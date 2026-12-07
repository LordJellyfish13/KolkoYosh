import '../domain/work_rules.dart';
import 'format.dart';

/// The home screen's line about today: how much is left on a workday, or
/// what kind of day it is on a day that expects no hours, so a weekend
/// doesn't nag about last week's missing hours.
///
/// [remaining] is how much more today needs (`BalanceSnapshot.remainingToday`).
String todayHeadline({
  required DateTime today,
  required Map<DateTime, DayKind> overrides,
  required Duration remaining,
  WorkRules rules = const WorkRules(),
}) => switch (rules.kindOf(today, overrides)) {
  DayKind.workday =>
    remaining == Duration.zero
        ? 'Za danas si gotov ✓'
        : 'Kolko još: ${formatDuration(remaining)}',
  DayKind.holiday => switch (rules.holidayOn(today)) {
    // The user marked the day as a holiday that isn't a public one.
    null => 'Danas je praznik',
    final name => 'Danas je $name',
  },
  DayKind.vacation => 'Godišnji odmor – uživaj!',
  DayKind.sickLeave => 'Bolovanje – brzo ozdravi!',
  DayKind.dayOff =>
    rules.workdays.contains(today.weekday)
        ? 'Slobodan dan – odmori se!'
        : 'Vikend je – odmori se!',
};

/// A short name for the kind of day [day] is, like 'Božić', 'Vikend' or
/// 'Godišnji odmor'.
String dayLabel(
  DateTime day,
  Map<DateTime, DayKind> overrides, {
  WorkRules rules = const WorkRules(),
}) => switch (rules.kindOf(day, overrides)) {
  DayKind.workday => 'Radni dan',
  DayKind.holiday => rules.holidayOn(day) ?? 'Praznik',
  DayKind.vacation => 'Godišnji odmor',
  DayKind.sickLeave => 'Bolovanje',
  DayKind.dayOff =>
    rules.workdays.contains(day.weekday) ? 'Slobodan dan' : 'Vikend',
};
