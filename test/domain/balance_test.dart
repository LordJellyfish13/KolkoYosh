import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/domain/balance.dart';
import 'package:kolko_yosh/domain/dates.dart';
import 'package:kolko_yosh/domain/work_rules.dart';
import 'package:kolko_yosh/domain/work_session.dart';

// Week of 2026-12-07: Mon 7, Tue 8, Wed 9. Sat 5 and Sun 6 are the weekend.
DateTime dec(int day, [int hour = 0, int minute = 0]) =>
    DateTime(2026, 12, day, hour, minute);

WorkSession worked(DateTime start, DateTime end) =>
    WorkSession(start: start, end: end);

void main() {
  const calculator = BalanceCalculator();
  final monday = dec(7);

  group('flexible 40h week', () {
    final twelveHourMonday = worked(dec(7, 8), dec(7, 20));

    test('a 12h Monday banks +4h, so Tuesday needs only 4h', () {
      final s = calculator.snapshot(
        periodStart: monday,
        now: dec(8, 7),
        sessions: [twelveHourMonday],
      );
      expect(s.balanceBeforeToday, const Duration(hours: 4));
      // Stopping before starting Tuesday: +4h banked, 8h short today.
      expect(s.balance, const Duration(hours: -4));
      expect(s.remainingToday, const Duration(hours: 4));
    });

    test('after 4h on Tuesday the day is done, and Wednesday banks 0', () {
      final sessions = [twelveHourMonday, worked(dec(8, 8), dec(8, 12))];

      final tuesday = calculator.snapshot(
        periodStart: monday,
        now: dec(8, 12, 30),
        sessions: sessions,
      );
      expect(tuesday.balance, Duration.zero);
      expect(tuesday.remainingToday, Duration.zero);

      final wednesday = calculator.snapshot(
        periodStart: monday,
        now: dec(9, 7),
        sessions: sessions,
      );
      expect(wednesday.balanceBeforeToday, Duration.zero);
      expect(wednesday.balance, const Duration(hours: -8));
      expect(wednesday.remainingToday, const Duration(hours: 8));
    });

    test('time past today\'s target shows in the balance right away', () {
      final s = calculator.snapshot(
        periodStart: monday,
        now: dec(7, 19),
        sessions: [worked(dec(7, 8), dec(7, 19))],
      );
      expect(s.balance, const Duration(hours: 3));
    });

    test('a missed workday goes negative and adds to tomorrow', () {
      final s = calculator.snapshot(
        periodStart: monday,
        now: dec(8, 7),
        sessions: const [],
      );
      expect(s.balanceBeforeToday, const Duration(hours: -8));
      expect(s.balance, const Duration(hours: -16));
      expect(s.remainingToday, const Duration(hours: 16));
    });
  });

  test('a running session counts up to now', () {
    final s = calculator.snapshot(
      periodStart: monday,
      now: dec(7, 11, 30),
      sessions: [WorkSession(start: dec(7, 8))],
    );
    expect(s.workedToday, const Duration(hours: 3, minutes: 30));
    expect(s.remainingToday, const Duration(hours: 4, minutes: 30));
  });

  test('weekend work is all overtime', () {
    final s = calculator.snapshot(
      periodStart: dec(5),
      now: dec(7, 7),
      sessions: [worked(dec(5, 10), dec(5, 13))],
    );
    expect(s.balanceBeforeToday, const Duration(hours: 3));
    expect(s.expectedToday, const Duration(hours: 8));
  });

  test('a session past midnight counts on the day it started', () {
    final s = calculator.snapshot(
      periodStart: monday,
      now: dec(8, 9),
      sessions: [worked(dec(7, 20), dec(8, 2))],
    );
    expect(s.balanceBeforeToday, const Duration(hours: -2));
    expect(s.workedToday, Duration.zero);
  });

  test('sessions before the period start are ignored', () {
    final s = calculator.snapshot(
      periodStart: dec(1),
      now: dec(2, 7),
      sessions: [worked(DateTime(2026, 11, 30, 8), DateTime(2026, 11, 30, 20))],
    );
    expect(s.balanceBeforeToday, const Duration(hours: -8));
  });

  group('day overrides', () {
    test('a vacation day expects nothing', () {
      final s = calculator.snapshot(
        periodStart: monday,
        now: dec(8, 7),
        sessions: const [],
        overrides: {monday: DayKind.vacation},
      );
      expect(s.balanceBeforeToday, Duration.zero);
    });

    test('a Saturday marked as a workday expects the daily target', () {
      final s = calculator.snapshot(
        periodStart: dec(5),
        now: dec(6, 7),
        sessions: const [],
        overrides: {dec(5): DayKind.workday},
      );
      expect(s.balanceBeforeToday, const Duration(hours: -8));
    });

    test('today as a holiday needs no hours', () {
      final s = calculator.snapshot(
        periodStart: monday,
        now: dec(7, 9),
        sessions: const [],
        overrides: {monday: DayKind.holiday},
      );
      expect(s.expectedToday, Duration.zero);
      expect(s.remainingToday, Duration.zero);
    });
  });

  group('expectedFrom (when tracking started)', () {
    test('days before it are not missed', () {
      // Tue 1 to Thu 3 Dec expect nothing; Fri 4 Dec does.
      final s = calculator.snapshot(
        periodStart: dec(1),
        now: dec(7, 7),
        sessions: const [],
        expectedFrom: dec(4),
      );
      expect(s.balanceBeforeToday, const Duration(hours: -8));
    });

    test('hours worked before it are all overtime: a one-off', () {
      final s = calculator.snapshot(
        periodStart: dec(1),
        now: dec(7, 7),
        sessions: [worked(dec(2, 8), dec(2, 12))],
        expectedFrom: dec(7),
      );
      expect(s.balanceBeforeToday, const Duration(hours: 4));
    });

    test('without it, every day of the period expects its hours', () {
      final s = calculator.snapshot(
        periodStart: dec(1),
        now: dec(7, 7),
        sessions: const [],
      );
      expect(s.balanceBeforeToday, const Duration(hours: -32));
    });
  });

  test('balanceBetween sums a closed period', () {
    final week = [
      for (var day = 7; day <= 11; day++) worked(dec(day, 8), dec(day, 17)),
    ];
    final balance = calculator.balanceBetween(
      from: monday,
      until: dec(14),
      sessions: week,
      now: dec(20),
    );
    expect(balance, const Duration(hours: 5));
  });

  test('a custom daily target changes what each day expects', () {
    const sixHourDays = BalanceCalculator(
      WorkRules(dailyTarget: Duration(hours: 6)),
    );
    final s = sixHourDays.snapshot(
      periodStart: monday,
      now: dec(8, 7),
      sessions: [worked(dec(7, 8), dec(7, 16))],
    );
    expect(s.balanceBeforeToday, const Duration(hours: 2));
  });

  group('monthBalance', () {
    const november = YearMonth(2026, 11);
    const december = YearMonth(2026, 12);
    // Thu 26 Nov: 8h. Fri 27 Nov: 10h. Mon 30 Nov: nothing.
    final lateNovember = [
      worked(DateTime(2026, 11, 26, 8), DateTime(2026, 11, 26, 16)),
      worked(DateTime(2026, 11, 27, 8), DateTime(2026, 11, 27, 18)),
    ];

    test('a past month: how it ended, counting every day', () {
      final balance = calculator.monthBalance(
        month: november,
        now: dec(7, 10),
        sessions: lateNovember,
        expectedFrom: DateTime(2026, 11, 26),
      );
      // 0 on Thursday, +2h on Friday, -8h for the missed Monday.
      expect(balance, const Duration(hours: -6));
    });

    test('the current month: the same number as the home screen', () {
      final sessions = [worked(dec(7, 8), dec(7, 20))];
      final balance = calculator.monthBalance(
        month: december,
        now: dec(8, 7),
        sessions: sessions,
        expectedFrom: monday,
      );
      final home = calculator.snapshot(
        periodStart: december.firstDay,
        now: dec(8, 7),
        sessions: sessions,
        expectedFrom: monday,
      );
      // +4h from Monday, minus Tuesday's 8h not worked yet.
      expect(balance, const Duration(hours: -4));
      expect(balance, home.balance);
    });

    test('a month before tracking started only counts its hours', () {
      final balance = calculator.monthBalance(
        month: november,
        now: dec(8, 7),
        sessions: lateNovember,
        expectedFrom: monday,
      );
      // 8h + 10h, and none of November's workdays count as missed.
      expect(balance, const Duration(hours: 18));
    });

    test('a month that has not started has no balance yet', () {
      final balance = calculator.monthBalance(
        month: december.next,
        now: dec(8, 7),
        sessions: const [],
        expectedFrom: monday,
      );
      expect(balance, isNull);
    });
  });
}
