/// Everything the app can do, each by a name and a key (grondwet 9.1).
library;

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import 'life.dart';

class Command {
  const Command(this.name, this.keys, this.run);

  final String name;

  /// The keys that do it, any of them; `gg` is one pressed twice.
  final List<String> keys;

  /// Does it, so many times.
  final void Function(int count) run;
}

/// What a command needs of the window besides what is open.
abstract interface class Hands {
  MapViewState? get map;
  void toggleTime();
  void toggleLayer();
  void showCommands();
}

List<Command> commandsOf(Life life, Hands hands) {
  void pan(double x, double y, int count) =>
      hands.map?.pan(Offset(x, y) * 0.25 * count.toDouble());
  return <Command>[
    Command('Open the layer', const <String>[' '], (_) => hands.toggleLayer()),
    Command('The one before', const <String>[','], (count) {
      for (var i = 0; i < count; i++) {
        life.step(-1);
      }
    }),
    Command('The one after', const <String>['.'], (count) {
      for (var i = 0; i < count; i++) {
        life.step(1);
      }
    }),
    Command('First', const <String>['gg'], (_) => life.ends(last: false)),
    Command('Last', const <String>['G'], (_) => life.ends(last: true)),
    Command('Day', const <String>['d'], (_) => life.reach(Reach.day)),
    Command('Week', const <String>['w'], (_) => life.reach(Reach.week)),
    Command('Month', const <String>['m'], (_) => life.reach(Reach.month)),
    Command('Year', const <String>['y'], (_) => life.reach(Reach.year)),
    Command('Your whole line', const <String>[
      'a',
    ], (_) => life.reach(Reach.all)),
    Command('See all of it', const <String>['o'], (_) => life.fit()),
    Command('Go to where you are', const <String>['n'], (_) {
      life.goToNow();
    }),
    Command('Time', const <String>['t'], (_) => hands.toggleTime()),
    Command('Go it again', const <String>['p'], (_) => life.replay()),
    Command('The part before', const <String>['{', '['], (_) {
      life.stepMoment(-1);
    }),
    Command('The part after', const <String>['}', ']'], (_) {
      life.stepMoment(1);
    }),
    Command('Closer', const <String>['+', '='], (count) {
      hands.map?.zoom(count.toDouble());
    }),
    Command('Further away', const <String>['-'], (count) {
      hands.map?.zoom(-count.toDouble());
    }),
    Command('To the left', const <String>['h'], (n) => pan(-1, 0, n)),
    Command('Down', const <String>['j'], (n) => pan(0, 1, n)),
    Command('Up', const <String>['k'], (n) => pan(0, -1, n)),
    Command('To the right', const <String>['l'], (n) => pan(1, 0, n)),
    Command('All commands and their keys', const <String>[
      '?',
      ':',
      '/',
    ], (_) => hands.showCommands()),
  ];
}
