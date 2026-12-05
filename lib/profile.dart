import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/app_cache.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/create_post.dart';
import 'package:walkthrough1/edit_profile.dart';
import 'package:walkthrough1/post_card.dart';
import 'package:walkthrough1/profile_data.dart';
import 'package:walkthrough1/profile_settings.dart';

/// Perfil. Sem [userId] mostra o perfil de quem está logado (aba Perfil).
/// Com [userId] mostra o perfil de outra pessoa.
///
/// Mostra na hora o cache local (Hive) e só reconstrói quando algo mudou.
class Profile extends StatefulWidget {
  Profile({Key? key, this.userId}) : super(key: key);

  final String? userId;

  @override
  _ProfileState createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  ProfileData? _profile;
  List<Map<String, dynamic>> _posts = [];
  PostExtras _extras = PostExtras.empty();
  bool _loading = true;
  bool _error = false;
  bool _busyImage = false;
  int _tab = 0;
  String? _snapshot;

  String get _myId => Supabase.instance.client.auth.currentUser?.id ?? '';
  String get _uid => widget.userId ?? _myId;
  bool get _isMe => _uid == _myId;
  String get _cacheKey => 'profile:$_uid';

  @override
  void initState() {
    super.initState();
    _restoreCache();
    postsRefresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    postsRefresh.removeListener(_load);
    super.dispose();
  }

