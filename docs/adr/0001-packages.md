# 1. One workspace of small packages

**Status:** accepted, 2026-12-28

**Context.** The phone and the computer show the same thing. What makes a day of
some points decides most, and has to be tested most.

**Decision.** Flutter for both, as in aantekening. A Dart workspace: `core` without
input, output or toolkit, `store` for files and network, `draw` for the map and the
line, and the app. No packages of others are used while it runs, only Flutter; what
the app draws, it draws itself, without Material, which Flutter is taking out of its
framework.

**Consequences.** Core and store are tested without Flutter, in a second. Reading
vector tiles, a camera for a map and a few buttons are our own code to look after:
about two thousand lines.
