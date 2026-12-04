import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/post_pickers.dart';

/// Avise feed e perfil para recarregar: postsRefresh.value++
final ValueNotifier<int> postsRefresh = ValueNotifier<int>(0);

const String postSelectColumns =
    'id, author_id, content, media_urls, location, feeling, tagged_user_ids, '
    'created_at, profiles(username, display_name, avatar_url)';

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

Widget networkImage(String url, {BoxFit fit = BoxFit.cover, double? width}) {
  return Image.network(
    url,
    width: width,
    fit: fit,
    loadingBuilder: (context, child, progress) {
      if (progress == null) return child;
      return Container(
        width: width,
        height: 200,
        color: Colors.grey[200],
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    },
    errorBuilder: (context, error, stack) {
      return Container(
        width: width,
        height: 200,
        color: Colors.grey[200],
        child: Icon(Icons.broken_image, color: Colors.grey[500]),
      );
    },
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

class PostCard extends StatelessWidget {
  PostCard({
    Key? key,
    required this.post,
    required this.taggedNames,
    this.onTapAuthor,
  }) : super(key: key);

  final Map<String, dynamic> post;
  final Map<String, String> taggedNames;

  /// Toque no avatar/nome do autor (null = não faz nada).
  final VoidCallback? onTapAuthor;

  String _formatDate(dynamic raw) {
    final d = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _buildMedia(BuildContext context, List<String> urls) {
    if (urls.isEmpty) return SizedBox.shrink();

    if (urls.length == 1) {
      return Padding(
        padding: const EdgeInsets.only(left: 20.0, right: 20, top: 12),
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
      padding: const EdgeInsets.only(left: 20.0, right: 20, top: 12),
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

  @override
  Widget build(BuildContext context) {
    final profile = post['profiles'];
    String username = '';
    String displayName = '';
    String avatarUrl = '';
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

    final rawMedia = post['media_urls'];
    final urls = rawMedia is List
        ? rawMedia.map((e) => e.toString()).toList()
        : <String>[];

    final rawTagged = post['tagged_user_ids'];
    final tagged = rawTagged is List
        ? rawTagged
            .map((e) => taggedNames[e.toString()])
            .whereType<String>()
            .toList()
        : <String>[];

    final feeling = (post['feeling'] ?? '').toString();
    final location = (post['location'] ?? '').toString();

    final headerSpans = buildPostHeaderSpans(
      name: name,
      feeling: feeling,
      tagged: tagged,
      location: location,
      nameStyle: GoogleFonts.lato(
          color: Colors.grey[700],
          fontSize: 16,
          letterSpacing: 1,
          fontWeight: FontWeight.bold),
      textStyle: GoogleFonts.lato(
          color: Colors.grey[700],
          fontSize: 14,
          letterSpacing: 0.5,
          fontWeight: FontWeight.normal),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onTapAuthor,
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
                    backgroundColor: Colors.orange[100],
                    backgroundImage:
                        avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                    child: avatarUrl.isEmpty
                        ? Text(
                            initial,
                            style: GoogleFonts.lato(
                                color: Colors.orange[800],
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
        _buildMedia(context, urls),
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
}
