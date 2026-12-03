import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

InputDecoration authInputDecoration({
  required String hint,
  required IconData icon,
  Widget? suffix,
}) {
  return InputDecoration(
    prefixIcon: Icon(icon),
    suffixIcon: suffix,
    hintText: hint,
    hintStyle: GoogleFonts.lato(
        color: Colors.grey[600], fontSize: 15, fontWeight: FontWeight.normal),
    filled: true,
    fillColor: Colors.grey[200],
    contentPadding: EdgeInsets.symmetric(vertical: 16, horizontal: 20),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(40.0)),
      borderSide: BorderSide(color: Colors.transparent),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(40.0)),
      borderSide: BorderSide(color: Colors.orange),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(40.0)),
      borderSide: BorderSide(color: Colors.red),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(40.0)),
      borderSide: BorderSide(color: Colors.red),
    ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: showBack
          ? AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              iconTheme: IconThemeData(color: Colors.grey[700]),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(25.0),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.lato(
                        color: Colors.grey[800],
                        fontSize: 28,
                        letterSpacing: 1,
                        fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: GoogleFonts.lato(
                        color: Colors.grey[600],
                        fontSize: 15,
                        letterSpacing: 1,
                        fontWeight: FontWeight.normal),
                  ),
                  SizedBox(height: 30),
                  child,
                ],
              ),
            ),
          ),
        ),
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
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        disabledBackgroundColor: Colors.orange[300],
        disabledForegroundColor: Colors.white,
        minimumSize: Size.fromHeight(50),
        shape: StadiumBorder(),
        elevation: 2,
      ),
      onPressed: loading ? null : onPressed,
      child: loading
          ? SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Text(
              label,
              style: GoogleFonts.lato(
                  fontSize: 16, letterSpacing: 1, fontWeight: FontWeight.bold),
            ),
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
        color: isError ? Colors.red[50] : Colors.green[50],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: GoogleFonts.lato(
            color: isError ? Colors.red[800] : Colors.green[800],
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
