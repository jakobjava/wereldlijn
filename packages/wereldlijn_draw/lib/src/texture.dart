/// What the ground is made of, seen from above: blades of grass, furrows, trees. All
/// of it lies on the Earth and not on the screen: it grows as one comes closer, stays
/// where it is, and from afar runs into one.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'cell.dart';
import 'palette.dart';
import 'tile.dart';

class Textures {
  Textures(this.sharp);

  /// How many pixels there are to a logical one.
  final double sharp;

  /// How wide a texture is drawn, in logical pixels.
  static const double _across = 384;

  final Map<Object, ui.Image> _made = <Object, ui.Image>{};

  // ── Grain ─────────────────────────────────────────────────────────────────

  /// Lays the grain of [ground] on [path], which has its colour already.
  void grain(Canvas canvas, Path path, Ground ground, Cell cell, double size) {
    final zoom = zoomOf(cell.zoom, size);
    // Blades and furrows are small: from afar there are none.
    final (paint, from) = switch (ground) {
      Ground.green || Ground.pitch => (_blades, 14.0),
      Ground.yard || Ground.open || Ground.marsh => (_blades, 14.5),
      Ground.field => (_furrows, 12.5),
      Ground.rock => (_cracks, 9.0),
      Ground.built => (_roofs, 0.0),
      Ground.sand => (_grit, 13.0),
      _ => (null, 0.0),
    };
    if (paint == null) return;
    final strength = from == 0 ? 1.0 : ((zoom - from) / 1.5).clamp(0.0, 1.0);
    if (strength == 0) return;
    _octaves(cell, size, paint, 7, (shader, share) {
      canvas.drawPath(
        path,
        Paint()
          ..shader = shader
          ..color = Color.fromRGBO(0, 0, 0, share * strength),
      );
    });
  }

  /// How far [cell] is into a square of which there are 2^[level] each way.
  static Offset _into(Cell cell, int level) {
    if (level >= cell.zoom) return Offset.zero;
    final cells = 1 << (cell.zoom - level);
    return Offset((cell.x % cells) / cells, (cell.y % cells) / cells);
  }

  /// Gives what [paint] draws in three sizes, each twice the last and fixed to the
  /// Earth. As one comes closer each grows, the largest fades and a finer one comes,
  /// so that it never jumps. The smallest is 2^[least] pixels wide, where it begins.
  void _octaves(
    Cell cell,
    double size,
    void Function(Canvas, math.Random) paint,
    int least,
    void Function(ui.Shader, double share) draw,
  ) {
    final image = _image(paint, (_across * sharp).round(), (canvas) {
      canvas.scale(_across * sharp / 256);
      paint(canvas, math.Random(7));
    });
    final own = math.log(size) / math.ln2;
    for (var level = 0; level <= cell.zoom + 6; level++) {
      // How often it goes into the world is 2^level.
      final wide = own + cell.zoom - level;
      final at = (wide - least) / 3;
      if (at <= 0 || at >= 1) continue;
      final period = math.pow(2, wide).toDouble();
      final into = _into(cell, level);
      // Each size is moved along, so that they don't lie over one another.
      final aside = level * 0.381966 % 1;
      final share = math.pow(math.sin(math.pi * at), 2) * 0.9;
      draw(
        _shader(
          image,
          period / image.width,
          Offset((aside - into.dx) * period, (aside * 0.7 - into.dy) * period),
        ),
        share.toDouble(),
      );
    }
  }

  ui.Image _image(Object key, int pixels, void Function(Canvas) paint) =>
      _made[key] ??= () {
        final recorder = ui.PictureRecorder();
        paint(Canvas(recorder));
        final picture = recorder.endRecording();
        final image = picture.toImageSync(pixels, pixels);
        picture.dispose();
        return image;
      }();

  static ui.Shader _shader(ui.Image image, double scale, Offset from) =>
      ui.ImageShader(
        image,
        TileMode.repeated,
        TileMode.repeated,
        Float64List(16)
          ..[0] = scale
          ..[5] = scale
          ..[10] = 1
          ..[12] = from.dx
          ..[13] = from.dy
          ..[15] = 1,
        filterQuality: FilterQuality.low,
      );

  // Each of these draws a square of 256 that goes on at its sides.

  static const Color _black = Color(0xFF000000);
  static const Color _deep = Color(0xFF0E1C08);

