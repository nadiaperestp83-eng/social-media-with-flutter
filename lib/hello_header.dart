import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:walkthrough1/brand.dart';

/// Contadores dos badges do topo (0 = escondido).
/// Quando as sugestões de conexões e o chat existirem, basta atualizar estes valores.
final ValueNotifier<int> connectionsBadge = ValueNotifier<int>(0);
final ValueNotifier<int> chatBadge = ValueNotifier<int>(0);

/// Cabeçalho fixo da Home: wordmark Hello à esquerda e duas ações à direita
/// (Conexões e Chat). Ao rolar o feed, ganha fundo branco translúcido,
/// desfoque e uma linha fina de 1 px na base.
class HelloHeader extends StatelessWidget {
  HelloHeader({
    Key? key,
    required this.scrolled,
    required this.onConnections,
    required this.onChat,
  }) : super(key: key);

  /// Altura da barra, sem contar a área da barra de status.
  static const double barHeight = 68;

  final ValueNotifier<bool> scrolled;
  final VoidCallback onConnections;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;

    return ValueListenableBuilder<bool>(
      valueListenable: scrolled,
      builder: (context, isScrolled, _) {
        final bar = Container(
          padding: EdgeInsets.only(top: top),
          decoration: BoxDecoration(
            color: isScrolled ? Color(0xD9FFFFFF) : Colors.white,
            border: Border(
              bottom: BorderSide(
                color: isScrolled ? Brand.border : Colors.transparent,
                width: 1,
              ),
            ),
          ),
          child: SizedBox(
            height: barHeight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 10, 0),
              child: Row(
                children: [
                  BrandMark(size: 38),
                  SizedBox(width: 12),
                  ShaderMask(
                    shaderCallback: (rect) => Brand.gradient.createShader(rect),
                    child: Text(
                      'Hello',
                      style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 34,
                          letterSpacing: -1.2,
                          fontWeight: FontWeight.w800),
                    ),
                  ),
                  Spacer(),
                  _HeaderAction(
                    tooltip: 'Conexões',
                    badge: connectionsBadge,
                    onTap: onConnections,
                    icon: SizedBox(
                      width: 28,
                      height: 28,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: Icon(Icons.people_outline,
                                size: 26, color: Brand.ink),
                          ),
                          Positioned(
                            top: -3,
                            right: -4,
                            child: Icon(Icons.auto_awesome,
                                size: 13, color: Brand.pink),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: 4),
                  _HeaderAction(
                    tooltip: 'Mensagens',
                    badge: chatBadge,
                    onTap: onChat,
                    icon: Icon(Icons.chat_bubble_outline,
                        size: 26, color: Brand.ink),
                  ),
                ],
              ),
            ),
          ),
        );

        // O desfoque só é aplicado depois que o feed começa a rolar.
        if (!isScrolled) return bar;
        return ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: bar,
          ),
        );
      },
    );
  }
}

/// Botão de ícone 26 px (área de toque 38 px: 16 px visuais entre os ícones).
class _HeaderAction extends StatelessWidget {
  _HeaderAction({
    required this.icon,
    required this.tooltip,
    required this.badge,
    required this.onTap,
  });

  final Widget icon;
  final String tooltip;
  final ValueNotifier<int> badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              icon,
              Positioned(
                top: 0,
                right: -1,
                child: ValueListenableBuilder<int>(
                  valueListenable: badge,
                  builder: (context, count, _) =>
                      count <= 0 ? SizedBox.shrink() : _Badge(count: count),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Contador discreto na cor primária, com borda branca para separar do ícone.
class _Badge extends StatelessWidget {
  _Badge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Brand.pink,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        count > 9 ? '9+' : '$count',
        style: GoogleFonts.inter(
            color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}
