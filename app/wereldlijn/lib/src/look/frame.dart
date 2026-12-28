/// The window but for what is in it: the grey frame with the bar, the map as a
/// sheet in it, and the layer, which comes out from behind the bar: down from the
/// top at a computer, up from the foot on a phone, or along with a finger
/// (grondwet 5, 6.12, A6).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import 'parts.dart';

class WindowFrame extends StatefulWidget {
  const WindowFrame({
    required this.sheet,
    required this.bar,
    required this.layer,
    required this.open,
    required this.onOpen,
    super.key,
  });

  final Widget sheet;
  final Widget bar;
  final Widget layer;
  final bool open;

  /// The layer was called, or sent away.
  final ValueChanged<bool> onOpen;

  @override
  State<WindowFrame> createState() => _WindowFrameState();
}

class _WindowFrameState extends State<WindowFrame>
    with SingleTickerProviderStateMixin {
  /// How far out the layer's edge is, in pixels.
  late final AnimationController _edge = AnimationController.unbounded(
    vsync: this,
  );

  /// How tall the layer is.
  double _tall = 0;
  bool _held = false;

  /// How much of the window it takes at most.
  double get _most => Touch.of(context) ? 0.82 : 0.68;

  /// How far a finger draws it for it to go on by itself, of its height, and how
  /// fast a throw is, in pixels a second.
  static const double _enough = 0.25;
  static const double _fast = 500;

  @override
  void didUpdateWidget(WindowFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open != widget.open && !_held) _settle();
  }

  @override
  void dispose() {
    _edge.dispose();
    super.dispose();
  }

  void _settle() {
    final to = widget.open ? _tall : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _edge.value = to;
    } else if (_edge.value != to) {
      unawaited(
        _edge.animateTo(to, duration: Motion.arrive, curve: Motion.ease),
      );
    }
  }

  void _laidOut(Size size) {
    if (!mounted || size.height == _tall) return;
    final first = _tall == 0;
    setState(() => _tall = size.height);
    if (_held || !widget.open) return;
    // What it opens with is there at once, with nothing on its way.
    first ? _edge.value = _tall : _settle();
  }

  void _take(DragStartDetails _) {
    _held = true;
    _edge.stop();
  }

  void _draw(DragUpdateDetails details) =>
      _edge.value = (_edge.value - details.primaryDelta!).clamp(0.0, _tall);

  void _letGo(double speed) {
    if (!_held) return;
    _held = false;
    final out = _tall == 0 ? 0.0 : _edge.value / _tall;
    final open = speed.abs() > _fast
        ? speed < 0
        : out > (widget.open ? 1 - _enough : _enough);
    if (open != widget.open) widget.onOpen(open);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _settle();
    });
  }

  Widget _drawn(Widget child) => !Touch.of(context)
      ? child
      : GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragStart: _take,
          onVerticalDragUpdate: _draw,
          onVerticalDragEnd: (details) => _letGo(details.primaryVelocity ?? 0),
          onVerticalDragCancel: () => _letGo(0),
          child: child,
        );

  @override
  Widget build(BuildContext context) {
    final touched = Touch.of(context);
    final safe = MediaQuery.paddingOf(context);
    final bar = touched ? Sizes.touch + safe.bottom : Sizes.bar;
    final foot = touched ? Alignment.bottomCenter : Alignment.topCenter;
    return CustomPaint(
      painter: const _Ground(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final top = touched ? safe.top : 0.0;
          final most = (constraints.maxHeight - bar - top) * _most;
          final layer = _Measured(
            onSize: _laidOut,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: constraints.maxWidth,
                maxWidth: constraints.maxWidth,
                maxHeight: most,
              ),
              child: widget.layer,
            ),
          );
          final barAt = Align(
            alignment: foot,
            child: SizedBox(
              height: bar,
              child: _drawn(
                Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    height: touched ? Sizes.touch : Sizes.bar,
                    child: widget.bar,
                  ),
                ),
              ),
            ),
          );
          return AnimatedBuilder(
            animation: _edge,
            builder: (context, sheet) {
              final out = _edge.value;
              final shape = _Sheet(
                top: touched ? safe.top : bar + out,
                foot: touched ? bar + out : 0,
                touched: touched,
              );
              return Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Padding(
                    padding: touched
                        ? EdgeInsets.only(bottom: bar)
                        : EdgeInsets.only(top: bar),
                    child: ClipRect(
                      child: Align(
                        alignment: foot,
                        child: Transform.translate(
                          offset: Offset(0, (_tall - out) * (touched ? 1 : -1)),
                          child: Offstage(
                            offstage: out == 0 && !widget.open && _tall > 0,
                            child: ExcludeFocus(
                              excluding: !widget.open,
                              child: _drawn(layer),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: CustomPaint(painter: _Shadow(shape, out)),
                  ),
                  ClipRRect(clipper: _Clip(shape), child: sheet),
                  barAt,
                ],
              );
            },
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Padding(
                  padding: touched
                      ? EdgeInsets.only(top: safe.top, bottom: bar)
                      : EdgeInsets.only(top: bar),
                  child: widget.sheet,
                ),
                // A press on the map sends the layer away, and does nothing more.
                if (widget.open)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => widget.onOpen(false),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The frame, lit from above (5).
class _Ground extends CustomPainter {
  const _Ground();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Offset.zero & size,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color.lerp(Palette.side, Palette.white, 0.09)!,
          Palette.side,
        ],
      ).createShader(Offset.zero & Size(size.width, 240)),
  );

  @override
  bool shouldRepaint(_Ground old) => false;
}

/// What there is to see of the map.
@immutable
class _Sheet {
  const _Sheet({required this.top, required this.foot, required this.touched});

  final double top;
  final double foot;
  final bool touched;

  RRect within(Size size) {
    final whole = Rect.fromLTRB(
      0,
      math.min(top, size.height),
      size.width,
      math.max(top, size.height - foot),
    );
    // Soft towards the bar, and on a phone all round.
    return (touched ? Corners.page : Corners.pageBy(AxisDirection.down))
        .toRRect(whole);
  }

  @override
  bool operator ==(Object other) =>
      other is _Sheet &&
      other.top == top &&
      other.foot == foot &&
      other.touched == touched;

  @override
  int get hashCode => Object.hash(top, foot, touched);
}

class _Shadow extends CustomPainter {
  const _Shadow(this.sheet, this.out);

  final _Sheet sheet;
  final double out;

  @override
  void paint(Canvas canvas, Size size) => Shadows.paint(
    canvas,
    sheet.within(size),
    BoxShadow.lerpList(
      Shadows.window,
      Shadows.windowLifted,
      (out / 160).clamp(0.0, 1.0),
    )!,
  );

  @override
  bool shouldRepaint(_Shadow old) => old.sheet != sheet || old.out != out;
}

class _Clip extends CustomClipper<RRect> {
  const _Clip(this.sheet);

  final _Sheet sheet;

  @override
  RRect getClip(Size size) => sheet.within(size);

  @override
  bool shouldReclip(_Clip old) => old.sheet != sheet;
}

/// Says how large its child is, whenever that changes.
class _Measured extends SingleChildRenderObjectWidget {
  const _Measured({required this.onSize, required super.child});

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasured(onSize);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasured renderObject) =>
      renderObject.onSize = onSize;
}

class _RenderMeasured extends RenderProxyBox {
  _RenderMeasured(this.onSize);

  ValueChanged<Size> onSize;
  Size? _last;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _last) return;
    final now = _last = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize(now));
  }
}
