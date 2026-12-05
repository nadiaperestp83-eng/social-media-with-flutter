import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Paleta e componentes do novo visual (rosa Orkut + roxo + pastéis).
class Brand {
  const Brand._();

  // Rosa
  static const Color pink = Color(0xFFE9439D);
  static const Color pinkVivid = Color(0xFFFE5EA8);
  static const Color pinkSoft = Color(0xFFF372B8);
  static const Color link = Color(0xFFB02A74); // rosa escuro para textos

  // Roxo
  static const Color purple = Color(0xFF6F3ED6);
  static const Color orchid = Color(0xFFB44DC0);

  // Pastéis
  static const Color peach = Color(0xFFFECDAD);
  static const Color blush = Color(0xFFF9BFCD);
  static const Color lilac = Color(0xFFEADCEB);
  static const Color periwinkle = Color(0xFFBAC4E7);

  // Superfícies e texto
  static const Color background = Color(0xFFF2F3F8);
  static const Color ink = Color(0xFF433847);
  static const Color inkSoft = Color(0xFF7A6E80);

  /// Gradiente do botão: roxo → orquídea → rosa.
  static const LinearGradient gradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [purple, orchid, pinkSoft],
  );

  /// Sombra suave dos cartões.
  static const List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Color(0x146F3ED6),
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
  ];

  /// Cartão branco bem arredondado.
  static BoxDecoration card({double radius = 24}) => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: cardShadow,
      );
}

/// Botão com o gradiente roxo → rosa.
class GradientButton extends StatelessWidget {
  GradientButton({
    Key? key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
    this.height = 52,
  }) : super(key: key);

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final String? loadingLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final radius = BorderRadius.circular(height / 2);

    return Opacity(
      opacity: (onPressed == null && !loading) ? 0.45 : 1,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: Brand.gradient,
          borderRadius: radius,
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: Color(0x406F3ED6),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? onPressed : null,
            child: Center(
              child: loading
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        if (loadingLabel != null) ...[
                          SizedBox(width: 12),
                          Text(
                            loadingLabel!,
                            style: GoogleFonts.lato(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold),
                          ),
                        ],
                      ],
                    )
                  : Text(
                      label,
                      style: GoogleFonts.lato(
                          color: Colors.white,
                          fontSize: 17,
                          letterSpacing: 0.5,
                          fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Marca: anel rosa (inspirado no print).
class BrandMark extends StatelessWidget {
  BrandMark({Key? key, this.size = 56}) : super(key: key);

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Brand.pinkVivid, Brand.pink],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x40E9439D),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Center(
        child: Container(
          width: size * 0.38,
          height: size * 0.38,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
