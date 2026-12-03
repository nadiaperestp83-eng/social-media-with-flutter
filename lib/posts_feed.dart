import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Avise o feed para recarregar (ex.: depois de publicar): postsRefresh.value++
final ValueNotifier<int> postsRefresh = ValueNotifier<int>(0);

/// Postagens reais do Supabase, mais recentes primeiro.
/// Se não houver postagens, não ocupa espaço no feed.
class PostsFeed extends StatefulWidget {
  PostsFeed({Key? key}) : super(key: key);

  @override
  _PostsFeedState createState() => _PostsFeedState();
}

class _PostsFeedState extends State<PostsFeed> {
  List<Map<String, dynamic>> _posts = [];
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
          .select('id, content, created_at, profiles(username, display_name)')
          .order('created_at', ascending: false)
          .limit(30);

      if (!mounted) return;
      setState(() {
        _posts = List<Map<String, dynamic>>.from(data);
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  String _formatDate(dynamic raw) {
    final d = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _buildPost(Map<String, dynamic> post) {
    final profile = post['profiles'];
    String username = '';
    String displayName = '';
    if (profile is Map) {
      username = (profile['username'] ?? '').toString();
      displayName = (profile['display_name'] ?? '').toString();
    }

    final name = displayName.isNotEmpty
        ? displayName
        : (username.isNotEmpty ? username : 'Usuário');
    final initial = name[0].toUpperCase();
    final content = (post['content'] ?? '').toString();
    final when = _formatDate(post['created_at']);
    final subtitle = username.isNotEmpty ? '@$username  ·  $when' : when;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 18.0, top: 10),
              child: Material(
                elevation: 10,
                color: Colors.white,
                shape: CircleBorder(),
                child: CircleAvatar(
                  radius: 29,
                  backgroundColor: Colors.orange[100],
                  child: Text(
                    initial,
                    style: GoogleFonts.lato(
                        color: Colors.orange[800],
                        fontSize: 22,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 15.0, top: 13),
                    child: Text(
                      name,
                      style: GoogleFonts.lato(
                          color: Colors.grey[700],
                          fontSize: 16,
                          letterSpacing: 1,
                          fontWeight: FontWeight.bold),
                    ),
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
        SizedBox(
          height: 16,
        ),
        Padding(
          padding: const EdgeInsets.only(left: 18.0, right: 18),
          child: Divider(),
        ),
        SizedBox(
          height: 10,
        ),
      ],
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
      children: _posts.map(_buildPost).toList(),
    );
  }
}
