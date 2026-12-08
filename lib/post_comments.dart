import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/app_cache.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/skeleton.dart';

/// Folha de comentários (comentar, responder, curtir e apagar), estilo Facebook.
Future<void> showCommentsSheet(
  BuildContext context, {
  required String postId,
  required String postAuthorId,
  required ValueChanged<int> onCountChanged,
}) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _CommentsSheet(
      postId: postId,
      postAuthorId: postAuthorId,
      onCountChanged: onCountChanged,
    ),
  );
}

class _Comment {
  _Comment({
    required this.id,
    required this.authorId,
    required this.parentId,
    required this.content,
    required this.createdAt,
    required this.name,
    required this.username,
    required this.avatarUrl,
  });

  final String id;
  final String authorId;
  final String? parentId;
  final String content;
  final DateTime? createdAt;
  final String name;
  final String username;
  final String avatarUrl;

  factory _Comment.fromMap(Map<String, dynamic> m) {
    final profile = m['profiles'];
    var username = '';
    var displayName = '';
    var avatar = '';
    if (profile is Map) {
      username = (profile['username'] ?? '').toString();
      displayName = (profile['display_name'] ?? '').toString();
      avatar = (profile['avatar_url'] ?? '').toString();
    }
    final parent = m['parent_id'];
    return _Comment(
      id: (m['id'] ?? '').toString(),
      authorId: (m['author_id'] ?? '').toString(),
      parentId: parent == null ? null : parent.toString(),
      content: (m['content'] ?? '').toString(),
      createdAt: DateTime.tryParse((m['created_at'] ?? '').toString())?.toLocal(),
      name: displayName.isNotEmpty
          ? displayName
          : (username.isNotEmpty ? username : 'Usuário'),
      username: username,
      avatarUrl: avatar,
    );
  }
}

class _CommentsSheet extends StatefulWidget {
  _CommentsSheet({
    required this.postId,
    required this.postAuthorId,
    required this.onCountChanged,
  });

  final String postId;
  final String postAuthorId;
  final ValueChanged<int> onCountChanged;

  @override
  _CommentsSheetState createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  List<_Comment> _comments = [];
  Map<String, Set<String>> _likes = {};
  bool _loading = true;
  bool _error = false;
  bool _sending = false;
  _Comment? _replyTo;

