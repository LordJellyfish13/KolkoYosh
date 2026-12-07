/// Public holidays: which days are non-working days by law.
library;

/// Easter Sunday in [year] (Gregorian calendar, as used in Croatia).
///
/// The "anonymous Gregorian" algorithm (Meeus/Jones/Butcher). The variables
/// follow the published algorithm, so it can be checked against it line by
/// line; the tests check it against known dates.
DateTime easterSunday(int year) {
  final a = year % 19;
  final b = year ~/ 100;
  final c = year % 100;
  final d = b ~/ 4;
  final e = b % 4;
  final f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4;
  final k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final n = h + l - 7 * m + 114;
  return DateTime(year, n ~/ 31, n % 31 + 1);
}

/// Croatia's public holidays in [year], by date, with their names.
///
/// Tijelovo moves with Easter, so some years it falls on the same day as a
/// fixed holiday (30 May 2024 was Dan državnosti and Tijelovo); that day's
/// name then joins both.
///
/// A holiday that falls on a weekend gets no replacement day.
Map<DateTime, String> croatianHolidays(int year) {
  final easter = easterSunday(year);
  // Calendar arithmetic: DateTime normalizes day 65 of April into June, and
  // a daylight-saving change can't shift the result off midnight.
  DateTime afterEaster(int days) =>
      DateTime(easter.year, easter.month, easter.day + days);

  final holidays = <DateTime, String>{};
  void add(DateTime day, String name) =>
      holidays.update(day, (other) => '$other i $name', ifAbsent: () => name);

  add(DateTime(year, 1, 1), 'Nova godina');
  add(DateTime(year, 1, 6), 'Sveta tri kralja');
  add(easter, 'Uskrs');
  add(afterEaster(1), 'Uskrsni ponedjeljak');
  add(DateTime(year, 5, 1), 'Praznik rada');
  add(DateTime(year, 5, 30), 'Dan državnosti');
  add(afterEaster(60), 'Tijelovo');
  add(DateTime(year, 6, 22), 'Dan antifašističke borbe');
  add(DateTime(year, 8, 5), 'Dan pobjede');
  add(DateTime(year, 8, 15), 'Velika Gospa');
  add(DateTime(year, 11, 1), 'Svi sveti');
  add(DateTime(year, 11, 18), 'Dan sjećanja');
  add(DateTime(year, 12, 25), 'Božić');
  add(DateTime(year, 12, 26), 'Sveti Stjepan');
  return holidays;
}

/// The name of the Croatian public holiday on [day], or null if it isn't one.
/// The time of day doesn't matter.
String? croatianHolidayOn(DateTime day) =>
    croatianHolidays(day.year)[DateTime(day.year, day.month, day.day)];

/// No public holidays at all: for tests, or for someone who wants every
/// weekday to count.
String? noHolidays(DateTime day) => null;
