import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/login.dart';

/// Mostra o app quando há sessão, e a tela de login quando não há.
class AuthGate extends StatelessWidget {
  AuthGate({Key? key, required this.signedIn}) : super(key: key);

  final Widget signedIn;

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;

    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = auth.currentSession;
        if (session != null) {
          return signedIn;
        }
        return LoginPage();
      },
    );
  }
}

class ConfigMissingPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Text(
            'Supabase não configurado.\n\nCrie os secrets SUPABASE_URL e SUPABASE_ANON_KEY no GitHub e rode o build novamente.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
                color: Colors.grey[700],
                fontSize: 15,
                letterSpacing: 0,
                fontWeight: FontWeight.normal),
          ),
        ),
      ),
    );
  }
}
