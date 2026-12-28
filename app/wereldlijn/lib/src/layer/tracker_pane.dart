/// The tracker: whether it is on, what it is doing, and what it can't do without.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../life.dart';
import '../look/parts.dart';

class TrackerPane extends StatelessWidget {
  const TrackerPane(this.life, {super.key});

  final Life life;

  @override
  Widget build(BuildContext context) {
    final status = life.status;
    if (status == null) return const SizedBox.shrink();
    final on = status.recording;
    void ask(String what) => unawaited(life.ask(what));
    // One at a time, each with why: the most needed first (A11).
    final (String, String, String)? missing = !on
        ? null
        : !status.location
        ? ('location', 'Your line is where you are', 'Allow location …')
        : !status.always
        ? (
            'always',
            'To go on while you don’t look, it needs your location '
                '“all the time”',
            'Allow it always …',
          )
        : !status.steps
        ? (
            'steps',
            'Your steps tell it when to wake: coming up from the U-Bahn, say',
            'Allow counting steps …',
          )
        : !status.notify
        ? (
            'notify',
            'While it records, a notification says so and can stop it',
            'Allow the notification …',
          )
        : !status.unhindered
        ? (
            'unhindered',
            'To save battery, Android may stop it halfway through a day',
            'Let it run …',
          )
        : null;
    return Pane(
      title: 'Tracker',
      aside: on ? _doing(status.state) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Told(
            'Record my line',
            trailing: Switched(on: on),
            onPressed: () => unawaited(life.record(on: !on)),
          ),
          if (missing case (final what, final why, final name)) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
              child: Text(why, style: smallOf(context)),
            ),
            Told(name, onPressed: () => ask(what)),
            Told(
              'In the phone’s settings …',
              told: 'if nothing is asked',
              onPressed: () => ask('settings'),
            ),
          ] else if (!status.files)
            Told(
              'Read lines from before …',
              told: 'after installing anew',
              onPressed: () => ask('files'),
            ),
          for (final MapEntry(key: file, value: why) in life.failed.entries)
            Told(file.split('/').last, told: why),
        ],
      ),
    );
  }

  static String _doing(String? state) => switch (state) {
    'moving' => 'Moving',
    'still' => 'Still · satellites off',
    'lost' => 'No satellites here',
    'seeking' => 'Looking for satellites …',
    _ => 'Not running',
  };
}
