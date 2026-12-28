/// What is in the layer: the days by the shape of their ways, the weeks, months
/// and years they are in, what there is to say about what is open, and on a
/// phone the tracker.
library;

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import '../life.dart';
import '../look/parts.dart';
import 'folder_pane.dart';
import 'tracker_pane.dart';

class LayerView extends StatelessWidget {
  const LayerView(this.life, {required this.onPicked, super.key});

  final Life life;

  /// Something was picked to be looked at.
  final VoidCallback onPicked;

  /// From how wide a window the panes stand beside each other.
  static const double _beside = 720;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: life,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final touched = Touch.of(context);
        final wide = constraints.maxWidth >= _beside;
        final empty = life.days.isEmpty;
        final film = _Film(life, onPicked: onPicked);
        final longer = _Longer(life, onPicked: onPicked);
        final facts = _Facts(life);
        final setting = life.places.phone == null
            ? FolderPane(life)
            : TrackerPane(life);
        const gap = SizedBox.square(dimension: 8);
        final Widget panes;
        if (wide) {
          panes = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (!empty) ...<Widget>[film, gap],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (!empty) ...<Widget>[
                    Expanded(child: longer),
                    gap,
                    Expanded(child: facts),
                    gap,
                  ],
                  Expanded(child: setting),
                ],
              ),
            ],
          );
        } else {
          // What is used most is nearest the bar: at the foot of a phone, at the
          // top of a narrow window.
          final order = <Widget>[
            if (!empty) ...<Widget>[film, longer, facts],
            setting,
          ];
          panes = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final (i, pane)
                  in (touched ? order.reversed : order).indexed) ...<Widget>[
                if (i > 0) gap,
                pane,
              ],
            ],
          );
        }
        return SingleChildScrollView(
          reverse: touched,
          padding: const EdgeInsets.all(8),
          child: panes,
        );
      },
    ),
  );
}

/// The days, the last one first, each as it looks.
class _Film extends StatelessWidget {
  const _Film(this.life, {required this.onPicked});

  final Life life;
  final VoidCallback onPicked;

  @override
  Widget build(BuildContext context) {
    final touched = Touch.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final words = scaler.scale(touched ? Lettering.touchSmall : 12) * 1.5 * 2;
    final days = life.days;
    return Pane(
      title: 'Days',
      aside: '${days.length}',
      child: SizedBox(
        height: 80 + words + 14,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: days.length,
          separatorBuilder: (_, _) => const SizedBox(width: 3),
          itemBuilder: (context, i) {
            final day = days[days.length - 1 - i];
            final span = Span.of(Reach.day, day.date);
            return Pressable(
              key: ValueKey<DateTime>(day.date),
              name: '${tellDate(day.date)}, ${tellMetres(day.metres)}',
              chosen: life.span == span,
              onPressed: () {
                life.look(span);
                onPicked();
              },
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: Corners.tab,
                      child: ColoredBox(
                        color: Palette.side,
                        child: RepaintBoundary(
                          child: CustomPaint(
                            size: const Size(126, 80),
                            painter: Sketch(<Day>[day]),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    ExcludeSemantics(
                      child: SizedBox(
                        width: 126,
                        child: Text(
                          tellShortDate(day.date),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: smallOf(context, colour: Palette.text),
                        ),
                      ),
                    ),
                    ExcludeSemantics(
                      child: Text(
                        day.metres < 50 ? 'Stayed in' : tellMetres(day.metres),
                        style: smallOf(
                          context,
                          colour: life.span == span
                              ? Palette.text
                              : Palette.quiet,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The week, month and year of what is open, and all there is.
class _Longer extends StatelessWidget {
  const _Longer(this.life, {required this.onPicked});

  final Life life;
  final VoidCallback onPicked;

  @override
  Widget build(BuildContext context) {
    final date = life.shown.lastOrNull?.date ?? life.days.last.date;
    final cards = <Widget>[
      for (final reach in Reach.values.skip(1))
        _card(context, Span.of(reach, date)),
    ];
    return Pane(
      title: 'Longer',
      child: Column(
        children: <Widget>[
          for (var i = 0; i < cards.length; i += 2)
            Row(
              children: <Widget>[
                Expanded(child: cards[i]),
                const SizedBox(width: 3),
                Expanded(child: cards[i + 1]),
              ],
            ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, Span span) {
    final days = <Day>[
      for (final day in life.days)
        if (span.has(day.date)) day,
    ];
    final chosen = life.span == span;
    final metres = days.fold(0.0, (sum, day) => sum + day.metres);
    return Pressable(
      chosen: chosen,
      onPressed: () {
        life.look(span);
        onPicked();
      },
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Row(
          children: <Widget>[
            ClipRRect(
              borderRadius: Corners.tab,
              child: ColoredBox(
                color: Palette.side,
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(58, 44),
                    painter: Sketch(days),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    span.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: smallOf(
                      context,
                      colour: Palette.text,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    tellMetres(metres),
                    maxLines: 1,
                    style: smallOf(
                      context,
                      colour: chosen ? Palette.text : Palette.quiet,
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

class _Facts extends StatelessWidget {
  const _Facts(this.life);

  final Life life;

  @override
  Widget build(BuildContext context) => Pane(
    title: life.span.name,
    child: life.shown.isEmpty
        ? const Told('Nothing was measured')
        : Column(
            children: <Widget>[
              for (final (:name, :told) in factsOf(
                life.shown,
                DateTime.fromMillisecondsSinceEpoch,
              ))
                Told(name, told: told),
            ],
          ),
  );
}
