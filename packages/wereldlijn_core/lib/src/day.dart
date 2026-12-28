/// A day of the line, as it is looked at: where one stayed, the ways between, and
/// what nobody measured.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'geo.dart';

/// A part of a day. Times are in milliseconds since 1970.
sealed class Piece {
  const Piece(this.from, this.to);
  final int from;
  final int to;

  int get lasted => to - from;
  Spot get first;
  Spot get last;

  /// Where one was at [time].
  Spot at(int time);
}

/// Being somewhere for a while.
final class Stay extends Piece {
  const Stay(super.from, super.to, this.spot, {this.sure = true});
  final Spot spot;

  /// Whether it was measured, rather than told by where the line goes on.
  final bool sure;

  @override
  Spot get first => spot;
  @override
  Spot get last => spot;
  @override
  Spot at(int time) => spot;
}

/// Being on the way, as measured.
final class Way extends Piece {
  Way(this.track) : super(track.times.first, track.times.last);
  final Track track;

  @override
  Spot get first => track.spot(0);
  @override
  Spot get last => track.spot(track.length - 1);

  @override
  Spot at(int time) {
    final i = track.before(time);
    if (i >= track.length - 1) return last;
    final (from, to) = (track.times[i], track.times[i + 1]);
    final share = to == from ? 0.0 : ((time - from) / (to - from)).clamp(0, 1);
    return Spot.onMap(
      track.xs[i] + (track.xs[i + 1] - track.xs[i]) * share,
      track.ys[i] + (track.ys[i + 1] - track.ys[i]) * share,
    );
  }
}

/// Having come from one place to another without its being known how.
final class Leap extends Piece {
  const Leap(super.from, super.to, this.first, this.last);
  @override
  final Spot first;
  @override
  final Spot last;

  @override
  Spot at(int time) {
    final share = lasted <= 0 ? 1.0 : ((time - from) / lasted).clamp(0.0, 1.0);
    return Spot.onMap(
      first.x + (last.x - first.x) * share,
      first.y + (last.y - first.y) * share,
    );
  }
}

/// Places one after another: on the map ([Spot.x] and [Spot.y]), when, and how
/// fast in metres a second.
class Track {
  Track(this.xs, this.ys, this.times, this.speeds)
    : assert(xs.length == times.length && xs.isNotEmpty, 'One time each');

  final Float64List xs;
  final Float64List ys;
  final List<int> times;
  final Float32List speeds;

  int get length => xs.length;
  Spot spot(int i) => Spot.onMap(xs[i], ys[i]);

  /// The last place at or before [time]; the first if there is none.
  int before(int time) {
    var (low, high) = (0, length - 1);
    while (low < high) {
      final middle = (low + high + 1) >> 1;
      times[middle] <= time ? low = middle : high = middle - 1;
    }
    return low;
  }

  /// How long it is, in metres.
  late final double metres = () {
    var sum = 0.0;
    for (var i = 1; i < length; i++) {
      final dx = xs[i] - xs[i - 1];
      final dy = ys[i] - ys[i - 1];
      sum += math.sqrt(dx * dx + dy * dy);
    }
    return sum * metresAcross(ys[length >> 1]);
  }();
}

/// A rectangle on the map.
class Frame {
  const Frame(this.left, this.top, this.right, this.bottom);
  final double left;
  final double top;
  final double right;
  final double bottom;

  Frame and(Frame other) => Frame(
    math.min(left, other.left),
    math.min(top, other.top),
    math.max(right, other.right),
    math.max(bottom, other.bottom),
  );

  bool touches(Frame other) =>
      left <= other.right &&
      other.left <= right &&
      top <= other.bottom &&
      other.top <= bottom;
}

/// One day of someone's line.
class Day {
  Day(this.date, this.pieces);

  /// Its midnight, in UTC, whatever the clock said there: only its year, month
  /// and day mean anything.
  final DateTime date;
  final List<Piece> pieces;

  Iterable<Way> get ways => pieces.whereType<Way>();
  Iterable<Stay> get stays => pieces.whereType<Stay>();

  /// How far one went, as far as it was measured.
  late final double metres = ways.fold(0, (sum, way) => sum + way.track.metres);

  /// How long one was on the way, in milliseconds.
  late final int moving = ways.fold(0, (sum, way) => sum + way.lasted);

  int get from => pieces.first.from;
  int get to => pieces.last.to;

  /// All of it on the map; null for a day without a place.
  late final Frame? frame = () {
    Frame? all;
    void add(double x, double y) {
      final one = Frame(x, y, x, y);
      all = all?.and(one) ?? one;
    }

    for (final piece in pieces) {
      add(piece.first.x, piece.first.y);
      add(piece.last.x, piece.last.y);
      if (piece is! Way) continue;
      for (var i = 0; i < piece.track.length; i++) {
        add(piece.track.xs[i], piece.track.ys[i]);
      }
    }
    return all;
  }();

  /// The part of it that was going on at [time]; the nearest before it where
  /// nothing is known, or the first.
  Piece? pieceAt(int time) {
    Piece? found;
    for (final piece in pieces) {
      if (piece.from > time) break;
      found = piece;
    }
    return found ?? pieces.firstOrNull;
  }
}
