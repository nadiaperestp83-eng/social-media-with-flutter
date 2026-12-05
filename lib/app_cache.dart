import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

/// Cache local (Hive) em JSON.
/// Chaves com prefixo ("profile:<id>", "comments:<id>") ficam limitadas
/// às _maxPerGroup mais recentes.
class AppCache {
  AppCache._();

  static const int _maxPerGroup = 25;
  static Box<String>? _box;

  /// Abre o cache. Se falhar, o app funciona normalmente, só sem cache.
  static Future<void> init() async {
    try {
      await Hive.initFlutter();
      _box = await Hive.openBox<String>('app_cache');
    } catch (_) {
      _box = null;
    }
  }

  /// Lê um valor (Map, List, String...) ou null.
  static dynamic read(String key) {
    final box = _box;
    if (box == null) return null;
    final raw = box.get(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String key, dynamic value) async {
    final box = _box;
    if (box == null) return;
    try {
      await box.put(key, jsonEncode(value));
      final i = key.indexOf(':');
      if (i > 0) await _touch(box, key.substring(0, i), key);
    } catch (_) {}
  }

  static Future<void> remove(String key) async {
    try {
      await _box?.delete(key);
    } catch (_) {}
  }

  /// Apaga tudo (ao sair da conta ou excluir a conta).
  static Future<void> clear() async {
    try {
      await _box?.clear();
    } catch (_) {}
  }

  /// Garante que o cache pertence ao usuário logado.
  /// Se for outra pessoa, o cache antigo é descartado.
  static Future<void> bindUser(String? uid) async {
    final box = _box;
    if (box == null || uid == null) return;
    try {
      if (box.get('__owner') != uid) {
        await box.clear();
        await box.put('__owner', uid);
      }
    } catch (_) {}
  }

  static Future<void> _touch(Box<String> box, String group, String key) async {
    final indexKey = '__lru_$group';
    final raw = box.get(indexKey);
    final list = raw == null
        ? <String>[]
        : List<String>.from(jsonDecode(raw) as List);

    list.remove(key);
    list.add(key);
    while (list.length > _maxPerGroup) {
      await box.delete(list.removeAt(0));
    }
    await box.put(indexKey, jsonEncode(list));
  }
}
