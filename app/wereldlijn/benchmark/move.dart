/// How smoothly the map moves: drags it over a town, then zooms in and out, and says
/// how long the frames took. In `app/wereldlijn`, with the computer or a phone:
/// `flutter run --release -t benchmark/move.dart`.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';
import 'package:wereldlijn_store/wereldlijn_store.dart';

final Camera _camera = Camera(_at(52.5, 13.4, 15.3));

Look _at(double north, double east, double zoom) {
  final turn = north * math.pi / 180;
  final up = math.log(math.tan(turn) + 1 / math.cos(turn));
  return Look((east + 180) / 360, (1 - up / math.pi) / 2, zoom);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final cache = Platform.environment['MAP_CACHE'] ?? Directory.systemTemp.path;
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MapView(
        camera: _camera,
        source: TileStore(Directory('$cache/map')),
        heights: TileStore.heights(Directory('$cache/heights')),
        past: const <Day>[],
        days: const <Day>[],
        moment: ValueNotifier<int?>(null),
        now: ValueNotifier<Spot?>(null),
      ),
    ),
  );
  unawaited(_run());
}

Future<void> _run() async {
  final frames = <ui.FrameTiming>[];
  SchedulerBinding.instance.addTimingsCallback(frames.addAll);
  Future<void> part(
    String name,
    int seconds,
    Look Function(double) look,
  ) async {
    _camera.look = look(0);
    await Future<void>.delayed(const Duration(seconds: 4));
    frames.clear();
    final done = Completer<void>();
    final watch = Stopwatch()..start();
    late final Ticker ticker;
    ticker = Ticker((_) {
      final share = watch.elapsedMilliseconds / 1000 / seconds;
      _camera.look = look(math.min(1, share));
      if (share < 1) return;
      ticker.stop();
      done.complete();
    });
    unawaited(ticker.start());
    await done.future;
    await Future<void>.delayed(const Duration(milliseconds: 200));
    _tell(name, frames, seconds);
    ticker.dispose();
  }

  final town = _at(52.5, 13.4, 15.3);
  final wood = _at(52.475, 13.24, 16.2);
  Look along(Look from, double share, double wide) => Look(
    from.x + share * wide / from.scale,
    from.y + share * wide * 0.4 / from.scale,
    from.zoom,
  );
  await part('dragged over a town', 5, (share) => along(town, share, 4000));
  await part('dragged over a wood', 4, (share) => along(wood, share, 3200));
  await part(
    'zoomed in and out',
    8,
    (share) => Look(town.x, town.y, 14.3 + 2.6 * math.sin(share * 2 * math.pi)),
  );
  // Left alone it must draw nothing, or it costs battery for as long as it is open.
  await Future<void>.delayed(const Duration(seconds: 2));
  frames.clear();
  await Future<void>.delayed(const Duration(seconds: 3));
  stdout.writeln('left alone for 3 seconds: ${frames.length} frames');
  exit(0);
}

void _tell(String name, List<ui.FrameTiming> frames, int seconds) {
  String of(Duration Function(ui.FrameTiming) time) {
    final all = <double>[
      for (final frame in frames) time(frame).inMicroseconds / 1000,
    ]..sort();
    String at(double share) =>
        all[((all.length - 1) * share).round()].toStringAsFixed(1);
    return 'half under ${at(0.5)}, 95 in 100 under ${at(0.95)}, at most ${at(1)} ms';
  }

  final late = frames
      .where(
        (frame) =>
            frame.buildDuration.inMicroseconds > 16000 ||
            frame.rasterDuration.inMicroseconds > 16000,
      )
      .length;
  // What one sees as a jerk: more than one frame of 60 a second left out.
  var jerks = 0;
  var longest = 0;
  for (var i = 1; i < frames.length; i++) {
    final gap =
        frames[i].timestampInMicroseconds(ui.FramePhase.rasterFinish) -
        frames[i - 1].timestampInMicroseconds(ui.FramePhase.rasterFinish);
    if (gap > 34000) jerks++;
    longest = math.max(longest, gap);
  }
  stdout
    ..writeln(
      '$name: ${frames.length} frames, $late late, $jerks jerks, '
      'the longest ${longest ~/ 1000} ms',
    )
    ..writeln('  made: ${of((frame) => frame.buildDuration)}')
    ..writeln('  drawn: ${of((frame) => frame.rasterDuration)}');
}
