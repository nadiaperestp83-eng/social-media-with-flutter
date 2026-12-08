import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/app_cache.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/post_card.dart';
import 'package:walkthrough1/skeleton.dart';
import 'package:walkthrough1/status_create.dart';
import 'package:walkthrough1/status_data.dart';
import 'package:walkthrough1/status_viewer.dart';

/// Faixa de status (stories) da Home.
///
/// - Mostra na hora o cache local (Hive) e atualiza em segundo plano.
/// - Só reconstrói quando algo mudou.
/// - Novos status chegam sozinhos (Supabase Realtime).
class Status extends StatefulWidget {
  Status({Key? key}) : super(key: key);

  @override
  _StatusState createState() => _StatusState();
}

class _StatusState extends State<Status> {
  static const String _cacheKey = 'statuses';

  StatusData _data = StatusData.empty();
  bool _ready = false;
  String? _snapshot;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _restoreCache();
    statusRefresh.addListener(_load);
    postsRefresh.addListener(_load); // avatar novo depois de editar o perfil
    _load();
    _subscribe();
    purgeMyExpiredStatuses();
  }

  @override
  void dispose() {
    statusRefresh.removeListener(_load);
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
      _data = StatusData.fromJson(Map<String, dynamic>.from(cached));
      _snapshot = jsonEncode(_data.toJson());
      _ready = _data.meId.isNotEmpty;
    } catch (_) {
      _data = StatusData.empty();
    }
  }

  void _saveCache() {
    final json = _data.toJson();
    _snapshot = jsonEncode(json);
    AppCache.write(_cacheKey, json);
  }

  // ------------------------------------------------------------------- rede

  Future<void> _load() async {
    try {
      final fresh = await fetchStatuses();
      if (!mounted) return;

      final json = fresh.toJson();
      final snapshot = jsonEncode(json);
      if (snapshot == _snapshot && _ready) return; // nada mudou: não reconstrói

      setState(() {
        _data = fresh;
        _ready = true;
        _snapshot = snapshot;
      });
      AppCache.write(_cacheKey, json);
    } catch (_) {
      // Com cache na tela, falha de rede passa em silêncio.
      if (mounted && !_ready) setState(() => _ready = true);
    }
  }

  void _subscribe() {
    final client = Supabase.instance.client;
    _channel = client
        .channel('status-feed')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'statuses',
          callback: (_) => _load(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'statuses',
          callback: (_) => _load(),
        )
        .subscribe();
  }

  // ------------------------------------------------------------------- ações

  Future<void> _openCreate() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => CreateStatusPage(),
      ),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Status publicado por 24 horas!')),
      );
    }
  }

  Future<void> _openViewer(List<StatusGroup> playlist, int start) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => StatusViewerPage(
          groups: playlist,
          initialIndex: start,
          seen: _data.seen,
          onSeen: (_) {
            if (mounted) setState(() {});
          },
        ),
      ),
    );
    if (mounted) {
      setState(() {}); // anéis atualizados
      _saveCache();
    }
  }

  // --------------------------------------------------------------------- UI

  /// Mesmo desenho do fork (círculo com anel, nome embaixo e botão + no primeiro
  /// item), agora na cor primária: anel em gradiente = ainda não visto;
  /// anel cinza fino = já visto.
  Widget _tile({
    required String label,
    required String avatarUrl,
    required String initial,
    required bool unseen,
    required VoidCallback onTap,
    VoidCallback? onPlus,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            decoration: new BoxDecoration(color: Colors.white),
            height: 100,
            width: 87,
            child: Stack(
              children: <Widget>[
                Container(
                  height: 71,
                  width: 71,
                  margin: const EdgeInsets.fromLTRB(8, 25, 8, 4),
                  padding: const EdgeInsets.all(2.5),
                  decoration: unseen
                      ? BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Brand.pinkVivid, Brand.purple],
                          ),
                        )
                      : BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Brand.border, width: 2),
                        ),
                  child: Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: CircleAvatar(
                      backgroundColor: Brand.lilac,
                      backgroundImage: avatarUrl.isNotEmpty
                          ? CachedNetworkImageProvider(avatarUrl)
                          : null,
                      child: avatarUrl.isEmpty
                          ? Text(
                              initial,
                              style: GoogleFonts.inter(
                                  color: Brand.link,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold),
                            )
                          : null,
                    ),
                  ),
                ),
                if (onPlus != null)
                  Positioned(
                    bottom: 7,
                    right: 8,
                    child: GestureDetector(
                      onTap: onPlus,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          gradient: Brand.gradient,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: Icon(Icons.add, size: 16, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 87,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                  color: Brand.ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  String _shortName(String name) {
    final first = name.trim().split(' ').first;
    return first.isEmpty ? 'Usuário' : first;
  }

  @override
  Widget build(BuildContext context) {
    final split = _data.split();
    final mine = split.mine;
    final others = split.others;

    // Ordem de reprodução: meu status (se houver) e depois os das pessoas.
    final playlist = <StatusGroup>[if (mine != null) mine, ...others];

    final myName = _data.meName.isNotEmpty ? _data.meName : 'Você';

    if (!_ready) {
      return Container(color: Colors.white, child: StatusSkeleton());
    }

    return Container(
      color: Colors.white,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        children: [
          // Primeiro item: o meu status, com o botão + laranja.
          _tile(
            label: _shortName(myName),
            avatarUrl: _data.meAvatar,
            initial: myName[0].toUpperCase(),
            unseen: true,
            onTap: () {
              if (mine == null) {
                _openCreate();
              } else {
                _openViewer(playlist, 0);
              }
            },
            onPlus: _openCreate,
          ),
          for (var i = 0; i < others.length; i++)
            _tile(
              label: _shortName(others[i].name),
              avatarUrl: others[i].avatarUrl,
              initial: others[i].name[0].toUpperCase(),
              unseen: !others[i].allSeen(_data.seen),
              onTap: () => _openViewer(playlist, (mine != null ? 1 : 0) + i),
            ),
        ],
      ),
    );
  }
}
