/// The squares the map is drawn in.
library;

import 'dart:math' as math;

import 'package:wereldlijn_core/wereldlijn_core.dart';

import 'camera.dart' show worldSize;

/// Which square: [x] and [y] of the 2^[zoom] there are each way.
typedef Cell = ({int zoom, int x, int y});

/// How wide a cell is, in logical pixels, at the zoom it is drawn for. Small, so
/// that each is drawn in a moment.
const double cellSize = 256;

/// The deepest zoom there are tiles for; further in, they are enlarged.
const int deepestTile = 14;

/// From which zoom on there are houses in the tiles.
const int firstHouses = 13;

/// How closely one looks at a map made of cells of [zoom], each [size] wide.
double zoomOf(int zoom, double size) =>
    zoom + (math.log(size / worldSize) / math.ln2);

/// The tile [cell] is in, or is a part of: its zoom, and where it is.
(int, int, int) tileOf(Cell cell) {
  // The tiles know of houses from 13 on. The cells for just before that are made of
  // those too, so that a town looks the same a step further away.
  final zoom = cell.zoom == firstHouses
      ? firstHouses
      : math.max(0, math.min(deepestTile, cell.zoom - 1));
  final up = cell.zoom - zoom;
  return (zoom, cell.x >> up, cell.y >> up);
}

/// The square of the map [cell] is, on the whole of it.
Frame frameOf(Cell cell) {
  final across = 1 / (1 << cell.zoom);
  return Frame(
    cell.x * across,
    cell.y * across,
    (cell.x + 1) * across,
    (cell.y + 1) * across,
  );
}
