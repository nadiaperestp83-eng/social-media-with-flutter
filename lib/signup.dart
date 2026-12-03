import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/auth_widgets.dart';

class SignUpPage extends StatefulWidget {
  SignUpPage({Key? key}) : super(key: key);

  @override
  _SignUpPageState createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _loading = false;
  bool _obscure = true;
  bool _needsConfirmation = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final client = Supabase.instance.client;
      final username = _username.text.trim();

      final available = await client
          .rpc('is_username_available', params: {'p_username': username});
      if (available != true) {
        if (mounted) {
          setState(() => _error = 'Este nome de usuário já está em uso.');
        }
        return;
      }

      final response = await client.auth.signUp(
        email: _email.text.trim(),
        password: _password.text,
        data: {
          'username': username,
          'display_name': _name.text.trim(),
        },
      );

      if (!mounted) return;

      if (response.session != null) {
        // Conta criada e já logada: volta para a raiz, onde o AuthGate
        // mostra o app.
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        // O Supabase está exigindo confirmação por e-mail.
        setState(() => _needsConfirmation = true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_needsConfirmation) {
      return AuthLayout(
        title: 'Confirme seu e-mail',
        subtitle: 'Enviamos um link de confirmação para ${_email.text.trim()}.',
        showBack: true,
        child: AuthButton(
          label: 'Ir para o login',
          onPressed: () => Navigator.of(context).pop(),
        ),
      );
    }

    return AuthLayout(
      title: 'Criar conta',
      subtitle: 'Preencha os dados para começar.',
      showBack: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) AuthMessage(message: _error!),
            TextFormField(
              controller: _name,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              decoration: authInputDecoration(
                  hint: 'Nome (opcional)', icon: Icons.person_outline),
              validator: (v) => (v != null && v.length > 50)
                  ? 'Use no máximo 50 caracteres.'
                  : null,
            ),
            SizedBox(height: 16),
            TextFormField(
              controller: _username,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: authInputDecoration(
                  hint: 'Nome de usuário', icon: Icons.alternate_email),
              validator: AuthValidators.username,
            ),
            SizedBox(height: 16),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration:
                  authInputDecoration(hint: 'E-mail', icon: Icons.mail_outline),
              validator: AuthValidators.email,
            ),
            SizedBox(height: 16),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              textInputAction: TextInputAction.next,
              decoration: authInputDecoration(
                hint: 'Senha (mínimo 8 caracteres)',
                icon: Icons.lock_outline,
                suffix: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: AuthValidators.password,
            ),
            SizedBox(height: 16),
            TextFormField(
              controller: _confirm,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: authInputDecoration(
                  hint: 'Confirmar senha', icon: Icons.lock_outline),
              validator: (v) =>
                  v != _password.text ? 'As senhas não coincidem.' : null,
            ),
            SizedBox(height: 24),
            AuthButton(
                label: 'Criar conta', loading: _loading, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
