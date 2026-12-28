/// The names on the map: which there is room for, and where they go. They are
/// drawn over the ground at the size of the screen, sharp at any zoom, and stay
/// upright and still while the map moves under them.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'camera.dart';
import 'palette.dart';
import 'tile.dart';

/// The words of a name, and the picture of them, with the soft dark edge they are
/// read by. That edge takes the engine far longer than all else on the map, so it is
/// drawn once and not in every frame.
class _Words {
  _Words(this.kind, this.painter);

  final Naming kind;
  final TextPainter painter;
  ui.Image? image;

  /// How far the picture reaches past the words, for their edge and their sign.
  static const double edge = 9;
  static const double over = 16;

  double get width => painter.width;
  double get height => painter.height;

  void draw(double sharp) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(sharp)
      ..translate(edge, over);
    painter.paint(canvas, Offset.zero);
    _sign(canvas, Offset(width / 2, -4));
    final picture = recorder.endRecording();
    image = picture.toImageSync(
      ((width + 2 * edge) * sharp).ceil(),
      ((height + over + edge) * sharp).ceil(),
    );
    picture.dispose();
  }

  /// A dot over a station, a peak over a peak.
  void _sign(Canvas canvas, Offset at) {
    if (kind == Naming.station) {
      canvas
        ..drawCircle(at, 4.6, Paint()..color = MapTones.halo)
        ..drawCircle(at, 3.4, Paint()..color = MapTones.placeName)
        ..drawCircle(at, 1.5, Paint()..color = MapTones.halo);
    } else if (kind == Naming.peak) {
      final sign = Path()
        ..addPolygon(<Offset>[
          at + const Offset(-4, 2),
          at + const Offset(0, -5),
          at + const Offset(4, 2),
        ], true);
      canvas
        ..drawPath(
          sign,
          Paint()
            ..color = MapTones.halo
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeJoin = StrokeJoin.round,
        )
        ..drawPath(sign, Paint()..color = MapTones.placeName);
    }
  }

  void dispose() {
    painter.dispose();
    image?.dispose();
  }
}

/// A name in its place on the map.
class _Placed {
  const _Placed(this.name, this.words, this.x, this.y);
  final Name name;
  final _Words words;
  final double x;
  final double y;
}

class Names {
  List<_Placed> _placed = const <_Placed>[];
  final Map<(String, Naming, int), _Words> _words =
      <(String, Naming, int), _Words>{};
  double _sharp = 0;

  /// From which zoom each kind is shown, and until which.
  static (double, double) _range(Naming kind, int rank) => switch (kind) {
    Naming.country => (rank <= 2 ? 1.5 : 3, 7),
    Naming.state => (5.5, 8.5),
    Naming.city => (rank <= 4 ? 3.5 : math.min(9, 3.5 + rank * 0.45), 14.5),
    Naming.town => (8.5, 15),
    Naming.village => (10.8, 16),
    Naming.suburb => (11.3, 15.5),
    Naming.quarter => (13.8, 17.5),
    Naming.station => (13.3, 20),
    Naming.water => (rank <= 1 ? 3 : 11.5, 20),
    Naming.peak => (rank <= 1 ? 10.5 : 12.5, 20),
    Naming.green => (rank <= 6 ? 14 : 15.5, 20),
    Naming.road => (14.2, 20),
  };

  static TextStyle _style(Naming kind, int rank) {
    final (size, colour, weight) = switch (kind) {
      Naming.country => (15.0, MapTones.placeName, FontWeight.w600),
      Naming.city => (
        rank <= 6 ? 17.0 : 14.0,
        MapTones.placeName,
        FontWeight.w600,
      ),
      Naming.state => (12.0, MapTones.smallName, FontWeight.w400),
      Naming.town => (13.0, MapTones.placeName, FontWeight.w400),
      Naming.water => (12.0, MapTones.waterName, FontWeight.w400),
      Naming.road => (11.0, MapTones.smallName, FontWeight.w400),
      Naming.green => (11.0, MapTones.greenName, FontWeight.w400),
      Naming.peak => (11.0, MapTones.placeName, FontWeight.w400),
      Naming.station => (11.0, MapTones.placeName, FontWeight.w600),
      _ => (12.0, MapTones.smallName, FontWeight.w400),
    };
    final halo = kind == Naming.water ? MapTones.waterHalo : MapTones.halo;
    return TextStyle(
      fontFamily: Lettering.sans,
      fontSize: size,
      height: 1.15,
      color: colour,
      fontWeight: weight,
      shadows: <Shadow>[
        Shadow(color: halo, blurRadius: 2),
        Shadow(color: halo, blurRadius: 4),
      ],
    );
  }

