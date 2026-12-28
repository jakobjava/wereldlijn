/// The colours, the type, the sizes and the movement, in one place: those of
/// grondwet (10.2), and what the map is drawn in, which is made of them (ADR 5).
library;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Grondwet 2.1: greys that are each a clear step from the next, and strong
/// colours with one job each.
abstract final class Palette {
  static const Color side = Color(0xFF2A2A2C);
  static const Color base = Color(0xFF303033);
  static const Color float = Color(0xFF38383C);
  static const Color raised = Color(0xFF45454A);
  static const Color picked = Color(0xFF56565C);
  static const Color line = Color(0xFF4B4B51);
  static const Color edge = Color(0xFF6B6B73);
  static const Color dim = Color(0xFF96969E);
  static const Color quiet = Color(0xFFC0C0C6);
  static const Color text = Color(0xFFF4F4F5);
  static const Color white = Color(0xFFFFFFFF);
  static const Color red = Color(0xFFF0623F);
  static const Color yellow = Color(0xFFF2B632);
  static const Color green = Color(0xFF4CC76A);
  static const Color blue = Color(0xFF5E94FF);
  static const Color redWords = Color(0xFFFF9C82);
  static const Color blueWords = Color(0xFFA3C3FF);

  /// Where one is: the line, and whatever has the keyboard (2.6).
  static const Color here = blue;
  static final Color hereBand = Color.lerp(side, here, 0.36)!;
  static final Color hereEdge = Color.lerp(hereBand, here, 0.45)!;
}

/// The map: the land as it is, at dusk. Its colours are those of earth, grass and
/// stone, warm, so that the line's blue is found nowhere else on it.
abstract final class MapTones {
  /// Land no more is known of; and where houses stand.
  static const Color open = Color(0xFF4F573E);

  /// Where houses stand: the gardens between them, or the paving where they stand
  /// close; and a town from so far that no house is seen.
  static const Color built = Color(0xFF4B4A41);
  static const Color paved = Color(0xFF514D49);
  static const Color town = Color(0xFF564E48);
  static const Color field = Color(0xFF6A6142);
  static const Color green = Color(0xFF566D40);
  static const Color yard = Color(0xFF516442);
  static const Color pitch = Color(0xFF5E784B);
  static const Color pitchLine = Color(0x80E6EBD2);
  static const Color sand = Color(0xFF8A7A56);
  static const Color rock = Color(0xFF66625C);
  static const Color ice = Color(0xFFB9C6CC);
  static const Color marsh = Color(0xFF456050);

  /// A wood: as a whole, between its trees, and the trees.
  static const Color wood = Color(0xFF2F4A2C);
  static const Color undergrowth = Color(0xFF182618);
  static const Color crownDark = Color(0xFF26402A);
  static const Color crownLight = Color(0xFF4A6338);

  static const Color fir = Color(0xFF1F3524);
  static const Color firLight = Color(0xFF557349);

  /// A blade of grass, or a leaf, that catches the light.
  static const Color blade = Color(0xFF949F60);

  static const Color water = Color(0xFF1B5268);
  static const Color shallow = Color(0xFF4A98A0);
  static const Color stream = Color(0xFF36798A);
  static const Color underBank = Color(0xFF2B5A60);
  static const Color bank = Color(0x8C1C2420);
  static const Color pool = Color(0xFF58B0B4);

  /// What roofs are of: tiles, new and old, slate, gravel; and tin, high up.
  static const Color tiles = Color(0xFFA0634A);
  static const Color tilesOld = Color(0xFF875B4A);
  static const Color slate = Color(0xFF605F62);
  static const Color roof = Color(0xFF75706A);
  static const Color sunlit = Color(0xFFF2D3A8);
  static const Color roofHigh = Color(0xFF9C958C);
  static const Color wall = Color(0xFF3F3733);
  static const Color eaves = Color(0x40FFF0D8);
  static const Color shadow = Color(0x80090B0A);

  static const Color path = Color(0x73D9C49A);
  static const Color tunnel = Color(0x59A39C92);
  static const Color service = Color(0xFF6E6963);
  static const Color street = Color(0xFF8B857C);
  static const Color road = Color(0xFFA9A196);
  static const Color mainRoad = Color(0xFFCFC3AF);
  static const Color motorway = Color(0xFFE5A64A);

  /// Round each road, so that it stands off from what it crosses.
  static const Color kerb = Color(0xFF2A2927);
  static const Color rail = Color(0xFF35312F);
  static const Color railMiddle = Color(0xFF9A928A);
  static const Color region = Color(0x66E6DCEB);
  static const Color border = Color(0x99E6DCEB);

