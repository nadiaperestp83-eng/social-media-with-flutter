import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/auth_widgets.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/chat_page.dart';
import 'package:walkthrough1/chat_service.dart';
import 'package:walkthrough1/chat_widgets.dart';

/// Lista de conversas (aba Mensagens).
class ChatListPage extends StatefulWidget {
  ChatListPage({Key? key}) : super(key: key);

  @override
  _ChatListPageState createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  final ChatService _service = ChatService.instance;
  int _tab = 0; // 0 Todas, 1 Não lidas, 2 Online

  @override
  void initState() {
    super.initState();
    _service.refreshPeers();
  }

  void _open(ChatPeer peer) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => ChatPage(peer: peer)),
    );
  }

  Future<void> _confirmDelete(ChatConversation c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Apagar conversa?'),
        content: Text(
            'O histórico some só deste aparelho. A outra pessoa continua com o dela.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Apagar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok == true) await _service.deleteConversation(c.peerId);
  }

  // --------------------------------------------------------------------- UI

  Widget _unreadBadge(int count) {
    return Container(
      constraints: BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: Brand.gradient,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: GoogleFonts.inter(
            color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }

  /// Contatos recentes, com o número de mensagens não lidas.
  Widget _shortcuts(List<ChatConversation> convs) {
    if (convs.isEmpty) return SizedBox.shrink();
    final recent = convs.take(10).toList();

    return SizedBox(
      height: 106,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        itemCount: recent.length,
        itemBuilder: (context, i) {
          final c = recent[i];
          final first = c.name.trim().split(' ').first;
          return GestureDetector(
            onTap: () => _open(c.peer),
            child: SizedBox(
              width: 78,
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ChatAvatar(
                        url: c.avatarUrl,
                        name: c.name,
                        radius: 31,
                        online: _service.isOnline(c.peerId),
                      ),
                      if (c.unread > 0)
                        Positioned(
                          top: -4,
                          right: -6,
                          child: _unreadBadge(c.unread),
                        ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    first.isEmpty ? 'Usuário' : first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                        color: Brand.ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tabs(int unreadChats) {
    Widget tab(String label, int index) {
      final selected = _tab == index;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _tab = index),
          child: AnimatedContainer(
            duration: Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? Color(0xFFFDEAF4) : Colors.transparent,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                  color: selected ? Brand.pink : Brand.inkSoft,
                  fontSize: 15,
                  fontWeight: FontWeight.w600),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      padding: const EdgeInsets.all(5),
      decoration: Brand.card(radius: 28),
      child: Row(
        children: [
          tab('Todas', 0),
          tab(unreadChats > 0 ? 'Não lidas ($unreadChats)' : 'Não lidas', 1),
          tab('Online', 2),
        ],
      ),
    );
  }

  Widget _tile(ChatConversation c) {
    final typing = _service.isTyping(c.peerId);
    final unread = c.unread > 0;

    String preview;
    if (typing) {
      preview = 'digitando…';
    } else {
      preview = c.lastFromMe ? 'Você: ${c.lastText}' : c.lastText;
    }

    return InkWell(
      onTap: () => _open(c.peer),
      onLongPress: () => _confirmDelete(c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            ChatAvatar(
              url: c.avatarUrl,
              name: c.name,
              radius: 28,
              online: _service.isOnline(c.peerId),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                        color: Brand.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 3),
                  Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                        color: typing
                            ? Brand.pink
                            : (unread ? Brand.ink : Brand.inkSoft),
                        fontSize: 14,
                        fontWeight: (unread || typing)
                            ? FontWeight.w600
                            : FontWeight.w400),
                  ),
                ],
              ),
            ),
            SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (c.lastFromMe && !unread) ...[
                      ChatTicks(status: c.lastStatus, size: 16),
                      SizedBox(width: 4),
                    ],
                    Text(
                      chatListTime(c.lastAt),
                      style: GoogleFonts.inter(
                          color: unread ? Brand.pink : Brand.inkSoft,
                          fontSize: 12,
                          fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                SizedBox(height: 6),
                unread ? _unreadBadge(c.unread) : SizedBox(height: 22),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                gradient: Brand.gradient,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.chat_bubble_outline,
                  color: Colors.white, size: 34),
            ),
            SizedBox(height: 18),
            Text(
              _tab == 0 ? 'Nenhuma conversa ainda' : 'Nada por aqui',
              style: GoogleFonts.inter(
                  color: Brand.ink, fontSize: 18, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 6),
            Text(
              _tab == 0
                  ? 'Toque no lápis para começar uma conversa.\nAs mensagens ficam só nos aparelhos.'
                  : 'Nenhuma conversa neste filtro.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                  color: Brand.inkSoft, fontSize: 14, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.background,
      appBar: AppBar(
        backgroundColor: Brand.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: Brand.ink),
        title: Text(
          'Mensagens',
          style: GoogleFonts.inter(
              color: Brand.ink,
              fontSize: 24,
              letterSpacing: -0.5,
              fontWeight: FontWeight.w800),
        ),
        centerTitle: false,
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Colors.white,
        elevation: 4,
        shape: CircleBorder(side: BorderSide(color: Brand.border)),
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (context) => NewChatPage()),
          );
        },
        child: Icon(Icons.edit_outlined, color: Brand.pink),
      ),
      body: ListenableBuilder(
        listenable: _service,
        builder: (context, _) {
          final all = _service.conversations;
          final unreadChats = all.where((c) => c.unread > 0).length;

          final shown = all.where((c) {
            if (_tab == 1) return c.unread > 0;
            if (_tab == 2) return _service.isOnline(c.peerId);
            return true;
          }).toList();

          return Column(
            children: [
              _shortcuts(all),
              _tabs(unreadChats),
              Divider(height: 1),
              Expanded(
                child: shown.isEmpty
                    ? _empty()
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: shown.length,
                        separatorBuilder: (context, _) => Divider(height: 1),
                        itemBuilder: (context, i) => _tile(shown[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Escolher uma pessoa para começar a conversar (qualquer pessoa do app).
class NewChatPage extends StatefulWidget {
  NewChatPage({Key? key}) : super(key: key);

  @override
  _NewChatPageState createState() => _NewChatPageState();
}

class _NewChatPageState extends State<NewChatPage> {
  final _search = TextEditingController();
  List<ChatPeer> _results = [];
  bool _loading = true;
  bool _error = false;
  Timer? _debounce;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: 300), () => _load(value));
  }

  Future<void> _load(String raw) async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = false;
    });

    try {
      final client = Supabase.instance.client;
      final me = client.auth.currentUser?.id ?? '';
      final q = raw.replaceAll(RegExp(r'[,()%*\\]'), ' ').trim();

      var query = client
          .from('profiles')
          .select('id, username, display_name, avatar_url')
          .neq('id', me);
      if (q.isNotEmpty) {
        query = query.or('username.ilike.%$q%,display_name.ilike.%$q%');
      }
      final data = await query.limit(30);

      if (!mounted || seq != _seq) return;
      setState(() {
        _results = data.map((m) => ChatPeer.fromProfile(m)).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.background,
      appBar: AppBar(
        backgroundColor: Brand.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: Brand.ink),
        title: Text(
          'Nova conversa',
          style: GoogleFonts.inter(
              color: Brand.ink, fontSize: 20, fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _search,
              onChanged: _onChanged,
              autocorrect: false,
              decoration: authInputDecoration(
                hint: 'Buscar por nome ou @usuário',
                icon: Icons.search,
              ),
            ),
          ),
          if (_loading) LinearProgressIndicator(minHeight: 2, color: Brand.pink),
          Expanded(
            child: _error
                ? Center(
                    child: Text('Não foi possível buscar pessoas.',
                        style: GoogleFonts.inter(color: Brand.inkSoft)),
                  )
                : (_results.isEmpty && !_loading)
                    ? Center(
                        child: Text('Ninguém encontrado.',
                            style: GoogleFonts.inter(color: Brand.inkSoft)),
                      )
                    : ListView.builder(
                        itemCount: _results.length,
                        itemBuilder: (context, i) {
                          final p = _results[i];
                          return ListTile(
                            leading: ChatAvatar(
                              url: p.avatarUrl,
                              name: p.name,
                              radius: 24,
                              online: ChatService.instance.isOnline(p.id),
                            ),
                            title: Text(
                              p.name,
                              style: GoogleFonts.inter(
                                  color: Brand.ink,
                                  fontWeight: FontWeight.w700),
                            ),
                            subtitle: p.username.isNotEmpty
                                ? Text('@${p.username}',
                                    style: GoogleFonts.inter(
                                        color: Brand.inkSoft))
                                : null,
                            onTap: () {
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(
                                    builder: (context) => ChatPage(peer: p)),
                              );
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
