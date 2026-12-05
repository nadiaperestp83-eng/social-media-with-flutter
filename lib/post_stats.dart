import 'package:supabase_flutter/supabase_flutter.dart';

/// [chave, emoji, rótulo]
const List<List<String>> kReactions = [
  ['like', '👍', 'Curtir'],
  ['love', '❤️', 'Amei'],
  ['haha', '😂', 'Haha'],
  ['wow', '😮', 'Uau'],
  ['sad', '😢', 'Triste'],
];

String reactionEmoji(String key) {
  for (final r in kReactions) {
    if (r[0] == key) return r[1];
  }
  return '👍';
}

String reactionLabel(String key) {
  for (final r in kReactions) {
    if (r[0] == key) return r[2];
  }
  return 'Curtir';
}

class PostStats {
  PostStats({
    Map<String, int>? reactions,
    this.commentCount = 0,
    this.shareCount = 0,
    this.myReaction,
  }) : reactions = reactions ?? <String, int>{};

  Map<String, int> reactions;
  int commentCount;
  int shareCount;
  String? myReaction;

  int get totalReactions => reactions.values.fold(0, (a, b) => a + b);

  PostStats copy() => PostStats(
        reactions: Map<String, int>.from(reactions),
        commentCount: commentCount,
        shareCount: shareCount,
        myReaction: myReaction,
      );

  Map<String, dynamic> toMap() => {
        'reactions': reactions,
        'comment_count': commentCount,
        'share_count': shareCount,
        'my_reaction': myReaction,
      };

  factory PostStats.fromMap(Map<String, dynamic> map) {
    final raw = map['reactions'];
    final reactions = <String, int>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        final n = v is num ? v.toInt() : int.tryParse(v.toString()) ?? 0;
        if (n > 0) reactions[k.toString()] = n;
      });
    }
    int asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    final mine = map['my_reaction'];
    return PostStats(
      reactions: reactions,
      commentCount: asInt(map['comment_count']),
      shareCount: asInt(map['share_count']),
      myReaction: (mine == null || mine.toString().isEmpty) ? null : mine.toString(),
    );
  }
}

/// Reações, comentários e compartilhamentos de vários posts de uma vez.
Future<Map<String, PostStats>> fetchPostStats(
  List<Map<String, dynamic>> posts,
) async {
  final ids = posts
      .map((p) => (p['id'] ?? '').toString())
      .where((s) => s.isNotEmpty)
      .toList();
  if (ids.isEmpty) return {};

  try {
    final rows = await Supabase.instance.client
        .rpc('get_post_stats', params: {'p_post_ids': ids});

    final result = <String, PostStats>{};
    if (rows is List) {
      for (final r in rows) {
        if (r is Map) {
          result[(r['post_id'] ?? '').toString()] =
              PostStats.fromMap(Map<String, dynamic>.from(r));
        }
      }
    }
    return result;
  } catch (_) {
    return {};
  }
}

/// reaction == null remove a reação do usuário.
Future<void> setPostReaction(String postId, String? reaction) async {
  final client = Supabase.instance.client;
  final uid = client.auth.currentUser?.id ?? '';

  if (reaction == null) {
    await client
        .from('post_reactions')
        .delete()
        .eq('post_id', postId)
        .eq('user_id', uid);
  } else {
    await client.from('post_reactions').upsert(
      {'post_id': postId, 'user_id': uid, 'reaction': reaction},
      onConflict: 'post_id,user_id',
    );
  }
}
