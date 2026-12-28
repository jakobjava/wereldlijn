/// Where the app keeps what it has, on each system.
library;

import 'dart:io';

import 'phone/phone.dart';

class Places {
  const Places({
    required this.settings,
    required this.cache,
    required this.line,
    this.phone,
  });

  final File settings;

  /// What can be thrown away: the map's tiles, and what was made of the days.
  final Directory cache;

  /// The folder the line is in, unless the user chose another.
  final Directory line;

  /// The phone the app is on, if it is on one.
  final Phone? phone;

  static Future<Places> find() async {
    if (Platform.isAndroid) {
      final phone = Phone();
      final status = await phone.status();
      return Places(
        settings: File('${status.own}/settings.json'),
        // Not the system's own folder for it: that is emptied when the phone is
        // full, and the map wouldn't be there without a network.
        cache: Directory('${status.own}/made'),
        line: Directory(status.folder),
        phone: phone,
      );
    }
    final env = Platform.environment;
    final home = env['HOME'] ?? '.';
    String at(String name, String otherwise) {
      final set = env[name] ?? '';
      return '${set.isEmpty ? '$home/$otherwise' : set}/wereldlijn';
    }

    return Places(
      settings: File('${at('XDG_CONFIG_HOME', '.config')}/settings.json'),
      cache: Directory(at('XDG_CACHE_HOME', '.cache')),
      line: Directory('$home/wereldlijn'),
    );
  }
}
