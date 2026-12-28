/// The window, worked as a person does, on a made-up line. With
/// `WERELDLIJN_SCREENS=1` it leaves pictures of itself in `build/screens`.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wereldlijn/src/app.dart';
import 'package:wereldlijn/src/layer/layer_view.dart';
import 'package:wereldlijn/src/life.dart';
import 'package:wereldlijn/src/look/parts.dart';
import 'package:wereldlijn/src/places.dart';
import 'package:wereldlijn/src/time_strip.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';

class _NoMap implements TileSource {
  @override
  Future<Uint8List?> tile(int zoom, int x, int y) async => null;
}

final DateTime _now = DateTime(2026, 12, 28, 20);

/// A walk in a bow from a place and back to it, [size] times as wide.
String _walk(DateTime date, double size) {
  final out = StringBuffer('<gpx><trk><trkseg>');
  for (var i = 0; i <= 1800; i++) {
    final angle = 2 * math.pi * i / 1800;
    final time = date.add(Duration(hours: 9, seconds: i)).toUtc();
    out.write(
      '<trkpt lat="${52.5 + 0.003 * size * math.sin(angle)}" '
      'lon="${13.4 + 0.004 * size * (1 - math.cos(angle * 2))}">'
      '<time>${time.toIso8601String()}</time></trkpt>',
    );
  }
  final home = date.add(const Duration(hours: 9, minutes: 31)).toUtc();
  out.write(
    '<trkpt lat="52.5" lon="13.4"><time>${home.toIso8601String()}</time>'
    '<extensions><w:m still="1"/></extensions></trkpt>',
  );
  return '$out</trkseg></trk></gpx>';
}

