import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/post_comments.dart';
import 'package:walkthrough1/post_pickers.dart';
import 'package:walkthrough1/post_share.dart';
import 'package:walkthrough1/post_stats.dart';

/// Avise feed e perfil para recarregar: postsRefresh.value++
final ValueNotifier<int> postsRefresh = ValueNotifier<int>(0);

const String postSelectColumns =
    'id, author_id, content, media_urls, location, feeling, tagged_user_ids, '
    'shared_post_id, created_at, profiles!author_id(username, display_name, avatar_url)';

// ---------------------------------------------------------------------------
// Dados extras dos posts (pessoas marcadas, contagens e posts compartilhados)
// ---------------------------------------------------------------------------

class PostExtras {
  PostExtras({
    required this.taggedNames,
    required this.stats,
    required this.shared,
  });

  factory PostExtras.empty() =>
      PostExtras(taggedNames: {}, stats: {}, shared: {});

  final Map<String, String> taggedNames;
  final Map<String, PostStats> stats;
  final Map<String, Map<String, dynamic>> shared;

  PostStats statsFor(String postId) => stats[postId]?.copy() ?? PostStats();

  Map<String, dynamic> toJson() => {
        'tagged': taggedNames,
        'stats': stats.map((k, v) => MapEntry(k, v.toMap())),
        'shared': shared,
      };

  factory PostExtras.fromJson(Map<String, dynamic> json) {
    final tagged = (json['tagged'] as Map? ?? {})
        .map((k, v) => MapEntry(k.toString(), v.toString()));
    final stats = (json['stats'] as Map? ?? {}).map((k, v) => MapEntry(
        k.toString(), PostStats.fromMap(Map<String, dynamic>.from(v as Map))));
    final shared = (json['shared'] as Map? ?? {}).map(
        (k, v) => MapEntry(k.toString(), Map<String, dynamic>.from(v as Map)));
    return PostExtras(taggedNames: tagged, stats: stats, shared: shared);
  }

  Map<String, dynamic>? sharedFor(Map<String, dynamic> post) {
    final id = post['shared_post_id'];
    if (id == null) return null;
    return shared[id.toString()];
  }
}

/// Nomes das pessoas marcadas (uma consulta só para todos os posts).
Future<Map<String, String>> fetchTaggedNames(
  List<Map<String, dynamic>> posts,
) async {
  final ids = <String>{};
  for (final p in posts) {
    final t = p['tagged_user_ids'];
    if (t is List) ids.addAll(t.map((e) => e.toString()));
  }

  final names = <String, String>{};
  if (ids.isEmpty) return names;

  try {
    final rows = await Supabase.instance.client
        .from('profiles')
        .select('id, username, display_name')
        .inFilter('id', ids.toList());
    for (final r in rows) {
      final u = TaggedUser.fromMap(r);
      names[u.id] = u.label;
    }
  } catch (_) {}
  return names;
}

/// Posts originais dos compartilhamentos.
Future<Map<String, Map<String, dynamic>>> fetchSharedPosts(
  List<Map<String, dynamic>> posts,
) async {
  final ids = <String>{};
  for (final p in posts) {
    final s = p['shared_post_id'];
    if (s != null) ids.add(s.toString());
  }
  if (ids.isEmpty) return {};

  try {
    final rows = await Supabase.instance.client
        .from('posts')
        .select('id, author_id, content, media_urls, created_at, '
            'profiles!author_id(username, display_name, avatar_url)')
        .inFilter('id', ids.toList());
    return {
      for (final r in rows) (r['id'] ?? '').toString(): Map<String, dynamic>.from(r),
    };
  } catch (_) {
    return {};
  }
}

Future<PostExtras> fetchPostExtras(List<Map<String, dynamic>> posts) async {
  final namesFuture = fetchTaggedNames(posts);
  final statsFuture = fetchPostStats(posts);
  final sharedFuture = fetchSharedPosts(posts);

  return PostExtras(
    taggedNames: await namesFuture,
    stats: await statsFuture,
    shared: await sharedFuture,
  );
}

// ---------------------------------------------------------------------------
// Imagens
// ---------------------------------------------------------------------------

