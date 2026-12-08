import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/status_data.dart';

/// Tela para publicar um status: foto + legenda opcional (dura 24 horas).
class CreateStatusPage extends StatefulWidget {
  CreateStatusPage({Key? key}) : super(key: key);

  @override
  _CreateStatusPageState createState() => _CreateStatusPageState();
}

class _CreateStatusPageState extends State<CreateStatusPage> {
  static const int _maxBytes = 10 * 1024 * 1024;

  static const Map<String, String> _types = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
  };

  final _caption = TextEditingController();
  final _picker = ImagePicker();

  Uint8List? _bytes;
  String _ext = 'jpg';
  bool _publishing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _chooseSource());
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _chooseSource() async {
    if (!mounted) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 8),
            ListTile(
              leading: Icon(Icons.photo_library, color: Brand.pink),
              title: Text('Galeria'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: Icon(Icons.photo_camera, color: Brand.pink),
              title: Text('Câmera'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source != null) await _pick(source);
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1440,
        imageQuality: 85,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      if (bytes.length > _maxBytes) {
        if (mounted) setState(() => _error = 'A foto pode ter no máximo 10 MB.');
        return;
      }

      var ext = 'jpg';
      final name = file.name.toLowerCase();
      final dot = name.lastIndexOf('.');
      if (dot != -1) {
        final e = name.substring(dot + 1);
        if (_types.containsKey(e)) ext = e;
      }

      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _ext = ext;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível abrir a foto.');
    }
  }

  Future<void> _publish() async {
    final bytes = _bytes;
    if (bytes == null || _publishing) return;

    setState(() {
      _publishing = true;
      _error = null;
    });

    try {
      await publishStatus(
        bytes: bytes,
        ext: _ext,
        contentType: _types[_ext]!,
        caption: _caption.text,
      );
      statusRefresh.value++;
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StorageException catch (e) {
      if (mounted) setState(() => _error = 'Erro ao enviar a foto: ${e.message}');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = 'Erro ao publicar: ${e.message}');
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Não foi possível publicar. Verifique sua internet.');
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: Colors.white),
        leading: IconButton(
          icon: Icon(Icons.close),
          onPressed: _publishing ? null : () => Navigator.of(context).pop(false),
        ),
        title: Text(
          'Novo status',
          style: GoogleFonts.inter(
              color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          if (bytes != null)
            IconButton(
              tooltip: 'Trocar foto',
              icon: Icon(Icons.swap_horiz),
              onPressed: _publishing ? null : _chooseSource,
            ),
        ],
      ),
      body: SafeArea(
        child: bytes == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandMark(size: 64),
                      SizedBox(height: 22),
                      Text(
                        'Escolha uma foto para o seu status.\nEla fica no ar por 24 horas.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                            color: Colors.white70, fontSize: 15, height: 1.4),
                      ),
                      if (_error != null) ...[
                        SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(color: Brand.blush),
                        ),
                      ],
                      SizedBox(height: 22),
                      GradientButton(
                        label: 'Escolher foto',
                        onPressed: _chooseSource,
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.memory(
                          bytes,
                          fit: BoxFit.contain,
                          width: double.infinity,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: TextField(
                      controller: _caption,
                      maxLength: 200,
                      maxLines: 2,
                      minLines: 1,
                      textCapitalization: TextCapitalization.sentences,
                      style: GoogleFonts.inter(color: Colors.white, fontSize: 16),
                      buildCounter: (context,
                              {required currentLength,
                              required isFocused,
                              required maxLength}) =>
                          null,
                      decoration: InputDecoration(
                        hintText: 'Adicione uma legenda...',
                        hintStyle: GoogleFonts.inter(color: Colors.white54),
                        filled: true,
                        fillColor: Color(0x33FFFFFF),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(color: Brand.blush, fontSize: 13),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: GradientButton(
                      label: 'Compartilhar status',
                      loadingLabel: 'Publicando...',
                      loading: _publishing,
                      onPressed: _publish,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
