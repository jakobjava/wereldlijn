/// The line as it was measured.
library;

import 'geo.dart';

/// Why nothing was measured before a stretch of the line.
enum Gap {
  /// The tracker was off, or it isn't said.
  off,

  /// One had been still, and the satellites had yet to be found.
  woke,

  /// The satellites couldn't be heard: indoors, or under the ground.
  lost,

  /// There is none: the line goes on from the file of the day before.
  day,
}

/// One place that was measured.
class Fix {
  const Fix({
    required this.time,
    required this.spot,
    this.near = 5,
    this.height,
    this.speed,
    this.heading,
    this.steps,
    this.still = false,
  });

  /// In milliseconds since 1970.
  final int time;
  final Spot spot;

  /// How far off it may be, in metres.
  final double near;

  /// Above the sea, in metres.
  final double? height;

  /// In metres a second; and to where, in degrees from the north.
  final double? speed;
  final double? heading;

  /// The steps counted since the phone was started.
  final int? steps;

  /// Whether one was still here, from this one to the next or until it.
  final bool still;
}

/// Places measured one after another, without a hole.
class Stretch {
  Stretch(this.after, this.fixes);

  final Gap after;
  final List<Fix> fixes;
}
