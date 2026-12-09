import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/hello_header.dart';

// ---------------------------------------------------------------------------
// Modelos
// ---------------------------------------------------------------------------

class ChatPeer {
  ChatPeer({
    required this.id,
    required this.name,
    required this.username,
    required this.avatarUrl,
  });

  final String id;
  final String name;
  final String username;
  final String avatarUrl;

  factory ChatPeer.fromProfile(Map<String, dynamic> m) {
    final username = (m['username'] ?? '').toString();
    final display = (m['display_name'] ?? '').toString();
    return ChatPeer(
      id: (m['id'] ?? '').toString(),
      name: display.isNotEmpty
          ? display
          : (username.isNotEmpty ? username : 'Usuário'),
      username: username,
      avatarUrl: (m['avatar_url'] ?? '').toString(),
    );
  }
}

/// Status: sending, sent, delivered, read, failed (minhas) e received (recebidas).
class ChatMessage {
  ChatMessage({
    required this.id,
    required this.fromMe,
    required this.text,
    required this.at,
    required this.status,
    this.queuedAt,
  });

  final String id;
  final bool fromMe;
  final String text;
  final DateTime at;
  String status;

  /// Quando entrou na fila do servidor (base da janela de 24 h).
  DateTime? queuedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'me': fromMe,
        't': text,
        'at': at.millisecondsSinceEpoch,
        's': status,
        'q': queuedAt?.millisecondsSinceEpoch,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> j) {
    final q = j['q'];
    return ChatMessage(
      id: (j['id'] ?? '').toString(),
      fromMe: j['me'] == true,
      text: (j['t'] ?? '').toString(),
      at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
      status: (j['s'] ?? 'sent').toString(),
      queuedAt:
          q == null ? null : DateTime.fromMillisecondsSinceEpoch((q as num).toInt()),
    );
  }
}

class ChatConversation {
  ChatConversation({
    required this.peerId,
    required this.name,
    required this.username,
    required this.avatarUrl,
    this.lastText = '',
    this.lastAt,
    this.lastFromMe = false,
    this.lastStatus = '',
    this.unread = 0,
  });

  final String peerId;
  String name;
  String username;
  String avatarUrl;
  String lastText;
  DateTime? lastAt;
  bool lastFromMe;
  String lastStatus;
  int unread;

  ChatPeer get peer => ChatPeer(
        id: peerId,
        name: name,
        username: username,
        avatarUrl: avatarUrl,
      );

  Map<String, dynamic> toJson() => {
        'id': peerId,
        'name': name,
        'user': username,
        'avatar': avatarUrl,
        'lt': lastText,
        'la': lastAt?.millisecondsSinceEpoch,
        'lm': lastFromMe,
        'ls': lastStatus,
        'u': unread,
      };

  factory ChatConversation.fromJson(Map<String, dynamic> j) {
    final la = j['la'];
    return ChatConversation(
      peerId: (j['id'] ?? '').toString(),
      name: (j['name'] ?? 'Usuário').toString(),
      username: (j['user'] ?? '').toString(),
      avatarUrl: (j['avatar'] ?? '').toString(),
      lastText: (j['lt'] ?? '').toString(),
      lastAt:
          la == null ? null : DateTime.fromMillisecondsSinceEpoch((la as num).toInt()),
      lastFromMe: j['lm'] == true,
      lastStatus: (j['ls'] ?? '').toString(),
      unread: ((j['u'] ?? 0) as num).toInt(),
    );
  }
}

class _LifecycleObserver extends WidgetsBindingObserver {
  _LifecycleObserver(this.service);

  final ChatService service;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    service._onLifecycle(state);
  }
}

// ---------------------------------------------------------------------------
// Serviço do chat
// ---------------------------------------------------------------------------

/// Chat sem histórico no servidor:
///  - as mensagens passam por uma fila temporária (tabela chat_events), que o
///    destinatário esvazia ao receber (ou expira em 24 h);
///  - o histórico fica só no aparelho (Hive);
///  - "digitando" (Broadcast) e "online" (Presence) são efêmeros.
class ChatService extends ChangeNotifier {
  ChatService._();

  static final ChatService instance = ChatService._();

  static const Duration _deliveryWindow = Duration(hours: 24);
  static const int _maxMessages = 1000;

