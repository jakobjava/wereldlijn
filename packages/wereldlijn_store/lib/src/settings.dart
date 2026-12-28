/// The few things the app remembers, in one file where the system keeps them.
library;

import 'dart:convert';
import 'dart:io';

import 'whole.dart';

class Settings {
  Settings(this.file) {
    try {
      final read = jsonDecode(file.readAsStringSync());
      if (read is Map<String, Object?>) _values.addAll(read);
    } on FileSystemException {
      // The first time there is none.
    } on FormatException {
      // Spoilt; what is set from now on goes into a new one.
    }
  }

  final File file;
  final Map<String, Object?> _values = <String, Object?>{};
  Future<void> _written = Future<void>.value();

  T? read<T extends Object>(String name) {
    final value = _values[name];
    return value is T ? value : null;
  }

  /// Remembers [value]; what a newer app has put beside it stays as it is.
  Future<void> write(String name, Object? value) {
    if (_values[name] == value) return _written;
    value == null ? _values.remove(name) : _values[name] = value;
    final text = const JsonEncoder.withIndent('  ').convert(_values);
    return _written = _written.then((_) => writeWhole(file, utf8.encode(text)));
  }
}
