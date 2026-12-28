/// The folder the line is in (docs/file-format.md), and what was made of each of
/// its days, which is kept beside the app and made again when a file changes.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:wereldlijn_core/wereldlijn_core.dart';

import 'whole.dart';

/// All that could be read of the line.
class ReadLine {
  const ReadLine(this.days, this.failed);

  /// In order.
  final List<Day> days;

  /// The files that could not be read, and why.
  final Map<String, String> failed;
}

class LineFolder {
  LineFolder(this.folder, this.cache);

  final Directory folder;
  final Directory cache;

  static final RegExp _name = RegExp(r'^(\d{4})-(\d\d)-(\d\d)(?:-\d+)?\.gpx$');

  /// What each day was last read from, and the day.
  final Map<DateTime, (String, Day)> _known = <DateTime, (String, Day)>{};

  /// The files of each day, by their names.
  Map<DateTime, List<File>> _files() {
    final lines = Directory('${folder.path}/lines');
    final days = <DateTime, List<File>>{};
    if (!lines.existsSync()) return days;
    for (final file in lines.listSync(recursive: true).whereType<File>()) {
      final match = _name.firstMatch(file.uri.pathSegments.last);
      if (match == null) continue;
      final date = DateTime.utc(
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
      );
      (days[date] ??= <File>[]).add(file);
    }
    return days;
  }

  /// Reads what is new or has changed since the last time. [now] is where today
  /// ends as yet.
  Future<ReadLine> read(DateTime now) async {
    final failed = <String, String>{};
    final files = _files();
    _known.removeWhere((date, _) => !files.containsKey(date));
    final today = dateOf(now);
    final wanted = <(DateTime, List<String>, String)>[];
    for (final MapEntry(key: date, value: parts) in files.entries) {
      parts.sort((a, b) => a.path.compareTo(b.path));
      final mark = StringBuffer('$dayVersion');
      for (final part in parts) {
        final stat = part.statSync();
        mark.write(' ${stat.size} ${stat.modified.microsecondsSinceEpoch}');
      }
      // Until today is over, whoever is still is so until now.
      if (date == today) mark.write(' ${now.millisecondsSinceEpoch ~/ 60000}');
      if (_known[date]?.$1 == '$mark') continue;
      wanted.add((
        date,
        <String>[for (final part in parts) part.path],
        '$mark',
      ));
    }
    if (wanted.isNotEmpty) {
      final (path, at) = (cache.path, now.millisecondsSinceEpoch);
      final made = await Isolate.run(() => _make(wanted, path, today, at));
      for (final (date, mark, day, wrong) in made) {
        if (day != null) _known[date] = (mark, day);
        failed.addAll(wrong);
      }
    }
    final days = <Day>[
      for (final (_, day) in _known.values)
        if (day.pieces.isNotEmpty) day,
    ]..sort((a, b) => a.date.compareTo(b.date));
    return ReadLine(days, failed);
  }

  static Future<List<(DateTime, String, Day?, Map<String, String>)>> _make(
    List<(DateTime, List<String>, String)> wanted,
    String cache,
    DateTime today,
    int now,
  ) async {
    final made = <(DateTime, String, Day?, Map<String, String>)>[];
    for (final (date, paths, mark) in wanted) {
      final kept = File('$cache/${date.toIso8601String().substring(0, 10)}');
      final before = _keptDay(kept, mark);
      if (before != null) {
        made.add((date, mark, before, const <String, String>{}));
        continue;
      }
      final wrong = <String, String>{};
      final stretches = _read(paths, wrong);
      final day = dayOf(date, stretches, now);
      made.add((date, mark, day, wrong));
      // Today's is another one in a minute.
      if (date == today || wrong.isNotEmpty) continue;
      try {
        final head = '$mark\n'.codeUnits;
        await writeWhole(
          kept,
          (BytesBuilder()
                ..add(head)
                ..add(dayToBytes(day)))
              .takeBytes(),
        );
      } on FileSystemException {
        // Made again the next time.
      }
    }
    return made;
  }

  static Day? _keptDay(File kept, String mark) {
    try {
      final bytes = kept.readAsBytesSync();
      final end = bytes.indexOf(0x0A);
      if (end < 0 || String.fromCharCodes(bytes, 0, end) != mark) return null;
      return dayFromBytes(Uint8List.fromList(bytes.sublist(end + 1)));
    } on FileSystemException {
      return null;
    }
  }

  static List<Stretch> _read(List<String> paths, Map<String, String> wrong) {
    final stretches = <Stretch>[];
    for (final path in paths) {
      try {
        stretches.addAll(readGpx(File(path).readAsStringSync()));
      } on FileSystemException catch (error) {
        wrong[path] = error.osError?.message ?? error.message;
      } on NoGpx catch (error) {
        wrong[path] = error.message;
      }
    }
    return stretches
      ..sort((a, b) => a.fixes.first.time.compareTo(b.fixes.first.time));
  }

  /// What was measured on [date], as it is in the files.
  List<Stretch> measured(DateTime date) {
    final files = _files()[date] ?? const <File>[];
    return _read(<String>[
      for (final file in files) file.path,
    ], <String, String>{});
  }

  /// The day [date] made of [stretches], when it is [now].
  static Day dayOf(DateTime date, List<Stretch> stretches, int now) {
    // The clock's own midnights: a day may have 23 hours, or 25.
    final begins = DateTime(date.year, date.month, date.day);
    final ends = DateTime(date.year, date.month, date.day + 1);
    final end = ends.millisecondsSinceEpoch;
    return deriveDay(
      date,
      stretches,
      begins: begins.millisecondsSinceEpoch,
      ends: now < end ? now : end,
    );
  }

  /// Calls [changed] whenever something in the folder has, once it has been quiet
  /// for a moment. Gives what ends that.
  void Function() watch(void Function() changed) {
    if (!folder.existsSync()) return () {};
    Timer? quiet;
    final watch = folder.watch(recursive: true).listen((_) {
      quiet?.cancel();
      quiet = Timer(const Duration(milliseconds: 400), changed);
    }, onError: (Object _) {});
    return () {
      quiet?.cancel();
      unawaited(watch.cancel());
    };
  }
}
