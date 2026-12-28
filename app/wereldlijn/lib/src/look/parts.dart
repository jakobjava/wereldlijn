/// The few parts everything is made of: what can be pressed, a pane, a switch
/// and a field (grondwet 6).
library;

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import 'label.dart';
import 'line_icon.dart';

/// Whether the app is worked with a finger, which needs larger things (A3).
class Touch extends InheritedWidget {
  const Touch({required this.on, required super.child, super.key});

  final bool on;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Touch>()?.on ?? false;

  @override
  bool updateShouldNotify(Touch old) => old.on != on;
}

TextStyle bodyOf(BuildContext context, {Color colour = Palette.text}) =>
    TextStyle(
      fontFamily: Lettering.sans,
      fontSize: Touch.of(context) ? Lettering.touchBody : Lettering.body,
      height: Lettering.bodyHeight,
      leadingDistribution: Lettering.even,
      fontFeatures: Lettering.lining,
      color: colour,
    );

TextStyle smallOf(BuildContext context, {Color colour = Palette.quiet}) =>
    bodyOf(context, colour: colour).copyWith(
      fontSize: Touch.of(context) ? Lettering.touchSmall : Lettering.small,
      height: Lettering.smallHeight,
    );

/// Something to press: a band of picked at once, which fades when let go; one of
/// raised under the pointer; and the band of where one is while [chosen].
class Pressable extends StatefulWidget {
  const Pressable({
    required this.child,
    required this.onPressed,
    this.chosen = false,
    this.name,
    super.key,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final bool chosen;

  /// What it is called, where that isn't written on it.
  final String? name;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _held = false;
  bool _over = false;

  void _hold(bool held) => setState(() => _held = held);

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final colour = _held
        ? Palette.picked
        : widget.chosen
        ? Palette.hereBand
        : _over
        ? Palette.raised
        : Palette.picked.withValues(alpha: 0);
    return Semantics(
      button: true,
      selected: widget.chosen,
      label: widget.name,
      enabled: widget.onPressed != null,
      child: MouseRegion(
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onPressed == null ? null : (_) => _hold(true),
          onTapCancel: widget.onPressed == null ? null : () => _hold(false),
          onTapUp: widget.onPressed == null ? null : (_) => _hold(false),
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: _held || still ? Duration.zero : Motion.release,
            curve: Motion.ease,
            decoration: BoxDecoration(
              color: colour,
              borderRadius: Corners.row,
              border: Border.all(
                color: widget.chosen
                    ? Palette.hereEdge
                    : Palette.hereEdge.withValues(alpha: 0),
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// A pane of the layer, with its name along its top and what is said about it.
class Pane extends StatelessWidget {
  const Pane({required this.title, required this.child, this.aside, super.key});

  final String title;
  final String? aside;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Palette.float,
      borderRadius: Corners.sheet,
      border: Border.all(color: Palette.line),
      boxShadow: Shadows.card,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          constraints: BoxConstraints(minHeight: Touch.of(context) ? 42 : 28),
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Palette.line)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: smallOf(
                      context,
                      colour: Palette.text,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              if (aside case final aside?)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(
                      aside,
                      textAlign: TextAlign.end,
                      style: smallOf(context),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(padding: const EdgeInsets.all(5), child: child),
      ],
    ),
  );
}

/// A row: its name at the left, what is said about it at the right.
class Told extends StatelessWidget {
  const Told(this.name, {this.told, this.trailing, this.onPressed, super.key});

  final String name;
  final String? told;
  final Widget? trailing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final touched = Touch.of(context);
    final row = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: onPressed == null
            ? (touched ? 32 : 24)
            : (touched ? Sizes.touch : Sizes.row),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Flexible(child: Text(name, style: bodyOf(context))),
            if (told case final told?)
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(
                    told,
                    textAlign: TextAlign.end,
                    style: smallOf(context),
                  ),
                ),
              ),
            if (trailing case final trailing?)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: trailing,
              ),
          ],
        ),
      ),
    );
    return onPressed == null
        ? row
        : Pressable(onPressed: onPressed, child: row);
  }
}

/// On or off, at the end of the row that is pressed for it.
class Switched extends StatelessWidget {
  const Switched({required this.on, super.key});

  final bool on;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: on,
    child: Container(
      width: 32,
      height: 18,
      padding: const EdgeInsets.all(3),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? Palette.here : Palette.picked,
        borderRadius: Corners.tab,
      ),
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: on ? Palette.side : Palette.quiet,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        ),
      ),
    ),
  );
}

/// A key of the bar: an icon everyone knows, read out by its [name].
class BarKey extends StatelessWidget {
  const BarKey(
    this.icon,
    this.name, {
    required this.onPressed,
    this.on = false,
    super.key,
  });

  final LineIcon icon;
  final String name;
  final VoidCallback onPressed;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final touched = Touch.of(context);
    final key = Pressable(
      name: name,
      onPressed: onPressed,
      child: SizedBox(
        width: touched ? Sizes.touch - 2 : 32,
        height: touched ? Sizes.touch - 2 : 28,
        child: Center(
          child: LineIconView(
            icon,
            colour: on ? Palette.here : Palette.text,
            size: touched ? Sizes.touchIcon : Sizes.icon,
          ),
        ),
      ),
    );
    return touched ? key : Label(name, child: key);
  }
}
