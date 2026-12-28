/// The reading of tiles and the drawing, by what comes of it.
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';
import 'package:wereldlijn_draw/src/ground_painter.dart';
import 'package:wereldlijn_draw/src/relief.dart';
import 'package:wereldlijn_draw/src/texture.dart';
import 'package:wereldlijn_draw/src/tile.dart';
import 'package:wereldlijn_draw/src/town.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

// ── A tile made by hand ─────────────────────────────────────────────────────

List<int> _varint(int value) {
  final out = <int>[];
  var left = value;
  while (left >= 0x80) {
    out.add(left & 0x7F | 0x80);
    left >>= 7;
  }
  return out..add(left);
}

List<int> _field(int number, List<int> bytes) => <int>[
  ..._varint(number << 3 | 2),
  ..._varint(bytes.length),
  ...bytes,
];

int _zig(int value) => value << 1 ^ value >> 63;

/// A layer with one feature that has [tags] and is drawn along [points].
List<int> _layer(
  String name,
  Map<String, String> tags,
  int kind,
  List<(int, int)> points,
) {
  var (x, y) = (0, 0);
  final drawn = <int>[];
  for (final (i, (px, py)) in points.indexed) {
    if (i == 0) drawn.add(1 << 3 | 1);
    if (i == 1) drawn.addAll(_varint((points.length - 1) << 3 | 2));
    drawn
      ..addAll(_varint(_zig(px - x)))
      ..addAll(_varint(_zig(py - y)));
    (x, y) = (px, py);
  }
  if (kind == 3) drawn.add(1 << 3 | 7);
  return _field(3, <int>[
    ..._field(1, utf8.encode(name)),
    ..._field(2, <int>[
      ..._field(2, <int>[
        for (var i = 0; i < tags.length; i++) ...<int>[i, i],
      ]),
      3 << 3,
      kind,
      ..._field(4, drawn),
    ]),
    for (final key in tags.keys) ..._field(3, utf8.encode(key)),
    for (final value in tags.values)
      ..._field(4, _field(1, utf8.encode(value))),
    5 << 3,
    ..._varint(4096),
  ]);
}

final Uint8List _tile = Uint8List.fromList(<int>[
  ..._layer(
    'water',
    <String, String>{'class': 'lake'},
    3,
    <(int, int)>[(0, 0), (2048, 0), (2048, 4096), (0, 4096)],
  ),
  ..._layer(
    'transportation',
    <String, String>{'class': 'primary'},
    2,
    <(int, int)>[(3072, 0), (3072, 4096)],
  ),
  ..._layer(
    'transportation_name',
    <String, String>{'class': 'primary', 'name': 'Long Street'},
    2,
    <(int, int)>[(3072, 4096), (3072, 100), (3000, 100)],
  ),
  ..._layer(
    'poi',
    <String, String>{'class': 'bench', 'name': 'x'},
    1,
    <(int, int)>[(5, 5)],
  ),
]);

Future<Color Function(int, int)> _drawn(
  void Function(Canvas) draw, [
  int size = 100,
]) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final image = await recorder.endRecording().toImage(size, size);
  final bytes = (await image.toByteData())!;
  return (int x, int y) {
    final at = (y * size + x) * 4;
    return Color.fromARGB(
      bytes.getUint8(at + 3),
      bytes.getUint8(at),
      bytes.getUint8(at + 1),
      bytes.getUint8(at + 2),
    );
  };
}

Track _track(List<(double, double)> points) => Track(
  Float64List.fromList(<double>[for (final (x, _) in points) x]),
  Float64List.fromList(<double>[for (final (_, y) in points) y]),
  <int>[for (var i = 0; i < points.length; i++) i * 1000],
  Float32List(points.length),
);

class _NoMap implements TileSource {
  @override
  Future<Uint8List?> tile(int zoom, int x, int y) async => null;
}

class _Tunnel implements TileSource {
  final List<(int, int, int)> asked = <(int, int, int)>[];

