import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:walkthrough1/brand.dart';

/// Avatar com bolinha verde quando a pessoa está online.
class ChatAvatar extends StatelessWidget {
  ChatAvatar({
    Key? key,
    required this.url,
    required this.name,
    this.radius = 27,
    this.online = false,
  }) : super(key: key);

  final String url;
  final String name;
  final double radius;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: Brand.lilac,
      backgroundImage: url.isNotEmpty ? CachedNetworkImageProvider(url) : null,
      child: url.isEmpty
          ? Text(
              (name.isEmpty ? '?' : name[0]).toUpperCase(),
              style: GoogleFonts.inter(
                  color: Brand.link,
                  fontSize: radius * 0.8,
                  fontWeight: FontWeight.w700),
            )
          : null,
    );

    if (!online) return avatar;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: radius * 0.5,
            height: radius * 0.5,
            decoration: BoxDecoration(
              color: Color(0xFF22C55E),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

/// Ticks de entrega: ✓ enviado, ✓✓ entregue, ✓✓ colorido = visto.
class ChatTicks extends StatelessWidget {
  ChatTicks({
    Key? key,
    required this.status,
    this.onBubble = false,
    this.size = 16,
  }) : super(key: key);

  final String status;

  /// true = sobre o balão em gradiente (ícones claros).
  final bool onBubble;
  final double size;

  @override
  Widget build(BuildContext context) {
    final muted = onBubble ? Color(0xB3FFFFFF) : Brand.inkSoft;
    final strong = onBubble ? Colors.white : Brand.pink;

    switch (status) {
      case 'sending':
        return Icon(Icons.schedule, size: size - 2, color: muted);
      case 'sent':
        return Icon(Icons.check, size: size, color: muted);
      case 'delivered':
        return Icon(Icons.done_all, size: size, color: muted);
      case 'read':
        return Icon(Icons.done_all, size: size, color: strong);
      case 'failed':
        return Icon(Icons.error_outline, size: size, color: Color(0xFFEF4444));
      default:
        return SizedBox.shrink();
    }
  }
}

/// Hora para a lista: hoje = HH:mm, ontem = "Ontem", antes = dd/MM.
String chatListTime(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return '${two(d.hour)}:${two(d.minute)}';
  if (diff == 1) return 'Ontem';
  return '${two(d.day)}/${two(d.month)}';
}

String chatClock(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)}';
}

bool chatSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String chatDayLabel(DateTime d) {
  final now = DateTime.now();
  if (chatSameDay(d, now)) return 'Hoje';
  if (chatSameDay(d, now.subtract(Duration(days: 1)))) return 'Ontem';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}
