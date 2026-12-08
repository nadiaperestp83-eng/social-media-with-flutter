import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/auth_widgets.dart';
import 'package:walkthrough1/brand.dart';

// ---------------------------------------------------------------------------
// Modelo
// ---------------------------------------------------------------------------

class TaggedUser {
  TaggedUser({
    required this.id,
    required this.username,
    required this.displayName,
  });

  final String id;
  final String username;
  final String displayName;

  String get label => displayName.isNotEmpty
      ? displayName
      : (username.isNotEmpty ? '@$username' : 'Usuário');

  factory TaggedUser.fromMap(Map<String, dynamic> map) {
    return TaggedUser(
      id: (map['id'] ?? '').toString(),
      username: (map['username'] ?? '').toString(),
      displayName: (map['display_name'] ?? '').toString(),
    );
  }
}

// ---------------------------------------------------------------------------
// Texto do cabeçalho do post: "Nome está ... com A e B em Local"
// Usado na tela Criar post e no feed.
// ---------------------------------------------------------------------------

List<InlineSpan> buildPostHeaderSpans({
  required String name,
  required TextStyle nameStyle,
  required TextStyle textStyle,
  String? feeling,
  List<String> tagged = const [],
  String? location,
}) {
  final bold = textStyle.copyWith(fontWeight: FontWeight.bold);
  final spans = <InlineSpan>[TextSpan(text: name, style: nameStyle)];

  if (feeling != null && feeling.isNotEmpty) {
    spans.add(TextSpan(text: ' está $feeling', style: textStyle));
  }

  if (tagged.isNotEmpty) {
    spans.add(TextSpan(text: ' com ', style: textStyle));
    spans.add(TextSpan(text: tagged[0], style: bold));
    if (tagged.length == 2) {
      spans.add(TextSpan(text: ' e ', style: textStyle));
      spans.add(TextSpan(text: tagged[1], style: bold));
    } else if (tagged.length > 2) {
      spans.add(TextSpan(
        text: ' e mais ${tagged.length - 1}',
        style: textStyle,
      ));
    }
  }

  if (location != null && location.isNotEmpty) {
    spans.add(TextSpan(text: ' em ', style: textStyle));
    spans.add(TextSpan(text: location, style: bold));
  }

  return spans;
}

// ---------------------------------------------------------------------------
// Helper dos bottom sheets
// ---------------------------------------------------------------------------

Future<T?> _openSheet<T>(BuildContext context, Widget child) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => child,
  );
}

Widget _sheetHeader({
  required String title,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.inter(
                color: Colors.grey[800],
                fontSize: 18,
                letterSpacing: 0,
                fontWeight: FontWeight.bold),
          ),
        ),
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            child: Text(
              actionLabel,
              style: GoogleFonts.inter(
                  color: Brand.pink,
                  fontSize: 16,
                  fontWeight: FontWeight.bold),
            ),
          ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Marcar pessoas
// ---------------------------------------------------------------------------

Future<List<TaggedUser>?> showTagPeopleSheet(
  BuildContext context,
  List<TaggedUser> current,
) {
  return _openSheet<List<TaggedUser>>(
    context,
    _TagPeopleSheet(initial: current),
  );
}

class _TagPeopleSheet extends StatefulWidget {
  _TagPeopleSheet({required this.initial});

  final List<TaggedUser> initial;

  @override
  _TagPeopleSheetState createState() => _TagPeopleSheetState();
}

class _TagPeopleSheetState extends State<_TagPeopleSheet> {
  static const int _max = 10;

