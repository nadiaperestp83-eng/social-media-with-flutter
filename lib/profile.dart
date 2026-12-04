import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/create_post.dart';
import 'package:walkthrough1/edit_profile.dart';
import 'package:walkthrough1/post_card.dart';
import 'package:walkthrough1/profile_data.dart';
import 'package:walkthrough1/profile_settings.dart';

/// Perfil. Sem [userId] mostra o perfil de quem está logado (aba Perfil).
/// Com [userId] mostra o perfil de outra pessoa.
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

  String get _myId => Supabase.instance.client.auth.currentUser?.id ?? '';
  String get _uid => widget.userId ?? _myId;
  bool get _isMe => _uid == _myId;

  @override
  void initState() {
    super.initState();
    postsRefresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    postsRefresh.removeListener(_load);
    super.dispose();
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
      setState(() {
        _profile = ProfileData.fromMap(row);
        _posts = posts;
        _extras = extras;
        _loading = false;
        _error = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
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

  Widget _cameraButton(VoidCallback onTap) {
    return Material(
      color: Colors.grey[200],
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
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(Icons.photo_camera, size: 22, color: Colors.grey[900]),
        ),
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
                child: Container(
                  color: Colors.orange[50],
                  child: p.coverUrl != null
                      ? GestureDetector(
                          onTap: () => openImageViewer(context, p.coverUrl!),
                          child: Image.network(
                            p.coverUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) =>
                                Container(color: Colors.orange[50]),
                          ),
                        )
                      : null,
                ),
              ),
              if (_isMe)
                Positioned(
                  right: 12,
                  top: 190 - 12 - 40,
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
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: CircleAvatar(
                              radius: 64,
                              backgroundColor: Colors.orange[100],
                              backgroundImage:
                                  hasAvatar ? NetworkImage(p.avatarUrl!) : null,
                              child: hasAvatar
                                  ? null
                                  : Text(
                                      p.name[0].toUpperCase(),
                                      style: GoogleFonts.lato(
                                          color: Colors.orange[800],
                                          fontSize: 48,
                                          fontWeight: FontWeight.bold),
                                    ),
                            ),
                          ),
                        ),
                        if (_isMe)
                          Positioned(
                            right: 2,
                            bottom: 6,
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
        SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            p.name,
            textAlign: TextAlign.center,
            style: GoogleFonts.lato(
                color: Colors.grey[900],
                fontSize: 26,
                letterSpacing: 0.5,
                fontWeight: FontWeight.bold),
          ),
        ),
        if (p.username.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '@${p.username}',
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  color: Colors.grey[600],
                  fontSize: 16,
                  letterSpacing: 1,
                  fontWeight: FontWeight.normal),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: postsLabel,
                  style: GoogleFonts.lato(
                      color: Colors.grey[900],
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
                ),
                TextSpan(
                  text: ' posts',
                  style: GoogleFonts.lato(
                      color: Colors.grey[800],
                      fontSize: 16,
                      fontWeight: FontWeight.normal),
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),
        ),
        if (p.bio.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
            child: Text(
              p.bio,
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  color: Colors.grey[800],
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
                  color: Colors.orange, fontWeight: FontWeight.bold),
            ),
          ),
        if (p.city != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.location_on, size: 20, color: Colors.grey[900]),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    p.city!,
                    style: GoogleFonts.lato(
                        color: Colors.grey[900],
                        fontSize: 15,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        if (_isMe)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.orange[800],
                side: BorderSide(color: Colors.orange),
                minimumSize: Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _openEdit,
              icon: Icon(Icons.edit, size: 18),
              label: Text(
                'Editar perfil',
                style: GoogleFonts.lato(
                    fontSize: 15,
                    letterSpacing: 1,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ),
        SizedBox(height: 16),
      ],
    );
  }

  Widget _buildTabs() {
    Widget tab(String label, int index) {
      final selected = _tab == index;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => _tab = index),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? Colors.orange : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  color: selected ? Colors.orange[800] : Colors.grey[600],
                  fontSize: 17,
                  letterSpacing: 1,
                  fontWeight: FontWeight.bold),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.grey.shade300, width: 4),
          bottom: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      child: Row(children: [tab('Tudo', 0), tab('Fotos', 1)]),
    );
  }

  Widget _buildPersonalData(ProfileData p) {
    final rows = <Widget>[];

    void add(IconData icon, String text) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 26, color: Colors.grey[900]),
              SizedBox(width: 18),
              Expanded(
                child: Text(
                  text,
                  style: GoogleFonts.lato(
                      color: Colors.grey[900],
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Dados pessoais',
                  style: GoogleFonts.lato(
                      color: Colors.grey[900],
                      fontSize: 20,
                      fontWeight: FontWeight.bold),
                ),
              ),
              if (_isMe)
                IconButton(
                  icon: Icon(Icons.edit_outlined, color: Colors.grey[700]),
                  onPressed: _openEdit,
                ),
            ],
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Toque no lápis para adicionar cidade, nascimento e gênero.',
                style: GoogleFonts.lato(color: Colors.grey[600], fontSize: 14),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Colors.orange[100],
            backgroundImage: hasAvatar ? NetworkImage(p.avatarUrl!) : null,
            child: hasAvatar
                ? null
                : Text(
                    p.name[0].toUpperCase(),
                    style: GoogleFonts.lato(
                        color: Colors.orange[800], fontWeight: FontWeight.bold),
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
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  'No que você está pensando?',
                  style: GoogleFonts.lato(color: Colors.grey[700], fontSize: 15),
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
          padding: const EdgeInsets.fromLTRB(20, 30, 20, 8),
          child: Text(
            'Posts',
            style: GoogleFonts.lato(
                color: Colors.grey[900],
                fontSize: 20,
                fontWeight: FontWeight.bold),
          ),
        ),
        if (_isMe) _composerRow(p),
        if (_posts.isEmpty)
          Padding(
            padding: const EdgeInsets.all(28),
            child: Text(
              'Nenhuma postagem ainda.',
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(color: Colors.grey[500], fontSize: 15),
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
      return Padding(
        padding: const EdgeInsets.all(40),
        child: Text(
          'Nenhuma foto ainda.',
          textAlign: TextAlign.center,
          style: GoogleFonts.lato(color: Colors.grey[500], fontSize: 15),
        ),
      );
    }

    return GridView.count(
      shrinkWrap: true,
      physics: NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      mainAxisSpacing: 3,
      crossAxisSpacing: 3,
      padding: const EdgeInsets.all(3),
      children: urls
          .map((u) => GestureDetector(
                onTap: () => openImageViewer(context, u),
                child: networkImage(u),
              ))
          .toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;

    Widget body;
    if (p == null) {
      body = Center(
        child: _loading
            ? CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Não foi possível carregar o perfil.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.lato(
                          color: Colors.grey[700], fontSize: 15),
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
                            color: Colors.orange, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
      );
    } else {
      body = RefreshIndicator(
        color: Colors.orange,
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
                _buildConnections(),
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
        backgroundColor: Colors.white,
        iconTheme: IconThemeData(color: Colors.grey[800]),
        title: Text(
          p?.name ?? '',
          style: GoogleFonts.lato(
              color: Colors.grey[800],
              fontSize: 17,
              letterSpacing: 1,
              fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_isMe && p != null)
            IconButton(
              tooltip: 'Editar perfil',
              icon: Icon(Icons.edit, color: Colors.grey[800]),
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
      backgroundColor: Colors.white,
      body: body,
    );
  }
}
