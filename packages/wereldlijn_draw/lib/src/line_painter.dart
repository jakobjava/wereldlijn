/// Draws the wereldlijn: what is looked at of it, over the map (ADR 5). What was
/// measured is a line of light; what nobody measured is dashed, and grey.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';

import 'camera.dart';
import 'ground_painter.dart';
import 'palette.dart';

class LinePainter extends CustomPainter {
  LinePainter(this.camera, this.days, this.moment)
    : super(repaint: Listenable.merge(<Listenable>[camera, moment]));

  final Camera camera;

  /// What is looked at.
  final List<Day> days;

  /// The time gone back to, in milliseconds since 1970; null for none.
  final ValueNotifier<int?> moment;

  // The paths are made for one zoom, round a place near by, and moved and
  // enlarged with the map until it is well away from that.
  double _madeAt = -100;
  double _left = 0;
  double _top = 0;
  final List<(Track, Path)> _ways = <(Track, Path)>[];
  Path _leaps = Path();

  // All ways until the [_split]th in one, and all from it on in another.
  int _split = -1;
  Path _gone = Path();
  Path _coming = Path();

  /// How far the zoom may go before the paths are made anew.
  static const double _far = 0.7;

  void _make() {
    final look = camera.look;
    _madeAt = look.zoom;
    _left = look.x;
    _top = look.y;
    _ways.clear();
    _split = -1;
    _leaps = Path();
    for (final day in days) {
      for (final piece in day.pieces) {
        switch (piece) {
          case Way(:final track):
            final path = pathOf(track, _left, _top, look.scale);
            if (path != null) _ways.add((track, path));
          case Leap(:final first, :final last):
            _dash(
              Offset(first.x - _left, first.y - _top) * look.scale,
              Offset(last.x - _left, last.y - _top) * look.scale,
            );
          case Stay():
        }
      }
    }
  }

  /// Puts the ways gone before [time] and those after it in a path each, and gives
  /// the part gone of the one it is in.
  Path? _splitAt(int? time, double scale) {
    final split = time == null
        ? _ways.length
        : _ways.where((way) => way.$1.times.last <= time).length;
    if (split != _split) {
      _split = split;
      _gone = Path();
      _coming = Path();
      for (var i = 0; i < _ways.length; i++) {
        (i < split ? _gone : _coming).addPath(_ways[i].$2, Offset.zero);
      }
    }
    if (time == null || split >= _ways.length) return null;
    final track = _ways[split].$1;
    if (track.times.first >= time) return null;
    final last = track.before(time);
    final spot = Way(track).at(time);
    Offset at(double x, double y) => Offset(x - _left, y - _top) * scale;
    return Path()..addPolygon(<Offset>[
      for (var i = 0; i <= last; i++) at(track.xs[i], track.ys[i]),
      at(spot.x, spot.y),
    ], false);
  }

