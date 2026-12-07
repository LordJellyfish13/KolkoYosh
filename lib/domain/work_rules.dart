import 'dates.dart';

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
  });

  /// Hours expected on each workday.
  final Duration dailyTarget;

  /// The weekdays (as [DateTime.weekday] values) that are workdays by default.
  final Set<int> workdays;

  /// The kind of [day], given the days the user marked differently.
  DayKind kindOf(DateTime day, Map<DateTime, DayKind> overrides) =>
      overrides[dateOnly(day)] ??
      (workdays.contains(day.weekday) ? DayKind.workday : DayKind.dayOff);

  /// The time [day] expects: [dailyTarget] on a workday, otherwise nothing.
  Duration expectedOn(DateTime day, Map<DateTime, DayKind> overrides) =>
      kindOf(day, overrides) == DayKind.workday ? dailyTarget : Duration.zero;
}
