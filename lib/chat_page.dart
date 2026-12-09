import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/chat_service.dart';
import 'package:walkthrough1/chat_widgets.dart';
import 'package:walkthrough1/profile.dart';

/// Conversa com uma pessoa. O histórico fica só neste aparelho.
class ChatPage extends StatefulWidget {
  ChatPage({Key? key, required this.peer}) : super(key: key);

  final ChatPeer peer;

  @override
  _ChatPageState createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final ChatService _service = ChatService.instance;
  final TextEditingController _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    _service.ensurePeer(widget.peer);
    _input.addListener(_onTextChanged);

    // Depois do primeiro frame: abrir marca como lido e notifica a lista.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _service.openConversation(widget.peer.id);
    });
  }

  @override
  void dispose() {
    _service.closeConversation();
    _input.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    setState(() {});
    if (_input.text.trim().isNotEmpty) {
      _service.notifyTyping(widget.peer.id);
    }
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _service.send(widget.peer, text);
    _input.clear();
  }

  // --------------------------------------------------------------------- UI

  PreferredSizeWidget _appBar() {
    return AppBar(
      backgroundColor: Brand.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      iconTheme: IconThemeData(color: Brand.ink),
      title: ListenableBuilder(
        listenable: _service,
        builder: (context, _) {
          final typing = _service.isTyping(widget.peer.id);
          final online = _service.isOnline(widget.peer.id);

          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => Profile(userId: widget.peer.id),
                ),
              );
            },
            child: Row(
              children: [
                ChatAvatar(
                  url: widget.peer.avatarUrl,
                  name: widget.peer.name,
                  radius: 19,
                  online: online,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.peer.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            color: Brand.ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w700),
                      ),
                      Text(
                        typing ? 'digitando…' : (online ? 'online' : 'offline'),
                        style: GoogleFonts.inter(
                            color: typing
                                ? Brand.pink
                                : (online ? Color(0xFF16A34A) : Brand.inkSoft),
                            fontSize: 12,
                            fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1),
      ),
    );
  }

  Widget _notice() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 18, 28, 14),
      child: Column(
        children: [
          Icon(Icons.lock_outline, size: 18, color: Brand.inkSoft),
          SizedBox(height: 6),
          Text(
            'As mensagens ficam salvas só neste aparelho e no da outra pessoa. '
            'Se ela não receber em 24 horas, aparece "Não entregue".',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
                color: Brand.inkSoft, fontSize: 12.5, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _dayChip(DateTime d) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: Brand.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            chatDayLabel(d),
            style: GoogleFonts.inter(
                color: Brand.inkSoft,
                fontSize: 12,
                fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }

  Widget _bubble(ChatMessage m) {
    final mine = m.fromMe;
    final maxWidth = MediaQuery.of(context).size.width * 0.78;

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.fromLTRB(14, 9, 12, 7),
      decoration: BoxDecoration(
        gradient: mine ? Brand.gradient : null,
        color: mine ? null : Brand.surface,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
          bottomLeft: Radius.circular(mine ? 20 : 5),
          bottomRight: Radius.circular(mine ? 5 : 20),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              m.text,
              style: GoogleFonts.inter(
                  color: mine ? Colors.white : Brand.ink,
                  fontSize: 16,
                  height: 1.35),
            ),
          ),
          SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                chatClock(m.at),
                style: GoogleFonts.inter(
                    color: mine ? Color(0xB3FFFFFF) : Brand.inkSoft,
                    fontSize: 11),
              ),
              if (mine) ...[
                SizedBox(width: 4),
                ChatTicks(status: m.status, onBubble: true, size: 15),
              ],
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment:
            mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          bubble,
          if (m.status == 'failed')
            InkWell(
              onTap: () => _service.resend(widget.peer.id, m.id),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline,
                        size: 14, color: Color(0xFFEF4444)),
                    SizedBox(width: 4),
                    Text(
                      'Não entregue · toque para reenviar',
                      style: GoogleFonts.inter(
                          color: Color(0xFFEF4444),
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _inputBar() {
    final canSend = _input.text.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Brand.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                buildCounter: (context,
                        {required currentLength,
                        required isFocused,
                        required maxLength}) =>
                    null,
                style: GoogleFonts.inter(color: Brand.ink, fontSize: 16),
                decoration: InputDecoration(
                  hintText: 'Mensagem',
                  hintStyle: GoogleFonts.inter(color: Brand.inkSoft),
                  filled: true,
                  fillColor: Brand.surface,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            SizedBox(width: 8),
            GestureDetector(
              onTap: canSend ? _send : null,
              child: AnimatedContainer(
                duration: Duration(milliseconds: 160),
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: canSend ? Brand.gradient : null,
                  color: canSend ? null : Brand.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.send_rounded,
                  size: 22,
                  color: canSend ? Colors.white : Brand.inkSoft,
                ),
              ),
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
      appBar: _appBar(),
      body: Column(
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: _service,
              builder: (context, _) {
                final msgs = _service.messagesOf(widget.peer.id);

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  itemCount: msgs.length + 1,
                  itemBuilder: (context, i) {
                    if (i == msgs.length) return _notice();

                    final index = msgs.length - 1 - i;
                    final m = msgs[index];
                    final newDay =
                        index == 0 || !chatSameDay(msgs[index - 1].at, m.at);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (newDay) _dayChip(m.at),
                        _bubble(m),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          _inputBar(),
        ],
      ),
    );
  }
}
