/// Reads a tile of the map: a *vector tile*, in which the roads, waters and
/// names of a square of the Earth are lines, areas and words, laid out as
/// OpenMapTiles does. What the map doesn't show is left out here already.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'town.dart';

/// The kinds of thing drawn on the map, in the order they are.
enum Ground {
  open,
  built,
  field,
  green,
  yard,
  sand,
  rock,
  ice,
  marsh,
  wood,
  pitch,
  water,
  pool,
  stream,
  river,
  building,
  tunnel,
  path,
  service,
  street,
  rail,
  road,
  mainRoad,
  motorway,
  region,
  border;

  bool get isArea => index <= pool.index || this == building;
}

/// The kinds of name, the most important first.
enum Naming {
  country,
  city,
  state,
  town,
  village,
  water,
  station,
  suburb,
  peak,
  road,
  quarter,
  green,
}

/// All of one kind in a tile. Points are from 0 to 1 across the tile, x and y
/// after each other.
class Shapes {
  Shapes(this.points, this.starts, this.boxes, [this.heights]);

  final Float32List points;

  /// Where in [points] each line begins, counted in points; and where the last
  /// ends.
  final Int32List starts;

  /// What each line spans: left, top, right and bottom after each other.
  final Float32List boxes;

  /// How high each is, in metres, if they are buildings.
  final Float32List? heights;
}

/// A name on the map: where in the tile, and for one along a road how long that
/// is straight for, and at what angle.
class Name {
  const Name(
    this.kind,
    this.text,
    this.x,
    this.y,
    this.rank, {
    this.angle = 0,
    this.length = 0,
  });

  final Naming kind;
  final String text;
  final double x;
  final double y;
  final int rank;
  final double angle;
  final double length;
}

class Tile {
  Tile(this.shapes, this.bridges, this.names, [this.townColours]);

  final Map<Ground, Shapes> shapes;

  /// The roads that are on a bridge, which [shapes] doesn't have.
  final Map<Ground, Shapes> bridges;
  final List<Name> names;

  /// The ground between the houses (`town.dart`): its colours, and the picture
  /// whoever draws the tile makes of them.
  final Uint8List? townColours;
  ui.Image? town;

  static final Tile empty = Tile(
    <Ground, Shapes>{},
    <Ground, Shapes>{},
    <Name>[],
  );
}

/// Reads tiles on a thread of its own, one after another, so that the picture
/// never waits for one.
class TileReader {
  SendPort? _to;
  Isolate? _isolate;
  final ReceivePort _from = ReceivePort();
  final Map<int, void Function(Tile)> _waiting = <int, void Function(Tile)>{};
  final List<(int, Uint8List)> _early = <(int, Uint8List)>[];
  int _count = 0;
  bool _begun = false;

  void read(Uint8List bytes, void Function(Tile) done) {
    if (!_begun) _begin();
    final id = _count++;
    _waiting[id] = done;
    final to = _to;
    to == null ? _early.add((id, bytes)) : to.send((id, bytes));
  }

  void _begin() {
    _begun = true;
    _from.listen((message) {
      switch (message) {
        case final SendPort to:
          _to = to;
          _early.forEach(to.send);
          _early.clear();
        case (final int id, final Tile tile):
          _waiting.remove(id)?.call(tile);
      }
    });
    unawaited(
      Isolate.spawn(
        _work,
        _from.sendPort,
      ).then((isolate) => _isolate = isolate),
    );
  }

  static void _work(SendPort to) {
    final from = ReceivePort();
    to.send(from.sendPort);
    from.listen((message) {
      final (id, bytes) = message as (int, Uint8List);
      to.send((id, readTile(bytes)));
    });
  }

  void dispose() {
    _isolate?.kill();
    _from.close();
    _waiting.clear();
  }
}

/// The tile in [bytes]; an empty one if they are none.
Tile readTile(Uint8List bytes) {
  final making = _Making();
  try {
    final fields = _Fields(bytes, 0, bytes.length);
    while (fields.next()) {
      if (fields.number == 3) making.layer(fields.inside);
    }
  } on RangeError {
    return Tile.empty;
  } on FormatException {
    return Tile.empty;
  }
  return making.tile;
}

