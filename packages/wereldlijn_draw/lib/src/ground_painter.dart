/// Draws a square of the map, a *cell*: the ground, and over it every way ever
/// gone, faint, so that where one often goes shines.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';

import 'camera.dart' show worldSize;
import 'cell.dart';
import 'palette.dart';
import 'texture.dart';
import 'tile.dart';
import 'town.dart';

/// How wide a kind of road is at [zoom], in logical pixels; nothing where it
/// isn't shown yet.
double widthOf(Ground ground, double zoom) {
  // From where it is shown, how wide it is there, and at zoom 18.
  final (from, least, most) = switch (ground) {
    Ground.stream => (12.0, 0.5, 4.0),
    Ground.river => (8.0, 0.7, 9.0),
    Ground.tunnel => (13.0, 0.6, 5.0),
    Ground.path => (14.0, 0.5, 1.8),
    Ground.service => (14.5, 0.5, 3.2),
    Ground.street => (12.5, 0.5, 7.0),
    Ground.rail => (10.0, 0.4, 2.4),
    Ground.road => (10.5, 0.6, 8.0),
    Ground.mainRoad => (8.0, 0.6, 9.0),
    Ground.motorway => (5.0, 0.8, 9.0),
    Ground.region => (6.5, 0.5, 1.4),
    Ground.border => (0.0, 1.0, 2.2),
    _ => (0.0, 0.0, 0.0),
  };
  if (zoom < from) return 0;
  final share = ((zoom - from) / (18 - from)).clamp(0.0, 1.0);
  return least + (most - least) * math.pow(share, 2).toDouble();
}

/// The roads that have a kerb.
const Set<Ground> _kerbed = <Ground>{
  Ground.service,
  Ground.street,
  Ground.road,
  Ground.mainRoad,
  Ground.motorway,
};

Color _colour(Ground ground) => switch (ground) {
  Ground.open => MapTones.open,
  Ground.built => MapTones.built,
  Ground.field => MapTones.field,
  Ground.green => MapTones.green,
  Ground.yard => MapTones.yard,
  Ground.sand => MapTones.sand,
  Ground.rock => MapTones.rock,
  Ground.ice => MapTones.ice,
  Ground.marsh => MapTones.marsh,
  Ground.wood => MapTones.wood,
  Ground.pitch => MapTones.pitch,
  Ground.water => MapTones.water,
  Ground.pool => MapTones.pool,
  Ground.stream || Ground.river => MapTones.stream,
  Ground.building => MapTones.roof,
  Ground.tunnel => MapTones.tunnel,
  Ground.path => MapTones.path,
  Ground.service => MapTones.service,
  Ground.street => MapTones.street,
  Ground.rail => MapTones.rail,
  Ground.road => MapTones.road,
  Ground.mainRoad => MapTones.mainRoad,
  Ground.motorway => MapTones.motorway,
  Ground.region => MapTones.region,
  Ground.border => MapTones.border,
};

/// The shade of the hills on a cell: a picture, and which part of it.
typedef Shade = (ui.Image, Rect);

/// Draws [cell], [size] logical pixels across, of the [tile] it is in or is: as a
/// model of the land, with the light from the upper left. Without [textures] each
/// ground is of one colour, and without [shade] all is flat.
void paintGround(
  Canvas canvas,
  Cell cell,
  double size,
  Tile? tile, {
  Textures? textures,
  Shade? shade,
}) {
  final steps = groundSteps(
    canvas,
    cell,
    size,
    tile,
    textures: textures,
    shade: shade,
  );
  for (final _ in steps) {}
}

/// The same, in steps of less than a few milliseconds each, so that whoever moves
/// the map meanwhile isn't held up.
Iterable<void> groundSteps(
  Canvas canvas,
  Cell cell,
  double size,
  Tile? tile, {
  Textures? textures,
  Shade? shade,
}) => _GroundPainter(canvas, cell, size, tile, textures, shade).paint();

