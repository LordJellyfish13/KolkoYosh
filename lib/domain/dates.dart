/// The local calendar day of [t], at midnight.
DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

/// The calendar day after [day].
///
/// Uses calendar arithmetic rather than `add(Duration(days: 1))`, so a
/// daylight-saving change can't shift the result off midnight.
DateTime nextDay(DateTime day) => DateTime(day.year, day.month, day.day + 1);

/// A calendar month: the unit monthly quotas are set for.
final class YearMonth implements Comparable<YearMonth> {
  const YearMonth(this.year, this.month) : assert(month >= 1 && month <= 12);

  YearMonth.of(DateTime t) : this(t.year, t.month);

  final int year;
  final int month;

  /// Months since year 0, so months can be compared and ordered as integers.
  int get index => year * 12 + (month - 1);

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