  /// A town from so far that no house is seen: roofs, and the shade between them.
  static void _roofs(Canvas canvas, math.Random random) {
    const roofs = <Color>[
      MapTones.tiles,
      MapTones.tilesOld,
      MapTones.slate,
      MapTones.roof,
    ];
    for (var i = 0; i < 2200; i++) {
      final wide = 1.6 + 2.4 * random.nextDouble();
      final high = 1.2 + 1.2 * random.nextDouble();
      final colour = roofs[random.nextInt(roofs.length)];
      final angle = (random.nextInt(4) * 0.4) + 0.15;
      _round(_anywhere(random), 6, (at) {
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(angle)
          ..drawRect(
            Rect.fromLTWH(0.6, 0.6, wide, high),
            Paint()..color = _black.withValues(alpha: 0.2),
          )
          ..drawRect(
            Rect.fromLTWH(0, 0, wide, high),
            Paint()..color = colour.withValues(alpha: 0.5),
          )
          ..restore();
      });
    }
  }

  static void _blades(Canvas canvas, math.Random random) {
    _spots(canvas, random, 60, 8, 30, _deep, 0.2);
    _spots(canvas, random, 50, 6, 26, MapTones.blade, 0.16);
    _strokes(canvas, random, 2000, 2.4, -1.25, MapTones.blade, 0.5);
    _strokes(canvas, random, 1700, 2.2, -1.25, _deep, 0.42);
  }

  static void _cracks(Canvas canvas, math.Random random) {
    _spots(canvas, random, 60, 4, 18, _black, 0.16);
    _strokes(canvas, random, 420, 7, 0.8, _black, 0.2);
    _strokes(canvas, random, 320, 5, 0.8, const Color(0xFFFFFFFF), 0.13);
  }

  static void _grit(Canvas canvas, math.Random random) {
    _strokes(canvas, random, 1500, 0.9, 0, _black, 0.3);
    _strokes(canvas, random, 1500, 0.9, 0, const Color(0xFFFFFFFF), 0.26);
  }

  static void _furrows(Canvas canvas, math.Random random) {
    _spots(canvas, random, 26, 16, 50, _black, 0.13);
    const step = 256 / 64;
    for (var i = -16; i < 64; i++) {
      final dark = 0.13 + 0.07 * math.sin((i + 16) % 64 / 64 * 6 * math.pi);
      canvas.drawLine(
        Offset(0, i * step),
        Offset(256, i * step + 64),
        Paint()
          ..color = _black.withValues(alpha: dark)
          ..strokeWidth = step * 0.36,
      );
    }
  }

  /// Does [draw] at [at], and where that comes in again at the other sides.
  static void _round(Offset at, double reach, void Function(Offset) draw) {
    for (final dx in <double>[-256, 0, 256]) {
      if (at.dx + dx < -reach || at.dx + dx > 256 + reach) continue;
      for (final dy in <double>[-256, 0, 256]) {
        if (at.dy + dy < -reach || at.dy + dy > 256 + reach) continue;
        draw(at.translate(dx, dy));
      }
    }
  }

  static Offset _anywhere(math.Random random) =>
      Offset(random.nextDouble() * 256, random.nextDouble() * 256);

  static void _spots(
    Canvas canvas,
    math.Random random,
    int count,
    double least,
    double most,
    Color colour,
    double alpha,
  ) {
    for (var i = 0; i < count; i++) {
      final radius = least + (most - least) * random.nextDouble();
      final strength = alpha * (0.4 + 0.6 * random.nextDouble());
      _round(_anywhere(random), radius, (at) {
        canvas.drawCircle(
          at,
          radius,
          Paint()
            ..shader = ui.Gradient.radial(at, radius, <Color>[
              colour.withValues(alpha: strength),
              colour.withValues(alpha: 0),
            ]),
        );
      });
    }
  }

  static void _strokes(
    Canvas canvas,
    math.Random random,
    int count,
    double length,
    double slant,
    Color colour,
    double alpha,
  ) {
    for (var i = 0; i < count; i++) {
      final long = length * (0.4 + 0.6 * random.nextDouble());
      final angle = slant + (random.nextDouble() - 0.5) * 0.7;
      final way = Offset(math.cos(angle), math.sin(angle)) * long;
      final paint = Paint()
        ..color = colour.withValues(alpha: alpha * random.nextDouble())
        ..strokeWidth = 0.6
        ..strokeCap = StrokeCap.round;
      _round(_anywhere(random), length, (at) {
        canvas.drawLine(at, at + way, paint);
      });
    }
  }

  // ── Trees ─────────────────────────────────────────────────────────────────

  /// Trees stand in a grid of 2^22 each way round the Earth, shaken up: some six
  /// metres apart here. After [_again] of them the same come again.
  static const int _grid = 22;
  static const int _again = 128;

  /// From which zoom each is drawn by itself, and until which none is seen.
  static const double single = 15;
  static const double _none = 11.5;

  /// How much of a wood at [zoom] is trees, and not yet a canopy.
  static double treesAt(double zoom) =>
      ((zoom - _none) / (single - 0.5 - _none)).clamp(0.0, 1.0);

