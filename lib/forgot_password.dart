import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/auth_widgets.dart';

class ForgotPasswordPage extends StatefulWidget {
  ForgotPasswordPage({Key? key}) : super(key: key);

  @override
  _ForgotPasswordPageState createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();

  bool _loading = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
      _sent = false;
    });

    try {
      await Supabase.instance.client.auth
          .resetPasswordForEmail(_email.text.trim());
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: 'Recuperar senha',
      subtitle: 'Informe seu e-mail para receber o link de redefinição.',
      showBack: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) AuthMessage(message: _error!),
            if (_sent)
              AuthMessage(
                message:
                    'Se o e-mail estiver cadastrado, você receberá o link em instantes.',
                isError: false,
              ),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration:
                  authInputDecoration(hint: 'E-mail', icon: Icons.mail_outline),
              validator: AuthValidators.email,
            ),
            SizedBox(height: 24),
            AuthButton(
                label: 'Enviar link', loading: _loading, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
