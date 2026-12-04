import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/post_card.dart';
import 'package:walkthrough1/profile.dart';

// create_post.dart importa este arquivo para usar o postsRefresh.
export 'package:walkthrough1/post_card.dart' show postsRefresh;

/// Postagens reais do Supabase, mais recentes primeiro.
/// Se não houver postagens, não ocupa espaço no feed.
class PostsFeed extends StatefulWidget {
  PostsFeed({Key? key}) : super(key: key);

  @override
  _PostsFeedState createState() => _PostsFeedState();
}

class _PostsFeedState extends State<PostsFeed> {
  List<Map<String, dynamic>> _posts = [];
  PostExtras _extras = PostExtras.empty();
  bool _error = false;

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
      final data = await Supabase.instance.client
          .from('posts')
          .select(postSelectColumns)
          .order('created_at', ascending: false)
          .limit(30);

      final posts = List<Map<String, dynamic>>.from(data);
      final extras = await fetchPostExtras(posts);

      if (!mounted) return;
      setState(() {
        _posts = posts;
        _extras = extras;
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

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
            style: GoogleFonts.lato(
                color: Colors.grey[500],
                fontSize: 13,
                letterSpacing: 1,
                fontWeight: FontWeight.normal),
          ),
        ),
      );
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
