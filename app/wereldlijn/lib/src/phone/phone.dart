/// The tracker, and what else only the phone's own system can do. Its other half
/// is MainActivity.kt.
library;

import 'package:flutter/services.dart';

/// How things stand with the tracker, and what it may do.
class PhoneStatus {
  const PhoneStatus(this._told);

  final Map<String, Object?> _told;

  bool _is(String name) => _told[name] == true;

  String get folder => _told['folder']! as String;
  String get own => _told['own']! as String;

  /// Whether the user wants to be tracked; and what the tracker is doing, which
  /// is nothing where it isn't running.
  bool get recording => _is('recording');
  String? get state => _told['state'] as String?;

  bool get location => _is('location');
  bool get always => _is('always');
  bool get steps => _is('steps');
  bool get notify => _is('notify');
  bool get unhindered => _is('unhindered');
  bool get files => _is('files');
}

class Phone {
  static const MethodChannel _channel = MethodChannel('wereldlijn/phone');
  static const EventChannel _lines = EventChannel('wereldlijn/lines');

  Future<PhoneStatus> status() async =>
      PhoneStatus((await _channel.invokeMapMethod<String, Object?>('status'))!);

  /// Begins to track, or ends it.
  Future<void> record({required bool on}) =>
      _channel.invokeMethod<void>('record', on);

  /// Has the tracker put all it has measured in the folder.
  Future<void> save() => _channel.invokeMethod<void>('save');

  /// Asks the user for [what]; it is done once they have answered.
  Future<void> ask(String what) => _channel.invokeMethod<void>('ask', what);

  /// What the tracker writes, while it does.
  Stream<List<String>> get lines => _lines.receiveBroadcastStream().map(
    (lines) => (lines as List<Object?>).cast<String>(),
  );
}
