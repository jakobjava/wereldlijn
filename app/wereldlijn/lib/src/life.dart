/// What the app has open: the line, which part of it is looked at, and the time
/// gone back to. It alone changes these (grondwet B3).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';
import 'package:wereldlijn_store/wereldlijn_store.dart';

import 'phone/phone.dart';
import 'places.dart';

class Life extends ChangeNotifier with WidgetsBindingObserver {
  Life(this.places, {TileSource? map, DateTime Function()? clock})
    : settings = Settings(places.settings),
      clock = clock ?? DateTime.now {
    final store = TileStore(Directory('${places.cache.path}/map'));
    _tiles = map == null ? store : null;
    this.map = map ?? store;
    heights = map == null
        ? TileStore.heights(Directory('${places.cache.path}/heights'))
        : null;
    final chosen = settings.read<String>('folder');
    _folder = _at(chosen == null ? places.line : Directory(chosen));
    final look = settings.read<List<Object?>>('look');
    if (look case [final num x, final num y, final num zoom]) {
      camera.look = Look(x.toDouble(), y.toDouble(), zoom.toDouble());
      _placed = true;
    }
  }

  final Places places;
  final Settings settings;
  final DateTime Function() clock;
  late final TileSource map;
  late final TileStore? _tiles;

  /// How high the land is, for the map's hills.
  late final TileStore? heights;
  final Camera camera = Camera();

  late LineFolder _folder;
  void Function() _unwatch = () {};
  StreamSubscription<List<String>>? _lines;
  Timer? _soon;
  Ticker? _replay;
  bool _placed = false;

  /// What was today when the line was last read.
  late Span _dayThen = Span.of(Reach.day, dateOf(clock()));
  bool _reading = false;
  bool _again = false;

  /// Every day there is, in order; and those looked at.
  List<Day> days = const <Day>[];
  List<Day> shown = const <Day>[];
  Map<String, String> failed = const <String, String>{};
  bool ready = false;

  late Span span = Span.of(Reach.day, dateOf(clock()));

  /// The time gone back to, in milliseconds since 1970.
  final ValueNotifier<int?> moment = ValueNotifier<int?>(null);

  /// Where one is, while that is being measured.
  final ValueNotifier<Spot?> now = ValueNotifier<Spot?>(null);

  PhoneStatus? status;

  /// What was measured today, as it goes on.
  List<Stretch> _today = <Stretch>[];

  Directory get folder => _folder.folder;
  bool get replaying => _replay != null;

  LineFolder _at(Directory folder) => LineFolder(
    folder,
    // Each folder has its own, so that none is taken for another's.
    Directory(
      '${places.cache.path}/days/${folder.path.replaceAll(RegExp('[^a-zA-Z0-9]'), '-')}',
    ),
  );

  Future<void> open() async {
    WidgetsBinding.instance.addObserver(this);
    camera.addListener(_remember);
    _unwatch = _folder.watch(refresh);
    _listen();
    await _refresh();
    unawaited(_tiles?.tidy());
    unawaited(heights?.tidy());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _unwatch();
    unawaited(_lines?.cancel());
    _soon?.cancel();
    _replay?.dispose();
    _tiles?.close();
    heights?.close();
    camera.dispose();
    moment.dispose();
    now.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
    if (state == AppLifecycleState.paused) pause();
  }

  Timer? _remembering;

  void _remember() {
    _remembering ??= Timer(const Duration(seconds: 1), () {
      _remembering = null;
      final look = camera.look;
      unawaited(settings.write('look', <double>[look.x, look.y, look.zoom]));
    });
  }

  // ── The line ──────────────────────────────────────────────────────────

  void refresh() => unawaited(_refresh());

