/// The folder the line is read from, at the computer.
library;

import 'dart:io';

import 'package:flutter/widgets.dart';

import '../life.dart';
import '../look/field.dart';
import '../look/parts.dart';

class FolderPane extends StatefulWidget {
  const FolderPane(this.life, {super.key});

  final Life life;

  @override
  State<FolderPane> createState() => _FolderPaneState();
}

class _FolderPaneState extends State<FolderPane> {
  late final TextEditingController _path = TextEditingController(
    text: widget.life.folder.path,
  );

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Pane(
    title: 'Folder',
    child: ListenableBuilder(
      listenable: _path,
      builder: (context, _) {
        final path = _path.text.trim();
        final there = Directory(path).existsSync();
        final lines = Directory('$path/lines').existsSync();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(3, 3, 3, 6),
              child: Field(
                controller: _path,
                hint: 'Where your phone’s line is synced to',
                onDone: () => widget.life.chooseFolder(path),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                !there
                    ? 'There is no such folder yet. Have Syncthing bring the '
                          'phone’s Documents/wereldlijn here.'
                    : !lines
                    ? 'No line in it yet'
                    : path == widget.life.folder.path
                    ? 'Your line is read from here'
                    : 'Enter reads your line from here',
                style: smallOf(context),
              ),
            ),
            for (final MapEntry(key: file, value: why)
                in widget.life.failed.entries)
              Told(file.split('/').last, told: why),
          ],
        );
      },
    ),
  );
}