  void _restoreCache() {
    final cached = AppCache.read(_cacheKey);
    if (cached is! Map) return;
    try {
      _profile = ProfileData.fromMap(
        Map<String, dynamic>.from(cached['profile'] as Map),
      );
      _posts = (cached['posts'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _extras = PostExtras.fromJson(
        Map<String, dynamic>.from(cached['extras'] as Map),
      );
      _loading = false;
      _snapshot = jsonEncode(cached);
    } catch (_) {
      _profile = null;
      _posts = [];
      _extras = PostExtras.empty();
    }
  }

  Future<void> _load() async {
    try {
      final client = Supabase.instance.client;

      final row = await client
          .from('profiles')
          .select(profileColumns)
          .eq('id', _uid)
          .maybeSingle();
      if (row == null) throw Exception('profile not found');

      final data = await client
          .from('posts')
          .select(postSelectColumns)
          .eq('author_id', _uid)
          .order('created_at', ascending: false)
          .limit(100);

      final posts = List<Map<String, dynamic>>.from(data);
      final extras = await fetchPostExtras(posts);

      if (!mounted) return;

      final payload = {
        'profile': row,
        'posts': posts,
        'extras': extras.toJson(),
      };
      final snapshot = jsonEncode(payload);

      // Igual ao que já está na tela: não reconstrói nada.
      if (snapshot == _snapshot && !_loading && !_error) return;

      setState(() {
        _profile = ProfileData.fromMap(row);
        _posts = posts;
        _extras = extras;
        _loading = false;
        _error = false;
        _snapshot = snapshot;
      });
      AppCache.write(_cacheKey, payload);
    } catch (_) {
      if (!mounted) return;
      // Com cache na tela, falha de rede passa em silêncio.
      if (_profile == null) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _changeImage({required bool cover}) async {
    final profile = _profile;
    if (_busyImage || profile == null) return;

    try {
      final picked = await pickProfileImage(cover: cover);
      if (picked == null) return;

      setState(() => _busyImage = true);

      final old = cover ? profile.coverUrl : profile.avatarUrl;
      final url =
          await uploadProfileImage(_uid, cover ? 'cover' : 'avatar', picked);

      await Supabase.instance.client
          .from('profiles')
          .update({cover ? 'cover_url' : 'avatar_url': url}).eq('id', _uid);

      await removeStoredImage(old);
      postsRefresh.value++; // recarrega perfil e feed
    } on ProfileImageException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Não foi possível atualizar a imagem.');
    } finally {
      if (mounted) setState(() => _busyImage = false);
    }
  }

  Future<void> _openEdit() async {
    final profile = _profile;
    if (profile == null) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => EditProfilePage(profile: profile),
      ),
    );
    // EditProfilePage já avisa o postsRefresh, que recarrega esta tela.
  }

  void _openCreatePost() {
    Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (context) => CreatePostPage()),
    );
  }

  // ------------------------------------------------------------------- UI

  Widget _card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(20),
    EdgeInsets margin = const EdgeInsets.fromLTRB(12, 0, 12, 12),
  }) {
    return Container(
      margin: margin,
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: Brand.card(radius: 26),
      child: child,
    );
  }

  Widget _cameraButton(VoidCallback onTap) {
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: Color(0x406F3ED6),
      shape: CircleBorder(),
      child: InkWell(
        customBorder: CircleBorder(),
        onTap: _busyImage ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(9.0),
          child: _busyImage
              ? SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Brand.pink,
                  ),
                )
              : Icon(Icons.photo_camera, size: 22, color: Brand.pink),
        ),
      ),
    );
  }

  Widget _infoPill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Brand.lilac, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Brand.pink),
          SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.lato(
                  color: Brand.ink, fontSize: 14, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(ProfileData p) {
    final hasAvatar = p.avatarUrl != null;
    final postsLabel = _posts.length >= 100 ? '100+' : '${_posts.length}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 254,
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 190,
                child: ClipRRect(
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Brand.peach, Brand.blush, Brand.lilac],
                      ),
                    ),
                    child: p.coverUrl != null
                        ? GestureDetector(
                            onTap: () => openImageViewer(context, p.coverUrl!),
                            child: CachedNetworkImage(
                              imageUrl: p.coverUrl!,
                              width: double.infinity,
                              height: 190,
                              fit: BoxFit.cover,
                              errorWidget: (context, _, __) => SizedBox.shrink(),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
              if (_isMe)
                Positioned(
                  right: 14,
                  top: 190 - 14 - 40,
                  child: _cameraButton(() => _changeImage(cover: true)),
                ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: SizedBox(
                    width: 136,
                    height: 136,
                    child: Stack(
                      children: [
                        GestureDetector(
                          onTap: hasAvatar
                              ? () => openImageViewer(context, p.avatarUrl!)
                              : null,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Brand.pinkVivid, Brand.purple],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x406F3ED6),
                                  blurRadius: 16,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: CircleAvatar(
                                radius: 60,
                                backgroundColor: Brand.lilac,
                                backgroundImage: hasAvatar
                                    ? CachedNetworkImageProvider(p.avatarUrl!)
                                    : null,
                                child: hasAvatar
                                    ? null
                                    : Text(
                                        p.name[0].toUpperCase(),
                                        style: GoogleFonts.playfairDisplay(
                                            color: Brand.link,
                                            fontSize: 48,
                                            fontWeight: FontWeight.bold),
                                      ),
                              ),
                            ),
                          ),
                        ),
                        if (_isMe)
                          Positioned(
                            right: 0,
                            bottom: 4,
                            child: _cameraButton(
                                () => _changeImage(cover: false)),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            p.name,
            textAlign: TextAlign.center,
            style: GoogleFonts.playfairDisplay(
                color: Brand.ink, fontSize: 28, fontWeight: FontWeight.bold),
          ),
        ),
        if (p.username.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '@${p.username}',
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  color: Brand.link,
                  fontSize: 16,
                  letterSpacing: 1,
                  fontWeight: FontWeight.bold),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _infoPill(Icons.grid_view_rounded, '$postsLabel posts'),
              if (p.city != null) _infoPill(Icons.location_on, p.city!),
            ],
          ),
        ),
        if (p.bio.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
            child: Text(
              p.bio,
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  color: Brand.ink,
                  fontSize: 15,
                  letterSpacing: 0.5,
                  fontWeight: FontWeight.normal),
            ),
          )
        else if (_isMe)
          TextButton(
            onPressed: _openEdit,
            child: Text(
              'Adicionar bio',
              style: GoogleFonts.lato(
                  color: Brand.link, fontWeight: FontWeight.bold),
            ),
          ),
        if (_isMe)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: GradientButton(
              label: 'Editar perfil',
              height: 46,
              onPressed: _openEdit,
            ),
          ),
        SizedBox(height: 18),
      ],
    );
  }

  Widget _buildTabs() {
    Widget tab(String label, int index) {
      final selected = _tab == index;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _tab = index),
          child: AnimatedContainer(
            duration: Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              gradient: selected ? Brand.gradient : null,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  color: selected ? Colors.white : Brand.inkSoft,
                  fontSize: 16,
                  letterSpacing: 1,
                  fontWeight: FontWeight.bold),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      padding: const EdgeInsets.all(5),
      decoration: Brand.card(radius: 30),
      child: Row(children: [tab('Tudo', 0), tab('Fotos', 1)]),
    );
  }

  Widget _buildPersonalData(ProfileData p) {
    final rows = <Widget>[];

    void add(IconData icon, String text) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Brand.background,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: Brand.pink),
              ),
              SizedBox(width: 14),
              Expanded(
                child: Text(
                  text,
                  style: GoogleFonts.lato(
                      color: Brand.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (p.city != null) add(Icons.location_on_outlined, p.city!);
    if (p.hometown != null) add(Icons.home_outlined, p.hometown!);
    if (p.birthDate != null) {
      add(Icons.cake_outlined, formatBirthDate(p.birthDate!));
    }
    if (p.gender != null) add(Icons.wc, p.gender!);

    if (rows.isEmpty && !_isMe) return SizedBox.shrink();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Dados pessoais',
                  style: GoogleFonts.lato(
                      color: Brand.ink,
                      fontSize: 19,
                      fontWeight: FontWeight.bold),
                ),
              ),
              if (_isMe)
                InkWell(
                  customBorder: CircleBorder(),
                  onTap: _openEdit,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(Icons.edit_outlined, color: Brand.pink),
                  ),
                ),
            ],
          ),
          SizedBox(height: 4),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Toque no lápis para adicionar cidade, nascimento e gênero.',
                style: GoogleFonts.lato(color: Brand.inkSoft, fontSize: 14),
              ),
            )
          else
            ...rows,
        ],
      ),
    );
  }

  // Seção de exemplo do fork (dados fictícios), agora chamada "Conexões".
  Widget _buildConnections() {
    return Column(
      children: [
        SizedBox(
          height: 20,
        ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 20.0, top: 0),
                  child: Row(
                    children: [
                      Icon(
                        Icons.person_search_outlined,
                        color: Colors.greenAccent,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 10, top: 4),
                        child: Text(
                          'Conexões',
                          style: GoogleFonts.lato(
                              color: Colors.grey[900],
                              fontSize: 16,
                              letterSpacing: 0,
                              fontWeight: FontWeight.bold),
                          textAlign: TextAlign.justify,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 20, top: 14),
                  child: Text(
                    '12 em comum',
                    style: GoogleFonts.lato(
                        color: Colors.grey[600],
                        fontSize: 14,
                        letterSpacing: 0,
                        fontWeight: FontWeight.normal),
                    textAlign: TextAlign.justify,
                  ),
                ),
              ],
            ),
            SizedBox(
              height: 20,
            ),
            Container(
              height: 130,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 20.0),
                        child: Material(
                          elevation: 6,
                          borderRadius: BorderRadius.all(Radius.circular(100)),
                          child: Padding(
                            padding: const EdgeInsets.all(5.0),
                            child: Container(
                              height: 70,
                              width: 70,
                              child: CircleAvatar(
                                backgroundImage: NetworkImage(
                                  'https://bloximages.newyork1.vip.townnews.com/roanoke.com/content/tncms/assets/v3/editorial/d/da/ddac1f83-ffae-5e84-a8e5-e71f8ff18119/5f3176da21b5c.image.jpg?crop=650%2C650%2C175%2C0&resize=1200%2C1200&order=crop%2Cresize',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                          padding: const EdgeInsets.only(left: 20.0, top: 10),
                          child: Text(
                            'Amy\nPatterson',
                            style: GoogleFonts.averageSans(
                                color: Colors.grey[700],
                                fontSize: 14,
                                letterSpacing: 1,
                                fontWeight: FontWeight.normal),
                            textAlign: TextAlign.center,
                          )),
                    ],
                  ),
                  Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 30.0),
                        child: Material(
                          elevation: 6,
                          borderRadius: BorderRadius.all(Radius.circular(100)),
                          child: Padding(
                            padding: const EdgeInsets.all(5.0),
                            child: Container(
                              height: 70,
                              width: 70,
                              child: CircleAvatar(
                                backgroundImage: NetworkImage(
                                  'https://cdn.psychologytoday.com/sites/default/files/styles/image-article_inline_full/public/field_blog_entry_images/2018-09/shutterstock_648907024.jpg?itok=ji6Xj8tv',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                          padding: const EdgeInsets.only(left: 30.0, top: 10),
                          child: Text(
                            'Buttle\nBenzos',
                            style: GoogleFonts.averageSans(
                                color: Colors.grey[700],
                                fontSize: 14,
                                letterSpacing: 1,
                                fontWeight: FontWeight.normal),
                            textAlign: TextAlign.center,
                          )),
                    ],
                  ),
                  Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 30.0),
                        child: Material(
                          elevation: 6,
                          borderRadius: BorderRadius.all(Radius.circular(100)),
                          child: Padding(
                            padding: const EdgeInsets.all(5.0),
                            child: Container(
                              height: 70,
                              width: 70,
                              child: CircleAvatar(
                                backgroundImage: NetworkImage(
                                  'https://www.theglobeandmail.com/resizer/a1tsouRgbsPGVK8OvdFYJqxNhEo=/4415x0/filters:quality(80)/arc-anglerfish-tgam-prod-tgam.s3.amazonaws.com/public/5HSZVXDII5BRRHH4S6KE4WZ7RE.jpg',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                          padding: const EdgeInsets.only(left: 30.0, top: 10),
                          child: Text(
                            'Trump\nDonald',
                            style: GoogleFonts.averageSans(
                                color: Colors.grey[700],
                                fontSize: 14,
                                letterSpacing: 1,
                                fontWeight: FontWeight.normal),
                            textAlign: TextAlign.center,
                          )),
                    ],
                  ),
                  Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 30.0),
                        child: Material(
                          elevation: 6,
                          borderRadius: BorderRadius.all(Radius.circular(100)),
                          child: Padding(
                            padding: const EdgeInsets.all(5.0),
                            child: Container(
                              height: 70,
                              width: 70,
                              child: CircleAvatar(
                                backgroundImage: NetworkImage(
                                  'https://www.readersdigest.ca/wp-content/uploads/2017/08/being-a-good-person.jpg',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                          padding: const EdgeInsets.only(left: 30.0, top: 10),
                          child: Text(
                            'Amy\nPatterson',
                            style: GoogleFonts.averageSans(
                                color: Colors.grey[700],
                                fontSize: 14,
                                letterSpacing: 1,
                                fontWeight: FontWeight.normal),
                            textAlign: TextAlign.center,
                          )),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 20,
            ),
            Material(
              borderRadius: BorderRadius.all(Radius.circular(5)),
              color: Colors.white,
              elevation: 2,
              child: Container(
                  height: 40,
                  width: MediaQuery.of(context).size.width / 1.1,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(5)),
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                  child: Center(
                      child: Text(
                    'Ver tudo',
                    style: GoogleFonts.averageSans(
                        color: Colors.grey[600],
                        fontSize: 14,
                        letterSpacing: 1,
                        fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ))),
            ),
      ],
    );
  }

  Widget _composerRow(ProfileData p) {
    final hasAvatar = p.avatarUrl != null;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: Brand.card(radius: 26),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Brand.lilac,
            backgroundImage:
                hasAvatar ? CachedNetworkImageProvider(p.avatarUrl!) : null,
            child: hasAvatar
                ? null
                : Text(
                    p.name[0].toUpperCase(),
                    style: GoogleFonts.lato(
                        color: Brand.link, fontWeight: FontWeight.bold),
                  ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: _openCreatePost,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                decoration: BoxDecoration(
                  color: Brand.background,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  'No que você está pensando?',
                  style: GoogleFonts.lato(color: Brand.inkSoft, fontSize: 15),
                ),
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.photo_library, color: Colors.green),
            onPressed: _openCreatePost,
          ),
        ],
      ),
    );
  }

  Widget _buildPosts(ProfileData p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 10, 20, 10),
          child: Text(
            'Posts',
            style: GoogleFonts.playfairDisplay(
                color: Brand.ink, fontSize: 24, fontWeight: FontWeight.bold),
          ),
        ),
        if (_isMe) _composerRow(p),
        if (_posts.isEmpty)
          Padding(
            padding: const EdgeInsets.all(28),
            child: Text(
              'Nenhuma postagem ainda.',
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(color: Brand.inkSoft, fontSize: 15),
            ),
          )
        else
          ..._posts.map(
            (post) => PostCard(
              key: ValueKey(post['id']),
              post: post,
              extras: _extras,
            ),
          ),
      ],
    );
  }

  Widget _buildPhotos() {
    final urls = <String>[];
    for (final post in _posts) {
      final media = post['media_urls'];
      if (media is List) urls.addAll(media.map((e) => e.toString()));
    }

    if (urls.isEmpty) {
      return _card(
        padding: const EdgeInsets.all(36),
        child: Text(
          'Nenhuma foto ainda.',
          textAlign: TextAlign.center,
          style: GoogleFonts.lato(color: Brand.inkSoft, fontSize: 15),
        ),
      );
    }

    return _card(
      padding: const EdgeInsets.all(8),
      child: GridView.count(
        shrinkWrap: true,
        physics: NeverScrollableScrollPhysics(),
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        children: urls
            .map((u) => GestureDetector(
                  onTap: () => openImageViewer(context, u),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: networkImage(u),
                  ),
                ))
            .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;

    Widget body;
    if (p == null) {
      body = Center(
        child: _loading
            ? CircularProgressIndicator(color: Brand.pink)
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Não foi possível carregar o perfil.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.lato(color: Brand.ink, fontSize: 15),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _loading = true;
                          _error = false;
                        });
                        _load();
                      },
                      child: Text(
                        'Tentar de novo',
                        style: GoogleFonts.lato(
                            color: Brand.link, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
      );
    } else {
      body = RefreshIndicator(
        color: Brand.pink,
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(p),
              _buildTabs(),
              if (_tab == 0) ...[
                _buildPersonalData(p),
                _card(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: _buildConnections(),
                ),
                _buildPosts(p),
              ] else
                _buildPhotos(),
              SizedBox(height: 30),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Brand.background,
        iconTheme: IconThemeData(color: Brand.ink),
        title: Text(
          p?.name ?? '',
          style: GoogleFonts.lato(
              color: Brand.ink,
              fontSize: 17,
              letterSpacing: 1,
              fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_isMe && p != null)
            IconButton(
              tooltip: 'Editar perfil',
              icon: Icon(Icons.edit, color: Brand.ink),
              onPressed: _openEdit,
            ),
          if (_isMe)
            InkWell(
              customBorder: CircleBorder(),
              onTap: () => showProfileSettingsSheet(context),
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Image.network(
                  'https://static.thenounproject.com/png/658625-200.png',
                  width: 35,
                ),
              ),
            ),
        ],
        centerTitle: true,
      ),
      backgroundColor: Brand.background,
      body: body,
    );
  }
}