/// The fields of a message in Google's protocol buffers.
class _Fields {
  _Fields(this.bytes, this.at, this.end);

  final Uint8List bytes;
  int at;
  final int end;

  int number = 0;
  int value = 0;
  int _from = 0;
  int _to = 0;

  bool next() {
    if (at >= end) return false;
    final key = varint();
    number = key >> 3;
    switch (key & 7) {
      case 0:
        value = varint();
      case 1:
        _from = at;
        at = _to = at + 8;
      case 2:
        final length = varint();
        _from = at;
        at = _to = at + length;
      case 5:
        _from = at;
        at = _to = at + 4;
      case _:
        throw const FormatException('No vector tile');
    }
    return true;
  }

  int varint() {
    var result = 0;
    var shift = 0;
    while (true) {
      final byte = bytes[at++];
      result |= (byte & 0x7F) << shift;
      if (byte < 0x80) return result;
      shift += 7;
    }
  }

  _Fields get inside => _Fields(bytes, _from, _to);
  String get text => utf8.decode(
    Uint8List.sublistView(bytes, _from, _to),
    allowMalformed: true,
  );
  double get real {
    final data = ByteData.sublistView(bytes, _from, _to);
    return _to - _from == 4
        ? data.getFloat32(0, Endian.little)
        : data.getFloat64(0, Endian.little);
  }
}

class _Gathered {
  final List<double> points = <double>[];
  final List<int> starts = <int>[0];
  final List<double> boxes = <double>[];
  final List<double> heights = <double>[];

  void add(List<double> line, [double? height]) {
    if (height != null) heights.add(height);
    var (left, top, right, bottom) = (
      double.infinity,
      double.infinity,
      double.negativeInfinity,
      double.negativeInfinity,
    );
    for (var i = 0; i < line.length; i += 2) {
      left = math.min(left, line[i]);
      right = math.max(right, line[i]);
      top = math.min(top, line[i + 1]);
      bottom = math.max(bottom, line[i + 1]);
    }
    points.addAll(line);
    starts.add(points.length ~/ 2);
    boxes.addAll(<double>[left, top, right, bottom]);
  }

  Shapes get shapes => Shapes(
    Float32List.fromList(points),
    Int32List.fromList(starts),
    Float32List.fromList(boxes),
    heights.isEmpty ? null : Float32List.fromList(heights),
  );
}

typedef _Feature = Map<String, Object?>;

class _Making {
  final Map<Ground, _Gathered> _shapes = <Ground, _Gathered>{};
  final Map<Ground, _Gathered> _bridges = <Ground, _Gathered>{};
  final List<Name> _names = <Name>[];

  static Map<Ground, Shapes> _made(
    Map<Ground, _Gathered> gathered,
  ) => <Ground, Shapes>{
    for (final MapEntry(:key, :value) in gathered.entries) key: value.shapes,
  };

  Tile get tile {
    final shapes = _made(_shapes);
    return Tile(shapes, _made(_bridges), _names, townOf(shapes));
  }

  static const Set<String> _shown = <String>{
    'landcover',
    'landuse',
    'water',
    'waterway',
    'building',
    'transportation',
    'boundary',
    'place',
    'water_name',
    'transportation_name',
    'poi',
    'mountain_peak',
  };

  void layer(_Fields fields) {
    var name = '';
    var extent = 4096;
    final keys = <String>[];
    final values = <Object?>[];
    final features = <_Fields>[];
    while (fields.next()) {
      switch (fields.number) {
        case 1:
          name = fields.text;
          if (!_shown.contains(name)) return;
        case 2:
          features.add(fields.inside);
        case 3:
          keys.add(fields.text);
        case 4:
          values.add(_value(fields.inside));
        case 5:
          extent = fields.value;
      }
    }
    for (final feature in features) {
      _feature(name, extent.toDouble(), keys, values, feature);
    }
  }

