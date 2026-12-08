import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/app_cache.dart';
import 'package:walkthrough1/post_card.dart';
import 'package:walkthrough1/profile.dart';
import 'package:walkthrough1/skeleton.dart';

// create_post.dart importa este arquivo para usar o postsRefresh.
export 'package:walkthrough1/post_card.dart' show postsRefresh;

/// Postagens reais do Supabase, mais recentes primeiro.
///
/// - Mostra na hora o cache local (Hive) e atualiza em segundo plano.
/// - Só reconstrói a tela quando algo realmente mudou.
/// - Novos posts chegam sozinhos (Supabase Realtime).
/// Se não houver postagens, não ocupa espaço no feed.
class PostsFeed extends StatefulWidget {
  PostsFeed({Key? key}) : super(key: key);

  @override
  _PostsFeedState createState() => _PostsFeedState();
}

class _PostsFeedState extends State<PostsFeed> {
  static const int _limit = 30;
  static const String _cacheKey = 'feed';

  List<Map<String, dynamic>> _posts = [];
  PostExtras _extras = PostExtras.empty();
  bool _error = false;
  bool _ready = false; // false = ainda sem dados: mostra o esqueleto
  String? _snapshot; // JSON do que está na tela (para evitar reconstruir à toa)
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _restoreCache();
    postsRefresh.addListener(_load);
    _load();
    _subscribe();
  }

  @override
  void dispose() {
    postsRefresh.removeListener(_load);
    final channel = _channel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    super.dispose();
  }

  // ------------------------------------------------------------------ cache

  void _restoreCache() {
    final cached = AppCache.read(_cacheKey);
    if (cached is! Map) return;
    try {
      _posts = (cached['posts'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _extras = PostExtras.fromJson(
        Map<String, dynamic>.from(cached['extras'] as Map),
      );
      _snapshot = jsonEncode(cached);
      _ready = _posts.isNotEmpty;
    } catch (_) {
      _posts = [];
      _extras = PostExtras.empty();
    }
  }

  Map<String, dynamic> _payload() => {
        'posts': _posts,
        'extras': _extras.toJson(),
      };

  void _saveCache() {
    final payload = _payload();
    _snapshot = jsonEncode(payload);
    AppCache.write(_cacheKey, payload);
  }

  // ------------------------------------------------------------------- rede

  Future<void> _load() async {
    try {
      final data = await Supabase.instance.client
          .from('posts')
          .select(postSelectColumns)
          .order('created_at', ascending: false)
          .limit(_limit);

      final posts = List<Map<String, dynamic>>.from(data);
      final extras = await fetchPostExtras(posts);

      if (!mounted) return;

      final payload = {'posts': posts, 'extras': extras.toJson()};
      final snapshot = jsonEncode(payload);

      // Igual ao que já está na tela: não reconstrói nada.
      if (snapshot == _snapshot && !_error && _ready) return;

      setState(() {
        _posts = posts;
        _extras = extras;
        _error = false;
        _ready = true;
        _snapshot = snapshot;
      });
      AppCache.write(_cacheKey, payload);
    } catch (_) {
      // Com cache na tela, falha de rede passa em silêncio.
      if (mounted && _posts.isEmpty) setState(() => _error = true);
    }
  }

  // --------------------------------------------------------------- tempo real

  void _subscribe() {
    final client = Supabase.instance.client;
    _channel = client
        .channel('feed-posts')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'posts',
          callback: (payload) =>
              _onInserted((payload.newRecord['id'] ?? '').toString()),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'posts',
          callback: (payload) =>
              _onDeleted((payload.oldRecord['id'] ?? '').toString()),
        )
        .subscribe();
  }

  bool _has(String id) => _posts.any((p) => (p['id'] ?? '').toString() == id);

  Future<void> _onInserted(String id) async {
    if (id.isEmpty || _has(id)) return;
    try {
      final row = await Supabase.instance.client
          .from('posts')
          .select(postSelectColumns)
          .eq('id', id)
          .maybeSingle();
      if (row == null || !mounted || _has(id)) return;

      final extras = await fetchPostExtras([row]);
      if (!mounted || _has(id)) return;

      // Junta os dados extras sem trocar o objeto (os cards não reiniciam).
      _extras.taggedNames.addAll(extras.taggedNames);
      _extras.stats.addAll(extras.stats);
      _extras.shared.addAll(extras.shared);

      setState(() {
        _posts = [row, ..._posts].take(_limit).toList();
        _error = false;
      });
      _saveCache();
    } catch (_) {}
  }

  void _onDeleted(String id) {
    if (id.isEmpty || !_has(id) || !mounted) return;
    setState(() {
      _posts = _posts.where((p) => (p['id'] ?? '').toString() != id).toList();
    });
    _saveCache();
  }

  // --------------------------------------------------------------------- UI

  void _openProfile(Map<String, dynamic> post) {
    final authorId = (post['author_id'] ?? '').toString();
    if (authorId.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => Profile(userId: authorId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_error) {
      return InkWell(
        onTap: _load,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            'Não foi possível carregar as postagens. Toque para tentar de novo.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
                color: Colors.grey[500],
                fontSize: 13,
                letterSpacing: 0,
                fontWeight: FontWeight.normal),
          ),
        ),
      );
    }

    if (!_ready && _posts.isEmpty) {
      return FeedSkeleton();
    }

    if (_posts.isEmpty) {
      return SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _posts
          .map((post) => PostCard(
                key: ValueKey(post['id']),
                post: post,
                extras: _extras,
                onTapAuthor: () => _openProfile(post),
              ))
          .toList(),
    );
  }
}