  Box<String>? _box;
  String _me = '';
  bool _running = false;
  bool _foreground = true;
  String? _activePeer;

  final Map<String, ChatConversation> _convs = {};
  final Map<String, List<ChatMessage>> _msgs = {};
  final Set<String> _online = {};
  final Map<String, DateTime> _typingUntil = {};
  final Map<String, DateTime> _typingSentAt = {};
  final Map<String, RealtimeChannel> _typingOut = {};
  final Set<String> _seenEvents = {};

  RealtimeChannel? _eventsChannel;
  RealtimeChannel? _presenceChannel;
  RealtimeChannel? _typingInChannel;
  Timer? _expiryTimer;
  Timer? _typingTimer;
  Future<void> _queue = Future.value();

  late final _LifecycleObserver _observer = _LifecycleObserver(this);

  // ------------------------------------------------------------ leitura (UI)

  /// Conversas que já têm mensagens, da mais recente para a mais antiga.
  List<ChatConversation> get conversations {
    final list = _convs.values.where((c) => c.lastAt != null).toList();
    list.sort((a, b) => b.lastAt!.compareTo(a.lastAt!));
    return list;
  }

  int get totalUnread => _convs.values.fold(0, (sum, c) => sum + c.unread);

  List<ChatMessage> messagesOf(String peerId) =>
      List<ChatMessage>.unmodifiable(_msgsFor(peerId));

  bool isOnline(String peerId) => _online.contains(peerId);

  bool isTyping(String peerId) {
    final until = _typingUntil[peerId];
    return until != null && until.isAfter(DateTime.now());
  }

  // ------------------------------------------------------------- ciclo de vida

  Future<void> start() async {
    if (_running) return;
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return;

    _me = me;
    _running = true;
    _foreground = true;

    try {
      _box = await Hive.openBox<String>('chat_$me');
    } catch (_) {
      _box = null;
    }

    _loadAll();
    WidgetsBinding.instance.addObserver(_observer);
    _subscribeEvents();
    _subscribePresence();
    _subscribeTyping();
    _notify();

    unawaited(_purgeExpired());
    _enqueue(_fetchPending);
    _checkExpiry();
    _expiryTimer = Timer.periodic(Duration(minutes: 5), (_) => _checkExpiry());
  }

  Future<void> stop() async {
    if (!_running) return;
    _running = false;

    WidgetsBinding.instance.removeObserver(_observer);
    _expiryTimer?.cancel();
    _typingTimer?.cancel();

    final client = Supabase.instance.client;
    for (final channel in [
      _eventsChannel,
      _presenceChannel,
      _typingInChannel,
      ..._typingOut.values,
    ]) {
      if (channel != null) {
        try {
          await client.removeChannel(channel);
        } catch (_) {}
      }
    }
    _eventsChannel = null;
    _presenceChannel = null;
    _typingInChannel = null;
    _typingOut.clear();

    try {
      await _box?.close();
    } catch (_) {}
    _box = null;

    _convs.clear();
    _msgs.clear();
    _online.clear();
    _typingUntil.clear();
    _typingSentAt.clear();
    _seenEvents.clear();
    _activePeer = null;
    chatBadge.value = 0;
  }

  /// Apaga o histórico deste aparelho (ao excluir a conta).
  Future<void> wipeLocalData() async {
    final me = _me;
    await stop();
    if (me.isEmpty) return;
    try {
      await Hive.deleteBoxFromDisk('chat_$me');
    } catch (_) {}
  }