  final _search = TextEditingController();
  late List<TaggedUser> _selected;
  List<TaggedUser> _results = [];
  bool _loading = false;
  String? _message;
  Timer? _debounce;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _selected = List<TaggedUser>.from(widget.initial);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(''));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: 350), () => _load(value));
  }

  Future<void> _load(String raw) async {
    final seq = ++_seq;
    if (mounted) {
      setState(() {
        _loading = true;
        _message = null;
      });
    }

    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id ?? '';
      final q = raw.replaceAll(RegExp(r'[,()%*\\]'), ' ').trim();

      var query = client
          .from('profiles')
          .select('id, username, display_name')
          .neq('id', uid);
      if (q.isNotEmpty) {
        query = query.or('username.ilike.%$q%,display_name.ilike.%$q%');
      }
      final data = await query.limit(20);

      if (!mounted || seq != _seq) return;
      setState(() {
        _results = data.map((m) => TaggedUser.fromMap(m)).toList();
        _loading = false;
        if (_results.isEmpty) _message = 'Nenhuma pessoa encontrada.';
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _message = 'Não foi possível buscar pessoas.';
      });
    }
  }

  void _toggle(TaggedUser user) {
    final index = _selected.indexWhere((s) => s.id == user.id);
    setState(() {
      if (index >= 0) {
        _selected.removeAt(index);
        _message = null;
      } else if (_selected.length >= _max) {
        _message = 'Máximo de $_max pessoas.';
      } else {
        _selected.add(user);
        _message = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(
          children: [
            _sheetHeader(
              title: 'Marcar pessoas',
              actionLabel: 'Concluído',
              onAction: () => Navigator.of(context).pop(_selected),
            ),
            if (_selected.isNotEmpty)
              SizedBox(
                height: 46,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _selected.length,
                  itemBuilder: (context, i) {
                    final u = _selected[i];
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: InputChip(
                        label: Text(u.label),
                        backgroundColor: Brand.lilac,
                        onDeleted: () => _toggle(u),
                      ),
                    );
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: _onChanged,
                autocorrect: false,
                decoration: authInputDecoration(
                  hint: 'Buscar por nome ou @usuário',
                  icon: Icons.search,
                ),
              ),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Text(
                  _message!,
                  style: GoogleFonts.inter(
                      color: Colors.grey[600], fontSize: 13),
                ),
              ),
            if (_loading) LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: ListView.builder(
                itemCount: _results.length,
                itemBuilder: (context, i) {
                  final u = _results[i];
                  final picked = _selected.any((s) => s.id == u.id);
                  final initial = u.label.replaceAll('@', '')[0].toUpperCase();
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Brand.lilac,
                      child: Text(
                        initial,
                        style: GoogleFonts.inter(
                            color: Brand.link,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    title: Text(
                      u.label,
                      style: GoogleFonts.inter(
                          color: Colors.grey[800],
                          fontWeight: FontWeight.bold),
                    ),
                    subtitle: u.username.isNotEmpty
                        ? Text(
                            '@${u.username}',
                            style: GoogleFonts.inter(color: Colors.grey[600]),
                          )
                        : null,
                    trailing: Icon(
                      picked ? Icons.check_circle : Icons.circle_outlined,
                      color: picked ? Brand.pink : Colors.grey[400],
                    ),
                    onTap: () => _toggle(u),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Localização (busca de lugares no OpenStreetMap / Nominatim, sem chave)
// ---------------------------------------------------------------------------

Future<String?> showLocationSheet(BuildContext context) {
  return _openSheet<String>(context, _LocationSheet());
}

class _LocationSheet extends StatefulWidget {
  @override
  _LocationSheetState createState() => _LocationSheetState();
}

class _LocationSheetState extends State<_LocationSheet> {
  final _controller = TextEditingController();
  List<String> _results = [];
  bool _loading = false;
  String? _message;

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

  String _shortName(String full) {
    final parts = full.split(', ');
    final short = parts.take(3).join(', ');
    return short.length > 120 ? short.substring(0, 120) : short;
  }

  Future<void> _searchPlaces() async {
    final q = _controller.text.trim();
    if (q.length < 3) {
      setState(() => _message = 'Digite pelo menos 3 letras.');
      return;
    }

    setState(() {
      _loading = true;
      _message = null;
      _results = [];
    });

    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': q,
        'format': 'jsonv2',
        'limit': '8',
        'accept-language': 'pt-BR',
      });
      final response = await http.get(uri, headers: {
        'User-Agent': 'walkthrough1-app/0.1',
        'Accept-Language': 'pt-BR',
      }).timeout(Duration(seconds: 10));

      if (response.statusCode != 200) throw Exception('status');

      final list = jsonDecode(utf8.decode(response.bodyBytes)) as List;
      final names = <String>[];
      for (final item in list) {
        final name = _shortName(((item as Map)['display_name'] ?? '').toString());
        if (name.isNotEmpty && !names.contains(name)) names.add(name);
      }

      if (!mounted) return;
      setState(() {
        _results = names;
        _loading = false;
        if (names.isEmpty) {
          _message = 'Nenhum lugar encontrado. Você pode usar o texto digitado.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = 'Não foi possível buscar lugares. Você pode usar o texto digitado.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final typed = _controller.text.trim();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(
          children: [
            _sheetHeader(title: 'Adicionar localização'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _controller,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _searchPlaces(),
                decoration: authInputDecoration(
                  hint: 'Buscar um lugar',
                  icon: Icons.search,
                  suffix: IconButton(
                    icon: Icon(Icons.arrow_forward),
                    onPressed: _searchPlaces,
                  ),
                ),
              ),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Text(
                  _message!,
                  style: GoogleFonts.inter(
                      color: Colors.grey[600], fontSize: 13),
                ),
              ),
            if (_loading) LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: ListView(
                children: [
                  if (typed.isNotEmpty)
                    ListTile(
                      leading: Icon(Icons.edit_location_alt,
                          color: Brand.pink),
                      title: Text(
                        'Usar “$typed”',
                        style: GoogleFonts.inter(
                            color: Colors.grey[800],
                            fontWeight: FontWeight.bold),
                      ),
                      onTap: () => Navigator.of(context).pop(
                        typed.length > 120 ? typed.substring(0, 120) : typed,
                      ),
                    ),
                  ..._results.map(
                    (place) => ListTile(
                      leading: Icon(Icons.location_on, color: Colors.red),
                      title: Text(
                        place,
                        style: GoogleFonts.inter(color: Colors.grey[800]),
                      ),
                      onTap: () => Navigator.of(context).pop(place),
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

// ---------------------------------------------------------------------------
// Sentimento / atividade
// ---------------------------------------------------------------------------

const List<List<String>> _feelings = [
  ['😊', 'feliz'],
  ['🥰', 'apaixonado(a)'],
  ['🙏', 'abençoado(a)'],
  ['🤩', 'animado(a)'],
  ['🥳', 'empolgado(a)'],
  ['😎', 'tranquilo(a)'],
  ['😌', 'grato(a)'],
  ['😴', 'cansado(a)'],
  ['😢', 'triste'],
  ['😬', 'ansioso(a)'],
  ['😡', 'irritado(a)'],
  ['🤒', 'doente'],
];

const List<List<String>> _activities = [
  ['🎉', 'comemorando'],
  ['📺', 'assistindo'],
  ['🎧', 'ouvindo'],
  ['🍽️', 'comendo'],
  ['🥤', 'bebendo'],
  ['✈️', 'viajando'],
  ['📖', 'lendo'],
  ['🎮', 'jogando'],
  ['💪', 'treinando'],
  ['🛒', 'fazendo compras'],
  ['💼', 'trabalhando'],
  ['🎓', 'estudando'],
];

/// Retorna a frase pronta, ex.: "sentindo-se 😊 feliz" ou "🎉 comemorando".
Future<String?> showFeelingSheet(BuildContext context) {
  return _openSheet<String>(context, _FeelingSheet());
}

class _FeelingSheet extends StatelessWidget {
  Widget _list(BuildContext context, List<List<String>> items, bool feeling) {
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) {
        final emoji = items[i][0];
        final label = items[i][1];
        return ListTile(
          leading: Text(emoji, style: TextStyle(fontSize: 26)),
          title: Text(
            label,
            style: GoogleFonts.inter(color: Colors.grey[800], fontSize: 16),
          ),
          onTap: () => Navigator.of(context).pop(
            feeling ? 'sentindo-se $emoji $label' : '$emoji $label',
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            _sheetHeader(title: 'Como você está?'),
            TabBar(
              labelColor: Brand.pink,
              unselectedLabelColor: Colors.grey[600],
              indicatorColor: Brand.pink,
              tabs: [
                Tab(text: 'Sentimento'),
                Tab(text: 'Atividade'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _list(context, _feelings, true),
                  _list(context, _activities, false),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
