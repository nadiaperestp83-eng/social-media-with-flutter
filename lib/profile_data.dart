import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String profileColumns =
    'id, username, display_name, bio, avatar_url, cover_url, city, hometown, birth_date, gender';

class ProfileData {
  ProfileData({
    required this.id,
    required this.username,
    required this.displayName,
    required this.bio,
    this.avatarUrl,
    this.coverUrl,
    this.city,
    this.hometown,
    this.birthDate,
    this.gender,
  });

  final String id;
  final String username;
  final String displayName;
  final String bio;
  final String? avatarUrl;
  final String? coverUrl;
  final String? city;
  final String? hometown;
  final DateTime? birthDate;
  final String? gender;

  String get name => displayName.isNotEmpty
      ? displayName
      : (username.isNotEmpty ? username : 'Usuário');

  static String? _clean(dynamic value) {
    final s = value?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  factory ProfileData.fromMap(Map<String, dynamic> map) {
    return ProfileData(
      id: (map['id'] ?? '').toString(),
      username: (map['username'] ?? '').toString(),
      displayName: (map['display_name'] ?? '').toString(),
      bio: (map['bio'] ?? '').toString(),
      avatarUrl: _clean(map['avatar_url']),
      coverUrl: _clean(map['cover_url']),
      city: _clean(map['city']),
      hometown: _clean(map['hometown']),
      birthDate: DateTime.tryParse((map['birth_date'] ?? '').toString()),
      gender: _clean(map['gender']),
    );
  }
}

const List<String> _months = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

String formatBirthDate(DateTime d) =>
    '${d.day} de ${_months[d.month - 1]} de ${d.year}';

String birthDateToIso(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
}

// ---------------------------------------------------------------------------
// Fotos de perfil / capa
// ---------------------------------------------------------------------------

class ProfileImageException implements Exception {
  ProfileImageException(this.message);
  final String message;
}

class PickedImage {
  PickedImage({
    required this.bytes,
    required this.ext,
    required this.contentType,
  });

  final Uint8List bytes;
  final String ext;
  final String contentType;
}

const Map<String, String> _imageTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
};

const String _bucket = 'avatars';

/// Abre a galeria e devolve a imagem escolhida (ou null se cancelou).
Future<PickedImage?> pickProfileImage({required bool cover}) async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: cover ? 1600 : 800,
    imageQuality: 85,
  );
  if (file == null) return null;

  final bytes = await file.readAsBytes();
  if (bytes.length > 5 * 1024 * 1024) {
    throw ProfileImageException('A imagem pode ter no máximo 5 MB.');
  }

  var ext = 'jpg';
  final name = file.name.toLowerCase();
  final dot = name.lastIndexOf('.');
  if (dot != -1) {
    final e = name.substring(dot + 1);
    if (_imageTypes.containsKey(e)) ext = e;
  }

  return PickedImage(bytes: bytes, ext: ext, contentType: _imageTypes[ext]!);
}

/// Envia a imagem para avatars/<uid>/<kind>_<timestamp>.<ext> e devolve a URL pública.
Future<String> uploadProfileImage(
  String uid,
  String kind,
  PickedImage image,
) async {
  final client = Supabase.instance.client;
  final path =
      '$uid/${kind}_${DateTime.now().microsecondsSinceEpoch}.${image.ext}';
  await client.storage.from(_bucket).uploadBinary(
        path,
        image.bytes,
        fileOptions: FileOptions(
          contentType: image.contentType,
          cacheControl: '31536000',
        ),
      );
  return client.storage.from(_bucket).getPublicUrl(path);
}

/// Apaga a imagem antiga do Storage (best effort).
Future<void> removeStoredImage(String? url) async {
  if (url == null || url.isEmpty) return;
  const marker = '/$_bucket/';
  final i = url.indexOf(marker);
  if (i == -1) return;

  var path = url.substring(i + marker.length);
  final q = path.indexOf('?');
  if (q != -1) path = path.substring(0, q);

  try {
    await Supabase.instance.client.storage
        .from(_bucket)
        .remove([Uri.decodeComponent(path)]);
  } catch (_) {}
}
