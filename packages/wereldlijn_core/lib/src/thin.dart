/// Leaves out the places of a line that don't change it to look at.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// Which of the places at [xs] and [ys], in metres, at [times], are needed for
/// none to be further than [across] from the line, nor further than [along] from
/// where one was on it at that time.
List<int> thin(
  Float64List xs,
  Float64List ys,
  List<int> times, {
  double across = 0.8,
  double along = 6,
}) {
  final count = xs.length;
  if (count < 3) return <int>[for (var i = 0; i < count; i++) i];
  final kept = Uint8List(count);
  kept[0] = kept[count - 1] = 1;
  final open = <(int, int)>[(0, count - 1)];
  while (open.isNotEmpty) {
    final (first, last) = open.removeLast();
    if (last - first < 2) continue;
    final dx = xs[last] - xs[first];
    final dy = ys[last] - ys[first];
    final length = math.sqrt(dx * dx + dy * dy);
    final lasted = times[last] - times[first];
    var worst = 1.0;
    var at = -1;
    for (var i = first + 1; i < last; i++) {
      final px = xs[i] - xs[first];
      final py = ys[i] - ys[first];
      final off = length < 0.01
          ? math.sqrt(px * px + py * py)
          : (px * dy - py * dx).abs() / length;
      final share = lasted <= 0 ? 0.0 : (times[i] - times[first]) / lasted;
      final late = math.sqrt(
        math.pow(px - dx * share, 2) + math.pow(py - dy * share, 2),
      );
      final bad = math.max(off / across, late / along);
      if (bad > worst) {
        worst = bad;
        at = i;
      }
    }
    if (at < 0) continue;
    kept[at] = 1;
    open
      ..add((first, at))
      ..add((at, last));
  }
  return <int>[
    for (var i = 0; i < count; i++)
      if (kept[i] == 1) i,
  ];
}