class _GroundPainter {
  _GroundPainter(
    this.canvas,
    this.cell,
    this.size,
    this.tile,
    this.textures,
    this.shade,
  ) : zoom = zoomOf(cell.zoom, size),
      _deeper = cell.zoom - tileOf(cell).$1 {
    across = size * (1 << _deeper);
    left = (cell.x - ((cell.x >> _deeper) << _deeper)) * size;
    top = (cell.y - ((cell.y >> _deeper) << _deeper)) * size;
  }

  final Canvas canvas;
  final Cell cell;
  final double size;
  final Tile? tile;
  final Textures? textures;
  final Shade? shade;
  final double zoom;
  final int _deeper;

  /// How wide the tile is, and where in it the cell begins.
  late final double across;
  late final double left;
  late final double top;

  Rect get _all => Offset.zero & Size.square(size);

  /// How far a tile goes on past its sides, in logical pixels. Nothing cast or
  /// blurred may reach further, or a seam shows.
  double get _spare => across / 64;

  Iterable<void> paint() sync* {
    final tile = this.tile;
    canvas.drawRect(_all, Paint()..color = MapTones.open);
    if (tile != null) {
      final isFar = cell.zoom < firstHouses;
      if (_pathOf(Ground.built) case final path?) {
        canvas.drawPath(
          path,
          Paint()..color = isFar ? MapTones.town : MapTones.built,
        );
        if (isFar) textures?.grain(canvas, path, Ground.built, cell, size);
      }
      _paintTown(tile.town);
      for (final ground in const <Ground>[
        Ground.field,
        Ground.green,
        Ground.yard,
        Ground.sand,
        Ground.rock,
        Ground.ice,
        Ground.marsh,
      ]) {
        final path = _pathOf(ground);
        if (path == null) continue;
        _area(ground, path);
        yield null;
      }
      _paintPitches();
      yield* _paintWood();
    }
    if (shade case (final image, final part)) {
      // As a shader it goes on past its edges, so that no seam shows there.
      final grown = size / part.width;
      final shader = ui.ImageShader(
        image,
        TileMode.clamp,
        TileMode.clamp,
        Float64List(16)
          ..[0] = grown
          ..[5] = grown
          ..[10] = 1
          ..[12] = -part.left * grown
          ..[13] = -part.top * grown
          ..[15] = 1,
        filterQuality: grown > 1.5 ? FilterQuality.high : FilterQuality.low,
      );
      canvas.drawRect(
        _all,
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.overlay,
      );
    }
    if (tile == null) return;
    yield null;
    _paintWater();
    yield null;
    _paintRoads();
    yield null;
    yield* _paintBuildings();
    for (final ground in const <Ground>[Ground.region, Ground.border]) {
      final path = _pathOf(ground);
      if (path == null) continue;
      final dashes = Path();
      for (final line in path.computeMetrics()) {
        for (var at = 0.0; at < line.length; at += 9) {
          dashes.addPath(line.extractPath(at, at + 5), Offset.zero);
        }
      }
      canvas.drawPath(dashes, _pen(_colour(ground), widthOf(ground, zoom)));
    }
  }

  /// The ground between the houses. It is a small picture, much enlarged, so that it
  /// has no edges.
  void _paintTown(ui.Image? town) {
    if (town == null) return;
    final grown = across / townGrid;
    canvas.drawRect(
      _all,
      Paint()
        ..shader = ui.ImageShader(
          town,
          TileMode.clamp,
          TileMode.clamp,
          Float64List(16)
            ..[0] = grown
            ..[5] = grown
            ..[10] = 1
            ..[12] = -left - grown
            ..[13] = -top - grown
            ..[15] = 1,
          filterQuality: FilterQuality.high,
        ),
    );
  }

  void _area(Ground ground, Path path) {
    canvas.drawPath(path, Paint()..color = _colour(ground));
    textures?.grain(canvas, path, ground, cell, size);
  }

  Path? _pathOf(Ground ground) {
    if (!ground.isArea && widthOf(ground, zoom) == 0) return null;
    return _path(tile!.shapes[ground], isArea: ground.isArea);
  }

  Path? _path(Shapes? shapes, {required bool isArea}) {
    if (shapes == null) return null;
    final path = Path();
    var empty = true;
    for (var i = 0; i + 1 < shapes.starts.length; i++) {
      if (!_near(shapes, i)) continue;
      _ring(path, shapes, i);
      if (isArea) path.close();
      empty = false;
    }
    return empty ? null : path;
  }

