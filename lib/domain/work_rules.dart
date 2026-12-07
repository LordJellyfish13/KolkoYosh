import 'dates.dart';
import 'holidays.dart';

/// Finds the public holiday on a day: its name, or null if there is none.
typedef HolidayLookup = String? Function(DateTime day);

/// What kind of day a calendar date is. Only [workday] expects hours; on every
/// other kind, all time worked counts as overtime.
enum DayKind {
  workday,

  /// A day with no hours expected, such as a weekend.
  dayOff,
  holiday,
  vacation,
  sickLeave,
}

/// The rules that decide how many hours each day expects.
class WorkRules {
  const WorkRules({
    this.dailyTarget = const Duration(hours: 8),
    this.workdays = const {
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
    },
    this.holidayOn = croatianHolidayOn,
    this.newDayAt = const Duration(hours: 6),
  });

  /// Hours expected on each workday.
  final Duration dailyTarget;

  /// The weekdays (as [DateTime.weekday] values) that are workdays by default.
  final Set<int> workdays;

  /// Which days are public holidays.
  final HolidayLookup holidayOn;

  /// When a day starts expecting its hours, as time after midnight. Until
  /// then it's still the night after the day before: someone working past
  /// midnight is finishing yesterday, not already behind on today.
  final Duration newDayAt;

  /// The moment [day] starts expecting its hours: 06:00 by default.
  DateTime dayStartsAt(DateTime day) =>
      atTime(dateOnly(day), newDayAt.inHours, newDayAt.inMinutes.remainder(60));

  /// The kind of [day], given the days the user marked differently.
  ///
  /// A day the user marked wins, so a holiday they worked can be marked as a
  /// workday; then public holidays; then the weekday decides.
  DayKind kindOf(DateTime day, Map<DateTime, DayKind> overrides) =>
      overrides[dateOnly(day)] ?? defaultKindOf(day);

  /// The kind [day] has unless the user marks it: a public holiday, or else
  /// a workday or day off by its weekday.
  DayKind defaultKindOf(DateTime day) => holidayOn(day) != null
      ? DayKind.holiday
      : workdays.contains(day.weekday)
      ? DayKind.workday
      : DayKind.dayOff;

  /// The days from [first] to [last], both included, that are workdays unless
  /// marked otherwise: the days a vacation over that period uses up.
  /// Weekends and public holidays are left out.
  List<DateTime> workdaysIn({
    required DateTime first,
    required DateTime last,
  }) => [
    for (final day in daysFromTo(first, last))
      if (defaultKindOf(day) == DayKind.workday) day,
  ];

  /// The time [day] expects: [dailyTarget] on a workday, otherwise nothing.
  Duration expectedOn(DateTime day, Map<DateTime, DayKind> overrides) =>
      kindOf(day, overrides) == DayKind.workday ? dailyTarget : Duration.zero;
}
