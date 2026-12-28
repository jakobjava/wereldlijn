/// The folder and the map's tiles, with made-up files and a map of its own.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:wereldlijn_store/wereldlijn_store.dart';

String _gpx(DateTime date, {int points = 60, double lat = 52}) {
  final from = DateTime(date.year, date.month, date.day, 9).toUtc();
  final all = <String>[
    for (var i = 0; i < points; i++)
      '<trkpt lat="${lat + i * 0.0001}" lon="13"><time>'
          '${from.add(Duration(seconds: i * 10)).toIso8601String()}</time></trkpt>',
  ];
  return '<gpx><trk><trkseg>${all.join()}</trkseg></trk></gpx>';
}

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('wereldlijn'));
  tearDown(() => temp.deleteSync(recursive: true));

  group('The folder', () {
    late LineFolder folder;
    final now = DateTime(2026, 12, 28, 20);
    File day(String name) =>
        File('${temp.path}/line/lines/2026/$name')..createSync(recursive: true);

    setUp(() {
      folder = LineFolder(
        Directory('${temp.path}/line'),
        Directory('${temp.path}/made'),
      );
    });

    test('that isn’t there has no days', () async {
      expect((await folder.read(now)).days, isEmpty);
    });

    test('gives its days in order, and passes other files by', () async {
      day('2026-12-28.gpx').writeAsStringSync(_gpx(DateTime.utc(2026, 12, 28)));
      day('2026-12-02.gpx').writeAsStringSync(_gpx(DateTime.utc(2026, 12, 2)));
      day('.2026-12-02.gpx.part').writeAsStringSync('half');
      day('2026-12-02.sync-conflict-1.gpx').writeAsStringSync('other');
      final read = await folder.read(now);
      expect(read.days.map((day) => day.date.day), <int>[2, 28]);
      expect(read.failed, isEmpty);
    });

    test('puts two files of a day together', () async {
      final date = DateTime.utc(2026, 12, 2);
      day('2026-12-02.gpx').writeAsStringSync(_gpx(date));
      day('2026-12-02-2.gpx').writeAsStringSync(_gpx(date, lat: 52.1));
      final read = await folder.read(now);
      expect(read.days.single.ways, hasLength(2));
    });

    test('says which file is spoilt, and shows the rest', () async {
      day('2026-12-02.gpx').writeAsStringSync(_gpx(DateTime.utc(2026, 12, 2)));
      day('2026-12-03.gpx').writeAsStringSync('<gpx><trk>');
      final read = await folder.read(now);
      expect(read.days, hasLength(1));
      expect(read.failed.values.single, 'The file was cut short');
    });

    test('reads a changed file again, and else what it made before', () async {
      final date = DateTime.utc(2026, 12, 2);
      final file = day('2026-12-02.gpx')..writeAsStringSync(_gpx(date));
      final first = (await folder.read(now)).days.single;
      expect((await folder.read(now)).days.single, same(first));

      final again = LineFolder(folder.folder, folder.cache);
      expect((await again.read(now)).days.single.metres, first.metres);

      file.writeAsStringSync(_gpx(date, points: 120));
      expect((await folder.read(now)).days.single.metres, greaterThan(1200));
    });

    test('is never written to', () async {
      day('2026-12-02.gpx').writeAsStringSync(_gpx(DateTime.utc(2026, 12, 2)));
      List<String> files() => <String>[
        for (final file in folder.folder.listSync(recursive: true)) file.path,
      ];
      final before = files();
      await folder.read(now);
      expect(files(), before);
    });
  });

  test('settings stay, also those of a newer app', () async {
    final file = File('${temp.path}/settings.json')
      ..writeAsStringSync('{"newer": 1, "folder": "/a"}');
    final settings = Settings(file);
    expect(settings.read<String>('folder'), '/a');
    await settings.write('folder', '/b');
    expect(jsonDecode(file.readAsStringSync()), <String, Object?>{
      'newer': 1,
      'folder': '/b',
    });
  });

  group('The map', () {
    late HttpServer server;
    late Uri index;
    final asked = <String>[];
    var status = HttpStatus.ok;

    setUp(() async {
      asked.clear();
      status = HttpStatus.ok;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      index = Uri.parse('http://localhost:${server.port}/planet');
      server.listen((request) {
        asked.add(request.uri.path);
        request.response.statusCode = status;
        if (request.uri.path == '/planet') {
          request.response.write(
            jsonEncode(<String, Object?>{
              'tiles': <String>[
                'http://localhost:${server.port}/edition/{z}/{x}/{y}.pbf',
              ],
            }),
          );
        } else {
          request.response.add(<int>[1, 2, 3]);
        }
        request.response.close().ignore();
      });
    });
    tearDown(() => server.close(force: true));

    TileStore store() => TileStore(Directory('${temp.path}/map'), index: index);

    test('fetches a tile once, and then has it without a network', () async {
      final tiles = store();
      final both = await Future.wait(<Future<Object?>>[
        tiles.tile(3, 4, 2),
        tiles.tile(3, 4, 2),
      ]);
      expect(both, everyElement(<int>[1, 2, 3]));
      expect(asked, <String>['/planet', '/edition/3/4/2.pbf']);
      await server.close(force: true);
      expect(await store().tile(3, 4, 2), <int>[1, 2, 3]);
      expect(await store().tile(3, 4, 3), isNull);
    });

    test('fetches many tiles at once, also the first time', () async {
      final tiles = store();
      final all = await Future.wait(<Future<Object?>>[
        for (var x = 0; x < 12; x++) tiles.tile(4, x, 0),
      ]);
      expect(all, everyElement(<int>[1, 2, 3]));
      expect(asked.where((path) => path == '/planet'), hasLength(1));
    });

    test('knows heights there are none of from those it can’t have', () async {
      TileStore heights() =>
          TileStore.heights(Directory('${temp.path}/heights'), index: index);
      final tiles = heights();
      expect(await tiles.tile(14, 4, 2), <int>[1, 2, 3]);
      status = HttpStatus.notFound;
      expect(await tiles.tile(14, 4, 3), isEmpty);
      status = HttpStatus.internalServerError;
      expect(await tiles.tile(14, 4, 4), isNull);
      // What there is none of is not asked for again.
      expect(await heights().tile(14, 4, 3), isEmpty);
    });

    test('keeps nothing of an answer that is none', () async {
      status = HttpStatus.internalServerError;
      expect(await store().tile(3, 4, 2), isNull);
      expect(Directory('${temp.path}/map').existsSync(), isFalse);
    });

    test('throws the oldest away when there is too much', () async {
      final tiles = TileStore(Directory('${temp.path}/map'), most: 4);
      for (final (name, year) in <(String, int)>[('a', 2020), ('b', 2026)]) {
        File('${temp.path}/map/$name.pbf')
          ..createSync(recursive: true)
          ..writeAsBytesSync(<int>[1, 2, 3])
          ..setLastModifiedSync(DateTime(year));
      }
      await tiles.tidy();
      expect(File('${temp.path}/map/a.pbf').existsSync(), isFalse);
      expect(File('${temp.path}/map/b.pbf').existsSync(), isTrue);
    });
  });
}