  /// Whether the [i]th of [shapes] is not whole here, or not in the tile beside, as
  /// it goes further over the side between them than tiles go on past it.
  static bool _isCut(Shapes shapes, int i) {
    const past = 63 / 4096;
    for (final (from, to) in <(double, double)>[
      (shapes.boxes[4 * i], shapes.boxes[4 * i + 2]),
      (shapes.boxes[4 * i + 1], shapes.boxes[4 * i + 3]),
    ]) {
      if (from < 0 && to > 0 && (from < -past || to > past)) return true;
      if (from < 1 && to > 1 && (from < 1 - past || to > 1 + past)) return true;
    }
    return false;
  }

  /// Whether the [i]th of [shapes] is on the cell, or so near that it shows there.
  bool _near(Shapes shapes, int i) {
    final room = math.min(40, _spare + 4);
    final box = i * 4;
    return shapes.boxes[box] * across - left <= size + room &&
        shapes.boxes[box + 1] * across - top <= size + room &&
        shapes.boxes[box + 2] * across - left >= -room &&
        shapes.boxes[box + 3] * across - top >= -room;
  }

  void _ring(Path path, Shapes shapes, int i) {
    for (var j = shapes.starts[i]; j < shapes.starts[i + 1]; j++) {
      final x = shapes.points[2 * j] * across - left;
      final y = shapes.points[2 * j + 1] * across - top;
      j == shapes.starts[i] ? path.moveTo(x, y) : path.lineTo(x, y);
    }
  }