void main() {
  late Directory temp;
  late Life life;

  setUpAll(() async {
    final font = FontLoader('Source Sans 3');
    for (final weight in <String>['Regular', 'Semibold', 'Bold']) {
      final bytes = File('fonts/SourceSans3-$weight.otf').readAsBytesSync();
      font.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    }
    await font.load();
  });

  setUp(() => temp = Directory.systemTemp.createTempSync('wereldlijn'));
  tearDown(() => temp.deleteSync(recursive: true));

  Future<void> start(
    WidgetTester tester, {
    int days = 30,
    bool touched = false,
    Size size = const Size(1000, 700),
    double text = 1,
    DateTime Function()? clock,
  }) async {
    for (var i = 0; i < days; i++) {
      final date = DateTime(2026, 12, 28 - i);
      final name = date.toIso8601String().substring(0, 10);
      File('${temp.path}/lines/${date.year}/$name.gpx')
        ..createSync(recursive: true)
        ..writeAsStringSync(_walk(date, 1 + i % 4));
    }
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    life = Life(
      Places(
        settings: File('${temp.path}/settings.json'),
        cache: Directory('${temp.path}/cache'),
        line: temp,
      ),
      map: _NoMap(),
      clock: clock ?? () => _now,
    );
    await tester.pumpWidget(App(life, touched: touched));
    await tester.runAsync(life.open);
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      life.dispose();
      await tester.pump(const Duration(seconds: 2));
    });
  }

  Future<void> picture(WidgetTester tester, String name) async {
    if (Platform.environment['WERELDLIJN_SCREENS'] != '1') return;
    final view = tester.renderObject<RenderBox>(find.byType(App));
    final layer = view.debugNeedsPaint
        ? null
        : tester.binding.renderViews.first;
    final image = await tester.runAsync(
      () => (layer!.debugLayer! as OffsetLayer).toImage(
        Offset.zero & tester.view.physicalSize,
      ),
    );
    final bytes = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    File('build/screens/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  }

  Future<void> type(WidgetTester tester, String keys) async {
    for (final key in keys.split('')) {
      await tester.sendKeyEvent(switch (key) {
        ' ' => LogicalKeyboardKey.space,
        '?' => LogicalKeyboardKey.slash,
        _ => LogicalKeyboardKey(key.codeUnitAt(0)),
      }, character: key);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('it opens on today, and goes through the days by keys', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('Monday 28 December 2026'), findsWidgets);
    await type(tester, ',');
    expect(life.span.name, 'Sunday 27 December 2026');
    await type(tester, '3,');
    expect(life.span.name, 'Thursday 24 December 2026');
    await type(tester, 'w');
    expect(life.span.name, 'Week 52 · 2026');
    expect(life.shown, hasLength(7));
    await type(tester, 'a');
    expect(life.shown, hasLength(30));
    await type(tester, 'dgg');
    expect(life.span.name, 'Sunday 29 November 2026');
    await picture(tester, 'desktop');
  });

  testWidgets('Space opens the layer, and Escape goes back where one was', (
    tester,
  ) async {
    await start(tester);
    await type(tester, ' ');
    expect(find.text('Longer'), findsOneWidget);
    await picture(tester, 'desktop-layer');
    await type(tester, 'l');
    expect(life.span.name, 'Sunday 27 December 2026');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(life.span.name, 'Monday 28 December 2026');
    await type(tester, ' l');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(life.span.name, 'Sunday 27 December 2026');
  });

  testWidgets('time can be gone back to, and gone again', (tester) async {
    await start(tester);
    await type(tester, 't');
    expect(find.byType(TimeStrip), findsOneWidget);
    await type(tester, ']');
    expect(find.text('09:00'), findsOneWidget);
    await picture(tester, 'desktop-time');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP, character: 'p');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final after = life.moment.value!;
    expect(
      after,
      greaterThan(DateTime(2026, 12, 28, 9).millisecondsSinceEpoch),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(life.moment.value, greaterThan(after));
    await type(tester, 'p');
    expect(life.replaying, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TimeStrip), findsNothing);
    expect(life.moment.value, isNull);
  });

  testWidgets('a command is found by its name', (tester) async {
    await start(tester);
    await type(tester, '?');
    await tester.enterText(find.byType(EditableText), 'mon');
    await tester.pumpAndSettle();
    await picture(tester, 'desktop-commands');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(life.span.name, 'December 2026');
    expect(find.text('All commands and their keys'), findsNothing);
  });

  testWidgets('with nothing yet it says how there comes to be something', (
    tester,
  ) async {
    await start(tester, days: 0);
    expect(find.text('No line in it yet'), findsOneWidget);
  });

  testWidgets('after midnight it is the new day, if it was today', (
    tester,
  ) async {
    var now = _now;
    await start(tester, clock: () => now);
    expect(life.span.name, 'Monday 28 December 2026');
    now = DateTime(2026, 12, 29, 8);
    await tester.runAsync(() async {
      life.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    expect(life.span.name, 'Tuesday 29 December 2026');
  });

  testWidgets('an idle app draws nothing', (tester) async {
    await start(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  group('On a phone', () {
    const size = Size(360, 780);

    testWidgets('the layer comes up from the bar, and goes with back', (
      tester,
    ) async {
      await start(tester, touched: true, size: size);
      await picture(tester, 'phone');
      await tester.tap(find.text('Monday 28 December 2026').first);
      await tester.pumpAndSettle();
      final days = tester.getRect(find.text('Days'));
      final longer = tester.getRect(find.text('Longer'));
      expect(days.top, greaterThan(longer.top), reason: 'nearest the thumb');
      await picture(tester, 'phone-layer');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Days').hitTestable(), findsNothing);
    });

    testWidgets('the layer follows the finger', (tester) async {
      await start(tester, touched: true, size: size);
      final bar = tester.getCenter(find.text('Monday 28 December 2026').first);
      final finger = await tester.startGesture(bar);
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(0, -30));
        await tester.pump();
      }
      // Its upper edge has come as far as the finger, less what it takes for it
      // to be a drag.
      final edge = tester.getRect(find.byType(LayerView)).top;
      expect(size.height - edge, inInclusiveRange(300, 348));
      await finger.up();
      await tester.pumpAndSettle();
      expect(find.text('Longer').hitTestable(), findsOneWidget);
    });

    testWidgets('a day is picked by its picture', (tester) async {
      await start(tester, touched: true, size: size);
      await tester.tap(find.text('Monday 28 December 2026').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sun 27 Dec'));
      await tester.pumpAndSettle();
      expect(life.span.name, 'Sunday 27 December 2026');
      await tester.tap(find.bySemanticsLabel('Time · t'));
      await tester.pumpAndSettle();
      await picture(tester, 'phone-time');
      expect(find.byType(TimeStrip), findsOneWidget);
    });

    testWidgets('nothing to touch is too small', (tester) async {
      await start(tester, touched: true, size: size);
      await tester.tap(find.text('Monday 28 December 2026').first);
      await tester.pumpAndSettle();
      for (final found in find.byType(Pressable).evaluate()) {
        final box = found.renderObject! as RenderBox;
        expect(box.size.height, greaterThanOrEqualTo(46));
      }
    });

    testWidgets('text twice as large has room, also on its side', (
      tester,
    ) async {
      await start(tester, touched: true, size: size, text: 2);
      await tester.tap(find.text('Monday 28 December 2026').first);
      await tester.pumpAndSettle();
      await picture(tester, 'phone-large');
      tester.view.physicalSize = const Size(780, 360) * 2;
      await tester.pumpAndSettle();
      await picture(tester, 'phone-side');
    });
  });
}
