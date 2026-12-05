import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String statusBucket = 'status-media';

/// Avise a faixa de status para recarregar: statusRefresh.value++
final ValueNotifier<int> statusRefresh = ValueNotifier<int>(0);

// ---------------------------------------------------------------------------
// Modelos
// ---------------------------------------------------------------------------

class StatusItem {
  StatusItem({
    required this.id,
    required this.authorId,
    required this.mediaUrl,
    required this.caption,
    required this.createdAt,
  });

  final String id;
  final String authorId;
  final String mediaUrl;
  final String caption;
  final DateTime? createdAt;
}

class StatusGroup {
  StatusGroup({
    required this.authorId,
    required this.name,
    required this.username,
    required this.avatarUrl,
    required this.isMe,
  });

  final String authorId;
  final String name;
  final String username;
  final String avatarUrl;
  final bool isMe;
  final List<StatusItem> items = [];

  DateTime? get latest => items.isEmpty ? null : items.last.createdAt;

  bool allSeen(Set<String> seen) => items.every((i) => seen.contains(i.id));
}

class StatusSplit {
  StatusSplit({required this.mine, required this.others});

  final StatusGroup? mine;
  final List<StatusGroup> others;
}

/// Tudo o que a faixa de status precisa (e que vai para o cache Hive).
class StatusData {
  StatusData({
    required this.rows,
    required this.seen,
    this.meId = '',
    this.meAvatar = '',
    this.meName = '',
  });

  final List<Map<String, dynamic>> rows;
  final Set<String> seen;
  final String meId;
  final String meAvatar;
  final String meName;

  factory StatusData.empty() => StatusData(rows: [], seen: <String>{});

  Map<String, dynamic> toJson() => {
        'rows': rows,
        'seen': (seen.toList()..sort()),
        'meId': meId,
        'meAvatar': meAvatar,
        'meName': meName,
      };

  factory StatusData.fromJson(Map<String, dynamic> json) {
    return StatusData(
      rows: (json['rows'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      seen: (json['seen'] as List).map((e) => e.toString()).toSet(),
      meId: (json['meId'] ?? '').toString(),
      meAvatar: (json['meAvatar'] ?? '').toString(),
      meName: (json['meName'] ?? '').toString(),
    );
  }

  /// Separa o meu status dos das outras pessoas (não vistos primeiro).
  StatusSplit split() {
    final map = <String, StatusGroup>{};

    for (final r in rows) {
      final authorId = (r['author_id'] ?? '').toString();
      var username = '';
      var display = '';
      var avatar = '';
      final profile = r['profiles'];
      if (profile is Map) {
        username = (profile['username'] ?? '').toString();
        display = (profile['display_name'] ?? '').toString();
        avatar = (profile['avatar_url'] ?? '').toString();
      }

      final group = map.putIfAbsent(
        authorId,
        () => StatusGroup(
          authorId: authorId,
          name: display.isNotEmpty
              ? display
              : (username.isNotEmpty ? username : 'Usuário'),
          username: username,
          avatarUrl: avatar,
          isMe: authorId == meId,
        ),
      );

      group.items.add(StatusItem(
        id: (r['id'] ?? '').toString(),
        authorId: authorId,
        mediaUrl: (r['media_url'] ?? '').toString(),
        caption: (r['caption'] ?? '').toString(),
        createdAt: DateTime.tryParse((r['created_at'] ?? '').toString())?.toLocal(),
      ));
    }

    StatusGroup? mine;
    final others = <StatusGroup>[];
    for (final g in map.values) {
      if (g.isMe) {
        mine = g;
      } else {
        others.add(g);
      }
    }

    others.sort((a, b) {
      final seenA = a.allSeen(seen);
      final seenB = b.allSeen(seen);
      if (seenA != seenB) return seenA ? 1 : -1;
      final la = a.latest;
      final lb = b.latest;
      if (la == null || lb == null) return 0;
      return lb.compareTo(la);
    });

    return StatusSplit(mine: mine, others: others);
  }
}

// ---------------------------------------------------------------------------
// Consultas e ações
// ---------------------------------------------------------------------------

Future<StatusData> fetchStatuses() async {
  final client = Supabase.instance.client;
  final me = client.auth.currentUser?.id ?? '';

  final data = await client
      .from('statuses')
      .select('id, author_id, media_url, caption, created_at, '
          'profiles!author_id(username, display_name, avatar_url)')
      .gt('expires_at', DateTime.now().toUtc().toIso8601String())
      .order('created_at', ascending: true)
      .limit(300);

  final rows = List<Map<String, dynamic>>.from(data);
  final ids = rows.map((r) => (r['id'] ?? '').toString()).toList();

  final seen = <String>{};
  if (ids.isNotEmpty) {
    final views = await client
        .from('status_views')
        .select('status_id')
        .eq('viewer_id', me)
        .inFilter('status_id', ids);
    for (final v in views) {
      seen.add((v['status_id'] ?? '').toString());
    }
  }

  var avatar = '';
  var name = '';
  try {
    final profile = await client
        .from('profiles')
        .select('avatar_url, display_name, username')
        .eq('id', me)
        .maybeSingle();
    if (profile != null) {
      avatar = (profile['avatar_url'] ?? '').toString();
      final display = (profile['display_name'] ?? '').toString();
      name = display.isNotEmpty ? display : (profile['username'] ?? '').toString();
    }
  } catch (_) {}

  return StatusData(
    rows: rows,
    seen: seen,
    meId: me,
    meAvatar: avatar,
    meName: name,
  );
}

/// Caminho do arquivo dentro do bucket, a partir da URL pública.
String? storagePathFromUrl(String url) {
  const marker = '/$statusBucket/';
  final i = url.indexOf(marker);
  if (i == -1) return null;
  var path = url.substring(i + marker.length);
  final q = path.indexOf('?');
  if (q != -1) path = path.substring(0, q);
  return Uri.decodeComponent(path);
}

/// Envia a foto e cria o status. Se a criação falhar, apaga a foto enviada.
Future<void> publishStatus({
  required Uint8List bytes,
  required String ext,
  required String contentType,
  String caption = '',
}) async {
  final client = Supabase.instance.client;
  final uid = client.auth.currentUser!.id;
  final path = '$uid/${DateTime.now().microsecondsSinceEpoch}.$ext';

  await client.storage.from(statusBucket).uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: contentType, cacheControl: '86400'),
      );