  static Paint _pen(Color colour, double width) => Paint()
    ..color = colour
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static Paint _soft(Color colour, double blur) => Paint()
    ..color = colour
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);

  /// Lays [colour] on what is drawn already, where [path] is, and less and less
  /// within [soft] of its edge. The engine's own blur leaves dashes in shapes as large
  /// as a river, and so does taking away; so it is laid on many times, each a little
  /// beside the last.
  void _within(Path path, double soft, Color colour) {
    final times = soft < 9 ? 17 : 51;
    final faint = Paint()
      ..color = Color.fromARGB(255 ~/ times, 0, 0, 0)
      ..blendMode = BlendMode.plus;
    canvas.saveLayer(
      _all,
      Paint()
        ..blendMode = BlendMode.srcATop
        ..colorFilter = ColorFilter.mode(colour, BlendMode.srcIn),
    );
    for (var i = 0; i < times; i++) {
      // The seeds of a sunflower fill a circle evenly.
      canvas.drawPath(
        path.shift(
          Offset.fromDirection(i * 2.39996, soft * math.sqrt(i / times)),
        ),
        faint,
      );
    }
    canvas.restore();
  }

  void _paintPitches() {
    final path = _pathOf(Ground.pitch);
    if (path == null) return;
    _area(Ground.pitch, path);
    if (zoom >= 14.5) canvas.drawPath(path, _pen(MapTones.pitchLine, 0.8));
  }

  /// Trees stand higher than what is round them, and so cast a shadow.
  Iterable<void> _paintWood() sync* {
    final textures = this.textures;
    if (textures != null && zoom >= Textures.single) {
      // Gardens have some, and low ones. None stands where one plays.
      final played = _standsIn(tile!.shapes[Ground.pitch]);
      for (final (ground, many) in const <(Ground, double)>[
        (Ground.built, 0.045),
        (Ground.yard, 0.09),
      ]) {
        final there = _standsIn(tile!.shapes[ground]);
        if (there == null) continue;
        yield* textures.trees(
          canvas,
          cell,
          size,
          played == null ? there : (x, y) => there(x, y) && !played(x, y),
          many: many,
          large: 0.62,
        );
      }
    }
    final path = _pathOf(Ground.wood);
    if (path == null) return;
    if (zoom >= 11) {
      final far = math.min(_spare / 4, zoom < 14 ? 1.2 : 2.6);
      canvas.drawPath(
        path.shift(Offset(far, far)),
        Paint()..color = MapTones.shadow.withValues(alpha: 0.35),
      );
    }
    if (textures == null || zoom < Textures.single) {
      canvas.drawPath(path, Paint()..color = MapTones.wood);
      textures?.smallTrees(canvas, path, cell, size);
      return;
    }
    // Whole trees: the edge of a wood is their crowns, and no line.
    canvas.drawPath(path, Paint()..color = MapTones.undergrowth);
    yield* textures.trees(
      canvas,
      cell,
      size,
      _standsIn(tile!.shapes[Ground.wood])!,
    );
  }

  /// Says of a point on the cell, or a little beside it, whether it is in [shapes].
  /// It is asked for thousands of trees, so the edges are laid out by height.
  bool Function(double x, double y)? _standsIn(Shapes? shapes) {
    if (shapes == null) return null;
    const bands = 64;
    const beside = 80.0;
    final high = (size + 2 * beside) / bands;
    final edges = <List<double>>[for (var i = 0; i < bands; i++) <double>[]];
    for (var i = 0; i + 1 < shapes.starts.length; i++) {
      if (!_near(shapes, i)) continue;
      final (from, to) = (shapes.starts[i], shapes.starts[i + 1]);
      for (var j = from; j < to; j++) {
        final k = j + 1 < to ? j + 1 : from;
        final y1 = shapes.points[2 * j + 1] * across - top;
        final y2 = shapes.points[2 * k + 1] * across - top;
        if (y1 == y2) continue;
        final first = ((math.min(y1, y2) + beside) / high).floor();
        final last = ((math.max(y1, y2) + beside) / high).floor();
        if (last < 0 || first >= bands) continue;
        final x1 = shapes.points[2 * j] * across - left;
        final x2 = shapes.points[2 * k] * across - left;
        for (var b = math.max(0, first); b <= math.min(bands - 1, last); b++) {
          edges[b].addAll(<double>[x1, y1, x2, y2]);
        }
      }
    }
    return (x, y) {
      final band = ((y + beside) / high).floor();
      if (band < 0 || band >= bands) return false;
      final near = edges[band];
      var turns = 0;
      for (var i = 0; i < near.length; i += 4) {
        final (y1, y2) = (near[i + 1], near[i + 3]);
        if ((y1 > y) == (y2 > y)) continue;
        final at = near[i] + (near[i + 2] - near[i]) * (y - y1) / (y2 - y1);
        if (at > x) turns += y2 > y1 ? 1 : -1;
      }
      return turns != 0;
    };
  }

  /// Water is light where it is shallow, along its shores, and lies lower than the
  /// land: that casts a shadow on it.
  void _paintWater() {
    for (final ground in const <Ground>[Ground.stream, Ground.river]) {
      final path = _pathOf(ground);
      if (path == null) continue;
      final width = widthOf(ground, zoom);
      if (width > 1.2) {
        canvas.drawPath(path, _pen(MapTones.bank, width + 1.4));
      }
      canvas.drawPath(path, _pen(_colour(ground), width));
    }
    final path = _pathOf(Ground.water);
    if (path != null) {
      final shaded = zoom >= 13;
      canvas
        ..drawPath(path, _pen(MapTones.bank, zoom < 12 ? 0.8 : 1.8))
        ..saveLayer(_all, Paint())
        ..drawPath(
          path,
          Paint()..color = shaded ? MapTones.underBank : MapTones.shallow,
        );
      if (shaded) {
        final far = math.min(_spare / 6, 3.0);
        _within(path.shift(Offset(far, far)), far, MapTones.shallow);
      }
      _within(path, math.min(_spare * 0.9, 26), MapTones.water);
      canvas.restore();
    }
    if (zoom >= 15) {
      final pools = _pathOf(Ground.pool);
      if (pools != null) {
        canvas
          ..drawPath(pools, _pen(MapTones.pitchLine, 1))
          ..drawPath(pools, Paint()..color = MapTones.pool);
      }
    }
  }

  void _paintRoads() {
    if (_pathOf(Ground.tunnel) case final path?) {
      canvas.drawPath(
        path,
        _pen(MapTones.tunnel, widthOf(Ground.tunnel, zoom)),
      );
    }
    if (_pathOf(Ground.path) case final path?) {
      canvas.drawPath(path, _pen(MapTones.path, widthOf(Ground.path, zoom)));
    }
    if (zoom < 14) {
      _lines(<Map<Ground, Shapes>>[tile!.shapes, tile!.bridges]);
      return;
    }
    _lines(<Map<Ground, Shapes>>[tile!.shapes]);
    // Bridges, over what they cross: their shadow, and then as any road.
    for (final MapEntry(key: ground, value: shapes) in tile!.bridges.entries) {
      final width = widthOf(ground, zoom);
      final path = width == 0 ? null : _path(shapes, isArea: false);
      if (path == null) continue;
      final far = math.min(_spare / 5, 1 + width * 0.35);
      canvas.drawPath(
        path.shift(Offset(far, far)),
        _pen(MapTones.shadow, width + 2)
          ..strokeCap = StrokeCap.butt
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, far * 0.5),
      );
    }
    if (_path(tile!.bridges[Ground.path], isArea: false) case final path?) {
      canvas.drawPath(
        path,
        _pen(MapTones.service, widthOf(Ground.path, zoom) + 0.6),
      );
    }
    _lines(<Map<Ground, Shapes>>[tile!.bridges], kerb: StrokeCap.butt);
  }

  /// The roads and railways of [shapes], the largest last. All kerbs come first, so
  /// that roads that meet flow into each other.
  void _lines(
    List<Map<Ground, Shapes>> all, {
    StrokeCap kerb = StrokeCap.round,
  }) {
    final roads = <(Ground, double, Path)>[];
    for (final ground in Ground.values) {
      if (!_kerbed.contains(ground) && ground != Ground.rail) continue;
      final width = widthOf(ground, zoom);
      if (width == 0) continue;
      for (final shapes in all) {
        final path = _path(shapes[ground], isArea: false);
        if (path != null) roads.add((ground, width, path));
      }
    }
    for (final (ground, width, path) in roads) {
      if (ground != Ground.rail && width > 1.4) {
        canvas.drawPath(
          path,
          _pen(MapTones.kerb, width + 1.8)..strokeCap = kerb,
        );
      }
    }
    for (final (ground, width, path) in roads) {
      canvas.drawPath(path, _pen(_colour(ground), width));
      if (ground == Ground.rail && zoom >= 14.5) {
        canvas.drawPath(path, _pen(MapTones.railMiddle, width * 0.4));
      }
    }
  }

  /// Buildings, as high as they are: a shadow away from the light, the walls that
  /// face one, and a roof.
  Iterable<void> _paintBuildings() sync* {
    final shapes = tile!.shapes[Ground.building];
    if (shapes == null) return;
    // Of the tile, not the cell, so that a house is as large on each it is on.
    final row = cell.y >> _deeper;
    final n = math.pi * (1 - 2 * (row + 0.5) / (1 << (cell.zoom - _deeper)));
    final cosine = 2 / (math.exp(n) + math.exp(-n));
    final metre = worldSize * math.pow(2, zoom) / (40075016.7 * cosine);
    final most = math.min(_spare * 0.7, 46.0);
    final houses = <_House>[];
    for (var i = 0; i + 1 < shapes.starts.length; i++) {
      final points = <Offset>[
        for (var j = shapes.starts[i]; j < shapes.starts[i + 1]; j++)
          Offset(
            shapes.points[2 * j] * across - left,
            shapes.points[2 * j + 1] * across - top,
          ),
      ];
      final turned = _areaOf(points);
      // A ring the other way round is a yard in the house before it.
      if (turned < 0) {
        if (houses.isNotEmpty) houses.last.rings.add(points);
        continue;
      }
      houses.add(
        _House(
          points,
          shapes.heights?[i] ?? 6,
          turned,
          near: _near(shapes, i),
          cut: _isCut(shapes, i),
        ),
      );
    }
    yield null;
    houses
      ..removeWhere((house) => !house.near)
      ..sort((a, b) => a.foot.compareTo(b.foot));

    final shadows = Path();
    for (final house in houses) {
      final long = math.min(most, house.height * metre * 0.62);
      final to = Offset(long, long) * 0.7071;
      for (final ring in house.rings) {
        _sweep(shadows, ring, to);
        shadows.addPolygon(<Offset>[for (final at in ring) at + to], true);
      }
    }
    canvas.drawPath(
      shadows,
      zoom >= 15
          ? _soft(MapTones.shadow, zoom >= 16.5 ? 1.2 : 0.7)
          : (Paint()..color = MapTones.shadow),
    );
    final walls = Paint()..color = MapTones.wall;
    final eaves = _pen(MapTones.eaves, zoom >= 16.5 ? 0.9 : 0.5);
    yield null;
    var done = 0;
    for (final house in houses) {
      if (++done % 60 == 0) yield null;
      final up = Offset(0, -math.min(most, house.height * metre * 0.34));
      final wall = Path();
      final roof = Path();
      for (final ring in house.rings) {
        _sweep(wall, ring, up);
        roof.addPolygon(<Offset>[for (final at in ring) at + up], true);
      }
      final colour = _roofOf(house, metre);
      if (zoom >= 14) canvas.drawPath(wall, walls);
      canvas.drawPath(roof, Paint()..color = colour);
      _paintGable(house, up, colour, metre);
      if (zoom >= 15) canvas.drawPath(roof, eaves);
    }
  }

  /// Tiles on what is small and low, each a little different; and on what is large or
  /// high gravel and tin.
  Color _roofOf(_House house, double metre) {
    if (house.cut) {
      return Color.lerp(
        MapTones.tilesOld,
        MapTones.roof,
        (house.height * 0.37) % 1,
      )!;
    }
    final wide = house.area / (metre * metre);
    // Its own number: the same on every cell and at every zoom.
    // Twice its area, in the tile's own points, is always a whole number.
    final points = (2 * house.area / (across * across) * 4096 * 4096).round();
    final own = (points * 0.6180339887 + house.height * 0.37) % 1;
    // From afar whole blocks are one, of roofs of every kind.
    if (cell.zoom <= deepestTile) {
      return Color.lerp(MapTones.tilesOld, MapTones.roof, own)!;
    }
    if (wide > 1500 || house.height > 24) {
      final high = ((house.height - 6) / 50).clamp(0.0, 1.0);
      return Color.lerp(
        MapTones.roof,
        MapTones.roofHigh,
        0.7 * high + 0.3 * own,
      )!;
    }
    return own < 0.62
        ? Color.lerp(MapTones.tiles, MapTones.tilesOld, own / 0.62)!
        : Color.lerp(MapTones.slate, MapTones.roof, (own - 0.62) / 0.38)!;
  }

  /// A small house with four corners has a roof with two sides, one in the light.
  void _paintGable(_House house, Offset up, Color colour, double metre) {
    if (house.cut || house.rings.length != 1 || house.height > 16) return;
    final ring = house.rings.single;
    final wide = house.area / (metre * metre);
    if (ring.length != 5 || wide > 700 || house.area < 30) return;
    var [a, b, c, d, _] = ring;
    if ((b - a).distance > (c - b).distance) (a, b, c, d) = (b, c, d, a);
    // a–b and c–d are the short sides now, the ridge goes between their middles.
    final (from, to) = ((a + b) / 2 + up, (c + d) / 2 + up);
    for (final (one, other) in <(Offset, Offset)>[(b, c), (a, d)]) {
      final out = (one + other) / 2 + up - (from + to) / 2;
      if (out.distance == 0) continue;
      final light = -(out.dx + out.dy) / out.distance / math.sqrt2;
      canvas.drawPath(
        Path()..addPolygon(<Offset>[from, one + up, other + up, to], true),
        Paint()
          ..color = light > 0
              ? Color.lerp(colour, MapTones.sunlit, light * 0.34)!
              : Color.lerp(colour, MapTones.wall, -light * 0.6)!,
      );
    }
  }

  /// Adds to [path] what the edges of [ring] pass over as it is moved by [by].
  static void _sweep(Path path, List<Offset> ring, Offset by) {
    for (var i = 0; i + 1 < ring.length; i++) {
      final (a, b) = (ring[i], ring[i + 1]);
      // All the same way round, or they would undo each other.
      final turned = (b - a).dx * by.dy - (b - a).dy * by.dx;
      path.addPolygon(
        turned > 0
            ? <Offset>[a, b, b + by, a + by]
            : <Offset>[b, a, a + by, b + by],
        true,
      );
    }
  }

  static double _areaOf(List<Offset> ring) {
    var sum = 0.0;
    for (var i = 0; i + 1 < ring.length; i++) {
      sum += ring[i].dx * ring[i + 1].dy - ring[i + 1].dx * ring[i].dy;
    }
    return sum / 2;
  }
}

