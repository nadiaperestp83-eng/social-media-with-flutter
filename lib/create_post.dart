import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/auth_widgets.dart';
import 'package:walkthrough1/post_pickers.dart';
import 'package:walkthrough1/posts_feed.dart';

class _PickedMedia {
  _PickedMedia({
    required this.bytes,
    required this.ext,
    required this.contentType,
  });

  final Uint8List bytes;
  final String ext;
  final String contentType;

  bool get isGif => ext == 'gif';
}

class CreatePostPage extends StatefulWidget {
  CreatePostPage({Key? key}) : super(key: key);

  @override
  _CreatePostPageState createState() => _CreatePostPageState();
}

class _CreatePostPageState extends State<CreatePostPage> {
  static const int _maxMedia = 10;
  static const int _maxBytes = 10 * 1024 * 1024;
  static const String _bucket = 'post-media';

  static const Map<String, String> _contentTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
  };

  static const Map<String, String> _extByMime = {
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
    'image/gif': 'gif',
  };

  final _controller = TextEditingController();
  final _picker = ImagePicker();
  final List<_PickedMedia> _media = [];

  List<TaggedUser> _tagged = [];
  String? _location;
  String? _feeling;

  bool _loading = false;
  String? _error;

  bool get _canPost =>
      !_loading && (_controller.text.trim().isNotEmpty || _media.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ mídia

  String? _extFor(XFile file) {
    final name = file.name.toLowerCase();
    final dot = name.lastIndexOf('.');
    if (dot != -1 && dot < name.length - 1) {
      final ext = name.substring(dot + 1);
      if (_contentTypes.containsKey(ext)) return ext;
    }
    final mime = file.mimeType;
    if (mime != null) return _extByMime[mime.toLowerCase()];
    return null;
  }

  Future<void> _pickMedia() async {
    final remaining = _maxMedia - _media.length;
    if (remaining <= 0) {
      setState(() => _error = 'Máximo de $_maxMedia arquivos por post.');
      return;
    }

    try {
      // Sem redimensionar nem comprimir: assim o GIF continua animado.
      final files = await _picker.pickMultiImage();
      if (files.isEmpty) return;

      final added = <_PickedMedia>[];
      String? problem;

      for (final file in files.take(remaining)) {
        final ext = _extFor(file);
        if (ext == null) {
          problem = 'Formato não suportado. Use JPG, PNG, WEBP ou GIF.';
          continue;
        }
        final bytes = await file.readAsBytes();
        if (bytes.length > _maxBytes) {
          problem = 'Cada arquivo pode ter no máximo 10 MB.';
          continue;
        }
        added.add(_PickedMedia(
          bytes: bytes,
          ext: ext,
          contentType: _contentTypes[ext]!,
        ));
      }

      if (files.length > remaining) {
        problem = 'Máximo de $_maxMedia arquivos por post.';
      }

      if (!mounted) return;
      setState(() {
        _media.addAll(added);
        _error = problem;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível abrir a galeria.');
    }
  }

  // ------------------------------------------------ pessoas / local / humor

  Future<void> _tagPeople() async {
    final result = await showTagPeopleSheet(context, _tagged);
    if (result != null && mounted) setState(() => _tagged = result);
  }

  Future<void> _pickLocation() async {
    final result = await showLocationSheet(context);
    if (result != null && mounted) setState(() => _location = result);
  }

  Future<void> _pickFeeling() async {
    final result = await showFeelingSheet(context);
    if (result != null && mounted) setState(() => _feeling = result);
  }

  // ---------------------------------------------------------------- publicar

  Future<void> _cleanup(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await Supabase.instance.client.storage.from(_bucket).remove(paths);
    } catch (_) {}
  }

  Future<void> _publish() async {
    final text = _controller.text.trim();
    if (text.isEmpty && _media.isEmpty) {
      setState(() => _error = 'Escreva algo ou adicione uma foto.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final client = Supabase.instance.client;
    final uploaded = <String>[];

    try {
      final uid = client.auth.currentUser!.id;
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final urls = <String>[];

      for (var i = 0; i < _media.length; i++) {
        final m = _media[i];
        final path = '$uid/${stamp}_$i.${m.ext}';
        await client.storage.from(_bucket).uploadBinary(
              path,
              m.bytes,
              fileOptions: FileOptions(
                contentType: m.contentType,
                cacheControl: '31536000',
              ),
            );
        uploaded.add(path);
        urls.add(client.storage.from(_bucket).getPublicUrl(path));
      }

      await client.from('posts').insert({
        'content': text,
        'media_urls': urls,
        'tagged_user_ids': _tagged.map((u) => u.id).toList(),
        'location': _location,
        'feeling': _feeling,
      });

      postsRefresh.value++;
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StorageException catch (e) {
      await _cleanup(uploaded);
      if (mounted) setState(() => _error = 'Erro ao enviar a mídia: ${e.message}');
    } on PostgrestException catch (e) {
      await _cleanup(uploaded);
      if (mounted) setState(() => _error = 'Erro ao publicar: ${e.message}');
    } catch (_) {
      await _cleanup(uploaded);
      if (mounted) {
        setState(() => _error = 'Não foi possível publicar. Verifique sua internet.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ---------------------------------------------------------------------- UI

  Widget _buildThumb(int index) {
    final m = _media[index];
    return Padding(
      padding: const EdgeInsets.only(right: 10.0),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              m.bytes,
              width: 100,
              height: 100,
              fit: BoxFit.cover,
            ),
          ),
          if (m.isGif)
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'GIF',
                  style: GoogleFonts.lato(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ),
          Positioned(
            right: 4,
            top: 4,
            child: InkWell(
              onTap: _loading ? null : () => setState(() => _media.removeAt(index)),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(3),
                child: Icon(Icons.close, size: 16, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _optionRow({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
    String? value,
    VoidCallback? onClear,
  }) {
    return InkWell(
      onTap: _loading ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: color, size: 28),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.lato(
                        color: Colors.black87,
                        fontSize: 17,
                        fontWeight: FontWeight.normal),
                  ),
                  if (value != null && value.isNotEmpty)
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.lato(
                          color: Colors.orange[800],
                          fontSize: 13,
                          fontWeight: FontWeight.bold),
                    ),
                ],
              ),
            ),
            if (onClear != null)
              IconButton(
                icon: Icon(Icons.close, color: Colors.grey[600]),
                onPressed: _loading ? null : onClear,
              ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar() {
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Colors.grey.shade300)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          IconButton(
            icon: Icon(Icons.photo_library, color: Colors.green),
            onPressed: _loading ? null : _pickMedia,
          ),
          IconButton(
            icon: Icon(Icons.person_add, color: Colors.blue),
            onPressed: _loading ? null : _tagPeople,
          ),
          IconButton(
            icon: Icon(Icons.location_on, color: Colors.red),
            onPressed: _loading ? null : _pickLocation,
          ),
          IconButton(
            icon: Icon(Icons.emoji_emotions, color: Colors.amber[700]),
            onPressed: _loading ? null : _pickFeeling,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    final meta = Supabase.instance.client.auth.currentUser?.userMetadata;
    final username = (meta?['username'] as String?) ?? '';
    final displayName = (meta?['display_name'] as String?) ?? '';
    final name = displayName.isNotEmpty
        ? displayName
        : (username.isNotEmpty ? '@$username' : 'Você');
    final initial = (displayName.isNotEmpty
            ? displayName
            : (username.isNotEmpty ? username : '?'))[0]
        .toUpperCase();

    final headerSpans = buildPostHeaderSpans(
      name: name,
      feeling: _feeling,
      tagged: _tagged.map((u) => u.label).toList(),
      location: _location,
      nameStyle: GoogleFonts.lato(
          color: Colors.black87, fontSize: 17, fontWeight: FontWeight.bold),
      textStyle: GoogleFonts.lato(
          color: Colors.grey[700],
          fontSize: 15,
          fontWeight: FontWeight.normal),
    );

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.grey[800]),
          onPressed: _loading ? null : () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Criar post',
          style: GoogleFonts.lato(
              color: Colors.grey[800],
              fontSize: 19,
              fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: _canPost ? _publish : null,
            child: Text(
              'Postar',
              style: GoogleFonts.lato(
                  color: _canPost ? Colors.orange : Colors.grey[400],
                  fontSize: 18,
                  fontWeight: FontWeight.bold),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: Colors.orange[100],
                    child: Text(
                      initial,
                      style: GoogleFonts.lato(
                          color: Colors.orange[800],
                          fontSize: 20,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(children: headerSpans),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.grey[200],
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.public,
                                  size: 16, color: Colors.grey[800]),
                              SizedBox(width: 6),
                              Text(
                                'Público',
                                style: GoogleFonts.lato(
                                    color: Colors.grey[800],
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                color: Color(0xFFF0F2F5),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: TextField(
                  controller: _controller,
                  maxLines: null,
                  expands: true,
                  maxLength: 2000,
                  textAlignVertical: TextAlignVertical.top,
                  buildCounter: (context,
                          {required currentLength,
                          required isFocused,
                          required maxLength}) =>
                      null,
                  style: GoogleFonts.lato(
                      color: Colors.black87,
                      fontSize: 20,
                      fontWeight: FontWeight.normal),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: 'No que você está pensando?',
                    hintStyle: GoogleFonts.lato(
                        color: Colors.grey[600],
                        fontSize: 24,
                        fontWeight: FontWeight.normal),
                  ),
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: AuthMessage(message: _error!),
              ),
            if (!keyboardOpen && _media.isNotEmpty)
              Container(
                height: 112,
                padding: const EdgeInsets.fromLTRB(16, 12, 6, 0),
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _media.length,
                  itemBuilder: (context, i) => _buildThumb(i),
                ),
              ),
            if (keyboardOpen)
              _toolbar()
            else ...[
              _optionRow(
                icon: Icons.photo_library,
                color: Colors.green,
                label: 'Fotos/GIFs',
                value: _media.isNotEmpty ? '${_media.length}/$_maxMedia' : null,
                onTap: _pickMedia,
              ),
              _optionRow(
                icon: Icons.person_add,
                color: Colors.blue,
                label: 'Marcar pessoas',
                value: _tagged.isNotEmpty
                    ? _tagged.map((u) => u.label).join(', ')
                    : null,
                onTap: _tagPeople,
                onClear: _tagged.isNotEmpty
                    ? () => setState(() => _tagged = [])
                    : null,
              ),
              _optionRow(
                icon: Icons.location_on,
                color: Colors.red,
                label: 'Adicionar localização',
                value: _location,
                onTap: _pickLocation,
                onClear: _location != null
                    ? () => setState(() => _location = null)
                    : null,
              ),
              _optionRow(
                icon: Icons.emoji_emotions,
                color: Colors.amber.shade700,
                label: 'Sentimento/atividade',
                value: _feeling,
                onTap: _pickFeeling,
                onClear: _feeling != null
                    ? () => setState(() => _feeling = null)
                    : null,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.orange[200],
                    disabledForegroundColor: Colors.white,
                    minimumSize: Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 0,
                  ),
                  onPressed: _canPost ? _publish : null,
                  child: _loading
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(width: 12),
                            Text(
                              'Publicando...',
                              style: GoogleFonts.lato(
                                  fontSize: 17, fontWeight: FontWeight.bold),
                            ),
                          ],
                        )
                      : Text(
                          'Postar',
                          style: GoogleFonts.lato(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