  /// The names, and what is round their letters to be read by.
  static const Color placeName = Color(0xFFFBF7EE);
  static const Color smallName = Color(0xFFE2DCCF);
  static const Color waterName = Color(0xFFB5E0E4);
  static const Color greenName = Color(0xFFC9DDA4);
  static const Color halo = Color(0xFF1D1E1A);
  static const Color waterHalo = Color(0xFF0E303F);
}

/// The type: Source Sans 3 for every word (grondwet 3).
abstract final class Lettering {
  /// Every word of the interface.
  static const String sans = 'Source Sans 3';

  /// Rows, buttons, sentences.
  static const double body = 14;
  static const double bodyHeight = 21 / body;

  /// What is said about a row, a date, a count.
  static const double small = 12;
  static const double smallHeight = 18 / small;

  /// The same two on a phone.
  static const double touchBody = 16;
  static const double touchSmall = 14;

  /// The line typed into.
  static const double line = 16;
  static const double lineHeight = 24 / line;

  /// The name of what is open, and a number that is the answer.
  static const double name = 24;
  static const double nameHeight = 32 / name;

  /// Figures of one height and one width: the interface's.
  static const List<FontFeature> lining = <FontFeature>[
    FontFeature.liningFigures(),
    FontFeature.tabularFigures(),
  ];

  /// How the room of a line is shared out: as much above the letters as
  /// below, so that capitals stand in the middle of a row or a button to a
  /// tenth of a pixel. By itself Flutter puts most of it above, and every
  /// word a pixel too low.
  static const TextLeadingDistribution even = TextLeadingDistribution.even;

  /// Numbers set to be compared: [style] with [lining] figures.
  static TextStyle figures(TextStyle style) =>
      style.copyWith(fontFeatures: lining);

  /// The name of what is open: a notebook, a chat, a page of the settings.
  static const TextStyle title = TextStyle(
    fontFamily: sans,
    fontSize: name,
    height: nameHeight,
    leadingDistribution: even,
    fontWeight: FontWeight.w600,
    fontFeatures: lining,
    color: Palette.text,
  );

  /// A heading over a part of it.
  static const TextStyle heading = TextStyle(
    fontFamily: sans,
    fontSize: body,
    height: bodyHeight,
    leadingDistribution: even,
    fontWeight: FontWeight.w700,
    fontFeatures: lining,
    color: Palette.text,
  );

  /// A kind, set beside what is of it: *page*, *file*, *chat*.
  static TextStyle label({Color color = Palette.quiet}) => TextStyle(
    fontFamily: sans,
    fontSize: small,
    height: smallHeight,
    leadingDistribution: even,
    fontWeight: FontWeight.w400,
    fontFeatures: lining,
    color: color,
  );

  /// What is said about something rather than the thing itself: a count
  /// beside a heading, an empty list, *3 h ago*.
  static const TextStyle aside = TextStyle(
    fontFamily: sans,
    fontSize: small,
    height: smallHeight,
    leadingDistribution: even,
    fontFeatures: lining,
    color: Palette.quiet,
  );
}

/// The sizes of the frame (grondwet 4 and 6): those for a pointer and a
/// keyboard, and those for a finger.
abstract final class Sizes {
  /// A row of a list, and of one that opens over the page.
  static const double row = 27;
  static const double panelRow = 32;

  /// A row something is set in, a button at its right.
  static const double settingRow = 38;

  /// A button, a field in a form.
  static const double button = 30;

  /// The head of a panel or a pane: its name, over a hairline.
  static const double head = 40;

  /// The least anything to click is high.
  static const double click = 27;

  /// The least anything to touch is, but for a row as wide as the screen;
  /// and one with a second line.
  static const double touch = 48;
  static const double touchRow = 44;
  static const double touchTwoLines = 60;

  /// An icon in a row, and how far from where it begins the name does; and
  /// both in a row for a finger (grondwet 6.2, 7, A3).
  static const double icon = 16;
  static const double iconRoom = 24;
  static const double touchIcon = 18;
  static const double touchIconRoom = 28;

  /// How far what lies in something is set in.
  static const double indent = 16;
  static const double touchIndent = 20;

  /// A panel: how wide, wide enough for sentences, and to search in; round
  /// what it says, round rows in it, and to what it belongs to.
  static const double panel = 340;
  static const double panelWide = 420;
  static const double panelSearch = 540;
  static const double panelPadding = 16;
  static const double panelRows = 6;
  static const double panelAway = 8;

  /// How far the band behind a row reaches past what is in it.
  static const double band = 8;

  /// Between groups of a list, and between the parts of a page.
  static const double groupGap = 10;
  static const double partGap = 26;