  void _onLifecycle(AppLifecycleState state) {
    if (!_running) return;
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _trackPresence();
      _enqueue(_fetchPending);
      _checkExpiry();
      final active = _activePeer;
      if (active != null) _sendRead(active);
    } else if (state == AppLifecycleState.paused) {
      _foreground = false;
      try {
        _presenceChannel?.untrack();
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------- armazenamento

  void _loadAll() {
    _convs.clear();
    _msgs.clear();
    final box = _box;
    if (box == null) return;

    for (final key in box.keys) {
      final k = key.toString();
      try {
        final raw = box.get(k);
        if (raw == null) continue;
        if (k.startsWith('c:')) {
          final c = ChatConversation.fromJson(
            Map<String, dynamic>.from(jsonDecode(raw) as Map),
          );
          _convs[c.peerId] = c;
        } else if (k.startsWith('m:')) {
          _msgs[k.substring(2)] = (jsonDecode(raw) as List)
              .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      } catch (_) {}
    }
  }

  List<ChatMessage> _msgsFor(String peerId) =>
      _msgs.putIfAbsent(peerId, () => <ChatMessage>[]);

  void _persistConv(String peerId) {
    final c = _convs[peerId];
    if (c == null) return;
    _box?.put('c:$peerId', jsonEncode(c.toJson()));
  }

  void _persistMsgs(String peerId) {
    final list = _msgsFor(peerId);
    if (list.length > _maxMessages) {
      list.removeRange(0, list.length - _maxMessages);
    }
    _box?.put('m:$peerId', jsonEncode(list.map((m) => m.toJson()).toList()));
  }

  void _refreshLast(String peerId) {
    final c = _convs[peerId];
    final list = _msgsFor(peerId);
    if (c == null || list.isEmpty) return;
    final last = list.last;
    c.lastText = last.text;
    c.lastAt = last.at;
    c.lastFromMe = last.fromMe;
    c.lastStatus = last.status;
  }

  void _save(String peerId) {
    _persistMsgs(peerId);
    _persistConv(peerId);
    _notify();
  }

  void _notify() {
    chatBadge.value = totalUnread;
    notifyListeners();
  }

  // ------------------------------------------------------------------ conversas

  /// Garante que a conversa existe (sem notificar a UI).
  void ensurePeer(ChatPeer peer) {
    final existing = _convs[peer.id];
    if (existing == null) {
      _convs[peer.id] = ChatConversation(
        peerId: peer.id,
        name: peer.name,
        username: peer.username,
        avatarUrl: peer.avatarUrl,
      );
      _persistConv(peer.id);
    } else {
      existing.name = peer.name;
      existing.username = peer.username;
      existing.avatarUrl = peer.avatarUrl;
    }
  }

  /// Abre a conversa: zera os não lidos e avisa a outra pessoa que li.
  void openConversation(String peerId) {
    _activePeer = peerId;
    final c = _convs[peerId];
    if (c != null && c.unread > 0) {
      c.unread = 0;
      _persistConv(peerId);
      _notify();
    }
    _sendRead(peerId);
  }

  void closeConversation() {
    final peer = _activePeer;
    _activePeer = null;
    if (peer != null) {
      final channel = _typingOut.remove(peer);
      if (channel != null) {
        Supabase.instance.client.removeChannel(channel);
      }
    }
  }

  /// Apaga a conversa só deste aparelho.
  Future<void> deleteConversation(String peerId) async {
    _convs.remove(peerId);
    _msgs.remove(peerId);
    await _box?.delete('c:$peerId');
    await _box?.delete('m:$peerId');
    _notify();
  }

  /// Atualiza nome e foto das pessoas das conversas.
  Future<void> refreshPeers() async {
    await _fetchProfiles(_convs.keys.toList());
  }

  Future<void> _fetchProfiles(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      final rows = await Supabase.instance.client
          .from('profiles')
          .select('id, username, display_name, avatar_url')
          .inFilter('id', ids);
      for (final r in rows) {
        final peer = ChatPeer.fromProfile(r);
        final c = _convs[peer.id];
        if (c == null) continue;
        c.name = peer.name;
        c.username = peer.username;
        c.avatarUrl = peer.avatarUrl;
        _persistConv(peer.id);
      }
      _notify();
    } catch (_) {}
  }

  // ------------------------------------------------------------------- envio

  Future<void> send(ChatPeer peer, String text) async {
    final body = text.trim();
    if (body.isEmpty || !_running) return;

    ensurePeer(peer);
    final msg = ChatMessage(
      id: _uuid(),
      fromMe: true,
      text: body,
      at: DateTime.now(),
      status: 'sending',
    );
    _msgsFor(peer.id).add(msg);
    _refreshLast(peer.id);
    _save(peer.id);

    await _deliver(peer.id, msg);
  }

  Future<void> resend(String peerId, String msgId) async {
    final list = _msgsFor(peerId);
    final index = list.indexWhere((m) => m.id == msgId);
    if (index == -1) return;
    final msg = list[index];
    if (msg.status != 'failed') return;

    msg.status = 'sending';
    _refreshLast(peerId);
    _save(peerId);
    await _deliver(peerId, msg);
  }

  Future<void> _deliver(String peerId, ChatMessage msg) async {
    try {
      await _insertEvent({
        'kind': 'message',
        'to_id': peerId,
        'msg_id': msg.id,
        'body': msg.text,
        'sent_at': msg.at.toUtc().toIso8601String(),
      });
      // Não rebaixa um "entregue/lido" que já tenha chegado.
      if (msg.status == 'sending' || msg.status == 'failed') {
        msg.status = 'sent';
      }
      msg.queuedAt = DateTime.now();
    } catch (_) {
      if (msg.status == 'sending') msg.status = 'failed';
    }
    _refreshLast(peerId);
    _save(peerId);
  }

  Future<void> _insertEvent(Map<String, dynamic> event) async {
    await Supabase.instance.client.from('chat_events').insert(event);
  }

  // ------------------------------------------------------- recebimento (fila)

  void _subscribeEvents() {
    final client = Supabase.instance.client;
    _eventsChannel = client
        .channel('chat-events-$_me')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'chat_events',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'to_id',
            value: _me,
          ),
          callback: (payload) {
            final row = Map<String, dynamic>.from(payload.newRecord);
            _enqueue(() => _processEvent(row));
          },
        )
        .subscribe();
  }

