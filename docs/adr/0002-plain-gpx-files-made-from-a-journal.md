# 2. Plain GPX files, made from a journal

**Status:** accepted, 2026-12-28

**Context.** The line should still be readable in fifty years, by whatever there is
then. It has to reach the computer without a server. A phone may go off at any
moment.

**Decision.** One GPX file for each day, in `Documents/wereldlijn`, which a sync app
brings to the computer. Only the phone writes them. While the day goes on, each point
goes into a journal first, on the disk at once; the GPX file is made from that, whole.
Every measured point is kept as it was. Whatever is made of it is only in the cache.

**Consequences.** No database, and nothing of ours is needed to read it. A crash costs
nothing that was measured. A day of two hours' walking is about a megabyte, a year some
hundreds. After installing anew, Android doesn't let the app read or replace its old
files without asking, so it begins another file for the same day.