  /// Reads what has changed in the folder; one time after another.
  Future<void> _refresh() async {
    if (_reading) {
      _again = true;
      return;
    }
    _reading = true;
    // Who looked at today when it was yesterday looks at today.
    final today = Span.of(Reach.day, dateOf(clock()));
    if (span == _dayThen && today != _dayThen) {
      span = today;
      _placed = false;
    }
    _dayThen = today;
    try {
      final phone = places.phone;
      if (phone != null) {
        await phone.save();
        status = await phone.status();
      }
      final folder = _folder;
      final read = await folder.read(clock());
      if (folder != _folder) {
        _again = true;
        return;
      }
      if (phone != null) _today = folder.measured(dateOf(clock()));
      failed = read.failed;
      _take(read.days);
      ready = true;
    } on FileSystemException catch (error) {
      failed = <String, String>{
        folder.path: error.osError?.message ?? error.message,
      };
      ready = true;
    } finally {
      _reading = false;
    }
    notifyListeners();
    if (_again) {
      _again = false;
      refresh();
    }
  }

  void _take(List<Day> read) {
    final first = !ready;
    days = read;
    // Opens on the last day there is, if today has nothing yet.
    if (first && read.isNotEmpty && !read.any((day) => span.has(day.date))) {
      span = Span.of(Reach.day, read.last.date);
    }
    _show();
    _place();
  }

  /// Brings the first line there is into view.
  void _place() {
    if (_placed || shown.every((day) => day.frame == null)) return;
    _placed = true;
    fit();
  }

  void _show() => shown = <Day>[
    for (final day in days)
      if (span.has(day.date)) day,
  ];

  /// Goes along with the tracker, while the app is looked at.
  void _listen() {
    _lines = places.phone?.lines.listen((lines) {
      for (final line in lines) {
        addLine(_today, line);
      }
      if (lines.any((line) => line.startsWith('s '))) refresh();
      final last = _today.lastOrNull?.fixes.lastOrNull;
      if (last != null) now.value = last.spot;
      // Made anew now and then, not with every step.
      _soon ??= Timer(const Duration(seconds: 3), () {
        _soon = null;
        _remakeToday();
      });
    });
  }

  void _remakeToday() {
    final date = dateOf(clock());
    final measured = <Stretch>[
      for (final stretch in _today)
        if (stretch.fixes.isNotEmpty) stretch,
    ];
    if (measured.isEmpty) return;
    final day = LineFolder.dayOf(
      date,
      measured,
      clock().millisecondsSinceEpoch,
    );
    days = <Day>[
      for (final other in days)
        if (other.date.isBefore(date)) other,
      day,
    ];
    _show();
    _place();
    notifyListeners();
  }

  // ── What is looked at ─────────────────────────────────────────────────

  void look(Span to) {
    if (to == span) return fit();
    pause();
    span = to;
    moment.value = null;
    _show();
    fit();
    notifyListeners();
  }

  /// The one [by] further that has something in it.
  void step(int by) {
    if (days.isEmpty || span.reach == Reach.all) return;
    final others = by > 0
        ? days.where((day) => !day.date.isBefore(span.until))
        : days.reversed.where((day) => day.date.isBefore(span.from));
    final next = others.firstOrNull;
    if (next != null) look(Span.of(span.reach, next.date));
  }

  void ends({required bool last}) {
    if (days.isEmpty) return;
    look(Span.of(span.reach, last ? days.last.date : days.first.date));
  }

  /// The same place in the line, in [reach].
  void reach(Reach reach) => look(
    Span.of(
      reach,
      shown.lastOrNull?.date ?? days.lastOrNull?.date ?? dateOf(clock()),
    ),
  );

  /// Where the map glides to, for the view that shows it.
  void Function(Look)? glide;

  /// Shows all of what is looked at.
  void fit() {
    Frame? all;
    for (final day in shown) {
      final frame = day.frame;
      if (frame != null) all = all?.and(frame) ?? frame;
    }
    if (all == null) return;
    final look = camera.fitting(all);
    final glide = this.glide;
    look == null || glide == null ? camera.fit(all) : glide(look);
  }

