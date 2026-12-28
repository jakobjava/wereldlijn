/// Where the map comes from.
library;

import 'dart:typed_data';

abstract interface class TileSource {
  /// The tile [x] and [y] at [zoom], or null if it can't be had now.
  Future<Uint8List?> tile(int zoom, int x, int y);
}
