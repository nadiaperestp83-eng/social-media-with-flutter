import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/brand.dart';

InputDecoration authInputDecoration({
  required String hint,
  required IconData icon,
  Widget? suffix,
}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(40.0)),
        borderSide: BorderSide(color: color, width: width),
      );

  return InputDecoration(
    prefixIcon: Icon(icon),
    prefixIconColor: Brand.inkSoft,
    suffixIcon: suffix,
    hintText: hint,
    hintStyle: GoogleFonts.lato(
        color: Brand.inkSoft, fontSize: 15, fontWeight: FontWeight.normal),
    filled: true,
    fillColor: Brand.background,
    contentPadding: EdgeInsets.symmetric(vertical: 16, horizontal: 20),
    enabledBorder: border(Colors.transparent, 1),
    focusedBorder: border(Brand.pink, 1.5),
    errorBorder: border(Colors.red, 1),
    focusedErrorBorder: border(Colors.red, 1.5),
  );
}

class AuthLayout extends StatelessWidget {
  AuthLayout({
    Key? key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.showBack = false,
  }) : super(key: key);

  final String title;
  final String subtitle;
  final Widget child;
  final bool showBack;

  Widget _glow(double size, Color inner, Color outer) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [inner, outer]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.background,
      extendBodyBehindAppBar: true,
      appBar: showBack
          ? AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              iconTheme: IconThemeData(color: Brand.ink),
            )
          : null,
      body: Stack(
        children: [
          // Brilhos pastéis ao fundo (pêssego, azul-lilás, rosa e lilás).
          Positioned.fill(
            child: IgnorePointer(
              child: Stack(
                children: [
                  Positioned(
                    top: -120,
                    left: -100,
                    child: _glow(340, Color(0xA0FECDAD), Color(0x00FECDAD)),
                  ),
                  Positioned(
                    top: -60,
                    right: -150,
                    child: _glow(360, Color(0x90BAC4E7), Color(0x00BAC4E7)),
                  ),
                  Positioned(
                    bottom: -150,
                    left: -70,
                    child: _glow(380, Color(0x70F9BFCD), Color(0x00F9BFCD)),
                  ),
                  Positioned(
                    bottom: -110,
                    right: -130,
                    child: _glow(320, Color(0x60EADCEB), Color(0x00EADCEB)),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(22, showBack ? 56 : 22, 22, 22),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: BrandMark()),
                      SizedBox(height: 18),
                      ShaderMask(
                        shaderCallback: (rect) =>
                            Brand.gradient.createShader(rect),
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.playfairDisplay(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.lato(
                            color: Brand.inkSoft,
                            fontSize: 15,
                            letterSpacing: 0.5,
                            fontWeight: FontWeight.normal),
                      ),
                      SizedBox(height: 26),
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: Brand.card(radius: 28),
                        child: child,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AuthButton extends StatelessWidget {
  AuthButton({
    Key? key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  }) : super(key: key);

  final String label;
  final VoidCallback onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return GradientButton(
      label: label,
      onPressed: onPressed,
      loading: loading,
    );
  }
}

class AuthMessage extends StatelessWidget {
  AuthMessage({Key? key, required this.message, this.isError = true})
      : super(key: key);

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12.0),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isError ? Color(0xFFFDEAEF) : Brand.lilac,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        message,
        style: GoogleFonts.lato(
            color: isError ? Color(0xFFB3123F) : Brand.ink,
            fontSize: 14,
            fontWeight: FontWeight.normal),
      ),
    );
  }
}

class AuthValidators {
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _username = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Informe seu e-mail.';
    if (!_email.hasMatch(v)) return 'E-mail inválido.';
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Informe sua senha.';
    if (v.length < 8) return 'A senha deve ter pelo menos 8 caracteres.';
    return null;
  }

  static String? username(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Escolha um nome de usuário.';
    if (!_username.hasMatch(v)) {
      return 'Use 3 a 20 caracteres: letras, números ou _.';
    }
    return null;
  }
}

String friendlyAuthError(Object error) {
  if (error is AuthException) {
    final msg = error.message.toLowerCase();
    if (msg.contains('invalid login credentials')) {
      return 'E-mail ou senha incorretos.';
    }
    if (msg.contains('email not confirmed')) {
      return 'Confirme seu e-mail antes de entrar.';
    }
    if (msg.contains('already registered') ||
        msg.contains('already been registered')) {
      return 'Este e-mail já está cadastrado.';
    }
    if (msg.contains('rate limit')) {
      return 'Muitas tentativas. Aguarde um pouco e tente de novo.';
    }
    if (msg.contains('database error')) {
      return 'Não foi possível criar o perfil. Tente outro nome de usuário.';
    }
    if (msg.contains('password')) {
      return 'Senha inválida. Use pelo menos 8 caracteres.';
    }
    return error.message;
  }
  if (error is PostgrestException) {
    return 'Erro no servidor: ${error.message}';
  }
  return 'Não foi possível conectar. Verifique sua internet.';
}