  /// Shows all of what is looked at, if any of it lies under something else.
  void uncover() {
    final free = camera.free;
    for (final day in shown) {
      final frame = day.frame;
      if (frame == null) continue;
      if (!free.contains(camera.onScreen(frame.left, frame.top)) ||
          !free.contains(camera.onScreen(frame.right, frame.bottom))) {
        return fit();
      }
    }
  }

  /// Goes to where one is.
  void goToNow() {
    final spot = now.value ?? days.lastOrNull?.pieces.lastOrNull?.last;
    if (spot == null) return;
    final look = Look(spot.x, spot.y, camera.look.zoom.clamp(15, 17));
    glide == null ? camera.look = look : glide!(look);
  }

  // ── Time ──────────────────────────────────────────────────────────────

  int? get since =>
      shown.where((day) => day.pieces.isNotEmpty).firstOrNull?.from;
  int? get until => shown.where((day) => day.pieces.isNotEmpty).lastOrNull?.to;

  void goBackTo(int? time) {
    pause();
    moment.value = time;
  }

  /// To where the part before or after the one gone back to begins.
  void stepMoment(int by) {
    final starts = <int>[
      for (final day in shown)
        for (final piece in day.pieces)
          if (piece is! Leap) piece.from,
    ];
    if (starts.isEmpty) return;
    final at = moment.value ?? (by > 0 ? starts.first - 1 : starts.last + 1);
    final next = by > 0
        ? starts.where((time) => time > at).firstOrNull
        : starts.reversed.where((time) => time < at).firstOrNull;
    if (next != null) goBackTo(next);
  }

  /// How long all of what is looked at takes to be gone again.
  static const Duration replayTakes = Duration(seconds: 20);

  /// Goes the ways looked at again, from the time gone back to: every way at the
  /// same speed-up, and past the stays at once.
  void replay() {
    if (replaying) return pause();
    final ways = <Piece>[
      for (final day in shown)
        for (final piece in day.pieces)
          if (piece is! Stay) piece,
    ];
    if (ways.isEmpty) return;
    final whole = ways.fold(0, (sum, way) => sum + way.lasted);
    final faster = (whole / replayTakes.inMilliseconds).clamp(20.0, 1e9);
    var at = moment.value ?? ways.first.from;
    if (at >= ways.last.to) at = ways.first.from;
    var before = 0;
    moment.value = at;
    final replay = _replay = Ticker((elapsed) {
      final passed = elapsed.inMilliseconds;
      var left = ((passed - before) * faster).round();
      before = passed;
      for (final way in ways) {
        if (way.to <= at) continue;
        if (at < way.from) at = way.from;
        final rest = way.to - at;
        if (left < rest) {
          at += left;
          left = 0;
          break;
        }
        left -= rest;
        at = way.to;
      }
      moment.value = at;
      if (at >= ways.last.to) pause();
    });
    unawaited(replay.start());
    notifyListeners();
  }

  void pause() {
    if (_replay == null) return;
    _replay?.dispose();
    _replay = null;
    notifyListeners();
  }

  // ── What is set ───────────────────────────────────────────────────────

  /// Reads the line from [folder] from now on.
  void chooseFolder(String path) {
    if (path == folder.path || !Directory(path).existsSync()) return;
    unawaited(settings.write('folder', path));
    _unwatch();
    _folder = _at(Directory(path));
    _unwatch = _folder.watch(refresh);
    ready = false;
    refresh();
  }

  /// Turns the tracker on or off, asking for what it can't do without.
  Future<void> record({required bool on}) async {
    final phone = places.phone;
    if (phone == null) return;
    if (on && !(status?.location ?? false)) await phone.ask('location');
    await phone.record(on: on);
    if (!on) now.value = null;
    await _refresh();
  }

  Future<void> ask(String what) async {
    await places.phone?.ask(what);
    await _refresh();
  }
}
