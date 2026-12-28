/// The map with the line on it, which goes along with a hand: dragged, thrown,
/// pinched, or scrolled into.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';

import 'camera.dart';
import 'cell.dart';
import 'ground_painter.dart';
import 'line_painter.dart';
import 'names.dart';
import 'palette.dart';
import 'relief.dart';
import 'texture.dart';
import 'tile.dart';
import 'town.dart';

class MapView extends StatefulWidget {
  const MapView({
    required this.camera,
    required this.source,
    this.heights,
    required this.past,
    required this.days,
    required this.moment,
    required this.now,
    this.covered = EdgeInsets.zero,
    this.onTap,
    super.key,
  });

  final Camera camera;
  final TileSource source;

  /// How high the land is; without it all of it is flat.
  final TileSource? heights;

  /// Every day there is, which are drawn faint; and those looked at.
  final List<Day> past;
  final List<Day> days;
  final ValueNotifier<int?> moment;

  /// Where one is, while that is being measured.
  final ValueNotifier<Spot?> now;

  /// What of it lies under something else.
  final EdgeInsets covered;

  /// A press: on the time one was there, if it was on what is looked at.
  final void Function(int? time)? onTap;

  @override
  State<MapView> createState() => MapViewState();
}

class MapViewState extends State<MapView> with TickerProviderStateMixin {
  final _Ground _ground = _Ground();
  late final AnimationController _glide = AnimationController(vsync: this);
  late final AnimationController _thrown = AnimationController.unbounded(
    vsync: this,
  );
  VoidCallback? _gliding;
  VoidCallback? _throwing;
  double _pinched = 1;

  @override
  void initState() {
    super.initState();
    _ground
      ..source = widget.source
      ..heights = widget.heights
      ..setPast(widget.past, widget.days);
    widget.camera.addListener(_moved);
  }