  /// Round a sheet of paper in the window.
  static const double sheetGap = 6;

  /// The bar along the top; between two things in it, and between a sign
  /// and its number.
  static const double bar = 34;
  static const double barGap = 16;
  static const double barNear = 7;
}

/// The corners (grondwet 4): soft, and never round.
abstract final class Corners {
  /// A row, a button, a field.
  static const BorderRadius row = BorderRadius.all(Radius.circular(7));

  /// A pane of the layer; what stands on a page.
  static const BorderRadius sheet = BorderRadius.all(Radius.circular(8));

  /// A page in the window: one of several beside each other; and one alone,
  /// which goes on past the window's other sides, on the side it comes [from]
  /// the bar on, going [inward].
  static const Radius _page = Radius.circular(12);
  static const BorderRadius page = BorderRadius.all(_page);
  static BorderRadius pageBy(AxisDirection inward) => switch (inward) {
    AxisDirection.down => const BorderRadius.vertical(top: _page),
    AxisDirection.up => const BorderRadius.vertical(bottom: _page),
    AxisDirection.right => const BorderRadius.horizontal(left: _page),
    AxisDirection.left => const BorderRadius.horizontal(right: _page),
  };

  /// What floats; and what comes up from the foot of a phone.
  static const BorderRadius float = BorderRadius.all(Radius.circular(10));
  static const BorderRadius foot = BorderRadius.vertical(
    top: Radius.circular(10),
  );

  /// A tab, a key, a small button.
  static const BorderRadius tab = BorderRadius.all(Radius.circular(6));

  /// A mark of 10, a tick box, a knob.
  static const BorderRadius mark = BorderRadius.all(Radius.circular(3));
}

/// What a thing casts on what lies under it, the light coming from above: the
/// higher it lies, the wider and deeper. Each has a close part, which draws its
/// edge, and a wide one. Whatever else is drawn lies flat.
abstract final class Shadows {
  /// A card on the ground of its window: a pane of the layer.
  static const List<BoxShadow> card = <BoxShadow>[
    BoxShadow(color: Color(0x33000000), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: Color(0x33000000), offset: Offset(0, 2), blurRadius: 8),
  ];

  /// A window on the grey round it: a page, and what stands beside one. It is
  /// cast to every side, as the bar may be at any.
  static const List<BoxShadow> window = <BoxShadow>[
    BoxShadow(color: Color(0x33000000), spreadRadius: 1),
    BoxShadow(color: Color(0x66000000), blurRadius: 12),
    BoxShadow(color: Color(0x44000000), blurRadius: 30),
  ];

  /// The same as it lies over the layer.
  static const List<BoxShadow> windowLifted = <BoxShadow>[
    BoxShadow(color: Color(0x44000000), spreadRadius: 1),
    BoxShadow(color: Color(0x99000000), blurRadius: 18),
    BoxShadow(color: Color(0x99000000), blurRadius: 52),
  ];

  /// What floats over a window: a dialog, a drop-down, a label.
  static const List<BoxShadow> float = <BoxShadow>[
    BoxShadow(color: Color(0x44000000), offset: Offset(0, 3), blurRadius: 10),
    BoxShadow(color: Color(0x73000000), offset: Offset(0, 18), blurRadius: 42),
  ];

  /// Draws [shadows] of [shape] on [canvas].
  static void paint(Canvas canvas, RRect shape, List<BoxShadow> shadows) {
    for (final shadow in shadows) {
      canvas.drawRRect(
        shape.shift(shadow.offset).inflate(shadow.spreadRadius),
        shadow.toPaint(),
      );
    }
  }
}

/// How things move (grondwet 9.3): only as an answer, fast at first and then
/// settling, and over before one looks for it.
abstract final class Motion {
  static const Curve ease = Cubic(0.2, 0.8, 0.2, 1);

  /// The band of the row picked, going to the next.
  static const Duration glide = Duration(milliseconds: 180);

  /// What lies in a row, opening and shutting.
  static const Duration fold = Duration(milliseconds: 220);

  /// What was pressed, once let go.
  static const Duration release = Duration(milliseconds: 300);

  /// A view that takes the place of another: the old one goes, the new one
  /// comes; a panel comes as the latter does.
  static const Duration leave = Duration(milliseconds: 90);
  static const Duration arrive = Duration(milliseconds: 200);

  /// A panel that goes.
  static const Duration go = Duration(milliseconds: 120);

  /// What a search found, finding its place while one types.
  static const Duration sort = Duration(milliseconds: 140);

  /// A page of a phone sliding in, and back.
  static const Duration slide = Duration(milliseconds: 300);
}
