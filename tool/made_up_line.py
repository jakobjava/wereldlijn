#!/usr/bin/env python3
"""Makes up some weeks of someone's line, to look at the app with.

    tool/made_up_line.py FOLDER [DAYS]

Nobody went these ways: they are the shortest along the streets of a map tile's
roads in the middle of Berlin, walked and cycled with the errors a phone makes.
Never look at the app, or take a picture of it, with someone's real line.
"""

import gzip
import heapq
import json
import math
import random
import sys
import urllib.request
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from pathlib import Path

ZOOM, LEFT, TOP, ACROSS = 14, 8799, 5372, 4

# How near two points of streets are one crossing, in 4096ths of a tile: 7 m.
NEAR = 20
INDEX = "https://tiles.openfreemap.org/planet"


def get(url):
    asked = urllib.request.Request(url, headers={"User-Agent": "python"})
    data = urllib.request.urlopen(asked, timeout=30).read()
    return gzip.decompress(data) if data[:2] == b"\x1f\x8b" else data


def varint(data, at):
    result = shift = 0
    while True:
        byte = data[at]
        at += 1
        result |= (byte & 127) << shift
        shift += 7
        if byte < 128:
            return result, at


def fields(data):
    at = 0
    while at < len(data):
        key, at = varint(data, at)
        if key & 7 == 0:
            value, at = varint(data, at)
        else:
            length = {1: 8, 5: 4}.get(key & 7)
            if length is None:
                length, at = varint(data, at)
            value, at = data[at : at + length], at + length
        yield key >> 3, value


def roads(data):
    """The lines of the streets one may cycle or walk, from 0 to 4096."""
    for number, layer in fields(data):
        if number != 3:
            continue
        parts = list(fields(layer))
        if (1, b"transportation") not in parts:
            continue
        keys = [value.decode() for number, value in parts if number == 3]
        values = [list(fields(value))[0][1] for number, value in parts if number == 4]
        for number, feature in parts:
            if number != 2:
                continue
            has = dict(fields(feature))
            tags, at = [], 0
            while at < len(has.get(2, b"")):
                tag, at = varint(has[2], at)
                tags.append(tag)
            kind = {keys[k]: values[v] for k, v in zip(tags[::2], tags[1::2])}
            if has.get(3) != 2 or kind.get("class") not in (
                b"minor", b"tertiary", b"secondary", b"primary", b"path",
            ):
                continue
            x = y = at = 0
            line = []
            while at < len(has[4]):
                command, at = varint(has[4], at)
                for _ in range(command >> 3):
                    dx, at = varint(has[4], at)
                    dy, at = varint(has[4], at)
                    x += (dx >> 1) ^ -(dx & 1)
                    y += (dy >> 1) ^ -(dy & 1)
                    if command & 7 == 1 and line:
                        yield line
                        line = []
                    line.append((x, y))
            yield line


def spot(x, y):
    whole = 4096 * 2**ZOOM
    lat = math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * y / whole))))
    return lat, x / whole * 360 - 180


