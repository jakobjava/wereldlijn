/// Makes a [Day] of what was measured. It can always be made again, and better
/// once this gets better: what was measured is never changed.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'day.dart';
import 'fix.dart';
import 'geo.dart';
import 'smooth.dart';
import 'thin.dart';

/// So near a stay is still being there, in metres: the satellites are heard
/// badly indoors, and wander.
const double _there = 35;

/// A way that never gets further than this from a stay, and is back within
/// [_soon], is that wandering as well.
const double _wander = 60;
const int _soon = 10 * 60 * 1000;

/// Where nothing was measured, one was still in between if it went on as near as
/// this to where it had ended, and longer after than [_soon].
const double _same = 150;

/// The day [date], from what was measured on it, in order. It goes from [begins]
/// to [ends], in milliseconds since 1970; for today, [ends] is now.
Day deriveDay(
  DateTime date,
  List<Stretch> stretches, {
  required int begins,
  required int ends,
}) {
  final pieces = <Piece>[];
  for (final stretch in stretches) {
    final parts = _parts(stretch.fixes);
    if (parts.isEmpty) continue;
    if (pieces.isEmpty) {
      final first = parts.first;
      if (stretch.after == Gap.day && first is Stay) {
        parts.first = Stay(begins, first.to, first.spot);
      }
    } else {
      final between = _between(stretch.after, pieces.last, parts.first);
      if (between != null) pieces.add(between);
    }
    pieces.addAll(parts);
  }
  // Whoever is still at the end of it stays so until something is measured.
  if (pieces.lastOrNull case final Stay last when last.to < ends) {
    pieces.last = Stay(last.from, ends, last.spot, sure: last.sure);
  }
  return Day(date, _joined(pieces));
}

Piece? _between(Gap gap, Piece before, Piece after) {
  final (from, to) = (before.to, after.from);
  final (left, came) = (before.last, after.first);
  if (to <= from) return null;
  final far = left.to(came);
  if (far < _same && to - from > _soon) {
    return Stay(from, to, before is Stay ? left : came, sure: false);
  }
  return gap == Gap.off ? null : Leap(from, to, left, came);
}

/// The stays and ways of one stretch.
List<Piece> _parts(List<Fix> fixes) {
  final parts = <Piece>[];
  var going = <Fix>[];
  var i = 0;
  while (i < fixes.length) {
    if (!fixes[i].still) {
      going.add(fixes[i++]);
      continue;
    }
    final spot = fixes[i].spot;
    var from = fixes[i].time;
    while (i + 1 < fixes.length && fixes[i + 1].still) {
      i++;
    }
    final to = fixes[i++].time;
    // One had arrived before the phone was sure of it.
    while (going.isNotEmpty && going.last.spot.to(spot) < _there) {
      from = going.removeLast().time;
    }
    _addWay(parts, going);
    going = <Fix>[];
    parts.add(Stay(from, math.max(from, to), spot));
  }
  _addWay(parts, going);
  return parts;
}

void _addWay(List<Piece> parts, List<Fix> fixes) {
  if (fixes.length < 2) return;
  final (:spots, :speeds) = smooth(fixes);
  final across = metresPerDegree * math.cos(spots.first.lat * math.pi / 180);
  final needed = thin(
    Float64List.fromList(<double>[for (final s in spots) s.lon * across]),
    Float64List.fromList(<double>[
      for (final s in spots) s.lat * metresPerDegree,
    ]),
    <int>[for (final fix in fixes) fix.time],
  );
  parts.add(
    Way(
      Track(
        Float64List.fromList(<double>[for (final i in needed) spots[i].x]),
        Float64List.fromList(<double>[for (final i in needed) spots[i].y]),
        <int>[for (final i in needed) fixes[i].time],
        Float32List.fromList(<double>[for (final i in needed) speeds[i]]),
      ),
    ),
  );
}

/// [pieces], with stays at one place made one where nothing but wandering was
/// between them.
List<Piece> _joined(List<Piece> pieces) {
  final joined = <Piece>[];
  for (final piece in pieces) {
    joined.add(piece);
    if (piece is! Stay) continue;
    for (var i = joined.length - 2; i >= 0; i--) {
      final before = joined[i];
      if (before is! Stay) {
        if (piece.from - before.from > _soon || !_near(before, piece.spot)) {
          break;
        }
        continue;
      }
      if (before.spot.to(piece.spot) > _wander) break;
      joined
        ..removeRange(i, joined.length)
        ..add(
          Stay(
            before.from,
            piece.to,
            before.lasted >= piece.lasted ? before.spot : piece.spot,
            sure: before.sure || piece.sure,
          ),
        );
      break;
    }
  }
  return joined;
}

bool _near(Piece piece, Spot spot) => switch (piece) {
  Way(:final track) => <int>[
    for (var i = 0; i < track.length; i++) i,
  ].every((i) => track.spot(i).to(spot) < _wander),
  _ => piece.first.to(spot) < _wander && piece.last.to(spot) < _wander,
};
