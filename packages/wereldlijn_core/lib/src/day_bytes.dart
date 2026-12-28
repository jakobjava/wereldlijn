/// A [Day] as bytes, for the cache: it is made from the files once, and read
/// from there after that. It can be thrown away.
library;

import 'dart:typed_data';

import 'day.dart';
import 'geo.dart';

/// Goes up whenever what a day is made of, or how it is made, changes.
const int dayVersion = 1;

Uint8List dayToBytes(Day day) {
  final out = BytesBuilder(copy: false);
  void ints(List<int> numbers) =>
      out.add(Int64List.fromList(numbers).buffer.asUint8List());
  void doubles(List<double> numbers) =>
      out.add(Float64List.fromList(numbers).buffer.asUint8List());
  ints(<int>[dayVersion, day.date.millisecondsSinceEpoch, day.pieces.length]);
  for (final piece in day.pieces) {
    switch (piece) {
      case Stay():
        ints(<int>[0, piece.from, piece.to, piece.sure ? 1 : 0]);
        doubles(<double>[piece.spot.lat, piece.spot.lon]);
      case Leap(:final first, :final last):
        ints(<int>[1, piece.from, piece.to]);
        doubles(<double>[first.lat, first.lon, last.lat, last.lon]);
      case Way(:final track):
        ints(<int>[2, track.length]);
        ints(track.times);
        doubles(track.xs);
        doubles(track.ys);
        doubles(track.speeds);
    }
  }
  return out.takeBytes();
}

/// The day in [bytes]; null if they are from another version, or not whole.
Day? dayFromBytes(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  var at = 0;
  int number() => data.getInt64((at += 8) - 8, Endian.host);
  double real() => data.getFloat64((at += 8) - 8, Endian.host);
  Float64List reals(int count) =>
      Float64List.fromList(<double>[for (var i = 0; i < count; i++) real()]);
  try {
    if (number() != dayVersion) return null;
    final date = DateTime.fromMillisecondsSinceEpoch(number(), isUtc: true);
    final count = number();
    final pieces = <Piece>[];
    for (var i = 0; i < count; i++) {
      switch (number()) {
        case 0:
          final (from, to, sure) = (number(), number(), number() == 1);
          pieces.add(Stay(from, to, Spot(real(), real()), sure: sure));
        case 1:
          final (from, to) = (number(), number());
          pieces.add(
            Leap(from, to, Spot(real(), real()), Spot(real(), real())),
          );
        case 2:
          final length = number();
          final times = <int>[for (var j = 0; j < length; j++) number()];
          pieces.add(
            Way(
              Track(
                reals(length),
                reals(length),
                times,
                Float32List.fromList(reals(length)),
              ),
            ),
          );
        case _:
          return null;
      }
    }
    return Day(date, pieces);
  } on RangeError {
    return null;
  }
}
