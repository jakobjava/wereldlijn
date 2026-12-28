/// The icons, drawn in lines on a square of 16 (grondwet 7).
library;

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

enum LineIcon {
  time,
  here,
  play,
  pause,
  on;

  Path get _path {
    final path = Path();
    void circle(double radius) => path.addOval(
      Rect.fromCircle(center: const Offset(8, 8), radius: radius),
    );
    void line(List<double> at) {
      path.moveTo(at[0], at[1]);
      for (var i = 2; i < at.length; i += 2) {
        path.lineTo(at[i], at[i + 1]);
      }
    }

    switch (this) {
      case time:
        circle(6);
        line(<double>[8, 4.5, 8, 8, 10.5, 9.5]);
      case here:
        circle(4.5);
        circle(0.6);
        line(<double>[8, 1.2, 8, 3.5]);
        line(<double>[8, 12.5, 8, 14.8]);
        line(<double>[1.2, 8, 3.5, 8]);
        line(<double>[12.5, 8, 14.8, 8]);
      case play:
        line(<double>[5, 3, 12.5, 8, 5, 13, 5, 3]);
      case pause:
        line(<double>[5.5, 3.5, 5.5, 12.5]);
        line(<double>[10.5, 3.5, 10.5, 12.5]);
      case on:
        line(<double>[6, 3.5, 10.5, 8, 6, 12.5]);
    }
    return path;
  }
}

class LineIconView extends StatelessWidget {
  const LineIconView(
    this.icon, {
    this.colour = Palette.quiet,
    this.size = Sizes.icon,
    super.key,
  });

  final LineIcon icon;
  final Color colour;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _IconPainter(icon, colour));
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.icon, this.colour);

  final LineIcon icon;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.shortestSide / 16)
    ..drawPath(
      icon._path,
      Paint()
        ..color = colour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.colour != colour;
}
