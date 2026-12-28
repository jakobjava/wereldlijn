/// Makes a measured line truer: what comes later says something of what came
/// before, so each place is corrected by both its neighbours' (a Kalman filter
/// there, and Rauch, Tung and Striebel's way back).
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'fix.dart';
import 'geo.dart';

/// The places of [fixes], in the same order, put right by each other, and how
/// fast one went at each.
({List<Spot> spots, Float32List speeds}) smooth(List<Fix> fixes) {
  if (fixes.length < 3) {
    return (
      spots: <Spot>[for (final fix in fixes) fix.spot],
      speeds: Float32List.fromList(<double>[
        for (final fix in fixes) fix.speed ?? 0,
      ]),
    );
  }
  final origin = fixes.first.spot;
  final across = metresPerDegree * math.cos(origin.lat * math.pi / 180);
  final east = _Axis(fixes.length);
  final north = _Axis(fixes.length);
  var passedBy = 0;
  for (var i = 0; i < fixes.length; i++) {
    final fix = fixes[i];
    final x = (fix.spot.lon - origin.lon) * across;
    final y = (fix.spot.lat - origin.lat) * metresPerDegree;
    if (i == 0) {
      east.begin(x, fix.near);
      north.begin(y, fix.near);
      continue;
    }
    final seconds = math.max(0.001, (fix.time - fixes[i - 1].time) / 1000);
    // A bike or a tram gathers speed and turns harder than someone on foot.
    final push = 0.6 + math.min(1.4, 0.1 * (fix.speed ?? 1.5));
    east.guess(i, seconds, push);
    north.guess(i, seconds, push);
    // One far from where it can be is an echo off a wall; several of them are
    // where one is.
    final off = math.max(east.off(i, x, fix.near), north.off(i, y, fix.near));
    if (off > 4 && passedBy < 5) {
      passedBy++;
      continue;
    }
    passedBy = 0;
    east.measure(i, x, fix.near);
    north.measure(i, y, fix.near);
    final speed = fix.speed;
    final heading = fix.heading;
    if (speed != null && heading != null && speed > 0.7) {
      final angle = heading * math.pi / 180;
      east.measureSpeed(i, speed * math.sin(angle));
      north.measureSpeed(i, speed * math.cos(angle));
    }
  }
  east.back();
  north.back();
  return (
    spots: <Spot>[
      for (var i = 0; i < fixes.length; i++)
        Spot(
          origin.lat + north.place[i] / metresPerDegree,
          origin.lon + east.place[i] / across,
        ),
    ],
    speeds: Float32List.fromList(<double>[
      for (var i = 0; i < fixes.length; i++)
        math.sqrt(
          east.speed[i] * east.speed[i] + north.speed[i] * north.speed[i],
        ),
    ]),
  );
}

/// One direction: the place and the speed at each moment, how unsure both are
/// ([a] and [c]) and how far together ([b]); and the same as guessed before the
/// moment was measured.
class _Axis {
  _Axis(int length)
    : place = Float64List(length),
      speed = Float64List(length),
      a = Float64List(length),
      b = Float64List(length),
      c = Float64List(length),
      _place = Float64List(length),
      _speed = Float64List(length),
      _a = Float64List(length),
      _b = Float64List(length),
      _c = Float64List(length),
      _seconds = Float64List(length);

  final Float64List place;
  final Float64List speed;
  final Float64List a;
  final Float64List b;
  final Float64List c;
  final Float64List _place;
  final Float64List _speed;
  final Float64List _a;
  final Float64List _b;
  final Float64List _c;
  final Float64List _seconds;

  void begin(double at, double near) {
    place[0] = at;
    a[0] = near * near;
    c[0] = 25;
  }

  void guess(int i, double seconds, double push) {
    final t = seconds;
    final q = push * push;
    final j = i - 1;
    _seconds[i] = t;
    place[i] = _place[i] = place[j] + speed[j] * t;
    speed[i] = _speed[i] = speed[j];
    a[i] = _a[i] = a[j] + 2 * t * b[j] + t * t * c[j] + q * t * t * t / 3;
    b[i] = _b[i] = b[j] + t * c[j] + q * t * t / 2;
    c[i] = _c[i] = c[j] + q * t;
  }

  /// How far [at] is from where it was guessed, against how unsure both are.
  double off(int i, double at, double near) =>
      (at - place[i]).abs() / math.sqrt(a[i] + near * near);

  void measure(int i, double at, double near) {
    final whole = a[i] + near * near;
    final (k, l) = (a[i] / whole, b[i] / whole);
    final by = at - place[i];
    place[i] += k * by;
    speed[i] += l * by;
    c[i] -= l * b[i];
    b[i] *= 1 - k;
    a[i] *= 1 - k;
  }

  void measureSpeed(int i, double at) {
    const near = 0.5;
    final whole = c[i] + near * near;
    final (k, l) = (b[i] / whole, c[i] / whole);
    final by = at - speed[i];
    place[i] += k * by;
    speed[i] += l * by;
    a[i] -= k * b[i];
    b[i] *= 1 - l;
    c[i] *= 1 - l;
  }

  void back() {
    for (var i = place.length - 2; i >= 0; i--) {
      final j = i + 1;
      final t = _seconds[j];
      final (e, f) = (a[i] + t * b[i], b[i]);
      final (g, h) = (b[i] + t * c[i], c[i]);
      final whole = _a[j] * _c[j] - _b[j] * _b[j];
      if (whole <= 1e-12) continue;
      final k = (e * _c[j] - f * _b[j]) / whole;
      final l = (f * _a[j] - e * _b[j]) / whole;
      final m = (g * _c[j] - h * _b[j]) / whole;
      final n = (h * _a[j] - g * _b[j]) / whole;
      final (p, s) = (place[j] - _place[j], speed[j] - _speed[j]);
      place[i] += k * p + l * s;
      speed[i] += m * p + n * s;
    }
  }
}