  static Object? _value(_Fields fields) {
    if (!fields.next()) return null;
    return switch (fields.number) {
      1 => fields.text,
      2 || 3 => fields.real,
      6 => (fields.value >> 1) ^ -(fields.value & 1),
      _ => fields.value,
    };
  }

  void _feature(
    String layer,
    double extent,
    List<String> keys,
    List<Object?> values,
    _Fields fields,
  ) {
    final has = <String, Object?>{};
    var kind = 0;
    _Fields? drawn;
    while (fields.next()) {
      switch (fields.number) {
        case 2:
          final tags = fields.inside;
          while (tags.at < tags.end) {
            has[keys[tags.varint()]] = values[tags.varint()];
          }
        case 3:
          kind = fields.value;
        case 4:
          drawn = fields.inside;
      }
    }
    if (drawn == null) return;
    if (layer == 'place' ||
        layer == 'water_name' ||
        layer == 'transportation_name' ||
        layer == 'poi' ||
        layer == 'mountain_peak') {
      _name(layer, has, _lines(drawn, extent));
      return;
    }
    final ground = _groundOf(layer, has);
    if (ground == null || kind != (ground.isArea ? 3 : 2)) return;
    final bridge = has['brunnel'] == 'bridge' && layer == 'transportation';
    final gathered = (bridge ? _bridges : _shapes)[ground] ??= _Gathered();
    final height = switch (has['render_height']) {
      _ when ground != Ground.building => null,
      final num height => height.toDouble(),
      _ => 6.0,
    };
    for (final line in _lines(drawn, extent)) {
      gathered.add(line, height);
    }
  }

  static Ground? _groundOf(String layer, _Feature has) {
    final of = has['class'];
    switch (layer) {
      case 'landcover':
        return switch (of) {
          'wood' => Ground.wood,
          'grass' => switch (has['subclass']) {
            'allotments' || 'garden' || 'scrub' || 'heath' => Ground.yard,
            _ => Ground.green,
          },
          'farmland' => Ground.field,
          'wetland' => Ground.marsh,
          'sand' => Ground.sand,
          'rock' => Ground.rock,
          'ice' => Ground.ice,
          _ => null,
        };
      case 'landuse':
        return switch (of) {
          'pitch' || 'track' => Ground.pitch,
          'cemetery' || 'playground' || 'kindergarten' || 'zoo' => Ground.yard,
          'quarry' => Ground.rock,
          'residential' ||
          'suburb' ||
          'commercial' ||
          'industrial' ||
          'retail' ||
          'school' ||
          'university' ||
          'college' ||
          'hospital' ||
          'railway' => Ground.built,
          _ => null,
        };
      case 'water':
        if (has['brunnel'] == 'tunnel') return null;
        return of == 'swimming_pool' ? Ground.pool : Ground.water;
      case 'waterway':
        if (has['brunnel'] == 'tunnel') return null;
        return of == 'river' || of == 'canal' ? Ground.river : Ground.stream;
      case 'building':
        return Ground.building;
      case 'boundary':
        final level = has['admin_level'];
        if (level is! int || level > 4 || has['maritime'] == 1) return null;
        return level <= 2 ? Ground.border : Ground.region;
    }
    final tunnel = has['brunnel'] == 'tunnel';
    // The ways on and off a road are no more than a street.
    if (has['ramp'] == 1 && !tunnel) return Ground.street;
    return switch (of) {
      'path' || 'track' => tunnel ? null : Ground.path,
      'rail' || 'transit' => tunnel ? null : Ground.rail,
      'motorway' => tunnel ? Ground.tunnel : Ground.motorway,
      'trunk' || 'primary' => tunnel ? Ground.tunnel : Ground.mainRoad,
      'secondary' || 'tertiary' => tunnel ? Ground.tunnel : Ground.road,
      'minor' || 'busway' => tunnel ? Ground.tunnel : Ground.street,
      'service' => tunnel ? null : Ground.service,
      _ => null,
    };
  }