  @override
  Future<Uint8List?> tile(int zoom, int x, int y) async {
    asked.add((zoom, x, y));
    return null;
  }
}

void main() {
  test('a tile is read, but for what the map doesn’t show', () {
    final tile = readTile(_tile);
    expect(tile.shapes.keys, <Ground>[Ground.water, Ground.mainRoad]);
    final road = tile.shapes[Ground.mainRoad]!;
    expect(road.points, <double>[0.75, 0, 0.75, 1]);
    final name = tile.names.single;
    expect((name.text, name.kind), ('Long Street', Naming.road));
    expect(name.x, 0.75);
    expect(name.length, closeTo(0.976, 0.001));
    expect(name.angle.abs(), closeTo(1.5708, 0.001));
  });

  test('a road stays one road, and only a motorway is one', () {
    Ground kind(Map<String, String> tags) => readTile(
      Uint8List.fromList(
        _layer('transportation', tags, 2, <(int, int)>[(0, 0), (9, 9)]),
      ),
    ).shapes.keys.single;
    Map<String, String> of(String kind) => <String, String>{'class': kind};
    expect(kind(of('motorway')), Ground.motorway);
    expect(kind(of('trunk')), Ground.mainRoad);
    expect(kind(of('primary')), Ground.mainRoad);
  });

  test('no road is ever so wide that it hides the map', () {
    for (final ground in Ground.values) {
      for (var zoom = 0.0; zoom <= 20; zoom += 0.5) {
        expect(widthOf(ground, zoom), lessThanOrEqualTo(9), reason: '$ground');
      }
    }
  });

  test('what is no tile is an empty one', () {
    expect(readTile(Uint8List(0)).shapes, isEmpty);
    expect(readTile(Uint8List.fromList(<int>[26, 200, 1, 2])).shapes, isEmpty);
    expect(readTile(Uint8List.fromList(<int>[255, 255])).shapes, isEmpty);
  });

  testWidgets('the ground has water, land and roads', (tester) async {
    await tester.runAsync(() async {
      final tile = readTile(_tile);
      // A cell is a quarter of its tile: here the lower left, and the lower right.
      final left = await _drawn(
        (canvas) => paintGround(canvas, (zoom: 15, x: 6, y: 7), 100, tile),
      );
      expect(left(40, 50), isSameColorAs(MapTones.water));
      final right = await _drawn(
        (canvas) => paintGround(canvas, (zoom: 15, x: 7, y: 7), 100, tile),
      );
      expect(right(20, 50), isSameColorAs(MapTones.open));
      expect(right(50, 50), isSameColorAs(MapTones.mainRoad));
      // Closer still, the road is at the edge of the third of four.
      final deeper = await _drawn(
        (canvas) => paintGround(canvas, (zoom: 16, x: 14, y: 15), 100, tile),
      );
      expect(deeper(99, 50), isSameColorAs(MapTones.mainRoad));
      expect(deeper(50, 50), isSameColorAs(MapTones.open));
    });
  });

  test(
    'a town is paved where houses stand close, and has gardens elsewhere',
    () {
      // Houses of 0.012 each way: close to one another on the left, far on the right.
      final points = <double>[];
      final starts = <int>[0];
      final boxes = <double>[];
      void house(double x, double y) {
        const wide = 0.012;
        points.addAll(<double>[
          x,
          y,
          x + wide,
          y,
          x + wide,
          y + wide,
          x,
          y + wide,
        ]);
        starts.add(points.length ~/ 2);
        boxes.addAll(<double>[x, y, x + wide, y + wide]);
      }

      for (var y = 0.0; y < 0.98; y += 0.016) {
        for (var x = 0.0; x < 0.3; x += 0.016) {
          house(x, y);
        }
      }
      for (var y = 0.0; y < 0.98; y += 0.04) {
        for (var x = 0.4; x < 0.6; x += 0.04) {
          house(x, y);
        }
      }
      final town = townOf(<Ground, Shapes>{
        Ground.building: Shapes(
          Float32List.fromList(points),
          Int32List.fromList(starts),
          Float32List.fromList(boxes),
        ),
      })!;
      Color at(double x) {
        final i = 4 * ((townSide ~/ 2) * townSide + (x * townGrid + 1).floor());
        return Color.fromARGB(town[i + 3], town[i], town[i + 1], town[i + 2]);
      }

      expect(at(0.15), isSameColorAs(MapTones.paved));
      expect(at(0.5), isSameColorAs(MapTones.built));
      expect(at(0.85).a, 0, reason: 'nobody lives there');
      expect(townOf(const <Ground, Shapes>{}), isNull);
    },
  );

  test('a slope to the light is light, one away from it dark', () {
    const size = 32;
    // How high the land is at a point, from left to right and from the top down.
    Uint8List shade(double Function(int x, int y) height) {
      final raw = Uint8List(size * size * 4);
      for (var i = 0; i < size * size; i++) {
        final high = ((height(i % size, i ~/ size) + 32768) * 256).round();
        raw[4 * i] = high >> 16;
        raw[4 * i + 1] = high >> 8 & 0xFF;
        raw[4 * i + 2] = high & 0xFF;
      }
      return shadeOf(raw, size, 14, 5687);
    }

    final flat = shade((x, y) => 520);
    final rising = shade((x, y) => 520 + 10.0 * (x + y));
    final falling = shade((x, y) => 520 - 10.0 * (x + y));
    // Half grey changes nothing.
    expect(flat[0], closeTo(128, 1));
    // An edge is as light as the middle, or a line would show between tiles.
    for (final at in <int>[0, size - 1, size * size ~/ 2, size * size - 1]) {
      expect(rising[4 * at], rising[4 * (size * 16 + 16)]);
      expect(rising[4 * at], greaterThan(150));
      expect(falling[4 * at], lessThan(100));
    }
  });

  testWidgets('a tree stays where it is, and grows as one comes closer', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final tile = readTile(
        Uint8List.fromList(
          _layer(
            'landcover',
            <String, String>{'class': 'wood'},
            3,
            <(int, int)>[(-64, -64), (4160, -64), (4160, 4160), (-64, 4160)],
          ),
        ),
      );
      final textures = Textures(1);
      const size = 512;
      Future<Color Function(int, int)> wood(int zoom, int x, int y) => _drawn(
        (canvas) => paintGround(
          canvas,
          (zoom: zoom, x: x, y: y),
          size.toDouble(),
          tile,
          textures: textures,
        ),
        size,
      );
      // How light a square of the picture is.
      double light(Color Function(int, int) at, int x, int y, int wide) {
        var sum = 0.0;
        for (var i = 0; i < wide; i++) {
          for (var j = 0; j < wide; j++) {
            sum += at(x + i, y + j).g;
          }
        }
        return sum / wide / wide;
      }

      for (final zoom in <int>[15, 16, 17]) {
        final far = await wood(zoom, 8, 8);
        // The first quarter of it, a zoom closer.
        final near = await wood(zoom + 1, 16, 16);
        var (same, other) = (0.0, 0.0);
        for (var x = 0; x < 240; x += 6) {
          for (var y = 0; y < 240; y += 6) {
            final one = light(near, 2 * x, 2 * y, 12);
            same += (light(far, x, y, 6) - one).abs();
            other += (light(far, x + 256, y, 6) - one).abs();
          }
        }
        expect(same, lessThan(other * 0.6), reason: 'from $zoom');
      }
      textures.dispose();
    });
  });

  testWidgets('a house stands out from its ground, and casts a shadow', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final tile = readTile(
        Uint8List.fromList(
          _layer(
            'building',
            <String, String>{'x': 'y'},
            3,
            <(int, int)>[
              (1800, 1800),
              (2000, 1800),
              (2000, 2000),
              (1800, 2000),
            ],
          ),
        ),
      );
      const size = 512;
      final at = await _drawn(
        (canvas) => paintGround(
          canvas,
          (zoom: 16, x: 34869, y: 22749),
          size.toDouble(),
          tile,
        ),
        size,
      );
      // The cell is the second of four each way, and has two points to a pixel.
      final house = at(1900 ~/ 2 - size, 1900 ~/ 2 - size);
      final beside = at(490, 470);
      final away = at(1700 ~/ 2 - size, 1700 ~/ 2 - size);
      expect(away, isSameColorAs(MapTones.open));
      expect(house.r, greaterThan(away.r + 0.1));
      expect(beside.r, lessThan(away.r - 0.03));
    });
  });

  testWidgets('a way gone often is stronger, never past the colour', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final track = _track(<(double, double)>[(0.5, 0.1), (0.5, 0.9)]);
      Future<Color> after(int times) async => (await _drawn(
        (canvas) => paintPast(
          canvas,
          (zoom: 0, x: 0, y: 0),
          100,
          List<Track>.filled(times, track),
        ),
      ))(50, 50);
      final (once, often, always) = (
        await after(1),
        await after(5),
        await after(400),
      );
      expect(often.a, greaterThan(once.a * 2));
      expect(always.a, lessThan(0.6));
    });
  });

  testWidgets('a tile that couldn’t be had is asked for again', (tester) async {
    final source = _Tunnel();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        // What comes in softly does so by the real clock, not that of the test.
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MapView(
            camera: Camera(const Look(0.5, 0.5, 14)),
            source: source,
            past: const <Day>[],
            days: const <Day>[],
            moment: ValueNotifier<int?>(null),
            now: ValueNotifier<Spot?>(null),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    const middle = (14, 8192, 8192);
    int times() => source.asked.where((tile) => tile == middle).length;
    expect(times(), 1);
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(times(), 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('The camera', () {
    test('keeps the place under the pointer as it zooms', () {
      final camera = Camera()..laidOut(const Size(800, 600), EdgeInsets.zero);
      const point = Offset(700, 100);
      final before = camera.onMap(point);
      camera.look = camera.zoomed(2, point);
      final after = camera.onMap(point);
      expect(after.$1, closeTo(before.$1, 1e-12));
      expect(after.$2, closeTo(before.$2, 1e-12));
    });

    test('shows all of a frame, clear of what covers the map', () {
      const frame = Frame(0.53, 0.33, 0.5301, 0.3302);
      final camera = Camera()
        ..fit(frame)
        ..laidOut(const Size(400, 800), const EdgeInsets.only(bottom: 100));
      final from = camera.onScreen(frame.left, frame.top);
      final to = camera.onScreen(frame.right, frame.bottom);
      expect(from.dy, closeTo(44, 1));
      expect(to.dy, closeTo(656, 1));
      expect((from.dx + to.dx) / 2, closeTo(200, 0.01));
    });
  });

  testWidgets('a press on the line says when one was there', (tester) async {
    final camera = Camera(const Look(0.5, 0.5, 14));
    final day = Day(DateTime.utc(2026), <Piece>[
      Way(_track(<(double, double)>[(0.49999, 0.5), (0.50001, 0.5)])),
    ]);
    final times = <int?>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MapView(
          camera: camera,
          source: _NoMap(),
          past: <Day>[day],
          days: <Day>[day],
          moment: ValueNotifier<int?>(null),
          now: ValueNotifier<Spot?>(null),
          onTap: times.add,
        ),
      ),
    );
    await tester.tapAt(const Offset(400, 310));
    await tester.tapAt(const Offset(400, 500));
    expect(times, <Object?>[closeTo(500, 2), null]);
    final before = camera.look;
    await tester.drag(find.byType(MapView), const Offset(-100, 0));
    // All but the little a finger goes before it is a drag.
    expect(
      (camera.look.x - before.x) * before.scale,
      inInclusiveRange(100 - kDragSlopDefault, 100),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
