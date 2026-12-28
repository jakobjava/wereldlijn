/// The one window: the bar, the map with the line, the strip of time on it, and
/// the layer with all the rest.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import 'commands.dart';
import 'layer/commands_view.dart';
import 'layer/layer_view.dart';
import 'life.dart';
import 'look/frame.dart';
import 'look/line_icon.dart';
import 'look/parts.dart';
import 'time_strip.dart';

class Home extends StatefulWidget {
  const Home(this.life, {super.key});

  final Life life;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> implements Hands {
  static const MethodChannel _window = MethodChannel('wereldlijn/window');

  final GlobalKey<MapViewState> _map = GlobalKey<MapViewState>();
  final FocusNode _focus = FocusNode();
  late final List<Command> _commands = commandsOf(_life, this);

  bool _open = false;
  bool _asked = false;
  bool _time = false;
  bool _firstSeen = false;
  String? _title;

  /// What was open as the layer was, to go back to.
  Span? _before;
  String _typed = '';
  int _count = 0;

  Life get _life => widget.life;

  @override
  MapViewState? get map => _map.currentState;

  @override
  void initState() {
    super.initState();
    _life
      ..glide = ((look) => map?.glideTo(look))
      ..addListener(_changed);
  }

  @override
  void dispose() {
    _life
      ..glide = null
      ..removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    // With nothing of a line yet, the layer says how there comes to be one.
    if (_life.ready && !_firstSeen) {
      _firstSeen = true;
      if (_life.days.isEmpty) _open = true;
    }
    setState(() {});
    final title = '${_life.span.name} – wereldlijn';
    if (title != _title && !Touch.of(context)) {
      _title = title;
      unawaited(
        _window
            .invokeMethod<void>('title', title)
            .catchError(
              (Object _) {},
              test: (e) => e is MissingPluginException,
            ),
      );
    }
  }

  void _show({required bool open}) => setState(() {
    if (open && !_open) _before = _life.span;
    _open = open;
    if (!open) {
      _asked = false;
      _focus.requestFocus();
    }
  });

  @override
  void toggleLayer() => _show(open: !_open);

  @override
  void toggleTime() {
    _showTime(on: !_time);
    if (!_time) _life.goBackTo(null);
  }

  void _showTime({required bool on}) {
    if (_time == on) return;
    setState(() => _time = on);
    // The strip lies on the foot of the map: what is looked at moves out from
    // under it.
    if (!on) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _life.uncover();
    });
  }

  @override
  void showCommands() {
    _asked = true;
    _show(open: true);
  }

  /// One step back; whether there was one.
  bool _back() {
    if (_open) {
      _show(open: false);
    } else if (_time) {
      toggleTime();
    } else {
      return false;
    }
    return true;
  }

  // ── The keyboard ──────────────────────────────────────────────────────

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      final before = _before;
      if (_open && !_asked && before != null) _life.look(before);
      return _back() ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    // While something is typed, the keys are that field's.
    if (!node.hasPrimaryFocus) return KeyEventResult.ignored;
    final pressed = HardwareKeyboard.instance;
    if (pressed.isControlPressed || pressed.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final typed = switch (key) {
      LogicalKeyboardKey.arrowLeft => 'h',
      LogicalKeyboardKey.arrowDown => 'j',
      LogicalKeyboardKey.arrowUp => 'k',
      LogicalKeyboardKey.arrowRight => 'l',
      LogicalKeyboardKey.tab => pressed.isShiftPressed ? '{' : '}',
      _ => event.character ?? '',
    };
    if (_open && _inLayer(key, typed)) return KeyEventResult.handled;
    final digit = int.tryParse(typed);
    if (digit != null && (digit > 0 || _count > 0)) {
      _count = (_count * 10 + digit).clamp(0, 999);
      return KeyEventResult.handled;
    }
    final keys = _typed + typed;
    for (final command in _commands) {
      if (!command.keys.contains(keys)) continue;
      final count = _count == 0 ? 1 : _count;
      _typed = '';
      _count = 0;
      if ('p{}[]'.contains(keys)) _showTime(on: true);
      command.run(count);
      return KeyEventResult.handled;
    }
    _typed = typed == 'g' && _typed.isEmpty ? 'g' : '';
    if (_typed.isEmpty) _count = 0;
    return typed.isEmpty ? KeyEventResult.ignored : KeyEventResult.handled;
  }

  /// In the layer h and l go through the days, the map following, and j and k to
  /// more or less of them.
  bool _inLayer(LogicalKeyboardKey key, String typed) {
    if (key == LogicalKeyboardKey.enter) {
      _show(open: false);
      return true;
    }
    final digit = int.tryParse(typed);
    if (digit != null && digit > 0) {
      final days = _life.days;
      if (digit <= days.length) {
        _life.look(Span.of(Reach.day, days[days.length - digit].date));
      }
      return true;
    }
    final reach = _life.span.reach.index;
    switch (typed) {
      case 'h':
        _life.step(1);
      case 'l':
        _life.step(-1);
      case 'j' when reach < Reach.values.length - 1:
        _life.reach(Reach.values[reach + 1]);
      case 'k' when reach > 0:
        _life.reach(Reach.values[reach - 1]);
      case _:
        return false;
    }
    return true;
  }

  // ── What is seen ──────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_open && !_time,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _back();
    },
    child: Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: WindowFrame(
        open: _open,
        onOpen: (open) => _show(open: open),
        bar: _bar(context),
        layer: _asked
            ? CommandsView(
                _commands,
                onRun: (command) {
                  _show(open: false);
                  command.run(1);
                },
              )
            : LayerView(_life, onPicked: () => _show(open: false)),
        sheet: _sheet(context),
      ),
    ),
  );

  Widget _bar(BuildContext context) {
    final touched = Touch.of(context);
    final metres = _life.shown.fold(0.0, (sum, day) => sum + day.metres);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: touched ? 6 : 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Pressable(
              onPressed: toggleLayer,
              child: SizedBox(
                height: touched ? Sizes.touch - 2 : 28,
                child: Row(
                  children: <Widget>[
                    const SizedBox(width: 10),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Palette.here,
                        borderRadius: Corners.mark,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        _asked ? 'Commands' : _life.span.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: bodyOf(context)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (!touched && metres > 0) ...<Widget>[
                      const SizedBox(width: Sizes.barGap),
                      Text(
                        tellMetres(metres),
                        style: bodyOf(context, colour: Palette.quiet),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (_life.places.phone != null)
            BarKey(
              LineIcon.here,
              'Go to where you are',
              onPressed: _life.goToNow,
            ),
          BarKey(LineIcon.time, 'Time · t', on: _time, onPressed: toggleTime),
        ],
      ),
    );
  }

  Widget _sheet(BuildContext context) {
    final time = _time && _life.since != null;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        MapView(
          key: _map,
          camera: _life.camera,
          source: _life.map,
          heights: _life.heights,
          past: _life.days,
          days: _life.shown,
          moment: _life.moment,
          now: _life.now,
          covered: EdgeInsets.only(
            bottom: time ? TimeStrip.tallOf(context) : 0,
          ),
          onTap: (at) {
            if (at == null) return;
            _showTime(on: true);
            _life.goBackTo(at);
          },
        ),
        Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Whose map it is, as its licence asks to be said.
            IgnorePointer(
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  margin: const EdgeInsets.all(8),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: Palette.side.withValues(alpha: 0.75),
                    borderRadius: Corners.tab,
                  ),
                  child: Text(
                    '© OpenMapTiles © OpenStreetMap © Mapterhorn',
                    style: smallOf(context).copyWith(fontSize: 11),
                  ),
                ),
              ),
            ),
            if (time) TimeStrip(_life),
          ],
        ),
      ],
    );
  }
}
