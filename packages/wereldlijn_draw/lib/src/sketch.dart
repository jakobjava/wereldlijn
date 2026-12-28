/// A day drawn small, by the shape of its way: what one remembers it by
/// (grondwet 6.10).
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';

import 'ground_painter.dart';
import 'palette.dart';

class Sketch extends CustomPainter {
  const Sketch(this.days);

  final List<Day> days;

  /// What is less than this across is not enlarged to fill the picture: a day at
  /// home is a small thing in it.
  static const double _least = 0.4 / 40075;

  @override
  void paint(Canvas canvas, Size size) {
    Frame? frame;
    for (final day in days) {
      final one = day.frame;
      if (one != null) frame = frame?.and(one) ?? one;
    }
    if (frame == null) return;
    final room = size.shortestSide * 0.13;
    final across = math.min(
      (size.width - 2 * room) / math.max(_least, frame.right - frame.left),
      (size.height - 2 * room) / math.max(_least, frame.bottom - frame.top),
    );
    final left = (frame.left + frame.right) / 2 - size.width / 2 / across;
    final top = (frame.top + frame.bottom) / 2 - size.height / 2 / across;
    final many = days.length > 1;
    Paint pen(double alpha, double width) => Paint()
      ..color = Palette.here.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final light = pen(many ? 0.08 : 0.2, 6);
    final line = pen(many ? 0.6 : 1, many ? 1.3 : 2);
    final marks = Paint()..color = Palette.text;
    for (final day in days) {
      for (final way in day.ways) {
        final path = pathOf(way.track, left, top, across);
        if (path == null) continue;
        canvas
          ..drawPath(path, light)
          ..drawPath(path, line);
      }
    }
    if (many) return;
    for (final stay in days.single.stays) {
      final at = Offset(
        (stay.spot.x - left) * across,
        (stay.spot.y - top) * across,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCircle(center: at, radius: 2.5),
          const Radius.circular(1.5),
        ),
        marks,
      );
    }
  }

  @override
  bool shouldRepaint(Sketch old) => old.days != days;
}
