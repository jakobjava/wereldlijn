/// What a thing is, said once the pointer has rested on it (grondwet 6.6).
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:wereldlijn_draw/wereldlijn_draw.dart';

import 'parts.dart';

class Label extends StatefulWidget {
  const Label(this.text, {required this.child, super.key});

  final String text;
  final Widget child;

  @override
  State<Label> createState() => _LabelState();
}

class _LabelState extends State<Label> {
  final OverlayPortalController _over = OverlayPortalController();
  final LayerLink _link = LayerLink();
  Timer? _rest;

  void _hide() {
    _rest?.cancel();
    if (_over.isShowing) _over.hide();
  }

  @override
  void dispose() {
    _rest?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) =>
        _rest = Timer(const Duration(milliseconds: 350), _over.show),
    onExit: (_) => _hide(),
    child: Listener(
      onPointerDown: (_) => _hide(),
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _over,
          overlayChildBuilder: (context) => UnconstrainedBox(
            child: CompositedTransformFollower(
              link: _link,
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.topRight,
              offset: const Offset(0, Sizes.panelAway),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Palette.float,
                  borderRadius: Corners.row,
                  border: Border.all(color: Palette.edge),
                  boxShadow: Shadows.float,
                ),
                child: Text(
                  widget.text,
                  style: smallOf(context, colour: Palette.text),
                ),
              ),
            ),
          ),
          child: widget.child,
        ),
      ),
    ),
  );
}
