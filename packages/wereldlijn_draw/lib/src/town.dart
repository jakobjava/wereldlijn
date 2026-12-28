/// The ground of a town, as no map says what it is: paved where houses stand close,
/// gardens where they don't, and open land where there are none.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'palette.dart';
import 'tile.dart';

/// How many squares a tile is divided into each way, and one more at each side.
const int townGrid = 64;
const int townSide = townGrid + 2;

/// The ground of the town in a tile of [shapes], as a picture of [townSide] by
/// [townSide] colours to lay over the land; null if there is none.
Uint8List? townOf(Map<Ground, Shapes> shapes) {
  final houses = shapes[Ground.building];
  if (houses == null) return null;
  // How much of each square is built on.
  final built = Float64List(townSide * townSide);
  final points = houses.points;
  for (var i = 0; i + 1 < houses.starts.length; i++) {
    final (from, to) = (houses.starts[i], houses.starts[i + 1]);
    var area = 0.0;
    for (var j = from; j < to; j++) {
      // From the last point it goes back to the first.
      final k = j + 1 < to ? j + 1 : from;
      area +=
          points[2 * j] * points[2 * k + 1] - points[2 * k] * points[2 * j + 1];
    }
    area = area / 2 * townGrid * townGrid;
    int kept(double at) =>
        (at * townGrid + 1).floor().clamp(0, townSide - 1).toInt();
    final (left, right) = (
      kept(houses.boxes[4 * i]),
      kept(houses.boxes[4 * i + 2]),
    );
    final (top, bottom) = (
      kept(houses.boxes[4 * i + 1]),
      kept(houses.boxes[4 * i + 3]),
    );
    final share = area / ((right - left + 1) * (bottom - top + 1));
    for (var y = top; y <= bottom; y++) {
      for (var x = left; x <= right; x++) {
        built[y * townSide + x] += share;
      }
    }
  }
  // A street belongs to the houses along it, and a yard to those round it.
  Float64List spread(Float64List of) {
    final out = Float64List(of.length);
    for (var y = 0; y < townSide; y++) {
      for (var x = 0; x < townSide; x++) {
        var (sum, weight) = (0.0, 0.0);
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final (nx, ny) = (x + dx, y + dy);
            if (nx < 0 || ny < 0 || nx >= townSide || ny >= townSide) continue;
            final by = (2 - dx.abs()) * (2 - dy.abs()).toDouble();
            sum += of[ny * townSide + nx] * by;
            weight += by;
          }
        }
        out[y * townSide + x] = sum / weight;
      }
    }
    return out;
  }

  final near = spread(spread(built));
  final out = Uint8List(near.length * 4);
  final (garden, paved) = (MapTones.built, MapTones.paved);
  for (var i = 0; i < near.length; i++) {
    final there = math.min(1, near[i] / 0.05);
    final dense = ((near[i] - 0.14) / 0.22).clamp(0.0, 1.0);
    int part(double from, double to) =>
        ((from + (to - from) * dense) * there * 255).round();
    out[4 * i] = part(garden.r, paved.r);
    out[4 * i + 1] = part(garden.g, paved.g);
    out[4 * i + 2] = part(garden.b, paved.b);
    out[4 * i + 3] = (there * 255).round();
  }
  return out;
}
