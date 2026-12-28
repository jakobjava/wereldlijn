/// What of the line is looked at: a day, a week, a month, a year, or all of it.
library;

import 'package:meta/meta.dart';

import 'tell.dart';

enum Reach { day, week, month, year, all }

/// The midnight, in UTC, of the day it is by the clock at [time].
DateTime dateOf(DateTime time) => DateTime.utc(time.year, time.month, time.day);

@immutable
class Span {
  const Span._(this.reach, this.from, this.until);

  /// The day, week, month or year [date] is in.
  factory Span.of(Reach reach, DateTime date) => switch (reach) {
    Reach.day => Span._(
      reach,
      date,
      DateTime.utc(date.year, date.month, date.day + 1),
    ),
    Reach.week => () {
      final monday = date.day - date.weekday + 1;
      return Span._(
        reach,
        DateTime.utc(date.year, date.month, monday),
        DateTime.utc(date.year, date.month, monday + 7),
      );
    }(),
    Reach.month => Span._(
      reach,
      DateTime.utc(date.year, date.month),
      DateTime.utc(date.year, date.month + 1),
    ),
    Reach.year => Span._(
      reach,
      DateTime.utc(date.year),
      DateTime.utc(date.year + 1),
    ),
    Reach.all => all,
  };

  static final Span all = Span._(
    Reach.all,
    DateTime.utc(1),
    DateTime.utc(9999),
  );

  final Reach reach;

  /// Its first day, and the first after it.
  final DateTime from;
  final DateTime until;

  bool has(DateTime date) => !date.isBefore(from) && date.isBefore(until);

  /// Its name, as it is written over what is open.
  String get name => switch (reach) {
    Reach.day => tellDate(from),
    Reach.week => 'Week ${weekOf(from)} · ${from.add(_toThursday).year}',
    Reach.month => '${months[from.month - 1]} ${from.year}',
    Reach.year => '${from.year}',
    Reach.all => 'Your whole line',
  };

  /// The same where the year is plain, and there is little room.
  String get shortName => switch (reach) {
    Reach.day => tellShortDate(from),
    Reach.week => 'Week ${weekOf(from)}',
    Reach.month => months[from.month - 1],
    Reach.year => '${from.year}',
    Reach.all => 'All of it',
  };

  static const Duration _toThursday = Duration(days: 3);

  @override
  bool operator ==(Object other) =>
      other is Span && other.reach == reach && other.from == from;

  @override
  int get hashCode => Object.hash(reach, from);

  @override
  String toString() => name;
}

/// Which week of its year [date] is in: the one with the first Thursday is 1.
int weekOf(DateTime date) {
  final thursday = DateTime.utc(
    date.year,
    date.month,
    date.day - date.weekday + 4,
  );
  return thursday.difference(DateTime.utc(thursday.year)).inDays ~/ 7 + 1;
}