class _House {
  _House(
    List<Offset> ring,
    this.height,
    this.area, {
    required this.near,
    required this.cut,
  }) : rings = <List<Offset>>[ring],
       foot = ring.fold(double.negativeInfinity, (y, at) => math.max(y, at.dy));

  /// The first is its outside, the others are yards.
  final List<List<Offset>> rings;
  final double height;
  final double area;
  final bool near;

  /// Whether part of it is missing, or is in the tile beside. Then only its height is
  /// the same in both.
  final bool cut;

  /// How far down it reaches: what is lower stands before it.
  final double foot;
}

/// Draws all [tracks] that touch [cell] on it: faint where one went once, and
/// nearer to the whole colour the more often, but never past it, so that what is
/// looked at stays the brightest.
void paintPast(Canvas canvas, Cell cell, double size, Iterable<Track> tracks) {
  final frame = frameOf(cell);
  final across = size * (1 << cell.zoom).toDouble();
  final zoom = zoomOf(cell.zoom, size);
  final width = zoom < 10 ? 1.3 : math.min(4.0, 1.3 + (zoom - 10) * 0.32);
  Paint pen(double alpha, double width) => Paint()
    ..color = Palette.here.withValues(alpha: alpha)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final wide = pen(0.035, width * 3.4);
  final thin = pen(0.32, width);
  canvas.saveLayer(
    Offset.zero & Size.square(size),
    Paint()..color = const Color(0x8C000000),
  );
  for (final track in tracks) {
    final path = pathOf(track, frame.left, frame.top, across);
    if (path == null) continue;
    canvas
      ..drawPath(path, wide)
      ..drawPath(path, thin);
  }
  canvas.restore();
}