  _Words _wordsOf(Name name) {
    final step = name.kind == Naming.city ? (name.rank <= 6 ? 0 : 1) : 0;
    final key = (name.text, name.kind, step);
    final had = _words.remove(key);
    final words =
        had ??
        _Words(
          name.kind,
          TextPainter(
            text: TextSpan(
              text: name.text,
              style: _style(name.kind, name.rank),
            ),
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            maxLines: name.kind == Naming.road ? 1 : 2,
          )..layout(maxWidth: name.kind == Naming.road ? 400 : 120),
        );
    _words[key] = words;
    return words;
  }

  /// Draws the pictures of at most [most] names that have none yet, [sharp] pixels
  /// to a logical one. Says whether it drew any.
  bool prepare(double sharp, int most) {
    if (sharp != _sharp) {
      _sharp = sharp;
      for (final words in _words.values) {
        words.image?.dispose();
        words.image = null;
      }
    }
    var drawn = 0;
    for (final placed in _placed) {
      if (placed.words.image != null) continue;
      placed.words.draw(sharp);
      if (++drawn == most) break;
    }
    return drawn > 0;
  }

  /// Finds a place for as many as there is room for, the most important first.
  /// [tiles] are those in view, each with where it is on the map: its left and
  /// top, and how much of the map it is across.
  void place(Camera camera, Iterable<(Tile, double, double, double)> tiles) {
    final zoom = camera.look.zoom;
    final scale = camera.look.scale;
    final view = (Offset.zero & camera.size).inflate(80);
    final wanted = <(Name, double, double, double)>[];
    for (final (tile, left, top, across) in tiles) {
      for (final name in tile.names) {
        final (from, until) = _range(name.kind, name.rank);
        if (zoom < from || zoom > until) continue;
        final (x, y) = (left + name.x * across, top + name.y * across);
        if (!view.contains(camera.onScreen(x, y))) continue;
        wanted.add((name, x, y, name.length * across * scale));
      }
    }
    // What is there already stays, if there is still room: a name that jumps about
    // can't be read.
    final there = <Name>{for (final placed in _placed) placed.name};
    int order(Name name) =>
        name.kind.index * 200 +
        name.rank.clamp(0, 99) +
        (there.contains(name) ? 0 : 100);
    wanted.sort((a, b) {
      final by = order(a.$1).compareTo(order(b.$1));
      return by != 0 ? by : b.$4.compareTo(a.$4);
    });
    final placed = <_Placed>[];
    final taken = <Rect>[];
    final where = <String, List<Offset>>{};
    for (final (name, x, y, length) in wanted) {
      final at = camera.onScreen(x, y);
      // The same road or station from the tile beside, or a little further on.
      final others = where[name.text] ??= <Offset>[];
      final apart = name.kind == Naming.road ? 260.0 : 120.0;
      if (others.any((other) => (other - at).distance < apart)) continue;
      final words = _wordsOf(name);
      if (name.kind == Naming.road && words.width > length * 0.95) continue;
      final cos = math.cos(name.angle).abs();
      final sin = math.sin(name.angle).abs();
      final room = Rect.fromCenter(
        center: at,
        width: words.width * cos + words.height * sin + 8,
        height: words.width * sin + words.height * cos + 6,
      );
      if (taken.any(room.overlaps)) continue;
      taken.add(room);
      others.add(at);
      placed.add(_Placed(name, words, x, y));
      if (placed.length >= 90) break;
    }
    _placed = placed;
    // The words used longest ago go, but for those shown.
    if (_words.length > 500) {
      final shown = <_Words>{for (final one in placed) one.words};
      _words.removeWhere((_, words) {
        if (_words.length <= 300 || shown.contains(words)) return false;
        words.dispose();
        return true;
      });
    }
  }

  void paint(Canvas canvas, Camera camera) {
    if (_sharp == 0) return;
    final paint = Paint()..filterQuality = FilterQuality.low;
    for (final placed in _placed) {
      final words = placed.words;
      final image = words.image;
      if (image == null) continue;
      final at = camera.onScreen(placed.x, placed.y);
      final from = Offset(
        -words.width / 2 - _Words.edge,
        -words.height / 2 - _Words.over,
      );
      final size = Size(image.width / _sharp, image.height / _sharp);
      final all =
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble());
      final angle = placed.name.angle;
      if (angle == 0) {
        // On whole pixels, or the letters would blur.
        double whole(double at) => (at * _sharp).roundToDouble() / _sharp;
        final to = Offset(whole(at.dx + from.dx), whole(at.dy + from.dy));
        canvas.drawImageRect(image, all, to & size, paint);
        continue;
      }
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(angle)
        ..drawImageRect(image, all, from & size, paint)
        ..restore();
    }
  }

  void dispose() {
    for (final words in _words.values) {
      words.dispose();
    }
    _words.clear();
  }
}