  void _dash(Offset from, Offset to) {
    final length = (to - from).distance;
    // A leap across the world is not drawn in a million dashes.
    final step = math.max(10.0, length / 600);
    if (length < 1) return;
    for (var at = 0.0; at < length; at += step) {
      final start = Offset.lerp(from, to, at / length)!;
      final end = Offset.lerp(from, to, math.min(1, (at + step / 2) / length))!;
      _leaps
        ..moveTo(start.dx, start.dy)
        ..lineTo(end.dx, end.dy);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final look = camera.look;
    final near = math.max(size.width, size.height) * 40;
    if ((look.zoom - _madeAt).abs() > _far ||
        Offset(look.x - _left, look.y - _top).distance * look.scale > near) {
      _make();
    }
    final grown = math.pow(2, look.zoom - _madeAt).toDouble();
    final at = camera.onScreen(_left, _top);
    final thick = (2.2 + (look.zoom - 11) * 0.28).clamp(2.0, 4.6);
    Paint pen(Color colour, double width) => Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = width / grown
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final part = _splitAt(
      moment.value,
      worldSize * math.pow(2, _madeAt).toDouble(),
    );
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(grown);
    // Many days are drawn into the map, by how often one was where.
    final many = isMany(days);
    if (many) {
      canvas.drawPath(_leaps, pen(Palette.quiet.withValues(alpha: 0.3), 1.2));
    } else {
      canvas
        ..drawPath(_leaps, pen(Palette.side, 4))
        ..drawPath(_leaps, pen(Palette.quiet, 1.6));
    }
    if (moment.value != null && !many) {
      canvas.drawPath(
        _coming,
        pen(Palette.here.withValues(alpha: 0.4), thick * 0.7),
      );
    }
    final lit = <Path>[if (!many || moment.value != null) _gone, ?part];
    // The light round it, the line, and the brightest in its middle.
    for (final (colour, width) in <(Color, double)>[
      (MapTones.halo.withValues(alpha: 0.4), thick * 3.2),
      (Palette.here.withValues(alpha: 0.10), thick * 5),
      (Palette.here.withValues(alpha: 0.18), thick * 2.8),
      (MapTones.halo.withValues(alpha: 0.75), thick + 2.4),
      (Palette.here, thick),
      (Palette.white.withValues(alpha: 0.8), thick * 0.36),
    ]) {
      for (final path in lit) {
        canvas.drawPath(path, pen(colour, width));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LinePainter old) =>
      old.days != days || old.camera != camera || old.moment != moment;
}

/// Draws the places on the line: where one stayed, and where one is, or was. They
/// lie over all else, also over the names.
class PlacesPainter extends CustomPainter {
  PlacesPainter(this.camera, this.days, this.moment, this.now)
    : super(repaint: Listenable.merge(<Listenable>[camera, moment, now]));

  final Camera camera;
  final List<Day> days;
  final ValueNotifier<int?> moment;

  /// Where one is, while that is being measured.
  final ValueNotifier<Spot?> now;

  @override
  void paint(Canvas canvas, Size size) {
    _paintStays(canvas, size);
    _paintMoment(canvas);
  }

  void _paintStays(Canvas canvas, Size size) {
    final view = (Offset.zero & size).inflate(20);
    final stays = <Stay>[for (final day in days) ...day.stays]
      ..sort((a, b) => b.lasted.compareTo(a.lasted));
    final drawn = <Offset>[];
    for (final stay in stays) {
      final at = camera.onScreen(stay.spot.x, stay.spot.y);
      if (!view.contains(at)) continue;
      if (drawn.any((other) => (other - at).distance < 14)) continue;
      drawn.add(at);
      if (drawn.length > 150) return;
      // Larger the longer it was: from 8 for some minutes to 16 for a night.
      final hours = stay.lasted / 3600000;
      final across = (8 + 3 * math.log(1 + hours) / math.ln2).clamp(8.0, 16.0);
      final mark = RRect.fromRectAndRadius(
        Rect.fromCircle(center: at, radius: across / 2),
        const Radius.circular(3),
      );
      canvas
        ..drawRRect(
          mark.inflate(2),
          Paint()..color = Palette.side.withValues(alpha: 0.8),
        )
        ..drawRRect(mark, Paint()..color = Palette.text)
        ..drawRRect(mark.deflate(2), Paint()..color = Palette.here);
    }
  }

  void _paintMoment(Canvas canvas) {
    final time = moment.value;
    final spot = time == null ? now.value : spotAt(days, time);
    if (spot == null) return;
    final at = camera.onScreen(spot.x, spot.y);
    canvas
      ..drawCircle(
        at,
        20,
        Paint()..color = Palette.here.withValues(alpha: 0.22),
      )
      ..drawCircle(at, 9, Paint()..color = Palette.side)
      ..drawCircle(at, 7.5, Paint()..color = Palette.white)
      ..drawCircle(at, 4.5, Paint()..color = Palette.here);
  }

  @override
  bool shouldRepaint(PlacesPainter old) =>
      old.days != days ||
      old.camera != camera ||
      old.moment != moment ||
      old.now != now;
}

/// Where one was at [time], as far as [days], in order, know it.
Spot? spotAt(List<Day> days, int time) {
  Piece? found;
  for (final day in days) {
    if (day.pieces.isEmpty) continue;
    if (found != null && day.from > time) break;
    found = day.pieceAt(time);
  }
  return found?.at(time);
}
