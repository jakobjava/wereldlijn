/// The line one types into (grondwet 6.4, 6.7).
library;

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import 'parts.dart';

class Field extends StatefulWidget {
  const Field({
    required this.controller,
    required this.hint,
    required this.onDone,
    this.begins = false,
    super.key,
  });

  final TextEditingController controller;

  /// What it is for, in dim words that go with the first letter.
  final String hint;
  final VoidCallback onDone;

  /// Whether it takes the keyboard as it appears.
  final bool begins;

  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  final FocusNode _focus = FocusNode();
  final GlobalKey<EditableTextState> _text = GlobalKey<EditableTextState>();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: _focus.requestFocus,
    child: MouseRegion(
      cursor: SystemMouseCursors.text,
      child: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[_focus, widget.controller]),
        builder: (context, _) => Container(
          height: Touch.of(context) ? Sizes.touch : Sizes.button,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: Palette.raised,
            borderRadius: Corners.row,
            border: Border.all(
              color: _focus.hasFocus ? Palette.here : Palette.edge,
            ),
          ),
          child: Stack(
            children: <Widget>[
              if (widget.controller.text.isEmpty)
                Text(
                  widget.hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: bodyOf(context, colour: Palette.dim),
                ),
              EditableText(
                key: _text,
                controller: widget.controller,
                focusNode: _focus,
                autofocus: widget.begins,
                style: bodyOf(context),
                cursorColor: Palette.here,
                backgroundCursorColor: Palette.dim,
                selectionColor: Palette.here.withValues(alpha: 0.3),
                cursorWidth: 1.5,
                showCursor: true,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) => widget.onDone(),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
