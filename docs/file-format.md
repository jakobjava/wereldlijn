# The files

On the phone all is in `Documents/wereldlijn`. Only the phone writes there.

```
lines/2026/2026-12-28.gpx      what was measured on that day
lines/2026/2026-12-28-2.gpx    more of it, by the app installed anew that day
battery/2026-12.csv            what the battery did meanwhile
```

## A day

A [GPX 1.1](https://www.topografix.com/GPX/1/1/) file that any program for maps
opens, from midnight to midnight by the clock at the place. Times in it are in
UTC. A `trkseg` is a stretch measured without a break; in it a `trkpt` is a point.
What GPX has no word for is in `extensions`, in the namespace
`https://github.com/jakobjava/wereldlijn`, here `w`:

| | |
|---|---|
| `w:m near="4.5"` | the point is this exact, in metres, as the phone sees it |
| `speed="1.42"` | in metres a second, measured by the satellites themselves |
| `heading="87"` | in degrees from north |
| `steps="1204"` | the phone's step counter, since it was started |
| `w:m still="1"` | one stayed here: the first and last such point say how long |
| `w:after` | in `trkseg`: why there is nothing measured before it |

`ele` is the height above the sea where the phone knows it. `w:after` is

- `day`: it goes on from the day before,
- `woke`: the phone lay still, and saw a little late that it no longer did,
- `lost`: there were no satellites to be seen, as in the U-Bahn,
- `off`: nothing was recorded.

A reader passes by what it doesn't know. Whatever is added later is added so that
an app that doesn't know it still reads the rest.

## The journal

While a day goes on it is a journal in the app's own folder, a line for each thing
measured, on the disk before the next. The GPX file is made from it whole, at the
latest every ten minutes, and takes the old one's place at once.

## The battery's log

`time,state,percent,microamphours,charging,screen`: a line whenever the tracker
starts doing something else, and each time the day is saved. `state` is what it
does from then on: `seeking`, `moving`, `lost` or `still`.

## Not part of the line

Settings are in `~/.config/wereldlijn/settings.json`. The map's tiles and what was
made of each day are in `~/.cache/wereldlijn`, and may be deleted at any time.
