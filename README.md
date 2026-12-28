# wereldlijn

*wereldlijn* is Dutch for world line: the path of one thing through space and
time. This app draws yours. A phone measures where you are, sparing its battery,
and the map shows where you have been: today, this year, or all your life.

It is made for fun and for memories, and for its maker's own phone and computer.

- **What was measured is never changed.** Smoothing, distances and pictures are
  made from it and can be thrown away. What nobody measured is dashed and grey.
- **Your line is yours.** It is plain GPX files in a folder, one for each day.
  There is no account and no server. A sync app of your choice, Syncthing say,
  brings the folder to the computer.
- **The satellites are on only while you move.** The phone's own chips for
  movement and steps, and the Wi-Fi you are on, say when that is.
- **The more often you went somewhere, the brighter it glows.**

## Installing

From the [releases](https://github.com/jakobjava/wereldlijn/releases):

- **Android 11 or newer:** open the `.apk` on the phone. Then draw the bar up,
  and turn on *Record my line*. It says, one at a time, what else it needs and
  why ([docs/permissions.md](docs/permissions.md)).
- **Arch Linux:** `sudo pacman -U wereldlijn-*-x86_64.pkg.tar.zst`
- **The line on the computer:** have your sync app bring the phone's
  `Documents/wereldlijn` to a folder on the computer (`~/wereldlijn` is where
  the app looks first), and only ever send from the phone.

## Using it

| | On the phone | At the computer |
|---|---|---|
| everything else | press the bar, or draw it up | `Space` |
| the day before, after | a day in the layer | `,` `.` |
| day, week, month, year, all | *Longer* in the layer | `d` `w` `m` `y` `a` |
| go back in time | press the line, or the clock | `t`, or press the line |
| go it again | the triangle | `p` |
| all commands and their keys | | `?` |

## What it fetches from the network

Only the map, from [OpenFreeMap](https://openfreemap.org), and how high the land
is, from [Mapterhorn](https://mapterhorn.com). Neither asks for an account. They
are asked for the squares of the map you look at, so they could see which those
are; never your line. The squares are kept on the device (at most 1 GB) and not
asked for again for half a year. The map is ©
[OpenMapTiles](https://openmaptiles.org), its data ©
[OpenStreetMap](https://www.openstreetmap.org/copyright), and the heights ©
[Mapterhorn](https://mapterhorn.com/attribution) and those it has them from.

## Building and checking

With Flutter 3.50, and for the phone an Android SDK with JDK 17 or newer:

```sh
flutter pub get
dart tool/check.dart                       # everything that must hold
cd app/wereldlijn
flutter run -d linux
flutter build apk --target-platform android-arm64
```

`tool/made_up_line.py FOLDER` makes up some weeks of a line to look at the app
with. Never use a real one for tests or pictures.

## Licence

MIT or Apache-2.0, as you like. The letters are Source Sans 3, under the Open
Font License.