def graph():
    address = json.loads(get(INDEX))["tiles"][0]
    ways = defaultdict(dict)
    nodes = {}
    metre = 4096 * 2**ZOOM / (40075017 * math.cos(math.radians(52.5)))
    for tx in range(LEFT, LEFT + ACROSS):
        for ty in range(TOP, TOP + ACROSS):
            for line in roads(get(address.format(z=ZOOM, x=tx, y=ty))):
                path = []
                for a, b in zip(line, line[1:]):
                    steps = max(1, round(math.dist(a, b) / (NEAR * 0.7)))
                    for i in range(steps + 1):
                        x = tx * 4096 + a[0] + (b[0] - a[0]) * i / steps
                        y = ty * 4096 + a[1] + (b[1] - a[1]) * i / steps
                        cell = (x // NEAR, y // NEAR)
                        path.append(nodes.setdefault(cell, (x, y)))
                for a, b in zip(path, path[1:]):
                    if a != b:
                        ways[a][b] = ways[b][a] = math.dist(a, b) / metre
    return ways


def together(ways):
    """The most streets that hang together: no yard one can't get out of."""
    most, seen = [], set()
    for start in ways:
        if start in seen:
            continue
        seen.add(start)
        reached = [start]
        for at in reached:
            new = [to for to in ways[at] if to not in seen]
            seen.update(new)
            reached.extend(new)
        most = max(most, reached, key=len)
    return sorted(most)


def shortest(ways, start, end):
    metre = 4096 * 2**ZOOM / (40075017 * math.cos(math.radians(52.5)))
    best, before, queue, done = {start: 0}, {}, [(0, start)], set()
    while queue:
        _, at = heapq.heappop(queue)
        if at == end:
            path = [at]
            while at in before:
                at = before[at]
                path.append(at)
            return path[::-1]
        if at in done:
            continue
        done.add(at)
        far = best[at]
        for to, length in ways[at].items():
            if far + length < best.get(to, math.inf):
                best[to], before[to] = far + length, at
                left = math.dist(to, end) / metre
                heapq.heappush(queue, (far + length + left, to))
    return None


class Phone:
    """Writes down a day, as the tracker would (docs/file-format.md)."""

    def __init__(self, date):
        self.time = datetime(date.year, date.month, date.day).astimezone()
        self.stretches = [("day", [])]
        self.error = [0.0, 0.0]

    def point(self, lat, lon, marks):
        time = self.time.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        self.stretches[-1][1].append(
            f'<trkpt lat="{lat:.7f}" lon="{lon:.7f}"><time>{time}</time>'
            f"<extensions><w:m {marks}/></extensions></trkpt>"
        )

    def still(self, at, until=None):
        self.point(*spot(*at), 'still="1"')
        if until:
            self.time = until
            self.point(*spot(*at), 'still="1"')

    def go(self, path, speed, after, skip=20):
        self.stretches.append((after, []))
        self.time += timedelta(seconds=skip)
        gone, metre = 0.0, 4096 * 2**ZOOM / (40075017 * math.cos(math.radians(52.5)))
        lengths = [math.dist(a, b) / metre for a, b in zip(path, path[1:])]
        ends = [sum(lengths[: i + 1]) for i in range(len(lengths))]
        gone, leg, now = speed * skip, 0, speed
        wait = 0
        while leg < len(lengths):
            if wait:
                wait -= 1
                now = 0
            else:
                now = max(0.6, now + random.gauss((speed - now) * 0.2, speed * 0.05))
                wait = random.randint(10, 50) if random.random() < 0.004 else 0
            gone += now
            self.time += timedelta(seconds=1)
            while leg < len(lengths) and gone > ends[leg]:
                leg += 1
            if leg == len(lengths):
                break
            a, b = path[leg], path[leg + 1]
            share = 1 - (ends[leg] - gone) / max(lengths[leg], 0.01)
            self.error = [0.97 * e + random.gauss(0, 0.6) for e in self.error]
            lat, lon = spot(
                a[0] + (b[0] - a[0]) * share + self.error[0] * metre,
                a[1] + (b[1] - a[1]) * share + self.error[1] * metre,
            )
            heading = math.degrees(math.atan2(b[0] - a[0], a[1] - b[1])) % 360
            self.point(
                lat, lon, f'near="4.5" speed="{now:.2f}" heading="{heading:.0f}"'
            )

    def write(self, folder):
        day = self.time.date() if self.time.hour else self.time.date() - timedelta(1)
        file = Path(folder, "lines", f"{day:%Y}", f"{day}.gpx")
        file.parent.mkdir(parents=True, exist_ok=True)
        text = "".join(
            "<trkseg>\n" + "\n".join(points) + "\n<extensions><w:after>"
            f"{after}</w:after></extensions>\n</trkseg>\n"
            for after, points in self.stretches
            if points
        )
        file.write_text(
            '<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1"'
            ' creator="wereldlijn" xmlns="http://www.topografix.com/GPX/1/1"'
            ' xmlns:w="https://github.com/jakobjava/wereldlijn">\n<trk>\n'
            f"{text}</trk>\n</gpx>\n"
        )


def main():
    folder = sys.argv[1]
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 40
    random.seed(5)
    ways = graph()
    places = random.sample(together(ways), 60)
    home, work, places = places[0], places[1], places[2:]
    favourites = places[:9]
    first = datetime.now().date() - timedelta(count - 1)
    for i in range(count):
        date = first + timedelta(i)
        phone = Phone(date)
        at = home
        weekend = date.weekday() > 4
        stops = random.sample(favourites, random.randint(1, 3))
        if not weekend:
            stops = [work] + stops[: random.randint(0, 2)]
        if random.random() < 0.3:
            stops.append(random.choice(places))
        clock = phone.time.replace(hour=11 if weekend else 8)
        phone.still(at, clock + timedelta(minutes=random.randint(0, 50)))
        for to in stops + [home]:
            path = shortest(ways, at, to)
            if path is None or len(path) < 3:
                continue
            length = sum(ways[a][b] for a, b in zip(path, path[1:]))
            if length > 3500 and random.random() < 0.35:
                # By U-Bahn: a walk, nothing, and a walk.
                third = len(path) // 5
                phone.go(path[:third], 1.4, "woke")
                phone.time += timedelta(seconds=length / 9)
                phone.go(path[-third:], 1.4, "lost")
            else:
                phone.go(path, 1.4 if length < 1400 else 5.2, "woke")
            at = to
            hours = 7.5 if to == work else random.uniform(0.5, 2.5)
            last = to == home
            end = phone.time + timedelta(hours=hours)
            if last or (end.date() != date):
                phone.still(at)
                break
            phone.still(at, end)
        phone.write(folder)


if __name__ == "__main__":
    main()
