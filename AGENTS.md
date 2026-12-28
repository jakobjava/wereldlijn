# Working in this repository

*wereldlijn* (Dutch: world line) records where its maker has been, and shows it
on a map. For Android and Linux, in Flutter, with the tracker in Kotlin.

It follows [grondwet](https://github.com/jakobjava/grondwet), the constitution of
all its maker's apps. Before any work on how it looks or behaves, read `DESIGN.md`,
`DESKTOP.md` and `ANDROID.md` there; before any other work, `BUILDING.md`. Where it
does otherwise, an ADR says why: [6](docs/adr/0006-no-mcp-server.md),
[7](docs/adr/0007-nothing-stops-it-by-mistake.md).

- [docs/architecture.md](docs/architecture.md) says what each part is for and what
  may depend on what, [docs/file-format.md](docs/file-format.md) what is in the
  files. A file of an older version always opens in a newer one.
- The reasons for the main choices are in [docs/adr/](docs/adr/). A decision one
  would ask about later gets one.
- Colours, sizes, type and movement are in
  `packages/wereldlijn_draw/lib/src/palette.dart` and nowhere else.
- **What was measured is never changed or thrown away.** Whatever is made of it is
  made anew from it.
- Whatever makes the phone wake up or listen more costs battery all day. Say what
  it costs, and look at the battery's log before and after.
- No real line, place or picture of one in the repository, tests or screenshots:
  `tool/made_up_line.py` makes one up.

`dart tool/check.dart` checks everything, and has to pass at each commit. A commit
is one step; its first line says what is different for the user.