  try {
    await client.from('statuses').insert({
      'media_url': client.storage.from(statusBucket).getPublicUrl(path),
      'caption': caption.trim(),
    });
  } catch (_) {
    try {
      await client.storage.from(statusBucket).remove([path]);
    } catch (_) {}
    rethrow;
  }
}

Future<void> deleteStatus(StatusItem item) async {
  final client = Supabase.instance.client;
  await client.from('statuses').delete().eq('id', item.id);

  final path = storagePathFromUrl(item.mediaUrl);
  if (path != null) {
    try {
      await client.storage.from(statusBucket).remove([path]);
    } catch (_) {}
  }
}

/// Registra que eu vi o status (sem sobrescrever uma reação já dada).
Future<void> markStatusViewed(String statusId) async {
  final client = Supabase.instance.client;
  final uid = client.auth.currentUser?.id ?? '';
  await client.from('status_views').upsert(
    {'status_id': statusId, 'viewer_id': uid},
    onConflict: 'status_id,viewer_id',
    ignoreDuplicates: true,
  );
}

/// reaction == null remove a reação.
Future<void> setStatusReaction(String statusId, String? reaction) async {
  final client = Supabase.instance.client;
  final uid = client.auth.currentUser?.id ?? '';
  await client.from('status_views').upsert(
    {'status_id': statusId, 'viewer_id': uid, 'reaction': reaction},
    onConflict: 'status_id,viewer_id',
  );
}

Future<String?> fetchMyStatusReaction(String statusId) async {
  final client = Supabase.instance.client;
  final uid = client.auth.currentUser?.id ?? '';
  final row = await client
      .from('status_views')
      .select('reaction')
      .eq('status_id', statusId)
      .eq('viewer_id', uid)
      .maybeSingle();
  final r = row?['reaction'];
  return (r == null || r.toString().isEmpty) ? null : r.toString();
}

/// Quem viu o status (só o dono consegue ler).
Future<List<Map<String, dynamic>>> fetchStatusViewers(String statusId) async {
  final rows = await Supabase.instance.client
      .from('status_views')
      .select('viewed_at, reaction, '
          'profiles!viewer_id(username, display_name, avatar_url)')
      .eq('status_id', statusId)
      .order('viewed_at', ascending: false)
      .limit(500);
  return List<Map<String, dynamic>>.from(rows);
}

/// Apaga os meus status vencidos e as fotos deles do Storage.
Future<void> purgeMyExpiredStatuses() async {
  try {
    final client = Supabase.instance.client;
    final urls = await client.rpc('delete_my_expired_statuses');
    if (urls is List && urls.isNotEmpty) {
      final paths = urls
          .map((u) => storagePathFromUrl(u.toString()))
          .whereType<String>()
          .toList();
      if (paths.isNotEmpty) {
        await client.storage.from(statusBucket).remove(paths);
      }
    }
  } catch (_) {}
}
