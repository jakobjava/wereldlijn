/// The time of what is looked at, from its beginning to its end: how fast one
/// went when, and where one was by the finger that goes along it.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import 'life.dart';
import 'look/line_icon.dart';
import 'look/parts.dart';

class TimeStrip extends StatelessWidget {
  const TimeStrip(this.life, {super.key});

  final Life life;

  /// How tall it is, with the room round it.
  static double tallOf(BuildContext context) =>
      (Touch.of(context) ? 84 : 72) + 2 * Sizes.panelAway;

  @override
  Widget build(BuildContext context) {
    final since = life.since;
    final until = life.until;
    if (since == null || until == null) return const SizedBox.shrink();
    void go(Offset at, double width) => life.goBackTo(
      since + ((until - since) * (at.dx / width).clamp(0.0, 1.0)).round(),
    );
    return Padding(
      padding: const EdgeInsets.all(Sizes.panelAway),
      child: Container(
        height: TimeStrip.tallOf(context) - 2 * Sizes.panelAway,
        padding: const EdgeInsets.fromLTRB(5, 5, 12, 8),
        decoration: BoxDecoration(
          color: Palette.float,
          borderRadius: Corners.float,
          border: Border.all(color: Palette.edge),
          boxShadow: Shadows.float,
        ),
        child: Row(
          children: <Widget>[
            Pressable(
              name: life.replaying ? 'Pause' : 'Go it again',
              onPressed: life.replay,
              child: SizedBox(
                width: Touch.of(context) ? Sizes.touch - 2 : 36,
                child: Center(
                  child: LineIconView(
                    life.replaying ? LineIcon.pause : LineIcon.play,
                    colour: Palette.text,
                    size: 18,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ValueListenableBuilder<int?>(
                    valueListenable: life.moment,
                    builder: (context, time, _) => _Said(life, time),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (details) =>
                              go(details.localPosition, width),
                          onHorizontalDragStart: (details) =>
                              go(details.localPosition, width),
                          onHorizontalDragUpdate: (details) =>
                              go(details.localPosition, width),
                          child: Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              RepaintBoundary(
                                child: CustomPaint(
                                  painter: _Band(life.shown, since, until),
                                ),
                              ),
                              CustomPaint(
                                painter: _Hand(life.moment, since, until),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// When it is one has gone back to, and what one did.
class _Said extends StatelessWidget {
  const _Said(this.life, this.time);

  final Life life;
  final int? time;

  @override
  Widget build(BuildContext context) {
    final time = this.time;
    var when = 'All of it';
    var what = tellMetres(life.shown.fold(0, (sum, day) => sum + day.metres));
    if (time != null) {
      final clock = DateTime.fromMillisecondsSinceEpoch(time);
      when = life.shown.length > 1
          ? '${tellShortDate(dateOf(clock))} · ${tellTime(clock)}'
          : tellTime(clock);
      what = _doing(time);
    }
    return Row(
      children: <Widget>[
        Text(
          when,
          style: smallOf(
            context,
            colour: Palette.text,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            what,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: smallOf(context),
          ),
        ),
      ],
    );
  }

  String _doing(int time) {
    Piece? piece;
    for (final day in life.shown) {
      if (day.pieces.isEmpty || day.from > time) continue;
      piece = day.pieceAt(time);
    }
    return switch (piece) {
      Stay() => 'Here for ${tellLasted(piece.lasted)}',
      Way(:final track) => tellSpeed(track.speeds[track.before(time)]),
      Leap() => 'Not measured',
      null => '',
    };
  }
}

/// The band of time: the ways as high as one was fast, the stays low and grey.
class _Band extends CustomPainter {
  const _Band(this.days, this.since, this.until);

  final List<Day> days;
  final int since;
  final int until;

  /// How fast fills the whole height, in metres a second: a tram's most.
  static const double _full = 17;

  @override
  void paint(Canvas canvas, Size size) {
    double at(int time) => (time - since) / (until - since) * size.width;
    _marks(canvas, size, at);
    final stay = Paint()..color = Palette.picked;
    final leap = Paint()
      ..color = Palette.quiet
      ..strokeWidth = 1.6;
    final foot = size.height;
    // The fastest in each pixel, so that a year is drawn as fast as a day.
    final highest = List<double>.filled(size.width.ceil() + 1, 0);
    for (final day in days) {
      for (final piece in day.pieces) {
        final (from, to) = (at(piece.from), at(piece.to));
        switch (piece) {
          case Stay():
            canvas.drawRect(Rect.fromLTRB(from, foot - 4, to, foot), stay);
          case Leap():
            for (var x = from; x < to; x += 5) {
              canvas.drawLine(
                Offset(x, foot - 8),
                Offset(math.min(to, x + 2.5), foot - 8),
                leap,
              );
            }
          case Way(:final track):
            for (var i = 1; i < track.length; i++) {
              final high = math.sqrt(math.min(1, track.speeds[i] / _full));
              final last = at(track.times[i]).floor();
              for (var x = at(track.times[i - 1]).floor(); x <= last; x++) {
                if (x < 0 || x >= highest.length) continue;
                highest[x] = math.max(highest[x], math.max(0.18, high));
              }
            }
        }
      }
    }
    final way = Paint()..color = Palette.here;
    for (var x = 0; x < highest.length; x++) {
      if (highest[x] == 0) continue;
      canvas.drawRect(
        Rect.fromLTRB(x.toDouble(), foot * (1 - highest[x]), x + 1.0, foot),
        way,
      );
    }
  }

  /// Every six hours of a day, or the beginning of each of some days.
  void _marks(Canvas canvas, Size size, double Function(int) at) {
    if (days.isEmpty || days.length > 40) return;
    final line = Paint()
      ..color = Palette.line
      ..strokeWidth = 1;
    final first = days.first.date;
    final last = days.last.date;
    if (last.difference(first).inDays > 40) return;
    final step = days.length == 1 ? 6 : 24;
    for (var hour = step; ; hour += step) {
      final time = DateTime(first.year, first.month, first.day, hour);
      final x = at(time.millisecondsSinceEpoch);
      if (x >= size.width - 1) return;
      if (x > 0) canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
  }

  @override
  bool shouldRepaint(_Band old) =>
      old.days != days || old.since != since || old.until != until;
}

class _Hand extends CustomPainter {
  _Hand(this.moment, this.since, this.until) : super(repaint: moment);

  final ValueNotifier<int?> moment;
  final int since;
  final int until;

  @override
  void paint(Canvas canvas, Size size) {
    final time = moment.value;
    if (time == null) return;
    final x = ((time - since) / (until - since)).clamp(0.0, 1.0) * size.width;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(x - 1.5, -3, x + 1.5, size.height + 3),
        const Radius.circular(1.5),
      ),
      Paint()..color = Palette.white,
    );
  }

  @override
  bool shouldRepaint(_Hand old) =>
      old.since != since || old.until != until || old.moment != moment;
}
