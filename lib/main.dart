// import 'package:flutter/material.dart';
// import 'package:walkthrough1/mainpage.dart';

// void main() {
//   runApp(MyApp());
// }

// class MyApp extends StatelessWidget {
//   // This widget is the root of your application.
//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       debugShowCheckedModeBanner: false,
//       title: 'Flutter Demo',
//       home: MainPage(),
//     );
//   }
// }

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/app_cache.dart';
import 'package:walkthrough1/auth_gate.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/chat_service.dart';
import 'package:walkthrough1/connections.dart';
import 'package:walkthrough1/create_post.dart';
import 'package:walkthrough1/env.dart';
import 'package:walkthrough1/mainpage.dart';
import 'package:walkthrough1/meetup.dart';
import 'package:walkthrough1/nav_events.dart';
import 'package:walkthrough1/notification.dart';
import 'package:walkthrough1/profile.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppCache.init();

  if (Env.isConfigured) {
    await Supabase.initialize(
      url: Env.supabaseUrl,
      anonKey: Env.supabaseAnonKey,
    );

    final auth = Supabase.instance.client.auth;
    await AppCache.bindUser(auth.currentUser?.id);
    auth.onAuthStateChange.listen((state) {
      final uid = state.session?.user.id;
      if (uid != null) AppCache.bindUser(uid);
    });
  }

  runApp(MyApp());
}

/// This Widget is the main application widget.
class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme:
            ColorScheme.fromSeed(seedColor: Brand.pink).copyWith(surface: Colors.white),
        scaffoldBackgroundColor: Colors.white,
        textTheme: GoogleFonts.interTextTheme(),
        dividerTheme: DividerThemeData(color: Brand.divider, thickness: 1, space: 1),
      ),
      home: Env.isConfigured
          ? AuthGate(signedIn: MyNavigationBar())
          : ConfigMissingPage(),
    );
  }
}

class MyNavigationBar extends StatefulWidget {
  MyNavigationBar({Key? key}) : super(key: key);

  @override
  _MyNavigationBarState createState() => _MyNavigationBarState();
}

class _MyNavigationBarState extends State<MyNavigationBar> {
  int _selectedIndex = 0;

  // As abas são criadas uma única vez, na primeira visita, e ficam vivas
  // (IndexedStack): trocar de aba não reconstrói nem recarrega a tela.
  final List<bool> _visited = [true, false, false, false, false];

  static List<Widget> _widgetOptions = <Widget>[
    MainPage(),
    Profile(),
    Connections(),
    Meetup(),
    NotificationPage()
  ];

  @override
  void initState() {
    super.initState();
    navRequest.addListener(_onNavRequest);
    ChatService.instance.start(); // chat ativo enquanto houver sessão
  }

  @override
  void dispose() {
    navRequest.removeListener(_onNavRequest);
    ChatService.instance.stop();
    super.dispose();
  }

  /// Atende pedidos de outras telas (ex.: ícone de Conexões no cabeçalho).
  void _onNavRequest() {
    final page = navRequest.value;
    if (page == null) return;
    navRequest.value = null;
    if (page < 0 || page >= _widgetOptions.length || page == _selectedIndex) {
      return;
    }
    setState(() {
      _selectedIndex = page;
      _visited[page] = true;
    });
  }

  // A barra tem 6 itens: o botão "+" fica no índice 2 e não é uma página.
  void _onItemTapped(int barIndex) {
    if (barIndex == 2) {
      _openCreatePost();
      return;
    }
    final page = barIndex < 2 ? barIndex : barIndex - 1;
    if (page == _selectedIndex) return;
    setState(() {
      _selectedIndex = page;
      _visited[page] = true;
    });
  }

  Future<void> _openCreatePost() async {
    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (context) => CreatePostPage()),
    );
    if (posted == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Postagem publicada!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.background,
      body: IndexedStack(
        index: _selectedIndex,
        children: List<Widget>.generate(
          _widgetOptions.length,
          (i) => _visited[i] ? _widgetOptions[i] : SizedBox.shrink(),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Brand.divider, width: 1)),
        ),
        child: BottomNavigationBar(
          items: <BottomNavigationBarItem>[
            BottomNavigationBarItem(
              icon: Icon(Icons.home),
              label: '',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person),
              label: '',
            ),
            BottomNavigationBarItem(
              icon: _PlusIcon(),
              label: '',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.search),
              label: '',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.location_on),
              label: '',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.notification_important_outlined),
              label: '',
            ),
          ],
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          showSelectedLabels: false,
          showUnselectedLabels: false,
          unselectedItemColor: Brand.inkSoft,
          selectedItemColor: Brand.pink,
          onTap: _onItemTapped,
          currentIndex: _selectedIndex < 2 ? _selectedIndex : _selectedIndex + 1,
          iconSize: 26,
          elevation: 0,
        ),
      ),
    );
  }
}

/// Botão "+" central com o gradiente roxo → rosa.
class _PlusIcon extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        gradient: Brand.gradient,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x556F3ED6),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Icon(Icons.add, color: Colors.white, size: 28),
    );
  }
}