  /// Fills [path] with trees too small to be drawn one by one.
  void smallTrees(Canvas canvas, Path path, Cell cell, double size) {
    final share = treesAt(zoomOf(cell.zoom, size));
    if (share == 0) return;
    // All that come again are as wide as a cell of zoom 15.
    const all = _grid - 7;
    final across = size * math.pow(2, cell.zoom - all);
    final pixels = (across * sharp).round();
    final image = _image(('trees', pixels), pixels, (canvas) {
      canvas
        ..scale(pixels / across)
        ..drawColor(MapTones.undergrowth, BlendMode.src);
      final steps = _plant(
        canvas,
        across / _again,
        0,
        0,
        across,
        1,
        1,
        (x, y) => true,
      );
      for (final _ in steps) {}
    });
    canvas.drawPath(
      path,
      Paint()
        ..shader = _shader(
          image,
          across / pixels,
          -_into(cell, all) * across.toDouble(),
        )
        ..color = Color.fromRGBO(0, 0, 0, share),
    );
  }

  /// Draws the trees of [cell] that stand where [stands] says: [many] of all there
  /// is room for, and [large] as those of a wood.
  Iterable<void> trees(
    Canvas canvas,
    Cell cell,
    double size,
    bool Function(double x, double y) stands, {
    double many = 1,
    double large = 1,
  }) {
    final count = 1 << (_grid - cell.zoom);
    return _plant(
      canvas,
      size / count,
      cell.x * count,
      cell.y * count,
      size,
      many,
      large,
      stands,
    );
  }

  /// A number for each tree, that is as good as thrown.
  static int _number(int x, int y) {
    var n =
        ((x & _again - 1) * 0x1F1F1F1F ^ (y & _again - 1) * 0x5BD1E995) &
        0xFFFFFFFF;
    n ^= n >> 15;
    n = n * 0x2C1B3C6D & 0xFFFFFFFF;
    n ^= n >> 12;
    n = n * 0x297A2D39 & 0xFFFFFFFF;
    return n ^ n >> 15;
  }

  Iterable<void> _plant(
    Canvas canvas,
    double step,
    int left,
    int top,
    double size,
    double many,
    double large,
    bool Function(double x, double y) stands,
  ) sync* {
    final (sheet, box, radius) = _sheetOf(step * _most * large);
    // The smallest first: what is higher stands over what is lower.
    final where = <List<double>>[for (var i = 0; i < 4; i++) <double>[]];
    final which = <List<double>>[for (var i = 0; i < 4; i++) <double>[]];
    final count = (size / step).round();
    for (var y = -2; y < count + 2; y++) {
      if (y % 16 == 0) yield null;
      for (var x = -2; x < count + 2; x++) {
        final n = _number(left + x, top + y);
        if ((n >> 24) >= many * 256) continue;
        final atX = (x + 0.5 + ((n & 0xFF) / 255 - 0.5) * 1.1) * step;
        final atY = (y + 0.5 + ((n >> 8 & 0xFF) / 255 - 0.5) * 1.1) * step;
        if (!stands(atX, atY)) continue;
        final tall = (n >> 16 & 0x3F) / 63;
        final own = step * large * (_least + (_most - _least) * tall);
        final kind = _number(n, n >> 9) % _kinds;
        final row = (tall * 3.99).floor();
        where[row].addAll(<double>[
          own / radius,
          0,
          atX - own * _middle,
          atY - own * _middle,
        ]);
        final (sx, sy) = (kind % 4 * box, kind ~/ 4 * box);
        which[row].addAll(<double>[sx, sy, sx + box, sy + box]);
      }
    }
    for (var row = 0; row < 4; row++) {
      if (where[row].isEmpty) continue;
      canvas.drawRawAtlas(
        sheet,
        Float32List.fromList(where[row]),
        Float32List.fromList(which[row]),
        null,
        null,
        null,
        Paint()..filterQuality = FilterQuality.low,
      );
    }
  }

  /// The radius of a crown, in steps of the grid.
  static const double _least = 0.5;
  static const double _most = 0.98;

  /// The kinds of tree on a sheet, four to a row; in a box of three radii, with
  /// where the middle of the tree is.
  static const int _kinds = 16;
  static const double _room = 3;
  static const double _middle = 1.25;

  /// Every kind of tree, [radius] large: the picture, how wide a box in it is, and
  /// how large a tree, both in pixels.
  (ui.Image, double, double) _sheetOf(double radius) {
    final pixels = (radius * sharp).clamp(1.2, 110.0);
    final box = (pixels * _room).ceilToDouble();
    final sheet = _image(('sheet', box), (box * 4).round(), (canvas) {
      for (var kind = 0; kind < _kinds; kind++) {
        final at = Offset(
          kind % 4 * box + pixels * _middle,
          kind ~/ 4 * box + pixels * _middle,
        );
        // One in four is a fir.
        kind % 4 == 3
            ? _fir(canvas, at, pixels * 0.86, math.Random(kind))
            : _leafy(canvas, at, pixels, math.Random(kind));
      }
    });
    return (sheet, box, pixels);
  }

