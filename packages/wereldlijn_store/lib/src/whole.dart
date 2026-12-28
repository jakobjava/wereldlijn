/// Writing a file whole or not at all (grondwet B6).
library;

import 'dart:io';
import 'dart:typed_data';

int _count = 0;

Future<void> writeWhole(File file, Uint8List bytes) async {
  await file.parent.create(recursive: true);
  final beside = File('${file.path}.$pid-${_count++}.part');
  await beside.writeAsBytes(bytes, flush: true);
  await beside.rename(file.path);
}
