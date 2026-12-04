import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Compartilhar um post no próprio perfil, estilo Facebook:
/// "Compartilhar agora" ou "Compartilhar com comentário".
Future<void> showShareSheet(
  BuildContext context, {
  required Map<String, dynamic> post,
  required VoidCallback onShared,
}) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _ShareSheet(post: post, onShared: onShared),
  );
}

class _ShareSheet extends StatefulWidget {
  _ShareSheet({required this.post, required this.onShared});

  final Map<String, dynamic> post;
  final VoidCallback onShared;

  @override
  _ShareSheetState createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _controller = TextEditingController();
  bool _withComment = false;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _share(String text) async {
    if (_sending) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      // Compartilhar um compartilhamento compartilha o post original.
      final original =
          (widget.post['shared_post_id'] ?? widget.post['id']).toString();

      await Supabase.instance.client.from('posts').insert({
        'content': text.trim(),
        'media_urls': <String>[],
        'tagged_user_ids': <String>[],
        'shared_post_id': original,
      });

      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onShared();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = 'Erro ao compartilhar: ${e.message}');
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Não foi possível compartilhar. Verifique sua internet.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Compartilhar',
                      style: GoogleFonts.lato(
                          color: Colors.grey[800],
                          fontSize: 18,
                          letterSpacing: 1,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: Colors.grey[700]),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text(
                  _error!,
                  style: GoogleFonts.lato(color: Colors.red[700], fontSize: 13),
                ),
              ),
            if (!_withComment) ...[
              ListTile(
                leading: Icon(Icons.shortcut, color: Colors.orange, size: 28),
                title: Text(
                  'Compartilhar agora',
                  style: GoogleFonts.lato(
                      color: Colors.grey[900],
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Publica no seu perfil · Público',
                  style: GoogleFonts.lato(color: Colors.grey[600]),
                ),
                trailing: _sending
                    ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: _sending ? null : () => _share(''),
              ),
              ListTile(
                leading: Icon(Icons.edit_note, color: Colors.orange, size: 30),
                title: Text(
                  'Compartilhar com comentário…',
                  style: GoogleFonts.lato(
                      color: Colors.grey[900],
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Escreva algo antes de publicar',
                  style: GoogleFonts.lato(color: Colors.grey[600]),
                ),
                onTap: _sending ? null : () => setState(() => _withComment = true),
              ),
              SizedBox(height: 8),
            ] else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _controller,
                      autofocus: true,
                      minLines: 3,
                      maxLines: 6,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'Diga algo sobre isso...',
                        filled: true,
                        fillColor: Color(0xFFF0F2F5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    SizedBox(height: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.orange[200],
                        disabledForegroundColor: Colors.white,
                        minimumSize: Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 0,
                      ),
                      onPressed: _sending ? null : () => _share(_controller.text),
                      child: _sending
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Compartilhar',
                              style: GoogleFonts.lato(
                                  fontSize: 17, fontWeight: FontWeight.bold),
                            ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
