// Everything that must hold before a change lands, in one command:
//
//   dart tool/check.dart        format, analysis, the licences of what the app
//                               is built from, every package's tests, and those
//                               of the tracker on the phone
//   dart tool/check.dart core   only the parts named
//
// What doesn't depend on each other runs at once. It stops at nothing: every
// step runs, and what failed is listed at the end with what it said.

import 'dart:convert';
import 'dart:io';

typedef _Step = ({String name, String run, List<String> with_, String inside});

const String _phone = 'app/wereldlijn/android';

/// Those of a list one after another, and the lists at once. Flutter's have to
/// wait for each other anyway.
const List<List<_Step>> _steps = <List<_Step>>[
  <_Step>[
    (
      name: 'format',
      run: 'dart',
      with_: <String>[
        'format',
        '--output=none',
        '--set-exit-if-changed',
        'app',
        'packages',
        'tool',
      ],
      inside: '.',
    ),
    (
      name: 'analysis',
      run: 'dart',
      with_: <String>['analyze', '--fatal-infos', '--fatal-warnings'],
      inside: '.',
    ),
    (
      name: 'licences',
      run: 'dart',
      with_: <String>['tool/licences.dart'],
      inside: '.',
    ),
    (
      name: 'core',
      run: 'dart',
      with_: <String>['test'],
      inside: 'packages/wereldlijn_core',
    ),
    (
      name: 'store',
      run: 'dart',
      with_: <String>['test'],
      inside: 'packages/wereldlijn_store',
    ),
  ],
  <_Step>[
    (
      name: 'draw',
      run: 'flutter',
      with_: <String>['test'],
      inside: 'packages/wereldlijn_draw',
    ),
    (
      name: 'app',
      run: 'flutter',
      with_: <String>['test'],
      inside: 'app/wereldlijn',
    ),
    // Only where there is what an Android app is built with.
    (
      name: 'tracker',
      run: './gradlew',
      with_: <String>['--console=plain', '-q', ':app:testDebugUnitTest'],
      inside: _phone,
    ),
  ],
];

Future<void> main(List<String> named) async {
  final root = File.fromUri(Platform.script).parent.parent.path;
  final names = <String>[
    for (final list in _steps)
      for (final step in list) step.name,
  ];
  final unknown = named.where((name) => !names.contains(name));
  if (unknown.isNotEmpty) {
    stderr.writeln('No ${unknown.join(', ')}; there are ${names.join(', ')}.');
    exit(64);
  }
  final watch = Stopwatch()..start();
  final failed = <String>[];

  Future<void> run(_Step step) async {
    if (named.isNotEmpty && !named.contains(step.name)) return;
    if (step.inside == _phone && !File('$root/$_phone/gradlew').existsSync()) {
      stdout.writeln('–  ${step.name}: build the app for Android once first');
      failed.add(step.name);
      return;
    }
    final done = await Process.run(
      step.run,
      step.with_,
      workingDirectory: '$root/${step.inside}',
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (done.exitCode == 0) return stdout.writeln('✓  ${step.name}');
    failed.add(step.name);
    stdout.writeln('✗  ${step.name}\n${done.stdout}${done.stderr}');
  }

  await Future.wait(<Future<void>>[
    for (final list in _steps)
      () async {
        for (final step in list) {
          await run(step);
        }
      }(),
  ]);
  if (failed.isNotEmpty) {
    stdout.writeln('\nFailed: ${failed.join(', ')}');
    exit(1);
  }
  stdout.writeln('\nAll of it holds, in ${watch.elapsed.inSeconds} s');
}