  /// Executa uma tarefa por vez (evita corrida entre eventos).
  void _enqueue(Future<void> Function() task) {
    _queue = _queue.then((_) async {
      try {
        await task();
      } catch (_) {}
    });
  }

  Future<void> _fetchPending() async {
    final rows = await Supabase.instance.client
        .from('chat_events')
        .select()
        .eq('to_id', _me)
        .order('created_at', ascending: true)
        .limit(500);
    for (final r in rows) {
      await _processEvent(Map<String, dynamic>.from(r));
    }
  }

  Future<void> _processEvent(Map<String, dynamic> row) async {
    final eventId = (row['id'] ?? '').toString();
    if (eventId.isEmpty) return;

    final firstTime = _seenEvents.add(eventId);
    if (_seenEvents.length > 2000) _seenEvents.clear();

    if (firstTime) {
      final kind = (row['kind'] ?? '').toString();
      if (kind == 'message') {
        _onMessage(row);
      } else if (kind == 'delivered') {
        _onDelivered(row);
      } else if (kind == 'read') {
        _onRead(row);
      }
    }

    // Recebido: tira da fila do servidor.
    try {
      await Supabase.instance.client
          .from('chat_events')
          .delete()
          .eq('id', eventId);
    } catch (_) {}
  }

  void _onMessage(Map<String, dynamic> row) {
    final peerId = (row['from_id'] ?? '').toString();
    final msgId = (row['msg_id'] ?? '').toString();
    final text = (row['body'] ?? '').toString();
    if (peerId.isEmpty || msgId.isEmpty || text.isEmpty) return;

    final at = DateTime.tryParse((row['sent_at'] ?? '').toString())?.toLocal() ??
        DateTime.now();
    final list = _msgsFor(peerId);

    if (!list.any((m) => m.id == msgId)) {
      final isActive = _activePeer == peerId && _foreground;

      var conv = _convs[peerId];
      final isNewPeer = conv == null;
      conv ??= _convs[peerId] = ChatConversation(
        peerId: peerId,
        name: 'Usuário',
        username: '',
        avatarUrl: '',
      );

      list.add(ChatMessage(
        id: msgId,
        fromMe: false,
        text: text,
        at: at,
        status: 'received',
      ));
      list.sort((a, b) => a.at.compareTo(b.at));

      _refreshLast(peerId);
      if (!isActive) conv.unread += 1;
      _save(peerId);

      if (isNewPeer) _fetchProfiles([peerId]);
      if (isActive) _sendRead(peerId);
    }

    // Avisa o remetente que chegou (✓✓).
    unawaited(_insertEvent({
      'kind': 'delivered',
      'to_id': peerId,
      'msg_id': msgId,
    }).catchError((_) {}));
  }