  void _name(String layer, _Feature has, List<List<double>> lines) {
    if (lines.isEmpty) return;
    final text = has['name:latin'] ?? has['name'];
    if (text is! String || text.isEmpty) return;
    final rank = has['rank'];
    final of = has['class'];
    final kind = switch (layer) {
      'place' => switch (of) {
        'country' => Naming.country,
        'state' || 'province' => Naming.state,
        'city' => Naming.city,
        'town' => Naming.town,
        'village' || 'hamlet' || 'island' => Naming.village,
        'suburb' || 'borough' => Naming.suburb,
        'quarter' || 'neighbourhood' => Naming.quarter,
        _ => null,
      },
      'water_name' => Naming.water,
      'mountain_peak' => of == 'peak' || of == 'volcano' ? Naming.peak : null,
      'poi' => switch (of) {
        'railway' when has['subclass'] != 'tram_stop' => Naming.station,
        'park' || 'cemetery' || 'zoo' => Naming.green,
        _ => null,
      },
      _ => of == 'path' || of == 'service' ? null : Naming.road,
    };
    if (kind == null) return;
    final order = rank is int ? rank : 20;
    if (kind != Naming.road) {
      final line = lines.first;
      final middle = line.length ~/ 4 * 2;
      final high = has['ele'];
      final whole = kind == Naming.peak && high is num
          ? '$text\n${high.round()} m'
          : text;
      _names.add(Name(kind, whole, line[middle], line[middle + 1], order));
      return;
    }
    for (final line in lines) {
      final straight = _straight(line);
      if (straight == null) continue;
      final (x, y, angle, length) = straight;
      _names.add(Name(kind, text, x, y, order, angle: angle, length: length));
    }
  }

  /// The longest part of [line] that is as good as straight: its middle, its
  /// angle, and its length.
  static (double, double, double, double)? _straight(List<double> line) {
    var best = 0.0;
    var from = 0;
    var to = 0;
    var begun = 0;
    for (var i = 2; i + 1 < line.length; i += 2) {
      final angle = math.atan2(
        line[begun + 3] - line[begun + 1],
        line[begun + 2] - line[begun],
      );
      final now = math.atan2(line[i + 1] - line[i - 1], line[i] - line[i - 2]);
      if (math.cos(now - angle) < 0.97) begun = i - 2;
      final dx = line[i] - line[begun];
      final dy = line[i + 1] - line[begun + 1];
      final length = math.sqrt(dx * dx + dy * dy);
      if (length > best) (best, from, to) = (length, begun, i);
    }
    if (best < 0.02) return null;
    var angle = math.atan2(
      line[to + 1] - line[from + 1],
      line[to] - line[from],
    );
    // Never upside down.
    if (angle > math.pi / 2) angle -= math.pi;
    if (angle < -math.pi / 2) angle += math.pi;
    return (
      (line[from] + line[to]) / 2,
      (line[from + 1] + line[to + 1]) / 2,
      angle,
      best,
    );
  }

  /// What is drawn: each line or ring as points from 0 to 1.
  static List<List<double>> _lines(_Fields drawn, double extent) {
    final lines = <List<double>>[];
    var line = <double>[];
    var x = 0;
    var y = 0;
    int step() {
      final value = drawn.varint();
      return (value >> 1) ^ -(value & 1);
    }

    while (drawn.at < drawn.end) {
      final command = drawn.varint();
      final count = command >> 3;
      switch (command & 7) {
        case 1:
          for (var i = 0; i < count; i++) {
            if (line.isNotEmpty) lines.add(line);
            x += step();
            y += step();
            line = <double>[x / extent, y / extent];
          }
        case 2:
          for (var i = 0; i < count; i++) {
            x += step();
            y += step();
            line
              ..add(x / extent)
              ..add(y / extent);
          }
        case 7:
          line
            ..add(line[0])
            ..add(line[1]);
        case _:
          throw const FormatException('No vector tile');
      }
    }
    if (line.isNotEmpty) lines.add(line);
    return lines;
  }
}
