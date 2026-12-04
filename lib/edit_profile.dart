import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/auth_widgets.dart';
import 'package:walkthrough1/post_card.dart';
import 'package:walkthrough1/profile_data.dart';

class EditProfilePage extends StatefulWidget {
  EditProfilePage({Key? key, required this.profile}) : super(key: key);

  final ProfileData profile;

  @override
  _EditProfilePageState createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  static const List<String> _genders = [
    'Feminino',
    'Masculino',
    'Outro',
    'Prefiro não dizer',
  ];

  late final TextEditingController _name;
  late final TextEditingController _bio;
  late final TextEditingController _city;
  late final TextEditingController _hometown;

  DateTime? _birth;
  String? _gender;
  PickedImage? _newAvatar;
  PickedImage? _newCover;

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _name = TextEditingController(text: p.displayName);
    _bio = TextEditingController(text: p.bio);
    _city = TextEditingController(text: p.city ?? '');
    _hometown = TextEditingController(text: p.hometown ?? '');
    _birth = p.birthDate;
    _gender = p.gender;
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _city.dispose();
    _hometown.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool cover}) async {
    try {
      final image = await pickProfileImage(cover: cover);
      if (image == null || !mounted) return;
      setState(() {
        _error = null;
        if (cover) {
          _newCover = image;
        } else {
          _newAvatar = image;
        }
      });
    } on ProfileImageException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível abrir a galeria.');
    }
  }

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 20, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Data de nascimento',
    );
    if (picked != null && mounted) setState(() => _birth = picked);
  }

  String? _nullIfEmpty(String value) {
    final v = value.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _save() async {
    if (_saving) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final client = Supabase.instance.client;
    final p = widget.profile;
    final uploadedNow = <String>[];

    try {
      String? avatarUrl = p.avatarUrl;
      String? coverUrl = p.coverUrl;

      if (_newAvatar != null) {
        avatarUrl = await uploadProfileImage(p.id, 'avatar', _newAvatar!);
        uploadedNow.add(avatarUrl);
      }
      if (_newCover != null) {
        coverUrl = await uploadProfileImage(p.id, 'cover', _newCover!);
        uploadedNow.add(coverUrl);
      }

      await client.from('profiles').update({
        'display_name': _name.text.trim(),
        'bio': _bio.text.trim(),
        'city': _nullIfEmpty(_city.text),
        'hometown': _nullIfEmpty(_hometown.text),
        'birth_date': _birth == null ? null : birthDateToIso(_birth!),
        'gender': _gender,
        'avatar_url': avatarUrl,
        'cover_url': coverUrl,
      }).eq('id', p.id);

      // Só apaga as imagens antigas depois de salvar com sucesso.
      if (_newAvatar != null) await removeStoredImage(p.avatarUrl);
      if (_newCover != null) await removeStoredImage(p.coverUrl);

      // Mantém o nome do cabeçalho de "Criar post" em dia (best effort).
      try {
        await client.auth.updateUser(
          UserAttributes(data: {'display_name': _name.text.trim()}),
        );
      } catch (_) {}

      postsRefresh.value++; // recarrega perfil e feed
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      for (final url in uploadedNow) {
        await removeStoredImage(url);
      }
      if (mounted) setState(() => _error = 'Erro ao salvar: ${e.message}');
    } on StorageException catch (e) {
      if (mounted) setState(() => _error = 'Erro ao enviar a imagem: ${e.message}');
    } catch (_) {
      for (final url in uploadedNow) {
        await removeStoredImage(url);
      }
      if (mounted) {
        setState(() => _error = 'Não foi possível salvar. Verifique sua internet.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------------- UI

  InputDecoration _decoration(String label, {IconData? icon}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: icon != null ? Icon(icon) : null,
      filled: true,
      fillColor: Colors.grey[100],
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.orange),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 10),
      child: Text(
        text,
        style: GoogleFonts.lato(
            color: Colors.grey[900],
            fontSize: 18,
            fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _changeButton(VoidCallback onTap) {
    return TextButton(
      onPressed: _saving ? null : onTap,
      child: Text(
        'Alterar',
        style: GoogleFonts.lato(
            color: Colors.orange, fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _avatarPreview(ProfileData p) {
    ImageProvider? image;
    if (_newAvatar != null) {
      image = MemoryImage(_newAvatar!.bytes);
    } else if (p.avatarUrl != null) {
      image = NetworkImage(p.avatarUrl!);
    }

    return CircleAvatar(
      radius: 48,
      backgroundColor: Colors.orange[100],
      backgroundImage: image,
      child: image == null
          ? Text(
              p.name[0].toUpperCase(),
              style: GoogleFonts.lato(
                  color: Colors.orange[800],
                  fontSize: 36,
                  fontWeight: FontWeight.bold),
            )
          : null,
    );
  }

  Widget _coverPreview(ProfileData p) {
    Widget? image;
    if (_newCover != null) {
      image = Image.memory(
        _newCover!.bytes,
        width: double.infinity,
        height: 150,
        fit: BoxFit.cover,
      );
    } else if (p.coverUrl != null) {
      image = Image.network(
        p.coverUrl!,
        width: double.infinity,
        height: 150,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) =>
            Container(height: 150, color: Colors.orange[50]),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 150,
        width: double.infinity,
        color: Colors.orange[50],
        child: image,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: IconThemeData(color: Colors.grey[800]),
        title: Text(
          'Editar perfil',
          style: GoogleFonts.lato(
              color: Colors.grey[800],
              fontSize: 18,
              letterSpacing: 1,
              fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(
              'Salvar',
              style: GoogleFonts.lato(
                  color: _saving ? Colors.grey[400] : Colors.orange,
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
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: AuthMessage(message: _error!),
              ),
            _sectionTitle('Foto de perfil'),
            Row(
              children: [
                _avatarPreview(p),
                Spacer(),
                _changeButton(() => _pick(cover: false)),
              ],
            ),
            _sectionTitle('Foto de capa'),
            _coverPreview(p),
            Align(
              alignment: Alignment.centerRight,
              child: _changeButton(() => _pick(cover: true)),
            ),
            _sectionTitle('Informações'),
            TextField(
              controller: _name,
              maxLength: 50,
              textCapitalization: TextCapitalization.words,
              decoration: _decoration('Nome', icon: Icons.person_outline),
            ),
            SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.alternate_email, color: Colors.grey[600]),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      p.username.isNotEmpty ? p.username : '—',
                      style: GoogleFonts.lato(
                          color: Colors.grey[700], fontSize: 16),
                    ),
                  ),
                  Icon(Icons.lock_outline, size: 18, color: Colors.grey[500]),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 16),
              child: Text(
                'O nome de usuário não pode ser alterado.',
                style: GoogleFonts.lato(color: Colors.grey[600], fontSize: 12),
              ),
            ),
            TextField(
              controller: _bio,
              maxLength: 160,
              minLines: 3,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: _decoration('Bio'),
            ),
            _sectionTitle('Dados pessoais'),
            TextField(
              controller: _city,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: _decoration('Cidade atual',
                  icon: Icons.location_on_outlined),
            ),
            SizedBox(height: 8),
            TextField(
              controller: _hometown,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration:
                  _decoration('Cidade natal', icon: Icons.home_outlined),
            ),
            SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _saving ? null : _pickBirth,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.cake_outlined, color: Colors.grey[700]),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _birth != null
                            ? formatBirthDate(_birth!)
                            : 'Data de nascimento',
                        style: GoogleFonts.lato(
                            color: _birth != null
                                ? Colors.grey[900]
                                : Colors.grey[600],
                            fontSize: 16),
                      ),
                    ),
                    if (_birth != null)
                      InkWell(
                        onTap: _saving ? null : () => setState(() => _birth = null),
                        child: Icon(Icons.close, color: Colors.grey[600]),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 16),
            Text(
              'Gênero',
              style: GoogleFonts.lato(
                  color: Colors.grey[700],
                  fontSize: 14,
                  fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: _genders.map((g) {
                final selected = _gender == g;
                return ChoiceChip(
                  label: Text(g),
                  selected: selected,
                  selectedColor: Colors.orange[200],
                  onSelected: _saving
                      ? null
                      : (value) => setState(() => _gender = value ? g : null),
                );
              }).toList(),
            ),
            SizedBox(height: 28),
            ElevatedButton(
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
              onPressed: _saving ? null : _save,
              child: _saving
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Salvar alterações',
                      style: GoogleFonts.lato(
                          fontSize: 17, fontWeight: FontWeight.bold),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