  void _onDelivered(Map<String, dynamic> row) {
    final peerId = (row['from_id'] ?? '').toString();
    final msgId = (row['msg_id'] ?? '').toString();
    final list = _msgsFor(peerId);
    final index = list.indexWhere((m) => m.id == msgId && m.fromMe);
    if (index == -1) return;

    final msg = list[index];
    if (msg.status == 'read') return;
    msg.status = 'delivered';
    _refreshLast(peerId);
    _save(peerId);
  }

  void _onRead(Map<String, dynamic> row) {
    final peerId = (row['from_id'] ?? '').toString();
    final refAt = DateTime.tryParse((row['ref_at'] ?? '').toString())?.toLocal();
    if (refAt == null) return;

    var changed = false;
    for (final m in _msgsFor(peerId)) {
      if (m.fromMe &&
          m.status != 'read' &&
          m.status != 'sending' &&
          m.at.millisecondsSinceEpoch <= refAt.millisecondsSinceEpoch) {
        m.status = 'read';
        changed = true;
      }
    }
    if (changed) {
      _refreshLast(peerId);
      _save(peerId);
    }
  }

  /// Avisa que li tudo o que a pessoa me enviou até agora.
  void _sendRead(String peerId) {
    DateTime? last;
    for (final m in _msgsFor(peerId)) {
      if (!m.fromMe && (last == null || m.at.isAfter(last))) last = m.at;
    }
    if (last == null) return;

    unawaited(_insertEvent({
      'kind': 'read',
      'to_id': peerId,
      'ref_at': last.toUtc().toIso8601String(),
    }).catchError((_) {}));
  }

  Future<void> _purgeExpired() async {
    try {
      await Supabase.instance.client.rpc('purge_expired_chat_events');
    } catch (_) {}
  }

  /// Mensagem que ficou mais de 24 h sem ser entregue vira "Não entregue".
  void _checkExpiry() {
    final now = DateTime.now();
    final touched = <String>[];

    _msgs.forEach((peerId, list) {
      var changed = false;
      for (final m in list) {
        if (m.fromMe &&
            m.status == 'sent' &&
            now.difference(m.queuedAt ?? m.at) > _deliveryWindow) {
          m.status = 'failed';
          changed = true;
        }
      }
      if (changed) touched.add(peerId);
    });

    for (final peerId in touched) {
      _refreshLast(peerId);
      _save(peerId);
    }
  }

  // ------------------------------------------------------------------ digitando

  void _subscribeTyping() {
    _typingInChannel = Supabase.instance.client
        .channel('typing:$_me')
        .onBroadcast(
          event: 'typing',
          callback: (payload) {
            final from = (payload['from'] ?? '').toString();
            if (from.isEmpty) return;
            _typingUntil[from] = DateTime.now().add(Duration(seconds: 4));
            notifyListeners();

            _typingTimer?.cancel();
            _typingTimer = Timer(Duration(milliseconds: 4200), () {
              if (_running) notifyListeners();
            });
          },
        )
        .subscribe();
  }

  /// Chame enquanto a pessoa digita (limitado a 1 aviso a cada 2,5 s).
  void notifyTyping(String peerId) {
    if (!_running) return;
    final now = DateTime.now();
    final last = _typingSentAt[peerId];
    if (last != null && now.difference(last).inMilliseconds < 2500) return;
    _typingSentAt[peerId] = now;

    try {
      final channel = _typingOut.putIfAbsent(
        peerId,
        () => Supabase.instance.client.channel('typing:$peerId')..subscribe(),
      );
      channel.sendBroadcastMessage(event: 'typing', payload: {'from': _me});
    } catch (_) {}
  }

  // --------------------------------------------------------------------- online

  void _subscribePresence() {
    final channel = Supabase.instance.client
        .channel('chat-online', opts: RealtimeChannelConfig(key: _me));
    _presenceChannel = channel;

    channel.onPresenceSync((_) {
      final online = <String>{};
      for (final state in channel.presenceState()) {
        for (final presence in state.presences) {
          final uid = presence.payload['uid'];
          if (uid != null) online.add(uid.toString());
        }
      }
      _online
        ..clear()
        ..addAll(online);
      notifyListeners();
    }).subscribe((status, error) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await _trackPresence();
      }
    });
  }

  Future<void> _trackPresence() async {
    try {
      await _presenceChannel?.track({'uid': _me});
    } catch (_) {}
  }

  // ------------------------------------------------------------------- utilidades

  String _uuid() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
    return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-'
        '${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
  }
}
