/// Starts the app: finds its folders, and opens the window.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'src/app.dart';
import 'src/life.dart';
import 'src/places.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(<String>[
      'Source Sans 3',
    ], await rootBundle.loadString('fonts/Source-OFL.txt'));
  });
  final life = Life(await Places.find());
  runApp(App(life));
  unawaited(life.open());
}
