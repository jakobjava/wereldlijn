/// All commands with their keys, found by their names.
library;

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import '../commands.dart';
import '../look/field.dart';
import '../look/parts.dart';

class CommandsView extends StatefulWidget {
  const CommandsView(this.commands, {required this.onRun, super.key});

  final List<Command> commands;
  final ValueChanged<Command> onRun;

  @override
  State<CommandsView> createState() => _CommandsViewState();
}

class _CommandsViewState extends State<CommandsView> {
  final TextEditingController _typed = TextEditingController();
  int _at = 0;

  @override
  void initState() {
    super.initState();
    _typed.addListener(() => setState(() => _at = 0));
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  List<Command> get _found {
    final words = _typed.text.toLowerCase().split(' ');
    return <Command>[
      for (final command in widget.commands)
        if (words.every(command.name.toLowerCase().contains)) command,
    ];
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final control = HardwareKeyboard.instance.isControlPressed;
    final key = event.logicalKey;
    final by =
        key == LogicalKeyboardKey.arrowDown ||
            control && key == LogicalKeyboardKey.keyN
        ? 1
        : key == LogicalKeyboardKey.arrowUp ||
              control && key == LogicalKeyboardKey.keyP
        ? -1
        : 0;
    if (by == 0) return KeyEventResult.ignored;
    setState(() => _at = (_at + by).clamp(0, math.max(0, _found.length - 1)));
    return KeyEventResult.handled;
  }

  static String _keyName(String key) => key == ' ' ? 'Space' : key;

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: Align(
        alignment: Alignment.topLeft,
        heightFactor: 1,
        child: SizedBox(
          width: Sizes.panelSearch,
          child: Focus(
            onKeyEvent: _key,
            child: Pane(
              title: 'Commands',
              aside: '${found.length}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.all(3),
                    child: Field(
                      controller: _typed,
                      hint: 'What to do',
                      begins: true,
                      onDone: () {
                        if (found.isNotEmpty) widget.onRun(found[_at]);
                      },
                    ),
                  ),
                  if (found.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text('Nothing found', style: smallOf(context)),
                    ),
                  for (final (i, command) in found.indexed)
                    Pressable(
                      chosen: i == _at,
                      onPressed: () => widget.onRun(command),
                      child: SizedBox(
                        height: Sizes.row,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  command.name,
                                  style: bodyOf(context),
                                ),
                              ),
                              Text(
                                command.keys.map(_keyName).join('  '),
                                style: bodyOf(
                                  context,
                                  colour: Palette.blueWords,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
