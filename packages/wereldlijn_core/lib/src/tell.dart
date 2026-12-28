/// Numbers, dates and times in words, as grondwet writes them (8).
library;

const List<String> months = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const List<String> weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// *Friday 27 November 2026*.
String tellDate(DateTime date) =>
    '${weekdays[date.weekday - 1]} ${date.day} ${months[date.month - 1]} '
    '${date.year}';

/// *Fri 27 Nov*, for where there is little room.
String tellShortDate(DateTime date) =>
    '${weekdays[date.weekday - 1].substring(0, 3)} ${date.day} '
    '${months[date.month - 1].substring(0, 3)}';

/// *20:05*.
String tellTime(DateTime time) =>
    '${'${time.hour}'.padLeft(2, '0')}:${'${time.minute}'.padLeft(2, '0')}';

/// *840 m*, *8.4 km*, *124 km*.
String tellMetres(double metres) {
  if (metres < 995) return '${(metres / 10).round() * 10} m';
  final km = metres / 1000;
  return km < 99.95 ? '${km.toStringAsFixed(1)} km' : '${km.round()} km';
}

/// *45 min*, *8 h 05*, *3 days*.
String tellLasted(int milliseconds) {
  final minutes = (milliseconds / 60000).round();
  if (minutes < 60) return '$minutes min';
  if (minutes >= 72 * 60) return '${(minutes / 1440).round()} days';
  return '${minutes ~/ 60} h ${'${minutes % 60}'.padLeft(2, '0')}';
}

/// *18 km/h*.
String tellSpeed(double metresPerSecond) =>
    '${(metresPerSecond * 3.6).round()} km/h';