  static const Color _shade = Color(0x70050D06);

  /// A crown of leaves: bulges, and tufts that are light where they face the light.
  static void _leafy(
    Canvas canvas,
    Offset at,
    double radius,
    math.Random random,
  ) {
    final colour = Color.lerp(
      MapTones.crownDark,
      MapTones.crownLight,
      random.nextDouble(),
    )!;
    final outline = Path()
      ..addOval(Rect.fromCircle(center: at, radius: radius * 0.74));
    final bulges = 7 + random.nextInt(3);
    for (var i = 0; i < bulges; i++) {
      final out = Offset.fromDirection(
        (i + random.nextDouble() * 0.6) / bulges * 2 * math.pi,
        radius * (0.56 + 0.12 * random.nextDouble()),
      );
      outline.addOval(
        Rect.fromCircle(
          center: at + out,
          radius: radius * (0.27 + 0.09 * random.nextDouble()),
        ),
      );
    }
    canvas
      ..drawPath(
        outline.shift(Offset(radius * 0.32, radius * 0.38)),
        Paint()..color = _shade,
      )
      ..drawPath(outline, Paint()..color = Color.lerp(colour, _deep, 0.45)!)
      ..save()
      ..clipPath(outline);
    // From the shaded side to the lit one, so that each lies on the last.
    final count = (radius * 4).clamp(14, 150).round();
    final tufts = <Offset>[
      for (var i = 0; i < count; i++)
        Offset.fromDirection(
          i * 2.39996 + random.nextDouble() * 0.9,
          0.96 * math.sqrt((i + 0.5) / count),
        ),
    ]..sort((a, b) => (b.dx + b.dy).compareTo(a.dx + a.dy));
    for (final tuft in tufts) {
      final light = (0.5 - (tuft.dx + tuft.dy) * 0.42).clamp(0.0, 1.0);
      final own = (light + (random.nextDouble() - 0.5) * 0.55).clamp(0.0, 1.0);
      final tone = own < 0.5
          ? Color.lerp(Color.lerp(colour, _deep, 0.5), colour, own * 2)!
          : Color.lerp(colour, MapTones.blade, (own - 0.5) * 0.8)!;
      final wide =
          radius *
          (0.05 + 0.09 * random.nextDouble()) *
          math.sqrt(150 / count).clamp(1, 1.8);
      canvas
        ..drawCircle(
          at + tuft * radius + Offset(wide * 0.3, wide * 0.35),
          wide,
          Paint()..color = _deep.withValues(alpha: 0.2),
        )
        ..drawCircle(at + tuft * radius, wide, Paint()..color = tone);
    }
    canvas.restore();
  }

  /// A fir: rings of branches, each smaller and lighter than the one below.
  static void _fir(
    Canvas canvas,
    Offset at,
    double radius,
    math.Random random,
  ) {
    Path star(double wide, double turned) {
      const points = 11;
      return Path()..addPolygon(<Offset>[
        for (var i = 0; i < points * 2; i++)
          at +
              Offset.fromDirection(
                turned + i * math.pi / points,
                wide * (i.isEven ? 0.9 + 0.1 * random.nextDouble() : 0.62),
              ),
      ], true);
    }

    canvas.drawPath(
      star(radius, 0).shift(Offset(radius * 0.42, radius * 0.48)),
      Paint()..color = _shade,
    );
    // Branches from the stem out, those below first, and light where they face it.
    for (var ring = 0; ring < 5; ring++) {
      final wide = radius * (1 - ring * 0.19);
      final turned = random.nextDouble();
      canvas.drawPath(
        star(wide, turned),
        Paint()..color = Color.lerp(MapTones.fir, _deep, 0.45 - ring * 0.08)!,
      );
      final branches = 15 - ring * 2;
      for (var i = 0; i < branches; i++) {
        final angle = turned + i * 2 * math.pi / branches;
        final way = Offset.fromDirection(angle, wide * 0.93);
        final light = (0.5 - (math.cos(angle) + math.sin(angle)) * 0.36).clamp(
          0.0,
          1.0,
        );
        canvas.drawLine(
          at + way * 0.12,
          at + way,
          Paint()
            ..color = Color.lerp(MapTones.fir, MapTones.firLight, light)!
            ..strokeWidth = radius * 0.075
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  void dispose() {
    for (final image in _made.values) {
      image.dispose();
    }
    _made.clear();
  }
}
