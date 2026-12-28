/// The app as a whole, without Material: all it shows is its own (ADR 1).
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import 'home.dart';
import 'life.dart';
import 'look/parts.dart';

class App extends StatelessWidget {
  const App(this.life, {this.touched, super.key});

  final Life life;

  /// Whether it is worked with a finger; as the device is, if it isn't said.
  final bool? touched;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: const Color(0x00000000),
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarContrastEnforced: false,
    ),
    child: WidgetsApp(
      title: 'wereldlijn',
      color: Palette.side,
      debugShowCheckedModeBanner: false,
      textStyle: const TextStyle(
        fontFamily: Lettering.sans,
        fontSize: Lettering.body,
        color: Palette.text,
      ),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      home: Touch(on: touched ?? Platform.isAndroid, child: Home(life)),
    ),
  );
}
