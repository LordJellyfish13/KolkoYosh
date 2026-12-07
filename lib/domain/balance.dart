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

  /// The headline number: where the period stands if the user stops working
  /// now. Today counts like any other day, as far as it has got: from 06:00
  /// a workday starts 8h lower and climbs back as the hours come in. Not
  /// from midnight, so working past midnight doesn't drop the number.
  Duration get balance => balanceBeforeToday + workedToday - expectedToday;

  /// How much more to work today to get the balance back to zero: with +4h
  /// banked, an 8h day needs only 4h. Zero once the balance is zero or more.
  Duration get remainingToday => balance.isNegative ? -balance : Duration.zero;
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

  // About `expectedFrom` below: the day the user started tracking. Days
  // before it expect nothing, so whatever was worked on them is all
  // overtime: a one-off, not a missed day. Without it, every day of the
  // period expects its usual hours.

  /// Time worked minus time expected over the days from [from] up to, but not
  /// including, [until].
  Duration balanceBetween({
    required DateTime from,
    required DateTime until,
    required Iterable<WorkSession> sessions,
    required DateTime now,
    Map<DateTime, DayKind> overrides = const {},
    DateTime? expectedFrom,
  }) => _balance(
    dateOnly(from),
    dateOnly(until),
    workedPerDay(sessions, now),
    overrides,
    dateOnly(expectedFrom ?? from),
  );

  /// The balance at [now] for the period starting on [periodStart].
  BalanceSnapshot snapshot({
    required DateTime periodStart,
    required DateTime now,
    required Iterable<WorkSession> sessions,
    Map<DateTime, DayKind> overrides = const {},
    DateTime? expectedFrom,
  }) {
    final today = dateOnly(now);
    final worked = workedPerDay(sessions, now);
    final expectedStart = dateOnly(expectedFrom ?? periodStart);
    return BalanceSnapshot(
      balanceBeforeToday: _balance(
        dateOnly(periodStart),
        today,
        worked,
        overrides,
        expectedStart,
      ),
      workedToday: worked[today] ?? Duration.zero,
      // Before the new day starts (06:00), today expects nothing yet.
      expectedToday: now.isBefore(rules.dayStartsAt(today))
          ? Duration.zero
          : _expectedOn(today, overrides, expectedStart),
    );
  }

  /// Time worked on the days from [from] up to, but not including, [until],
  /// whatever those days expect; a running session counts up to [now].
  Duration workedBetween({
    required DateTime from,
    required DateTime until,
    required Iterable<WorkSession> sessions,
    required DateTime now,
  }) {
    final first = dateOnly(from);
    final end = dateOnly(until);
    var total = Duration.zero;
    for (final session in sessions) {
      if (!session.day.isBefore(first) && session.day.isBefore(end)) {
        total += session.durationAt(now);
      }
    }
    return total;
  }

  /// The hours the days from [from] up to, but not including, [until]
  /// expect: a month's regular hours, before any overtime.
  Duration expectedBetween({
    required DateTime from,
    required DateTime until,
    Map<DateTime, DayKind> overrides = const {},
  }) {
    var total = Duration.zero;
    for (var day = dateOnly(from); day.isBefore(until); day = nextDay(day)) {
      total += rules.expectedOn(day, overrides);
    }
    return total;
  }

  /// [month]'s balance as it stands at [now]: how a past month ended, the
  /// same number the home screen shows for the current month, or null for a
  /// month that hasn't started yet.
  Duration? monthBalance({
    required YearMonth month,
    required DateTime now,
    required Iterable<WorkSession> sessions,
    Map<DateTime, DayKind> overrides = const {},
    DateTime? expectedFrom,
  }) {
    if (now.isBefore(month.firstDay)) return null;
    // The current month is exactly the home screen's live balance; a past
    // month counts all its days.
    if (now.isBefore(month.next.firstDay)) {
      return snapshot(
        periodStart: month.firstDay,
        now: now,
        sessions: sessions,
        overrides: overrides,
        expectedFrom: expectedFrom,
      ).balance;
    }
    return balanceBetween(
      from: month.firstDay,
      until: month.next.firstDay,
      sessions: sessions,
      now: now,
      overrides: overrides,
      expectedFrom: expectedFrom,
    );
  }

  Duration _balance(
    DateTime from,
    DateTime until,
    Map<DateTime, Duration> worked,
    Map<DateTime, DayKind> overrides,
    DateTime expectedFrom,
  ) {
    var balance = Duration.zero;
    for (var day = from; day.isBefore(until); day = nextDay(day)) {
      balance +=
          (worked[day] ?? Duration.zero) -
          _expectedOn(day, overrides, expectedFrom);
    }
    return balance;
  }

  Duration _expectedOn(
    DateTime day,
    Map<DateTime, DayKind> overrides,
    DateTime expectedFrom,
  ) => day.isBefore(expectedFrom)
      ? Duration.zero
      : rules.expectedOn(day, overrides);
}
