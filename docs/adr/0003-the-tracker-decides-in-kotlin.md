# 3. The satellites are on only while one moves

**Status:** accepted, 2026-12-28. The numbers are to be tuned after some weeks of
the battery's log.

**Context.** It should be as exact as can be, and cost as little battery as can be.
What costs is not writing points down but having the satellites on. Most of a day one
is somewhere, not on the way. Its maker walks and cycles, and sometimes takes the
tram or the U-Bahn, and hardly ever drives.

**Decision.** While moving, a point a second, handed over in batches so that the
phone's processor can sleep; every second only sparsely when the battery is nearly
empty. After a while in one place the satellites go off. What wakes them costs next to
nothing: the chip that notices walking off, the step counter, and leaving the Wi-Fi
of a place one often stays at. Underground, after some time without satellites, they
go off too, and steps bring them back. Positions other apps ask for are taken along.

This all is one class without Android in it (`Tracker.kt`), in Kotlin, so that no
Flutter has to run while nobody looks.

**Consequences.** The first metres after a stay may be missing; the line says so. What
decides is tested as a list of events. How much it really costs is measured by the log,
not guessed here.
