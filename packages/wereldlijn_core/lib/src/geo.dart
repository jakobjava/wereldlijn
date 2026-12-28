/// Places on the Earth, and where they are on the map.
library;

import 'dart:math' as math;

import 'package:meta/meta.dart';

/// How many metres a degree of latitude is.
const double metresPerDegree = 111195;

/// How many metres it is round the Earth.
const double roundTheEarth = 40075017;

/// A place on the Earth.
@immutable
class Spot {
  const Spot(this.lat, this.lon);

  /// The place at [x] and [y] on the [world] map.
  factory Spot.onMap(double x, double y) {
    final n = math.pi * (1 - 2 * y);
    return Spot(
      180 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n))),
      x * 360 - 180,
    );
  }

  final double lat;
  final double lon;

  /// Where it is on the map of the whole world (Mercator's, as every map on the
  /// web), from 0 to 1 to the east and to the south.
  double get x => (lon + 180) / 360;
  double get y {
    final sine = math.sin(lat.clamp(-85.05, 85.05) * math.pi / 180);
    return 0.5 - math.log((1 + sine) / (1 - sine)) / (4 * math.pi);
  }

  /// How far it is to [other], in metres, along the surface.
  double to(Spot other) {
    const radians = math.pi / 180;
    final north = math.sin((other.lat - lat) * radians / 2);
    final east = math.sin((other.lon - lon) * radians / 2);
    final a =
        north * north +
        math.cos(lat * radians) * math.cos(other.lat * radians) * east * east;
    return roundTheEarth / math.pi * math.asin(math.sqrt(math.min(1, a)));
  }

  @override
  bool operator ==(Object other) =>
      other is Spot && other.lat == lat && other.lon == lon;

  @override
  int get hashCode => Object.hash(lat, lon);

  @override
  String toString() => '$lat, $lon';
}

/// How many metres the whole width of the map is at [y] on it.
double metresAcross(double y) =>
    roundTheEarth * math.cos(Spot.onMap(0.5, y).lat * math.pi / 180);