/// Whether [days] are too many to be seen as a line each. Then what shows is how
/// often one was where, as light that adds up.
bool isMany(List<Day> days) => days.length > 7;

/// Draws all [tracks] that touch [cell] as light that adds up: clear where one
/// went once, and nearly white where one goes every day.
void paintMany(Canvas canvas, Cell cell, double size, Iterable<Track> tracks) {
  final frame = frameOf(cell);
  final across = size * (1 << cell.zoom).toDouble();
  final zoom = zoomOf(cell.zoom, size);
  final width = (1.6 + (zoom - 11) * 0.3).clamp(1.5, 4.4);
  Paint pen(Color colour, double alpha, double width) => Paint()
    ..color = colour.withValues(alpha: alpha)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final paths = <Path>[
    for (final track in tracks) ?pathOf(track, frame.left, frame.top, across),
  ];
  for (final pen in <Paint>[
    pen(Palette.here, 0.025, width * 5),
    pen(Palette.here, 0.06, width * 2.6),
    pen(Palette.here, 0.5, width),
    pen(Palette.white, 0.055, width * 0.6),
  ]) {
    for (final path in paths) {
      canvas.drawPath(path, pen);
    }
  }
}

/// [track] as a path, with [left] and [top] of the map at the origin and the map
/// [across] wide. What is nearer than half a pixel to the last is left out.
Path? pathOf(Track track, double left, double top, double across) {
  final Float64List xs = track.xs;
  final Float64List ys = track.ys;
  if (xs.length < 2) return null;
  final path = Path();
  var px = (xs[0] - left) * across;
  var py = (ys[0] - top) * across;
  path.moveTo(px, py);
  for (var i = 1; i < xs.length; i++) {
    final x = (xs[i] - left) * across;
    final y = (ys[i] - top) * across;
    if (i < xs.length - 1 && (x - px).abs() < 0.5 && (y - py).abs() < 0.5) {
      continue;
    }
    path.lineTo(x, y);
    (px, py) = (x, y);
  }
  return path;
}
