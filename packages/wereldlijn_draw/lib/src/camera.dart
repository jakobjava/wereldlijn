/// Where on the map one looks, and how closely.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';

/// How wide the whole world is at zoom 0, in logical pixels.
const double worldSize = 512;

/// The middle of the view on the map, from 0 to 1, and its zoom.
@immutable
class Look {
  const Look(this.x, this.y, this.zoom);

  final double x;
  final double y;
  final double zoom;

  static const double least = 1;
  static const double most = 19;

  /// How many logical pixels the world is across.
  double get scale => worldSize * math.pow(2, zoom);

  Look get kept =>
      Look(x.clamp(0.0, 1.0), y.clamp(0.0, 1.0), zoom.clamp(least, most));

  /// Between this one and [other].
  Look towards(Look other, double share) => Look(
    x + (other.x - x) * share,
    y + (other.y - y) * share,
    zoom + (other.zoom - zoom) * share,
  );

  @override
  bool operator ==(Object other) =>
      other is Look && other.x == x && other.y == y && other.zoom == zoom;

  @override
  int get hashCode => Object.hash(x, y, zoom);
}

/// The view of the map, which whoever draws it listens to.
class Camera extends ChangeNotifier {
  Camera([this._look = const Look(0.53, 0.33, 4)]);

  Look _look;
  Size _size = Size.zero;
  EdgeInsets _covered = EdgeInsets.zero;
  Frame? _toFit;

  Look get look => _look;
  set look(Look look) {
    _toFit = null;
    final kept = look.kept;
    if (kept == _look) return;
    _look = kept;
    notifyListeners();
  }

  Size get size => _size;

  /// The size the map has, and how much of it lies under something else.
  void laidOut(Size size, EdgeInsets covered) {
    _size = size;
    _covered = covered;
    final frame = _toFit;
    if (frame == null || size.isEmpty) return;
    _toFit = null;
    _look = _fitting(frame);
  }

  /// What of the view isn't covered.
  Rect get free => _covered.deflateRect(Offset.zero & _size);

  Offset onScreen(double x, double y) => Offset(
    (x - _look.x) * _look.scale + _size.width / 2,
    (y - _look.y) * _look.scale + _size.height / 2,
  );

  (double, double) onMap(Offset point) => (
    _look.x + (point.dx - _size.width / 2) / _look.scale,
    _look.y + (point.dy - _size.height / 2) / _look.scale,
  );

  /// What is in view.
  Frame get frame {
    final (left, top) = onMap(Offset.zero);
    final (right, bottom) = onMap(_size.bottomRight(Offset.zero));
    return Frame(left, top, right, bottom);
  }

  /// The look with the place at [point] kept under it, [by] further zoomed in.
  Look zoomed(double by, Offset point) {
    final (x, y) = onMap(point);
    final zoom = (_look.zoom + by).clamp(Look.least, Look.most);
    final scale = worldSize * math.pow(2, zoom);
    return Look(
      x - (point.dx - _size.width / 2) / scale,
      y - (point.dy - _size.height / 2) / scale,
      zoom,
    ).kept;
  }

  /// The look in which [frame] is whole, in what isn't covered of the view.
  Look? fitting(Frame frame) {
    if (_size.isEmpty) return null;
    return _fitting(frame);
  }

  /// Shows [frame] whole, now or as soon as the map has a size.
  void fit(Frame frame) {
    final fits = fitting(frame);
    if (fits == null) {
      _toFit = frame;
    } else {
      look = fits;
    }
  }

  Look _fitting(Frame frame) {
    const margin = 44.0;
    final width = math.max(80, _size.width - _covered.horizontal - 2 * margin);
    final height = math.max(80, _size.height - _covered.vertical - 2 * margin);
    // Not closer than a block of houses, for a day spent at home.
    const least = 1e-9;
    final scale = math.min(
      width / math.max(least, frame.right - frame.left),
      height / math.max(least, frame.bottom - frame.top),
    );
    final zoom = math.min(16.0, math.log(scale / worldSize) / math.ln2);
    final across = worldSize * math.pow(2, zoom);
    return Look(
      (frame.left + frame.right) / 2 +
          (_covered.right - _covered.left) / 2 / across,
      (frame.top + frame.bottom) / 2 +
          (_covered.bottom - _covered.top) / 2 / across,
      zoom,
    ).kept;
  }
}
