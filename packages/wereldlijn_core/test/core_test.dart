/// The line read, made truer, and told, on made-up days.
library;

import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:wereldlijn_core/wereldlijn_core.dart';

final DateTime _date = DateTime.utc(2026, 12, 28);
final int _midnight = _date.millisecondsSinceEpoch;
int _at(int hour, [int minute = 0, int second = 0]) =>
    _midnight + ((hour * 60 + minute) * 60 + second) * 1000;

Spot _north(double metres, [double east = 0]) => Spot(
  52 + metres / metresPerDegree,
  13 + east / (metresPerDegree * math.cos(52 * math.pi / 180)),
);

/// Going north from [start] metres on, [speed] metres a second.
List<Fix> _going(int from, int seconds, double start, double speed) => <Fix>[
  for (var i = 0; i < seconds; i++)
    Fix(time: from + i * 1000, spot: _north(start + speed * i), speed: speed),
];

Fix _still(int time, double metres) =>
    Fix(time: time, spot: _north(metres), still: true);

Day _day(List<Stretch> stretches, {int? ends}) =>
    deriveDay(_date, stretches, begins: _midnight, ends: ends ?? _at(24));

void main() {
  test('distances and the map agree', () {
    const berlin = Spot(52.52, 13.405);
    const amsterdam = Spot(52.3676, 4.9041);
    expect(berlin.to(amsterdam) / 1000, closeTo(577, 2));
    final back = Spot.onMap(berlin.x, berlin.y);
    expect(back.lat, closeTo(berlin.lat, 1e-9));
    expect(back.lon, closeTo(berlin.lon, 1e-9));
  });

  group('GPX', () {
    const file = '''
<?xml version="1.0"?><gpx version="1.1"><trk>
<trkseg>
<trkpt lat="52.5" lon="13.25"><ele>34.0</ele><time>2026-12-28T08:00:00.500Z</time><extensions><w:m near="4.2" speed="1.40" heading="90" steps="12"/></extensions></trkpt>
<trkpt lat="52.6" lon="13.25"><time>2026-12-28T08:10:00Z</time><extensions><w:m still="1"/></extensions></trkpt>
<extensions><w:after>woke</w:after></extensions>
</trkseg>
<trkseg><trkpt lat="x" lon="13"><time>2026-12-28T08:10:00Z</time></trkpt></trkseg>
</trk></gpx>''';

    test('is read, with what it says beside the places', () {
      final stretch = readGpx(file).single;
      expect(stretch.after, Gap.woke);
      final fix = stretch.fixes.first;
      expect(fix.spot, const Spot(52.5, 13.25));
      expect(fix.time, _at(8) + 500);
      expect(
        (fix.near, fix.height, fix.speed, fix.heading),
        (4.2, 34, 1.4, 90),
      );
      expect(fix.steps, 12);
      expect(stretch.fixes.last.still, isTrue);
    });

    test('of another program is read too', () {
      final other = readGpx(
        '<gpx><trk><trkseg><trkpt lon="13" lat="52">\n<time>2026-12-28T08:00:00Z'
        '</time></trkpt></trkseg></trk></gpx>',
      );
      expect(other.single.after, Gap.off);
      expect(other.single.fixes.single.spot, const Spot(52, 13));
    });

    test('cut short says so', () {
      expect(() => readGpx(file.substring(0, 300)), throwsA(isA<NoGpx>()));
    });

    test('goes on with what the tracker tells', () {
      final stretches = readGpx(file);
      addLine(stretches, 'p ${_at(8, 5)} 52.6 13.25 5.0 - 1.4 90 -');
      expect(stretches.single.fixes, hasLength(2), reason: 'known already');
      addLine(stretches, 's moving');
      addLine(stretches, 'b lost');
      addLine(stretches, 'p ${_at(8, 20)} 52.7 13.25 5.0 - 1.4 90 -');
      expect(stretches.last.after, Gap.lost);
      expect(stretches.last.fixes.single.height, isNull);
    });
  });

  test('smoothing takes away most of the error', () {
    final random = math.Random(3);
    double error() => (random.nextDouble() + random.nextDouble() - 1) * 12;
    final truth = _going(_at(9), 600, 0, 1.4);
    final measured = <Fix>[
      for (final fix in truth)
        Fix(
          time: fix.time,
          spot: Spot(
            fix.spot.lat + error() / metresPerDegree,
            fix.spot.lon + error() / 68000,
          ),
          speed: 1.4,
          heading: 0,
        ),
    ];
    double off(List<Spot> spots) {
      var sum = 0.0;
      for (var i = 0; i < spots.length; i++) {
        sum += spots[i].to(truth[i].spot);
      }
      return sum / spots.length;
    }

    final before = off(<Spot>[for (final fix in measured) fix.spot]);
    final after = off(smooth(measured).spots);
    expect(before, greaterThan(4));
    expect(after, lessThan(before / 3));
  });

  test('an echo off a wall is passed by', () {
    final fixes = _going(_at(9), 100, 0, 1.4);
    fixes[50] = Fix(time: fixes[50].time, spot: _north(70, 120), speed: 1.4);
    expect(smooth(fixes).spots[50].to(_north(70)), lessThan(3));
  });

  test('a corner is not cut by smoothing or thinning', () {
    final fixes = <Fix>[
      for (var i = 0; i <= 60; i++)
        Fix(
          time: _at(9) + i * 1000,
          spot: _north(i * 5.0),
          speed: 5,
          heading: 0,
        ),
      for (var i = 1; i <= 60; i++)
        Fix(
          time: _at(9, 1) + i * 1000,
          spot: _north(300, i * 5.0),
          speed: 5,
          heading: 90,
        ),
    ];
    final way = _day(<Stretch>[Stretch(Gap.off, fixes)]).ways.single;
    final nearest = <double>[
      for (var i = 0; i < way.track.length; i++)
        way.track.spot(i).to(_north(300)),
    ].reduce(math.min);
    expect(nearest, lessThan(4));
    expect(way.track.length, lessThan(30));
    expect(way.track.metres, closeTo(600, 12));
  });

  group('A day', () {
    test('is stays, ways, and leaps between', () {
      final day = _day(<Stretch>[
        Stretch(Gap.day, <Fix>[_still(_at(8), 0)]),
        Stretch(Gap.woke, <Fix>[
          ..._going(_at(8, 1), 600, 80, 1.4),
          _still(_at(8, 20), 920),
        ]),
      ]);
      expect(day.pieces.map((piece) => piece.runtimeType), <Type>[
        Stay,
        Leap,
        Way,
        Stay,
      ]);
      expect(day.from, _midnight);
      expect(day.to, _at(24));
      expect(day.metres, closeTo(800, 10));
      // It began before the phone was sure of it.
      expect(day.stays.last.from, lessThan(_at(8, 11)));
    });

    test('wandering indoors is part of the stay', () {
      final day = _day(<Stretch>[
        Stretch(Gap.day, <Fix>[_still(_at(8), 0)]),
        Stretch(Gap.woke, <Fix>[
          ..._going(_at(8, 1), 20, 40, 0.5),
          _still(_at(8, 5), 3),
        ]),
      ]);
      expect(day.pieces.single, isA<Stay>());
      expect(day.metres, 0);
    });

    test(
      'indoors without satellites, and out where one went in, is a stay',
      () {
        final day = _day(<Stretch>[
          Stretch(Gap.off, _going(_at(9), 600, 0, 1.4)),
          Stretch(Gap.lost, _going(_at(11), 600, 850, 1.4)),
        ]);
        expect(day.stays.single.sure, isFalse);
      },
    );

    test('under the ground is a leap, and off is nothing', () {
      List<Piece> after(Gap gap) => _day(<Stretch>[
        Stretch(Gap.off, _going(_at(9), 600, 0, 1.4)),
        Stretch(gap, _going(_at(9, 30), 600, 6000, 1.4)),
      ]).pieces;
      expect(after(Gap.lost).whereType<Leap>(), hasLength(1));
      expect(after(Gap.off).whereType<Leap>(), isEmpty);
    });

    test('says where one was at any time', () {
      final day = _day(<Stretch>[
        Stretch(Gap.off, _going(_at(9), 1000, 0, 1.4)),
      ]);
      final spot = day.pieceAt(_at(9, 5))!.at(_at(9, 5));
      expect(spot.to(_north(420)), lessThan(3));
    });

    test('comes back whole from its bytes', () {
      final day = _day(<Stretch>[
        Stretch(Gap.day, <Fix>[_still(_at(8), 0)]),
        Stretch(Gap.woke, _going(_at(8, 1), 600, 80, 1.4)),
      ]);
      final bytes = dayToBytes(day);
      final back = dayFromBytes(bytes)!;
      expect(back.date, day.date);
      expect(back.metres, closeTo(day.metres, 0.001));
      expect(back.pieces, hasLength(day.pieces.length));
      expect(dayFromBytes(bytes.sublist(0, bytes.length - 8)), isNull);
    });
  });

  group('A span', () {
    test('has its days', () {
      final week = Span.of(Reach.week, DateTime.utc(2027, 1, 2));
      expect(week.name, 'Week 53 · 2026');
      expect(week.has(_date), isTrue);
      expect(week.has(DateTime.utc(2027, 1, 4)), isFalse);
      expect(Span.of(Reach.day, _date).name, 'Monday 28 December 2026');
      expect(Span.of(Reach.month, _date).name, 'December 2026');
      expect(Span.all.has(_date), isTrue);
    });
  });

  test('numbers are told as grondwet writes them', () {
    expect(tellMetres(843), '840 m');
    expect(tellMetres(8420), '8.4 km');
    expect(tellMetres(123600), '124 km');
    expect(tellLasted(45 * 60000), '45 min');
    expect(tellLasted(485 * 60000), '8 h 05');
    expect(tellTime(DateTime(2026, 1, 1, 9, 5)), '09:05');
  });

  test('facts say how far and how fast', () {
    final day = _day(<Stretch>[
      Stretch(Gap.day, <Fix>[_still(_at(8), 0)]),
      Stretch(Gap.woke, _going(_at(8, 1), 600, 80, 5)),
    ]);
    final facts = <String, String>{
      for (final fact in factsOf(<Day>[
        day,
      ], (time) => DateTime.fromMillisecondsSinceEpoch(time, isUtc: true)))
        fact.name: fact.told,
    };
    expect(facts['Distance'], '3.0 km');
    expect(facts['Fastest'], startsWith('18 km/h · at 08:'));
    expect(facts['Farthest from your longest stay'], '3.1 km · at 08:10');
    expect(facts['That is'], '7.5 × a lap of a running track');
  });
}
