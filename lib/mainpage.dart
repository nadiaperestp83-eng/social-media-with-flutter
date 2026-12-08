import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:walkthrough1/connections.dart';
import 'package:walkthrough1/feedui/second.dart';
import 'package:walkthrough1/feedui/third.dart';
import 'package:walkthrough1/status.dart';
import 'package:walkthrough1/posts_feed.dart';
import 'package:walkthrough1/brand.dart';

import 'feedui/first.dart';
import 'feedui/fivth.dart';
import 'feedui/fourth.dart';
import 'feedui/sixth.dart';

class MainPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: Brand.background,
        body: SingleChildScrollView(
          child: Column(
            children: [
              SizedBox(
                height: 35,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 25.0),
                        child: BrandMark(size: 32),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 12.0),
                        child: ShaderMask(
                          shaderCallback: (rect) =>
                              Brand.gradient.createShader(rect),
                          child: Text(
                            'Hello',
                            style: GoogleFonts.inter(
                                color: Colors.white,
                                fontSize: 28,
                                letterSpacing: -0.8,
                                fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                  InkWell(
                    onTap: () {
                      var route = new MaterialPageRoute(
                        builder: (BuildContext context) => new Connections(),
                      );

                      Navigator.of(context).push(route);
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(right: 20.0, top: 4),
                      child: Icon(Icons.link),
                    ),
                  )
                ],
              ),
              SizedBox(
                height: 10,
              ),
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
        ));
  }
}