  @override
  void didUpdateWidget(MapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.camera != widget.camera) {
      old.camera.removeListener(_moved);
      widget.camera.addListener(_moved);
    }
    _ground
      ..source = widget.source
      ..heights = widget.heights;
    if (!identical(old.past, widget.past) ||
        !identical(old.days, widget.days) &&
            (isMany(old.days) || isMany(widget.days))) {
      _ground.setPast(widget.past, widget.days);
    }
  }

  @override
  void dispose() {
    widget.camera.removeListener(_moved);
    _glide.dispose();
    _thrown.dispose();
    _ground.dispose();
    super.dispose();
  }

  void _moved() => _ground.look(widget.camera);

  /// Goes to [look]; at once if the system asks for no movement, or if it is so
  /// far that there is nothing to follow on the way.
  void glideTo(Look look) {
    _stop();
    final camera = widget.camera;
    final from = camera.look;
    final far =
        camera.onScreen(look.x, look.y) - camera.onScreen(from.x, from.y);
    if (MediaQuery.disableAnimationsOf(context) ||
        far.distance > 3 * camera.size.longestSide ||
        (look.zoom - from.zoom).abs() > 4) {
      camera.look = look;
      return;
    }
    void go() =>
        camera.look = from.towards(look, Motion.ease.transform(_glide.value));
    _gliding = go;
    _glide
      ..value = 0
      ..addListener(go);
    unawaited(_glide.animateTo(1, duration: Motion.arrive));
  }

  /// Goes [by] closer, round [point] or the middle.
  void zoom(double by, [Offset? point]) => glideTo(
    widget.camera.zoomed(by, point ?? widget.camera.size.center(Offset.zero)),
  );

  /// Goes on by [by] of the view.
  void pan(Offset by) {
    final size = widget.camera.size;
    final look = widget.camera.look;
    glideTo(
      Look(
        look.x + by.dx * size.width / look.scale,
        look.y + by.dy * size.height / look.scale,
        look.zoom,
      ),
    );
  }

  void _stop() {
    _glide.stop();
    _thrown.stop();
    if (_gliding case final go?) _glide.removeListener(go);
    if (_throwing case final go?) _thrown.removeListener(go);
    _gliding = _throwing = null;
  }

  void _drag(Offset by) {
    final look = widget.camera.look;
    widget.camera.look = Look(
      look.x - by.dx / look.scale,
      look.y - by.dy / look.scale,
      look.zoom,
    );
  }

  void _began(ScaleStartDetails details) {
    _stop();
    _pinched = 1;
  }

  void _went(ScaleUpdateDetails details) {
    _drag(details.focalPointDelta);
    if (details.scale == _pinched) return;
    widget.camera.look = widget.camera.zoomed(
      math.log(details.scale / _pinched) / math.ln2,
      details.localFocalPoint,
    );
    _pinched = details.scale;
  }

  void _ended(ScaleEndDetails details) {
    final speed = details.velocity.pixelsPerSecond;
    if (speed.distance < 120 || MediaQuery.disableAnimationsOf(context)) return;
    // It goes on as a list does, slowing down.
    final way = speed / speed.distance;
    var gone = 0.0;
    void go() {
      _drag(way * (_thrown.value - gone));
      gone = _thrown.value;
    }

    _throwing = go;
    _thrown
      ..value = 0
      ..addListener(go);
    unawaited(
      _thrown.animateWith(
        FrictionSimulation(0.05, 0, math.min(4000, speed.distance)),
      ),
    );
  }

  void _signal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final by = -(event as PointerScrollEvent).scrollDelta.dy / 240;
      if (by == 0) return;
      _stop();
      widget.camera.look = widget.camera.zoomed(by, event.localPosition);
    });
  }

  void _tapped(TapUpDetails details) =>
      widget.onTap?.call(timeAt(details.localPosition));

  /// When one was at [point], within a finger's width, on what is looked at.
  int? timeAt(Offset point) {
    const near = 24.0;
    var best = near;
    int? time;
    void look(Offset from, Offset to, int begun, int ended) {
      final along = to - from;
      final length = along.distanceSquared;
      final share = length == 0
          ? 0.0
          : (((point - from).dx * along.dx + (point - from).dy * along.dy) /
                    length)
                .clamp(0.0, 1.0);
      final off = (from + along * share - point).distance;
      if (off >= best) return;
      best = off;
      time = (begun + (ended - begun) * share).round();
    }

    Offset at(double x, double y) => widget.camera.onScreen(x, y);
    for (final day in widget.days) {
      for (final piece in day.pieces) {
        if (piece is Way) {
          final track = piece.track;
          var from = at(track.xs[0], track.ys[0]);
          for (var i = 1; i < track.length; i++) {
            final to = at(track.xs[i], track.ys[i]);
            look(from, to, track.times[i - 1], track.times[i]);
            from = to;
          }
        } else {
          look(
            at(piece.first.x, piece.first.y),
            at(piece.last.x, piece.last.y),
            piece.from,
            piece is Stay ? piece.from : piece.to,
          );
        }
      }
    }
    return time;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      widget.camera.laidOut(constraints.biggest, widget.covered);
      _ground
        ..sharp = math.min(2.25, MediaQuery.devicePixelRatioOf(context))
        ..still = MediaQuery.disableAnimationsOf(context)
        ..look(widget.camera);
      return Listener(
        onPointerSignal: _signal,
        onPointerDown: (_) => _stop(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: _began,
          onScaleUpdate: _went,
          onScaleEnd: _ended,
          onTapUp: _tapped,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              RepaintBoundary(
                child: CustomPaint(
                  painter: _GroundPainter(
                    widget.camera,
                    _ground,
                    MediaQuery.devicePixelRatioOf(context),
                  ),
                ),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  painter: LinePainter(
                    widget.camera,
                    widget.days,
                    widget.moment,
                  ),
                ),
              ),
              // The names lie over the line, to be read on it as well.
              RepaintBoundary(
                child: CustomPaint(
                  painter: _NamesPainter(widget.camera, _ground),
                ),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  painter: PlacesPainter(
                    widget.camera,
                    widget.days,
                    widget.moment,
                    widget.now,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Whether the shade of the hills is here, on its way, or can't be had now.
enum _Hills { here, coming, lost }

/// A cell being drawn, a step at a time.
class _Job {
  _Job(this.cell, this.recorder, this.steps, this.done);

  final Cell cell;
  final ui.PictureRecorder recorder;
  final Iterator<void> steps;
  final void Function(ui.Picture) done;
}

/// The ground: its tiles, and the cells drawn of them, kept as pictures. A cell is
/// drawn once for each whole zoom, and comes in softly.
class _Ground extends ChangeNotifier {
  TileSource? source;
  TileSource? heights;

  /// How many pixels of the screen there are to a logical one.
  double sharp = 1;

  /// Whether nothing is to move by itself.
  bool still = false;

  final TileReader _reader = TileReader();
  final Names names = Names();
  Textures? _textures;

  /// The shade of the hills in a tile; null while it is on its way. Those there is
  /// none of are in [_flat].
  final LinkedHashMap<(int, int, int), ui.Image?> _reliefs =
      LinkedHashMap<(int, int, int), ui.Image?>();
  final Set<(int, int, int)> _flat = <(int, int, int)>{};

  /// And those that couldn't be had, until they are asked for again.
  final Set<(int, int, int)> _lost = <(int, int, int)>{};

  /// When the hills were first waited for, which is not done for long.
  final Stopwatch _waited = Stopwatch();

  /// The tiles read, the last used last; null for one that is on its way.
  final LinkedHashMap<(int, int, int), Tile?> _tiles =
      LinkedHashMap<(int, int, int), Tile?>();

  /// Those that couldn't be had, until they are asked for again.
  final Set<(int, int, int)> _failed = <(int, int, int)>{};
  final LinkedHashMap<Cell, _Picture> _cells = LinkedHashMap<Cell, _Picture>();

  /// The cell worked on, and those the engine makes pictures of.
  _Job? _job;
  final Set<Cell> _drawing = <Cell>{};

  /// The cells in view, and those round it, which may come into it next.
  List<Cell> _wanted = const <Cell>[];
  List<Cell> _beside = const <Cell>[];

  /// The same land in a few large cells, drawn before all others: however fast one
  /// moves, there is always something to see.
  List<Cell> _base = const <Cell>[];
  List<Track> _past = const <Track>[];
  Set<Track> _strong = const <Track>{};
  List<Frame> _frames = const <Frame>[];
  int _pastVersion = 0;
  Camera? _camera;
  Look? _namesAt;
  bool _namesOld = true;
  Timer? _retry;
  Timer? _patience;
  Timer? _rest;
  bool _planned = false;
  bool _gone = false;

  final Stopwatch _clock = Stopwatch()..start();
  int _movedAt = -1000;
  double _lastZoom = 0;

  /// Whether one is zooming so fast that what is drawn now is of no use soon.
  bool _rushing = false;

  /// How long after a tile couldn't be had it is asked for again.
  static const Duration tryAgain = Duration(seconds: 20);

  /// How much memory the pictures may take, in bytes.
  static const int _most = 130 * 1000 * 1000;

  /// How long a cell takes to come in, in milliseconds.
  static const int _coming = 220;

  /// How much finer than the screen a cell is drawn, as it is enlarged a little
  /// before the next takes its place.
  static const double _finer = 1.15;

  /// Has [days] drawn into the map: faint, but for those [shown] if they are too
  /// many to be a line each.
  void setPast(List<Day> days, List<Day> shown) {
    _past = <Track>[
      for (final day in days)
        for (final way in day.ways) way.track,
    ];
    _strong = <Track>{
      if (isMany(shown))
        for (final day in shown)
          for (final way in day.ways) way.track,
    };
    _frames = <Frame>[for (final track in _past) _frameOf(track)];
    _pastVersion++;
    _plan();
  }

  static Frame _frameOf(Track track) {
    final Float64List xs = track.xs;
    final Float64List ys = track.ys;
    return Frame(
      xs.reduce(math.min),
      ys.reduce(math.min),
      xs.reduce(math.max),
      ys.reduce(math.max),
    );
  }

  /// Sees to it that what [camera] shows gets drawn.
  void look(Camera camera) {
    _camera = camera;
    if (camera.size.isEmpty) return;
    final zoom = camera.look.zoom;
    final now = _clock.elapsedMilliseconds;
    final speed = (zoom - _lastZoom).abs() / math.max(4, now - _movedAt) * 1000;
    _rushing = now - _movedAt < 200 && speed > 1.2;
    _movedAt = now;
    _lastZoom = zoom;
    _rest?.cancel();
    _rest = Timer(const Duration(milliseconds: 130), () {
      _rushing = false;
      _plan();
    });
    // Cells are twice as many each way as at the zoom they are for.
    final level = (zoom + 0.4).floor() + 1;
    _wanted = _cellsIn(camera, level, 0);
    _base = _cellsIn(camera, math.max(0, level - 3), 1);
    final all = _cellsIn(camera, level, 1);
    final seen = _wanted.toSet();
    _beside = <Cell>[
      for (final cell in all)
        if (!seen.contains(cell)) cell,
    ];
    final last = _namesAt;
    if (last == null ||
        (last.zoom - zoom).abs() > 0.25 ||
        Offset(last.x - camera.look.x, last.y - camera.look.y).distance *
                camera.look.scale >
            160) {
      _namesOld = true;
    }
    _plan();
  }

  /// The cells in view and [more] beside it, those in the middle first.
  static List<Cell> _cellsIn(Camera camera, int zoom, int more) {
    final count = 1 << zoom;
    final frame = camera.frame;
    final (midX, midY) = (camera.look.x * count, camera.look.y * count);
    int kept(double at, int by) =>
        ((at * count).floor() + by).clamp(0, count - 1);
    final cells = <Cell>[
      for (var y = kept(frame.top, -more); y <= kept(frame.bottom, more); y++)
        for (var x = kept(frame.left, -more); x <= kept(frame.right, more); x++)
          (zoom: zoom, x: x, y: y),
    ];
    double far(Cell cell) =>
        (cell.x + 0.5 - midX).abs() + (cell.y + 0.5 - midY).abs();
    return cells..sort((a, b) => far(a).compareTo(far(b)));
  }

  /// Works on it after this frame, for a few milliseconds, so that none is late.
  void _plan() {
    if (_planned || _gone) return;
    _planned = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _planned = false;
        if (!_gone) _work();
      })
      ..ensureVisualUpdate();
  }

  void _work() {
    final camera = _camera;
    if (camera == null) return;
    for (final cell in _base.followedBy(_wanted)) {
      _fetch(tileOf(cell));
    }
    final moving = _clock.elapsedMilliseconds - _movedAt < 100;
    // Even while one zooms fast, names mustn't end up on top of one another.
    final last = _namesAt;
    final off = last == null ? 9.0 : (last.zoom - camera.look.zoom).abs();
    if (_namesOld && (!_rushing || off > 0.4)) {
      _namesOld = false;
      _namesAt = camera.look;
      names.place(camera, _tilesInView());
      notifyListeners();
    }
    // A few at a time: the soft edge of a name takes the engine a while.
    if (names.prepare(sharp, moving ? 3 : 8)) {
      notifyListeners();
      _plan();
    }
    final watch = Stopwatch()..start();
    final most = moving ? 4500 : 7000;
    while (watch.elapsedMicroseconds < most) {
      final job = _job ??= _next(moving: moving);
      if (job == null) return;
      if (job.steps.moveNext()) continue;
      _job = null;
      job.done(job.recorder.endRecording());
    }
    _plan();
  }

  /// The next cell to draw, if there is one, and the engine has time for it.
  _Job? _next({required bool moving}) {
    if (_drawing.length >= (moving ? 3 : 5)) return null;
    for (final cell in _base) {
      if (_cells.containsKey(cell)) continue;
      final job = _jobFor(cell);
      if (job != null) return job;
    }
    for (final cell in _wanted) {
      if (_rushing && _isCovered(cell)) continue;
      final job = _jobFor(cell);
      if (job != null) return job;
    }
    if (_rushing || _drawing.isNotEmpty) return null;
    for (final cell in _beside) {
      _fetch(tileOf(cell));
      final job = _jobFor(cell);
      if (job != null) return job;
    }
    return null;
  }

  /// Whether another cell shows what [cell] would, a little less sharply.
  bool _isCovered(Cell cell) {
    for (var up = 0; up <= 1 && up <= cell.zoom; up++) {
      final above = (zoom: cell.zoom - up, x: cell.x >> up, y: cell.y >> up);
      if (_cells.containsKey(above)) return true;
    }
    return _cells.containsKey((
      zoom: cell.zoom + 1,
      x: cell.x * 2,
      y: cell.y * 2,
    ));
  }

  _Job? _jobFor(Cell cell) {
    if (_drawing.contains(cell)) return null;
    final had = _cells[cell];
    final key = tileOf(cell);
    final tile = _tiles[key];
    final current =
        had != null &&
        had.past == _pastVersion &&
        had.sharp == sharp &&
        (had.whole || tile == null) &&
        (had.shaded || _reliefOf(cell).$2 != _Hills.here);
    if (current) return null;
    // Until its tile is there, what is near it stands in for it.
    if (tile == null && !_failed.contains(key)) return null;
    final (shade, hills) = _reliefOf(cell);
    if (hills == _Hills.coming) {
      if (had != null) return null;
      if (!_waited.isRunning) {
        _waited.start();
        _patience = Timer(const Duration(milliseconds: 700), _plan);
      }
      if (_waited.elapsedMilliseconds < 700) return null;
    }
    return _draw(cell, tile, shade, shaded: hills == _Hills.here);
  }

  Iterable<(Tile, double, double, double)> _tilesInView() sync* {
    final seen = <(int, int, int)>{};
    for (final cell in _wanted) {
      final key = tileOf(cell);
      if (!seen.add(key)) continue;
      final tile = _tiles[key];
      if (tile == null) continue;
      final across = 1 / (1 << key.$1);
      yield (tile, key.$2 * across, key.$3 * across, across);
    }
  }

  void _fetch((int, int, int) key) {
    if (_tiles.containsKey(key)) {
      final tile = _tiles.remove(key);
      _tiles[key] = tile;
      return;
    }
    if (_failed.contains(key)) return;
    final source = this.source;
    if (source == null) return;
    _tiles[key] = null;
    unawaited(
      source.tile(key.$1, key.$2, key.$3).then((bytes) {
        if (_gone) return;
        if (bytes == null) {
          _tiles.remove(key);
          _failed.add(key);
          _tryLater();
          _plan();
          return;
        }
        _reader.read(bytes, (tile) => _keep(key, tile));
      }),
    );
  }

  void _keep((int, int, int) key, Tile tile) {
    void keep() {
      if (_gone) return;
      _tiles[key] = tile;
      // All that is in view and round it, and some more.
      final most = 40 + _base.length + _wanted.length + _beside.length;
      while (_tiles.length > most) {
        _tiles.remove(_tiles.keys.first);
      }
      _namesOld = true;
      _plan();
    }

    final colours = tile.townColours;
    if (colours == null) {
      keep();
      return;
    }
    ui.decodeImageFromPixels(
      colours,
      townSide,
      townSide,
      ui.PixelFormat.rgba8888,
      (image) {
        tile.town = image;
        keep();
      },
    );
  }

  /// The hills under [cell]: their shade, if there is any, and how it is with them.
  /// Where the finest isn't had, a coarser one is enlarged.
  (Shade?, _Hills) _reliefOf(Cell cell) {
    final heights = this.heights;
    if (heights == null) return (null, _Hills.here);
    final first = cell.zoom - (cell.zoom - 1).clamp(0, deepestTile);
    for (var up = first; up <= math.min(cell.zoom, first + 4); up++) {
      final key = (cell.zoom - up, cell.x >> up, cell.y >> up);
      if (_lost.contains(key)) return (null, _Hills.lost);
      if (_flat.contains(key)) continue;
      final relief = _reliefs.remove(key);
      _reliefs[key] = relief;
      if (relief == null) {
        _fetchRelief(heights, key);
        return (null, _Hills.coming);
      }
      final part = relief.width / (1 << up);
      final at = Offset(
        (cell.x - (key.$2 << up)) * part,
        (cell.y - (key.$3 << up)) * part,
      );
      return ((relief, at & Size.square(part)), _Hills.here);
    }
    return (null, _Hills.here);
  }

  final Set<(int, int, int)> _asked = <(int, int, int)>{};

  void _fetchRelief(TileSource heights, (int, int, int) key) {
    if (!_asked.add(key)) return;
    Future<ui.Image?> get() async {
      final bytes = await heights.tile(key.$1, key.$2, key.$3);
      if (bytes == null) {
        _lost.add(key);
        _tryLater();
      }
      if (bytes == null || bytes.isEmpty || _gone) return null;
      return reliefOf(bytes, key.$1, key.$3);
    }

    unawaited(
      get().then((image) {
        _asked.remove(key);
        if (_gone) {
          image?.dispose();
          return;
        }
        if (image == null) {
          _reliefs.remove(key);
          if (!_lost.contains(key)) _flat.add(key);
        } else {
          _reliefs[key] = image;
          while (_reliefs.length > 50) {
            _reliefs.remove(_reliefs.keys.first)?.dispose();
          }
        }
        _plan();
      }),
    );
  }

  /// Tried again by itself: one may have come out of a tunnel.
  void _tryLater() => _retry ??= _gone
      ? null
      : Timer(tryAgain, () {
          _retry = null;
          _failed.clear();
          _lost.clear();
          _plan();
        });

  _Job _draw(Cell cell, Tile? tile, Shade? shade, {required bool shaded}) {
    final fine = sharp * _finer;
    final pixels = (cellSize * fine).round();
    if (_textures?.sharp != fine) {
      _textures?.dispose();
      _textures = Textures(fine);
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(pixels / cellSize)
      ..clipRect(Offset.zero & const Size.square(cellSize));
    final (past, sharpness) = (_pastVersion, sharp);
    return _Job(cell, recorder, _steps(canvas, cell, tile, shade).iterator, (
      picture,
    ) {
      _drawing.add(cell);
      unawaited(
        picture.toImage(pixels, pixels).then((image) {
          picture.dispose();
          _drawing.remove(cell);
          if (_gone) {
            image.dispose();
            return;
          }
          final had = _cells.remove(cell);
          had?.below?.dispose();
          _cells[cell] = _Picture(
            image,
            below: had?.image,
            past: past,
            sharp: sharpness,
            whole: tile != null,
            shaded: shaded,
            born: still ? -_coming : _clock.elapsedMilliseconds,
          );
          _forget();
          notifyListeners();
          _plan();
        }),
      );
    });
  }

  Iterable<void> _steps(
    Canvas canvas,
    Cell cell,
    Tile? tile,
    Shade? shade,
  ) sync* {
    yield* groundSteps(
      canvas,
      cell,
      cellSize,
      tile,
      textures: _textures,
      shade: shade,
    );
    yield null;
    final frame = frameOf(cell);
    final here = <Track>[
      for (var i = 0; i < _past.length; i++)
        if (_frames[i].touches(frame)) _past[i],
    ];
    if (here.isEmpty) return;
    paintPast(
      canvas,
      cell,
      cellSize,
      here.where((track) => !_strong.contains(track)),
    );
    if (_strong.isEmpty) return;
    yield null;
    paintMany(canvas, cell, cellSize, here.where(_strong.contains));
  }

  void _forget() {
    var bytes = 0;
    for (final picture in _cells.values) {
      bytes += picture.image.width * picture.image.height * 4;
    }
    if (bytes <= _most) return;
    final kept = <Cell>{..._base, ..._wanted, ..._beside};
    for (final cell in _cells.keys.toList()) {
      if (bytes <= _most) return;
      if (kept.contains(cell)) continue;
      final picture = _cells.remove(cell)!;
      bytes -= picture.image.width * picture.image.height * 4;
      picture.dispose();
    }
  }

  void paint(Canvas canvas, Camera camera, double ratio) {
    canvas.drawRect(Offset.zero & camera.size, Paint()..color = MapTones.open);
    final now = _clock.elapsedMilliseconds;
    double shown(Cell cell) {
      final born = _cells[cell]?.born;
      return born == null ? 0 : ((now - born) / _coming).clamp(0.0, 1.0);
    }

    // Whatever there is of other zooms, under what isn't there yet or not wholly:
    // the coarsest first.
    final under = <Cell>{};
    var soft = false;
    for (final cell in _wanted) {
      final share = shown(cell);
      if (share == 1) continue;
      if (share > 0) soft = true;
      for (var up = 1; up <= math.min(6, cell.zoom); up++) {
        final above = (zoom: cell.zoom - up, x: cell.x >> up, y: cell.y >> up);
        if (!_cells.containsKey(above)) continue;
        under.add(above);
        break;
      }
      for (var down = 1; down <= 2; down++) {
        for (var y = 0; y < 1 << down; y++) {
          for (var x = 0; x < 1 << down; x++) {
            final below = (
              zoom: cell.zoom + down,
              x: (cell.x << down) + x,
              y: (cell.y << down) + y,
            );
            if (_cells.containsKey(below)) under.add(below);
          }
        }
      }
    }
    for (final cell
        in under.toList()..sort((a, b) => a.zoom.compareTo(b.zoom))) {
      _paintCell(canvas, camera, ratio, cell, 1);
    }
    for (final cell in _wanted) {
      final share = shown(cell);
      if (_cells.containsKey(cell)) {
        _paintCell(canvas, camera, ratio, cell, share);
      }
    }
    if (soft) {
      SchedulerBinding.instance
        ..addPostFrameCallback((_) {
          if (!_gone) notifyListeners();
        })
        ..ensureVisualUpdate();
    }
  }

  void _paintCell(
    Canvas canvas,
    Camera camera,
    double ratio,
    Cell cell,
    double share,
  ) {
    final picture = _cells.remove(cell)!;
    // Used last, so forgotten last.
    _cells[cell] = picture;
    final frame = frameOf(cell);
    // On whole pixels of the screen, so that no seam shows between two.
    double whole(double at) => (at * ratio).roundToDouble() / ratio;
    final from = camera.onScreen(frame.left, frame.top);
    final to = camera.onScreen(frame.right, frame.bottom);
    final where = Rect.fromLTRB(
      whole(from.dx),
      whole(from.dy),
      whole(to.dx),
      whole(to.dy),
    );
    void draw(ui.Image image, double share) => canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      where,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(0, 0, 0, share),
    );
    if (picture.below case final below?) {
      if (share < 1) {
        draw(below, 1);
      } else {
        picture.below = null;
        // Not before this frame is drawn.
        SchedulerBinding.instance.addPostFrameCallback((_) => below.dispose());
      }
    }
    draw(picture.image, share);
  }

  @override
  void dispose() {
    _gone = true;
    _retry?.cancel();
    _patience?.cancel();
    _rest?.cancel();
    _job?.recorder.endRecording().dispose();
    _textures?.dispose();
    for (final relief in _reliefs.values) {
      relief?.dispose();
    }
    _reader.dispose();
    names.dispose();
    for (final picture in _cells.values) {
      picture.dispose();
    }
    super.dispose();
  }
}

class _Picture {
  _Picture(
    this.image, {
    required this.below,
    required this.past,
    required this.sharp,
    required this.whole,
    required this.shaded,
    required this.born,
  });

  final ui.Image image;

  /// What it takes the place of, until it has come in.
  ui.Image? below;
  final int past;
  final double sharp;

  /// Whether its tile was there when it was drawn.
  final bool whole;

  /// Whether it has its hills, or there are none to be had.
  final bool shaded;

  /// When it was made, by the ground's clock.
  final int born;

  void dispose() {
    image.dispose();
    below?.dispose();
  }
}

class _GroundPainter extends CustomPainter {
  _GroundPainter(this.camera, this.ground, this.ratio)
    : super(repaint: Listenable.merge(<Listenable>[camera, ground]));

  final Camera camera;
  final _Ground ground;
  final double ratio;

  @override
  void paint(Canvas canvas, Size size) => ground.paint(canvas, camera, ratio);

  @override
  bool shouldRepaint(_GroundPainter old) =>
      old.camera != camera || old.ground != ground || old.ratio != ratio;
}

class _NamesPainter extends CustomPainter {
  _NamesPainter(this.camera, this.ground)
    : super(repaint: Listenable.merge(<Listenable>[camera, ground]));

  final Camera camera;
  final _Ground ground;

  @override
  void paint(Canvas canvas, Size size) => ground.names.paint(canvas, camera);

  @override
  bool shouldRepaint(_NamesPainter old) =>
      old.camera != camera || old.ground != ground;
}