Widget networkImage(String url, {BoxFit fit = BoxFit.cover, double? width}) {
  return CachedNetworkImage(
    imageUrl: url,
    width: width,
    fit: fit,
    placeholder: (context, _) => Container(
      width: width,
      height: 200,
      color: Colors.grey[200],
      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
    ),
    errorWidget: (context, _, __) => Container(
      width: width,
      height: 200,
      color: Colors.grey[200],
      child: Icon(Icons.broken_image, color: Colors.grey[500]),
    ),
  );
}

void openImageViewer(BuildContext context, String url) {
  showDialog(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.black,
      insetPadding: EdgeInsets.zero,
      child: GestureDetector(
        onTap: () => Navigator.of(dialogContext).pop(),
        child: InteractiveViewer(
          child: Center(child: networkImage(url, fit: BoxFit.contain)),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Card do post
// ---------------------------------------------------------------------------

class PostCard extends StatefulWidget {
  PostCard({
    Key? key,
    required this.post,
    required this.extras,
    this.onTapAuthor,
  }) : super(key: key);

  final Map<String, dynamic> post;
  final PostExtras extras;

  /// Toque no avatar/nome do autor (null = não faz nada).
  final VoidCallback? onTapAuthor;

  @override
  _PostCardState createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  late PostStats _stats;

  String get _postId => (widget.post['id'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _stats = widget.extras.statsFor(_postId);
  }

  @override
  void didUpdateWidget(PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.extras, widget.extras)) {
      _stats = widget.extras.statsFor(_postId);
    }
  }

  // ----------------------------------------------------------------- ações

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _applyReaction(String? reaction) {
    final prev = _stats.myReaction;
    if (prev != null) {
      final left = (_stats.reactions[prev] ?? 1) - 1;
      if (left <= 0) {
        _stats.reactions.remove(prev);
      } else {
        _stats.reactions[prev] = left;
      }
    }
    if (reaction != null) {
      _stats.reactions[reaction] = (_stats.reactions[reaction] ?? 0) + 1;
    }
    _stats.myReaction = reaction;
  }

  Future<void> _react(String? reaction) async {
    final backup = _stats.copy();
    setState(() => _applyReaction(reaction));
    try {
      await setPostReaction(_postId, reaction);
    } catch (_) {
      if (mounted) setState(() => _stats = backup);
      _snack('Não foi possível reagir. Tente de novo.');
    }
  }

  void _toggleLike() => _react(_stats.myReaction == null ? 'like' : null);

  Future<String?> _pickReaction(BuildContext anchor) {
    final box = anchor.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    final screenWidth = MediaQuery.of(anchor).size.width;
    final left = origin.dx.clamp(8.0, screenWidth - 260.0).toDouble();

    return showDialog<String>(
      context: anchor,
      useSafeArea: false,
      barrierColor: Colors.transparent,
      builder: (dialogContext) => Stack(
        children: [
          Positioned(
            left: left,
            top: origin.dy - 64,
            child: Material(
              elevation: 8,
              color: Colors.white,
              borderRadius: BorderRadius.circular(30),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: kReactions
                      .map(
                        (r) => InkWell(
                          borderRadius: BorderRadius.circular(24),
                          onTap: () => Navigator.of(dialogContext).pop(r[0]),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Text(r[1], style: TextStyle(fontSize: 30)),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _longPressLike(BuildContext anchor) async {
    final picked = await _pickReaction(anchor);
    if (picked != null && picked != _stats.myReaction) {
      _react(picked);
    }
  }

  void _openComments() {
    showCommentsSheet(
      context,
      postId: _postId,
      postAuthorId: (widget.post['author_id'] ?? '').toString(),
      onCountChanged: (count) {
        if (mounted) setState(() => _stats.commentCount = count);
      },
    );
  }

  void _openShare() {
    final messenger = ScaffoldMessenger.of(context);
    showShareSheet(
      context,
      post: widget.post,
      onShared: () {
        postsRefresh.value++;
        messenger.showSnackBar(
          SnackBar(content: Text('Publicação compartilhada no seu perfil.')),
        );
      },
    );
  }

  // -------------------------------------------------------------------- UI

  String _formatDate(dynamic raw) {
    final d = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }

  List<String> _mediaOf(Map<String, dynamic> post) {
    final raw = post['media_urls'];
    return raw is List ? raw.map((e) => e.toString()).toList() : <String>[];
  }

  Widget _buildMedia(
    BuildContext context,
    List<String> urls, {
    double horizontal = 20,
    double top = 12,
  }) {
    if (urls.isEmpty) return SizedBox.shrink();

    if (urls.length == 1) {
      return Padding(
        padding: EdgeInsets.only(left: horizontal, right: horizontal, top: top),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: GestureDetector(
            onTap: () => openImageViewer(context, urls[0]),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: 360),
              child: networkImage(urls[0], width: double.infinity),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(left: horizontal, right: horizontal, top: top),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: GridView.count(
          shrinkWrap: true,
          physics: NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          children: urls
              .map((u) => GestureDetector(
                    onTap: () => openImageViewer(context, u),
                    child: networkImage(u),
                  ))
              .toList(),
        ),
      ),
    );
  }

  /// Caixa do post original dentro de um compartilhamento.
  Widget _buildShared(BuildContext context, Map<String, dynamic>? original) {
    final box = BoxDecoration(
      border: Border.all(color: Brand.lilac, width: 1.5),
      borderRadius: BorderRadius.circular(12),
    );

    if (original == null) {
      return Container(
        margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        padding: const EdgeInsets.all(16),
        decoration: box,
        child: Text(
          'Este conteúdo não está mais disponível.',
          style: GoogleFonts.lato(color: Colors.grey[600], fontSize: 14),
        ),
      );
    }

    final profile = original['profiles'];
    var username = '';
    var displayName = '';
    var avatarUrl = '';
    if (profile is Map) {
      username = (profile['username'] ?? '').toString();
      displayName = (profile['display_name'] ?? '').toString();
      avatarUrl = (profile['avatar_url'] ?? '').toString();
    }
    final name = displayName.isNotEmpty
        ? displayName
        : (username.isNotEmpty ? username : 'Usuário');
    final content = (original['content'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      decoration: box,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: Brand.lilac,
                  backgroundImage:
                      avatarUrl.isNotEmpty ? CachedNetworkImageProvider(avatarUrl) : null,
                  child: avatarUrl.isEmpty
                      ? Text(
                          name[0].toUpperCase(),
                          style: GoogleFonts.lato(
                              color: Brand.link,
                              fontWeight: FontWeight.bold),
                        )
                      : null,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: GoogleFonts.lato(
                            color: Colors.grey[800],
                            fontSize: 15,
                            fontWeight: FontWeight.bold),
                      ),
                      Text(
                        _formatDate(original['created_at']),
                        style: GoogleFonts.lato(
                            color: Colors.grey[500], fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (content.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Text(
                content,
                style: GoogleFonts.lato(
                    color: Colors.grey[700], fontSize: 15, letterSpacing: 0.5),
              ),
            ),
          _buildMedia(context, _mediaOf(original), horizontal: 0, top: 10),
          SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _summaryRow() {
    final total = _stats.totalReactions;
    if (total == 0) return SizedBox.shrink();

    final sorted = _stats.reactions.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(3).map((e) => e.key).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Row(
        children: [
          ...top.map(
            (k) => Padding(
              padding: const EdgeInsets.only(right: 2),
              child: Text(reactionEmoji(k), style: TextStyle(fontSize: 18)),
            ),
          ),
          SizedBox(width: 6),
          Text(
            '$total',
            style: GoogleFonts.lato(color: Colors.grey[700], fontSize: 15),
          ),
        ],
      ),
    );
  }

  Widget _pill({
    required Widget child,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return Material(
      color: Brand.background,
      shape: StadiumBorder(),
      child: InkWell(
        customBorder: StadiumBorder(),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Center(child: child),
        ),
      ),
    );
  }

  Widget _iconCount(IconData icon, int count) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 22, color: Colors.grey[800]),
        if (count > 0) ...[
          SizedBox(width: 6),
          Text(
            '$count',
            style: GoogleFonts.lato(color: Colors.grey[800], fontSize: 16),
          ),
        ],
      ],
    );
  }

  Widget _likeContent() {
    final mine = _stats.myReaction;
    final total = _stats.totalReactions;

    Widget icon;
    Color color = Colors.grey[800]!;
    if (mine == null) {
      icon = Icon(Icons.thumb_up_alt_outlined, size: 22, color: color);
    } else if (mine == 'like') {
      color = Brand.link;
      icon = Icon(Icons.thumb_up, size: 22, color: color);
    } else {
      color = Brand.link;
      icon = Text(reactionEmoji(mine), style: TextStyle(fontSize: 20));
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        if (total > 0) ...[
          SizedBox(width: 6),
          Text(
            '$total',
            style: GoogleFonts.lato(color: color, fontSize: 16),
          ),
        ],
      ],
    );
  }

  Widget _actionsRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Row(
        children: [
          Expanded(
            child: Builder(
              builder: (btnContext) => _pill(
                onTap: _toggleLike,
                onLongPress: () => _longPressLike(btnContext),
                child: _likeContent(),
              ),
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: _pill(
              onTap: _openComments,
              child: _iconCount(Icons.chat_bubble_outline, _stats.commentCount),
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: _pill(
              onTap: _openShare,
              child: _iconCount(Icons.shortcut, _stats.shareCount),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;

    final profile = post['profiles'];
    var username = '';
    var displayName = '';
    var avatarUrl = '';
    if (profile is Map) {
      username = (profile['username'] ?? '').toString();
      displayName = (profile['display_name'] ?? '').toString();
      avatarUrl = (profile['avatar_url'] ?? '').toString();
    }

    final name = displayName.isNotEmpty
        ? displayName
        : (username.isNotEmpty ? username : 'Usuário');
    final initial = name[0].toUpperCase();
    final content = (post['content'] ?? '').toString();
    final when = _formatDate(post['created_at']);
    final subtitle = username.isNotEmpty ? '@$username  ·  $when' : when;

    final isRepost = post['shared_post_id'] != null;
    final urls = _mediaOf(post);

    final rawTagged = post['tagged_user_ids'];
    final tagged = rawTagged is List
        ? rawTagged
            .map((e) => widget.extras.taggedNames[e.toString()])
            .whereType<String>()
            .toList()
        : <String>[];

    final feeling = (post['feeling'] ?? '').toString();
    final location = (post['location'] ?? '').toString();

    final nameStyle = GoogleFonts.lato(
        color: Colors.grey[700],
        fontSize: 16,
        letterSpacing: 1,
        fontWeight: FontWeight.bold);
    final textStyle = GoogleFonts.lato(
        color: Colors.grey[700],
        fontSize: 14,
        letterSpacing: 0.5,
        fontWeight: FontWeight.normal);

    final headerSpans = buildPostHeaderSpans(
      name: name,
      feeling: feeling,
      tagged: tagged,
      location: location,
      nameStyle: nameStyle,
      textStyle: textStyle,
    );
    if (isRepost) {
      headerSpans.insert(
        1,
        TextSpan(text: ' compartilhou uma publicação', style: textStyle),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: Brand.card(radius: 26),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: widget.onTapAuthor,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 18.0, top: 10),
                child: Material(
                  elevation: 10,
                  color: Colors.white,
                  shape: CircleBorder(),
                  child: CircleAvatar(
                    radius: 29,
                    backgroundColor: Brand.lilac,
                    backgroundImage:
                        avatarUrl.isNotEmpty ? CachedNetworkImageProvider(avatarUrl) : null,
                    child: avatarUrl.isEmpty
                        ? Text(
                            initial,
                            style: GoogleFonts.lato(
                                color: Brand.link,
                                fontSize: 22,
                                fontWeight: FontWeight.bold),
                          )
                        : null,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding:
                          const EdgeInsets.only(left: 15.0, top: 13, right: 13),
                      child: Text.rich(TextSpan(children: headerSpans)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 15.0, top: 3),
                      child: Text(
                        subtitle,
                        style: GoogleFonts.lato(
                            color: Colors.grey[500],
                            fontSize: 12,
                            letterSpacing: 1,
                            fontWeight: FontWeight.normal),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (content.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 20.0, top: 16, right: 13),
            child: Text(
              content,
              style: GoogleFonts.lato(
                  color: Colors.grey[700],
                  fontSize: 15,
                  letterSpacing: 1,
                  fontWeight: FontWeight.normal),
            ),
          ),
        if (isRepost)
          _buildShared(context, widget.extras.sharedFor(post))
        else
          _buildMedia(context, urls),
        _summaryRow(),
        _actionsRow(),
      ],
      ),
    );
  }
}
