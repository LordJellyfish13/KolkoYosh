/// The local calendar day of [t], at midnight.
DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

/// The calendar day after [day].
///
/// Uses calendar arithmetic rather than `add(Duration(days: 1))`, so a
/// daylight-saving change can't shift the result off midnight.
DateTime nextDay(DateTime day) => DateTime(day.year, day.month, day.day + 1);

/// [day] at [hour]:[minute].
DateTime atTime(DateTime day, int hour, int minute) =>
    DateTime(day.year, day.month, day.day, hour, minute);

/// The first moment after [after] when the clock shows [hour]:[minute]: the
/// same day if that is still to come, otherwise the next day. A shift from
/// 22:00 that ends at 02:00 ends the next morning.
DateTime nextAtTime(DateTime after, int hour, int minute) {
  final sameDay = atTime(after, hour, minute);
  return sameDay.isAfter(after)
      ? sameDay
      : atTime(nextDay(after), hour, minute);
}

/// Every day from [first] to [last], both included, at midnight: the days of
/// a period the way people say it ("21 to 24 December" includes the 24th).
/// Empty if [last] is before [first].
List<DateTime> daysFromTo(DateTime first, DateTime last) {
  final end = dateOnly(last);
  return [
    for (var day = dateOnly(first); !day.isAfter(end); day = nextDay(day)) day,
  ];
}

/// How many calendar days [b] is after [a], ignoring the time of day.
///
/// Compares the dates in UTC: two local midnights can be 23 or 25 hours apart
/// when the clocks change, which would throw off a plain difference.
int calendarDaysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// A calendar month: the unit monthly quotas are set for.
final class YearMonth implements Comparable<YearMonth> {
  const YearMonth(this.year, this.month) : assert(month >= 1 && month <= 12);

  YearMonth.of(DateTime t) : this(t.year, t.month);

  /// The month [index] months after the start of year 0: the reverse of
  /// [index].
  YearMonth.fromIndex(int index) : this(index ~/ 12, index % 12 + 1);

  final int year;
  final int month;

  /// Months since year 0, so months can be compared and ordered as integers.
  int get index => year * 12 + (month - 1);

  /// The month after this one: December 2026 is followed by January 2027.
  YearMonth get next => YearMonth.fromIndex(index + 1);

  /// The month before this one.
  YearMonth get previous => YearMonth.fromIndex(index - 1);

  /// Midnight on the first day of this month.
  DateTime get firstDay => DateTime(year, month);

  @override
  int compareTo(YearMonth other) => index.compareTo(other.index);

  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => '$year-${month.toString().padLeft(2, '0')}';
}
