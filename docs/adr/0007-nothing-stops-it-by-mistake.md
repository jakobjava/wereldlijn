# 7. Nothing stops the recording by mistake

**Status:** accepted, 2026-12-28.

**Context.** A line with holes in it can't be mended later. Grondwet wants a
notification that says when something runs in the background, and can stop it (A11).
That button is beside those one taps every day, and who hit it would only find out
when looking at the map, days later. One shouldn't have to think of the tracker at all.

**Decision.** The notification says that it records, and opens the app; it has no
*Stop*. The switch in the app is the one place that ends it. Whatever else does is made
good: the tracker begins again when the phone starts, when the app is updated or
opened, and when Android ended it. For that `Watchman` looks every quarter of an hour
whether it still runs.

**Consequences.** To stop takes a step more. The watchman doesn't wake the phone but
comes along when that is awake, and takes a few milliseconds. Two things can't be made
good: *Force stop* in the phone's settings, until the app is opened again, and switching
the phone's location off.
