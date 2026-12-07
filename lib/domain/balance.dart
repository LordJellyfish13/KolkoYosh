import 'dates.dart';
import 'work_rules.dart';
import 'work_session.dart';

/// Where the user stands at one moment within a balance period (a month, or
/// all time if the balance carries over).
class BalanceSnapshot {
  const BalanceSnapshot({
    required this.balanceBeforeToday,
    required this.workedToday,
    required this.expectedToday,
  });

  /// Time worked minus time expected over the period's days before today.
  final Duration balanceBeforeToday;

  /// Time worked today so far, including a running session.
  final Duration workedToday;

  /// The time today expects: the daily target on a workday, otherwise zero.
  final Duration expectedToday;

  /// The headline number: the balance up to today, plus whatever today has
  /// gone past its target.
  ///
  /// Today's shortfall is only counted once the day is over, so the number
  /// doesn't start every morning at -8h.
  Duration get balance {
    final todaySurplus = workedToday - expectedToday;
    return todaySurplus.isNegative
        ? balanceBeforeToday
        : balanceBeforeToday + todaySurplus;
  }

  /// How much more to work today for the period to end today at zero or
  /// above: with +4h banked, an 8h day needs only 4h.
  Duration get remainingToday {
    final remaining = expectedToday - workedToday - balanceBeforeToday;
    return remaining.isNegative ? Duration.zero : remaining;
  }
}

/// The day a period's balance counts from: [periodStart], or the day of the
/// user's first clock-in if that is later, so days before they started using
/// the app don't count as missed. Before any clock-in, that is today.
DateTime countingStart({
  required DateTime periodStart,
  required DateTime? firstClockIn,
  required DateTime now,
}) {
  final period = dateOnly(periodStart);
  final tracking = dateOnly(firstClockIn ?? now);
  return tracking.isAfter(period) ? tracking : period;
}

/// Works out overtime balances from work sessions.
class BalanceCalculator {
  const BalanceCalculator([this.rules = const WorkRules()]);

  final WorkRules rules;

  /// Time worked per calendar day, with each session counted on the day it
  /// started and a running session counted up to [now].
  Map<DateTime, Duration> workedPerDay(
    Iterable<WorkSession> sessions,
    DateTime now,
  ) {
    final perDay = <DateTime, Duration>{};
    for (final session in sessions) {
      perDay.update(
        session.day,
        (sum) => sum + session.durationAt(now),
        ifAbsent: () => session.durationAt(now),
      );
    }
    return perDay;
  }

  /// Time worked minus time expected over the days from [from] up to, but not
  /// including, [until].
  Duration balanceBetween({
    required DateTime from,
    required DateTime until,
    required Iterable<WorkSession> sessions,
    required DateTime now,
    Map<DateTime, DayKind> overrides = const {},
  }) => _balance(
    dateOnly(from),
    dateOnly(until),
    workedPerDay(sessions, now),
    overrides,
  );

  /// The balance at [now] for the period starting on [periodStart].
  BalanceSnapshot snapshot({
    required DateTime periodStart,
    required DateTime now,
    required Iterable<WorkSession> sessions,
    Map<DateTime, DayKind> overrides = const {},
  }) {
    final today = dateOnly(now);
    final worked = workedPerDay(sessions, now);
    return BalanceSnapshot(
      balanceBeforeToday: _balance(
        dateOnly(periodStart),
        today,
        worked,
        overrides,
      ),
      workedToday: worked[today] ?? Duration.zero,
      expectedToday: rules.expectedOn(today, overrides),
    );
  }

  /// [month]'s balance as it stands at [now]: how a past month ended, the
  /// same number the home screen shows for the current month, or null for a
  /// month that hasn't started yet.
  ///
  /// Like the home screen, it counts from [firstClockIn] if that came later
  /// than the month's start.
  Duration? monthBalance({
    required YearMonth month,
    required DateTime now,
    required DateTime? firstClockIn,
    required Iterable<WorkSession> sessions,
    Map<DateTime, DayKind> overrides = const {},
  }) {
    if (now.isBefore(month.firstDay)) return null;
    final from = countingStart(
      periodStart: month.firstDay,
      firstClockIn: firstClockIn,
      now: now,
    );
    final end = month.next.firstDay;
    if (now.isBefore(end)) {
      return snapshot(
        periodStart: from,
        now: now,
        sessions: sessions,
        overrides: overrides,
      ).balance;
    }
    return balanceBetween(
      from: from,
      until: end,
      sessions: sessions,
      now: now,
      overrides: overrides,
    );
  }

  Duration _balance(
    DateTime from,
    DateTime until,
    Map<DateTime, Duration> worked,
    Map<DateTime, DayKind> overrides,
  ) {
    var balance = Duration.zero;
    for (var day = from; day.isBefore(until); day = nextDay(day)) {
      balance +=
          (worked[day] ?? Duration.zero) - rules.expectedOn(day, overrides);
    }
    return balance;
  }
}
