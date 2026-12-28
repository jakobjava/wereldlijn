/// What there is to say about some days of the line, for the fun of knowing it.
library;

import 'day.dart';
import 'geo.dart';
import 'tell.dart';

/// Something said: its name, and what is said.
typedef Fact = ({String name, String told});

/// What is worth knowing of [days], which are not empty. [clock] turns a moment
/// into what the clock says.
List<Fact> factsOf(List<Day> days, DateTime Function(int) clock) {
  final metres = days.fold(0.0, (sum, day) => sum + day.metres);
  final moving = days.fold(0, (sum, day) => sum + day.moving);
  return <Fact>[
    (name: 'Distance', told: tellMetres(metres)),
    (name: 'On the way', told: tellLasted(moving)),
    ?_farthest(days, clock),
    ?_fastest(days, clock),
    ?_longestDay(days),
    ?_like(metres),
  ];
}

/// How far one got from where one spent the most time.
Fact? _farthest(List<Day> days, DateTime Function(int) clock) {
  Stay? home;
  for (final day in days) {
    for (final stay in day.stays) {
      if (home == null || stay.lasted > home.lasted) home = stay;
    }
  }
  if (home == null) return null;
  var most = 0.0;
  var when = 0;
  for (final day in days) {
    for (final piece in day.pieces) {
      final track = piece is Way ? piece.track : null;
      for (var i = 0; i < (track?.length ?? 1); i++) {
        final away = (track?.spot(i) ?? piece.first).to(home.spot);
        if (away <= most) continue;
        most = away;
        when = track?.times[i] ?? piece.from;
      }
    }
  }
  if (most < 200) return null;
  return (
    name: 'Farthest from your longest stay',
    told: '${tellMetres(most)} · ${_when(days, clock(when))}',
  );
}

/// The fastest one went, for ten seconds or more: a single moment may be an echo.
Fact? _fastest(List<Day> days, DateTime Function(int) clock) {
  var most = 0.0;
  var when = 0;
  for (final day in days) {
    for (final way in day.ways) {
      final track = way.track;
      var begun = 0;
      for (var i = 1; i < track.length; i++) {
        while (track.times[i] - track.times[begun + 1] >= 10000) {
          begun++;
        }
        final took = (track.times[i] - track.times[begun]) / 1000;
        if (took < 10) continue;
        var metres = 0.0;
        for (var j = begun + 1; j <= i; j++) {
          metres += track.spot(j - 1).to(track.spot(j));
        }
        if (metres / took <= most) continue;
        most = metres / took;
        when = track.times[i];
      }
    }
  }
  if (most < 1) return null;
  return (
    name: 'Fastest',
    told: '${tellSpeed(most)} · ${_when(days, clock(when))}',
  );
}

Fact? _longestDay(List<Day> days) {
  if (days.length < 3) return null;
  final most = days.reduce((a, b) => b.metres > a.metres ? b : a);
  return (
    name: 'The day with the most',
    told: '${tellMetres(most.metres)} · ${tellShortDate(most.date)}',
  );
}

String _when(List<Day> days, DateTime time) => days.length == 1
    ? 'at ${tellTime(time)}'
    : tellShortDate(DateTime.utc(time.year, time.month, time.day));

/// [metres], beside something one can picture.
Fact? _like(double metres) {
  const things = <(double, String)>[
    (roundTheEarth, 'the way round the Earth'),
    (1233000, 'the length of the Rhine'),
    (42195, 'a marathon'),
    (8849, 'the height of Mount Everest'),
    (400, 'a lap of a running track'),
  ];
  for (final (length, name) in things) {
    final times = metres / length;
    if (times < 1) continue;
    final told = times < 9.5 ? times.toStringAsFixed(1) : '${times.round()}';
    return (name: 'That is', told: '$told × $name');
  }
  return null;
}