  String get _myId => Supabase.instance.client.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _restoreFromCache();
    _load();
  }

  String get _cacheKey => 'comments:${widget.postId}';

  /// Mostra na hora o que já foi carregado antes (sem spinner).
  void _restoreFromCache() {
    final cached = AppCache.read(_cacheKey);
    if (cached is! Map) return;
    try {
      _applyData(
        (cached['c'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
        (cached['l'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
      );
      _loading = false;
    } catch (_) {}
  }

  void _applyData(
    List<Map<String, dynamic>> data,
    List<Map<String, dynamic>> likeRows,
  ) {
    _comments = data.map((m) => _Comment.fromMap(m)).toList();
    final likes = <String, Set<String>>{};
    for (final r in likeRows) {
      final cid = (r['comment_id'] ?? '').toString();
      likes.putIfAbsent(cid, () => <String>{}).add((r['user_id'] ?? '').toString());
    }
    _likes = likes;
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final client = Supabase.instance.client;

      final data = await client
          .from('post_comments')
          .select('id, author_id, parent_id, content, created_at, '
              'profiles!author_id(username, display_name, avatar_url)')
          .eq('post_id', widget.postId)
          .order('created_at', ascending: true)
          .limit(500);

      final comments = List<Map<String, dynamic>>.from(data);

      var likeRows = <Map<String, dynamic>>[];
      if (comments.isNotEmpty) {
        final rows = await client
            .from('comment_likes')
            .select('comment_id, user_id')
            .inFilter(
                'comment_id', comments.map((c) => (c['id'] ?? '').toString()).toList());
        likeRows = List<Map<String, dynamic>>.from(rows);
      }

      if (!mounted) return;
      setState(() {
        _applyData(comments, likeRows);
        _loading = false;
        _error = false;
      });
      widget.onCountChanged(comments.length);
      AppCache.write(_cacheKey, {'c': comments, 'l': likeRows});
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // Com cache na tela, não mostra erro: só mantém o que já há.
        _error = _comments.isEmpty;
      });
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      final reply = _replyTo;
      // Resposta a uma resposta vira resposta ao comentário principal.
      final parentId = reply == null ? null : (reply.parentId ?? reply.id);

      await Supabase.instance.client.from('post_comments').insert({
        'post_id': widget.postId,
        'content': text,
        if (parentId != null) 'parent_id': parentId,
      });

      _input.clear();
      if (mounted) setState(() => _replyTo = null);
      await _load();
    } catch (_) {
      _snack('Não foi possível comentar. Tente de novo.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _startReply(_Comment c) {
    setState(() => _replyTo = c);
    if (c.parentId != null && c.username.isNotEmpty) {
      _input.text = '@${c.username} ';
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
    }
    _focus.requestFocus();
  }

  Future<void> _toggleLike(_Comment c) async {
    final set = _likes.putIfAbsent(c.id, () => <String>{});
    final liked = set.contains(_myId);

    setState(() {
      if (liked) {
        set.remove(_myId);
      } else {
        set.add(_myId);
      }
    });

    try {
      final client = Supabase.instance.client;
      if (liked) {
        await client
            .from('comment_likes')
            .delete()
            .eq('comment_id', c.id)
            .eq('user_id', _myId);
      } else {
        await client
            .from('comment_likes')
            .insert({'comment_id': c.id, 'user_id': _myId});
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (liked) {
            set.add(_myId);
          } else {
            set.remove(_myId);
          }
        });
      }
      _snack('Não foi possível curtir o comentário.');
    }
  }

  Future<void> _confirmDelete(_Comment c) async {
    final hasReplies = _comments.any((x) => x.parentId == c.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Apagar comentário?'),
        content: hasReplies
            ? Text('As respostas a este comentário também serão apagadas.')
            : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Apagar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await Supabase.instance.client
          .from('post_comments')
          .delete()
          .eq('id', c.id);
      if (_replyTo?.id == c.id && mounted) setState(() => _replyTo = null);
      await _load();
    } catch (_) {
      _snack('Não foi possível apagar o comentário.');
    }
  }

  String _ago(DateTime? d) {
    if (d == null) return '';
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'agora';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min';
    if (diff.inHours < 24) return '${diff.inHours} h';
    if (diff.inDays < 7) return '${diff.inDays} d';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }

  Widget _avatar(_Comment c, double radius) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: Brand.lilac,
      backgroundImage: c.avatarUrl.isNotEmpty ? CachedNetworkImageProvider(c.avatarUrl) : null,
      child: c.avatarUrl.isEmpty
          ? Text(
              c.name[0].toUpperCase(),
              style: GoogleFonts.inter(
                  color: Brand.link,
                  fontSize: radius * 0.9,
                  fontWeight: FontWeight.bold),
            )
          : null,
    );
  }

  Widget _commentTile(_Comment c, {required bool isReply}) {
    final likes = _likes[c.id] ?? <String>{};
    final liked = likes.contains(_myId);
    final canDelete = c.authorId == _myId || widget.postAuthorId == _myId;

    final actionStyle = GoogleFonts.inter(
        color: Colors.grey[600], fontSize: 13, fontWeight: FontWeight.bold);

    return Padding(
      padding: EdgeInsets.fromLTRB(isReply ? 56 : 16, 8, 16, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _avatar(c, isReply ? 14 : 18),
          SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onLongPress: canDelete ? () => _confirmDelete(c) : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Brand.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.name,
                          style: GoogleFonts.inter(
                              color: Colors.grey[900],
                              fontSize: 14,
                              fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 2),
                        Text(
                          c.content,
                          style: GoogleFonts.inter(
                              color: Colors.grey[900], fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 4),
                  child: Row(
                    children: [
                      Text(_ago(c.createdAt),
                          style: GoogleFonts.inter(
                              color: Colors.grey[500], fontSize: 13)),
                      SizedBox(width: 14),
                      InkWell(
                        onTap: () => _toggleLike(c),
                        child: Text(
                          'Curtir',
                          style: actionStyle.copyWith(
                              color: liked ? Brand.link : Colors.grey[600]),
                        ),
                      ),
                      SizedBox(width: 14),
                      InkWell(
                        onTap: () => _startReply(c),
                        child: Text('Responder', style: actionStyle),
                      ),
                      if (canDelete) ...[
                        SizedBox(width: 14),
                        InkWell(
                          onTap: () => _confirmDelete(c),
                          child: Text('Apagar', style: actionStyle),
                        ),
                      ],
                      Spacer(),
                      if (likes.isNotEmpty)
                        Text(
                          '👍 ${likes.length}',
                          style: GoogleFonts.inter(
                              color: Colors.grey[700], fontSize: 13),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading) return CommentsSkeleton();

    if (_error) {
      return Center(
        child: TextButton(
          onPressed: () {
            setState(() {
              _loading = true;
              _error = false;
            });
            _load();
          },
          child: Text(
            'Não foi possível carregar. Toque para tentar de novo.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(color: Colors.grey[700]),
          ),
        ),
      );
    }

    if (_comments.isEmpty) {
      return Center(
        child: Text(
          'Seja o primeiro a comentar.',
          style: GoogleFonts.inter(color: Colors.grey[500], fontSize: 15),
        ),
      );
    }

    final roots = _comments.where((c) => c.parentId == null).toList();
    final children = <Widget>[];
    for (final root in roots) {
      children.add(_commentTile(root, isReply: false));
      for (final reply in _comments.where((c) => c.parentId == root.id)) {
        children.add(_commentTile(reply, isReply: true));
      }
    }

    return ListView(children: children);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.88,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _comments.isEmpty
                          ? 'Comentários'
                          : (_comments.length == 1
                              ? '1 comentário'
                              : '${_comments.length} comentários'),
                      style: GoogleFonts.inter(
                          color: Colors.grey[800],
                          fontSize: 18,
                          letterSpacing: 0,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: Colors.grey[700]),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1),
            Expanded(child: _buildList()),
            if (_replyTo != null)
              Container(
                color: Brand.surface,
                padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Respondendo a ${_replyTo!.name}',
                        style: GoogleFonts.inter(
                            color: Colors.grey[700], fontSize: 13),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, size: 18),
                      onPressed: () {
                        setState(() => _replyTo = null);
                        _input.clear();
                      },
                    ),
                  ],
                ),
              ),
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.grey.shade300)),
              ),
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              child: SafeArea(
                top: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        focusNode: _focus,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 1000,
                        textCapitalization: TextCapitalization.sentences,
                        buildCounter: (context,
                                {required currentLength,
                                required isFocused,
                                required maxLength}) =>
                            null,
                        decoration: InputDecoration(
                          hintText: 'Escreva um comentário...',
                          filled: true,
                          fillColor: Brand.surface,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: _sending
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(Icons.send, color: Brand.pink),
                      onPressed: _sending ? null : _send,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
