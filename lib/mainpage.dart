import 'package:flutter/material.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/feedui/second.dart';
import 'package:walkthrough1/feedui/third.dart';
import 'package:walkthrough1/hello_header.dart';
import 'package:walkthrough1/nav_events.dart';
import 'package:walkthrough1/posts_feed.dart';
import 'package:walkthrough1/status.dart';

import 'feedui/first.dart';
import 'feedui/fivth.dart';
import 'feedui/fourth.dart';
import 'feedui/sixth.dart';

class MainPage extends StatefulWidget {
  MainPage({Key? key}) : super(key: key);

  @override
  _MainPageState createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  final ScrollController _scroll = ScrollController();

  // true quando o feed já rolou (liga o desfoque e a linha fina do cabeçalho).
  // Só muda quando cruza o limite: rolar não reconstrói a tela inteira.
  final ValueNotifier<bool> _scrolled = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final isScrolled = _scroll.hasClients && _scroll.offset > 2;
      if (isScrolled != _scrolled.value) _scrolled.value = isScrolled;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _scrolled.dispose();
    super.dispose();
  }

  void _openChat() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('As mensagens chegam em breve.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: Brand.background,
      body: Stack(
        children: [
          SingleChildScrollView(
            controller: _scroll,
            child: Column(
              children: [
                // Espaço do cabeçalho fixo (o feed rola por baixo dele).
                SizedBox(height: topInset + HelloHeader.barHeight + 4),
              // Image.asset(
              //   'images/first.png',
              //   height: 300,
              // ),
              SizedBox(height: 120, child: Status()),
              SizedBox(
                height: 5,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 15.0, right: 15),
                child: Divider(),
              ),
              SizedBox(
                height: 10,
              ),
              PostsFeed(),
              FirstFeedUI(),
              SizedBox(
                height: 10,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 18.0, right: 18),
                child: Divider(),
              ),
              SizedBox(
                height: 0,
              ),
              SecondFeedUI(),
              SizedBox(
                height: 10,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 18.0, right: 18),
                child: Divider(),
              ),
              SizedBox(
                height: 10,
              ),
              ThirdFeedUI(),
              SizedBox(
                height: 20,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 18.0, right: 18),
                child: Divider(),
              ),
              SizedBox(
                height: 10,
              ),
              FivthFeedUI(),
              SizedBox(
                height: 10,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 18.0, right: 18),
                child: Divider(),
              ),
              SizedBox(
                height: 10,
              ),
              FourthFeedUI(),
              SizedBox(
                height: 10,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 18.0, right: 18),
                child: Divider(),
              ),

              SixthFeedUI(),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: HelloHeader(
              scrolled: _scrolled,
              onConnections: () => navRequest.value = 2,
              onChat: _openChat,
            ),
          ),
        ],
      ),
    );
  }
}
