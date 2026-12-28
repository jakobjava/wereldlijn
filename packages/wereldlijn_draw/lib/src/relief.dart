/// The hills: how high the land is, as light and shade from the upper left.
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// How high each point of a tile is comes as a picture, metres in its colours:
/// red * 256 + green + blue / 256 - 32768. Gives the shade of it as a picture to lay
/// over the land; null if [bytes] are none. [y] and [zoom] say which tile it is.
Future<ui.Image?> reliefOf(Uint8List bytes, int zoom, int y) async {
  final ui.Image heights;
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    heights = (await codec.getNextFrame()).image;
    codec.dispose();
  } on Exception {
    return null;
  }
  final size = heights.width;
  final data = await heights.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  final square = heights.height == size;
  heights.dispose();
  if (data == null || !square) return null;
  final raw = data.buffer.asUint8List();
  final shade = await Isolate.run(() => shadeOf(raw, size, zoom, y));
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    shade,
    size,
    size,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}

/// The shade of the land whose heights are the colours in [raw], [size] by [size].
Uint8List shadeOf(Uint8List raw, int size, int zoom, int y) {
  final heights = Float32List(size * size);
  for (var i = 0; i < heights.length; i++) {
    heights[i] =
        raw[4 * i] * 256.0 + raw[4 * i + 1] + raw[4 * i + 2] / 256 - 32768;
  }
  // How many metres a point is across there.
  final north = math.pi * (1 - 2 * (y + 0.5) / (1 << zoom));
  final cosine = 1 / ((math.exp(north) + math.exp(-north)) / 2);
  final metres = 40075016.7 * cosine / (1 << zoom) / size;
  // From afar all is flat: there the hills are made steeper than they are.
  final steeper = 1.8 * math.pow(2, (14 - zoom) * 0.24);
  final by = steeper / (8 * metres);
  // Past an edge it goes on as it came, so that no seam shows there.
  double at(int x, int y) {
    final (kx, ky) = (x.clamp(0, size - 1), y.clamp(0, size - 1));
    final here = heights[ky * size + kx];
    if (kx == x && ky == y) return here;
    return 2 * here - heights[(2 * ky - y) * size + (2 * kx - x)];
  }

  final out = Uint8List(size * size * 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final (a, b, c) = (at(x - 1, y - 1), at(x, y - 1), at(x + 1, y - 1));
      final (d, f) = (at(x - 1, y), at(x + 1, y));
      final (g, h, i) = (at(x - 1, y + 1), at(x, y + 1), at(x + 1, y + 1));
      final east = (c + 2 * f + i - a - 2 * d - g) * by;
      final south = (g + 2 * h + i - a - 2 * b - c) * by;
      final long = math.sqrt(1 + east * east + south * south);
      final light = (0.5 * east + 0.5 * south + 0.7071) / long - 0.7071;
      // Half grey leaves the land as it is; the light is warm, the shade cool.
      final grey = light < 0
          ? math.max(0.17, 0.5 + light * 0.66)
          : math.min(0.76, 0.5 + light * 1.1);
      final warm = (grey - 0.5) * 0.1;
      final o = 4 * (y * size + x);
      out[o] = ((grey + warm) * 255).round().clamp(0, 255);
      out[o + 1] = (grey * 255).round();
      out[o + 2] = ((grey - warm) * 255).round().clamp(0, 255);
      out[o + 3] = 255;
    }
  }
  return out;
}
