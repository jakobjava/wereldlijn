/// The map's tiles: from the disk if they were ever fetched, else from
/// OpenFreeMap, which asks for no account and keeps no addresses (ADR 4).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:wereldlijn_core/wereldlijn_core.dart';

import 'whole.dart';

class TileStore implements TileSource {
  TileStore(this.folder, {Uri? index, this.most = 600 * 1000 * 1000})
    : index = index ?? Uri.parse('https://tiles.openfreemap.org/planet'),
      _gaps = false;

  /// How high the land is, from Mapterhorn. Some places it has less finely.
  TileStore.heights(this.folder, {Uri? index, this.most = 400 * 1000 * 1000})
    : index = index ?? Uri.parse('https://tiles.mapterhorn.com/tilejson.json'),
      _gaps = true;

  /// Whether a tile it doesn't find is one there is none of, rather than one that
  /// couldn't be had.
  final bool _gaps;

  final Directory folder;

  /// Says where the tiles are, which changes with each edition of the map.
  final Uri index;

  /// How much of the disk they may take, in bytes.
  final int most;

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..maxConnectionsPerHost = 6;
  final Map<String, Future<Uint8List?>> _coming =
      <String, Future<Uint8List?>>{};
  Future<String?>? _address;
  String? _known;
  DateTime _askedAt = DateTime(0);

  /// A tile as old as this is fetched again, if that can be.
  static const Duration _old = Duration(days: 180);

  @override
  Future<Uint8List?> tile(int zoom, int x, int y) {
    final name = '$zoom/$x/$y';
    return _coming[name] ??= _tile(name)
        .whenComplete(() => unawaited(_coming.remove(name)));
  }

  Future<Uint8List?> _tile(String name) async {
    final file = File('${folder.path}/$name.pbf');
    Uint8List? had;
    try {
      final stat = file.statSync();
      if (stat.type == FileSystemEntityType.file) {
        had = await file.readAsBytes();
        if (DateTime.now().difference(stat.modified) < _old) return had;
      }
    } on FileSystemException {
      // Fetched instead.
    }
    final address = await _where();
    if (address == null) return had;
    final bytes = await _get(Uri.parse(address.replaceFirst('{name}', name)));
    if (bytes == null) return had;
    try {
      await writeWhole(file, bytes);
    } on FileSystemException {
      // The disk is full, or not to be written to: it is shown all the same.
    }
    return bytes;
  }

  /// The address of a tile, with `{name}` for which. It is asked for once, for
  /// all who want to know, and again after a while if there was no network.
  Future<String?> _where() {
    final asked = _address;
    if (asked != null &&
        (_known != null ||
            DateTime.now().difference(_askedAt) <
                const Duration(seconds: 15))) {
      return asked;
    }
    _askedAt = DateTime.now();
    return _address = _get(index).then((bytes) {
      if (bytes == null) return null;
      try {
        final read = jsonDecode(utf8.decode(bytes));
        if (read case {'tiles': [final String address, ...]}) {
          return _known = address.replaceFirst('{z}/{x}/{y}', '{name}');
        }
      } on FormatException {
        // No index: as if there were no network.
      }
      return null;
    });
  }

  Future<Uint8List?> _get(Uri address) async {
    try {
      final request = await _client.getUrl(address);
      final answer = await request.close();
      final parts = BytesBuilder(copy: false);
      await for (final part in answer.timeout(const Duration(seconds: 30))) {
        parts.add(part);
      }
      // Where there is nothing to draw there is no tile.
      if (answer.statusCode == HttpStatus.noContent) return Uint8List(0);
      if (_gaps &&
          address != index &&
          answer.statusCode == HttpStatus.notFound) {
        return Uint8List(0);
      }
      return answer.statusCode == HttpStatus.ok ? parts.takeBytes() : null;
    } on IOException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  /// Throws the oldest away until there is [most] left.
  Future<void> tidy() {
    final (path, most) = (folder.path, this.most);
    return Isolate.run(() {
      final folder = Directory(path);
      if (!folder.existsSync()) return;
      final files = <(File, FileStat)>[
        for (final file in folder.listSync(recursive: true).whereType<File>())
          (file, file.statSync()),
      ]..sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
      var size = files.fold(0, (sum, file) => sum + file.$2.size);
      for (final (file, stat) in files) {
        if (size <= most) return;
        file.deleteSync();
        size -= stat.size;
      }
    });
  }

  void close() => _client.close(force: true);
}
