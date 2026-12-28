# How it is laid out

```
app/wereldlijn                 the window, and on the phone the tracker
  ├── packages/wereldlijn_draw     the map and the line, drawn
  ├── packages/wereldlijn_store    files, settings, and the map's tiles
  └── packages/wereldlijn_core     what a line is, and what is made of it
```

Dependencies only go down; draw and store don't know of each other. Core has no
input or output and no toolkit.

## From satellite to picture

1. **The tracker** (`app/wereldlijn/android/…/tracker`, Kotlin) decides when to
   look where the phone is ([ADR 3](adr/0003-the-tracker-decides-in-kotlin.md)).
   `Tracker.kt` is all that decides: events go in, and what to write down and what
   to hear next comes out. It knows nothing of Android, and its tests run without
   a phone. `TrackerService.kt` is the thin edge that does as it says.
2. **The diary** (`Diary.kt`, `Gpx.kt`) writes each point into a journal at once,
   and makes the day's GPX file from it
   ([ADR 2](adr/0002-plain-gpx-files-made-from-a-journal.md)).
3. **The store** (`line_folder.dart`) reads the folder, on the phone and at the
   computer alike, and never writes to it. What is made of a day is kept in the
   cache for as long as its files are the same.
4. **Core** makes a day of what was measured (`derive.dart`): stays, ways and
   leaps. Ways are smoothed forwards and backwards (`smooth.dart`), and points
   that say nothing are left out (`thin.dart`).
5. **Draw** shows it ([ADR 5](adr/0005-how-the-map-and-the-line-look.md)). The
   ground and all the past are drawn into small square pictures (`cell.dart`), a few
   milliseconds of work to a frame, so that moving the map only moves pictures; a few
   coarse ones lie beneath, so that nothing is ever blank. Names are pictures too.
   `relief.dart` makes light and shade of how high the land is, `texture.dart` what
   grass, trees and fields look like, `town.dart` the ground between houses, and
   `ground_painter.dart` puts them together. `app/wereldlijn/benchmark/move.dart`
   says how smoothly it all moves. What is looked at is drawn over them as
   lines, then the names, then the places.

On the phone the app also goes along with the tracker while it is looked at: the
same lines that go into the journal are handed to it. While nobody looks, only the
tracker runs, without Flutter.

`Life` (`app/wereldlijn/lib/src/life.dart`) holds what is open and alone changes
it. The commands in `commands.dart` are all it can be told by the keyboard.
