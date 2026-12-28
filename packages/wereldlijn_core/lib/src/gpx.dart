/// Reads the files the line is kept in (docs/file-format.md), and any other GPX.
library;

import 'fix.dart';
import 'geo.dart';

/// Whether the text is not that of a GPX file, or of one cut short.
class NoGpx implements Exception {
  const NoGpx(this.message);
  final String message;
  @override
  String toString() => message;
}

final RegExp _attribute = RegExp(
  r'''([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''',
);

/// The stretches in [gpx]. A point without a time or a place is left out.
List<Stretch> readGpx(String gpx) {
  if (!gpx.contains('<gpx')) throw const NoGpx('This is no GPX file');
  if (!gpx.contains('</gpx>')) throw const NoGpx('The file was cut short');
  final stretches = <Stretch>[];
  var fixes = <Fix>[];
  var after = Gap.off;
  var point = const <String, String>{};
  var marks = const <String, String>{};
  String? height;
  String? time;
  var at = 0;
  while (true) {
    final open = gpx.indexOf('<', at);
    if (open < 0) break;
    final close = gpx.indexOf('>', open);
    if (close < 0) break;
    var end = open + 1;
    while (end < close && !_endsName(gpx.codeUnitAt(end))) {
      end++;
    }
    final name = gpx.substring(open + 1, end);
    at = close + 1;
    String text() {
      final next = gpx.indexOf('<', at);
      return next < 0 ? '' : gpx.substring(at, next).trim();
    }

    switch (name) {
      case 'trkseg':
        fixes = <Fix>[];
        after = Gap.off;
      case 'trkpt':
        point = _attributes(gpx.substring(end, close));
        marks = const <String, String>{};
        height = null;
        time = null;
      case 'ele':
        height = text();
      case 'time':
        time = text();
      case 'w:m':
        marks = _attributes(gpx.substring(end, close));
      case 'w:after':
        final word = text();
        after = Gap.values.firstWhere(
          (gap) => gap.name == word,
          orElse: () => Gap.off,
        );
      case '/trkpt':
        final fix = _fix(point, marks, height, time);
        if (fix != null) fixes.add(fix);
      case '/trkseg':
        if (fixes.isNotEmpty) stretches.add(Stretch(after, fixes));
    }
  }
  return stretches;
}

/// A space, a slash (but not the first of a closing tag) and what else ends the
/// name of a tag.
bool _endsName(int unit) => unit <= 0x20 || unit == 0x3E;

Map<String, String> _attributes(String text) => <String, String>{
  for (final match in _attribute.allMatches(text))
    match.group(1)!: match.group(2) ?? match.group(3)!,
};

Fix? _fix(
  Map<String, String> point,
  Map<String, String> marks,
  String? height,
  String? time,
) {
  final lat = double.tryParse(point['lat'] ?? '');
  final lon = double.tryParse(point['lon'] ?? '');
  final at = DateTime.tryParse(time ?? '');
  if (lat == null || lon == null || at == null) return null;
  double? number(String name) => double.tryParse(marks[name] ?? '');
  return Fix(
    time: at.millisecondsSinceEpoch,
    spot: Spot(lat, lon),
    near: number('near') ?? 5,
    height: double.tryParse(height ?? ''),
    speed: number('speed'),
    heading: number('heading'),
    steps: int.tryParse(marks['steps'] ?? ''),
    still: marks['still'] == '1',
  );
}

/// Adds what is on [line], as the phone's tracker tells it while it goes on, to
/// [stretches]. One that says nothing of the line is passed by.
void addLine(List<Stretch> stretches, String line) {
  final parts = line.split(' ');
  double? number(int index) =>
      index < parts.length ? double.tryParse(parts[index]) : null;
  switch (parts.first) {
    case 'b' when parts.length == 2:
      final after = Gap.values.where((gap) => gap.name == parts[1]);
      stretches.add(Stretch(after.firstOrNull ?? Gap.off, <Fix>[]));
    case 'p' || 'r':
      final time = int.tryParse(parts.elementAtOrNull(1) ?? '');
      final lat = number(2);
      final lon = number(3);
      if (time == null || lat == null || lon == null) return;
      if (stretches.isEmpty) stretches.add(Stretch(Gap.day, <Fix>[]));
      final fixes = stretches.last.fixes;
      // Told both by the file and as it came in.
      if (fixes.isNotEmpty && fixes.last.time >= time) return;
      fixes.add(
        Fix(
          time: time,
          spot: Spot(lat, lon),
          near: number(4) ?? 5,
          height: number(5),
          speed: number(6),
          heading: number(7),
          steps: number(8)?.toInt(),
          still: parts.first == 'r',
        ),
      );
  }
}
