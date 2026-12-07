import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/domain/balance.dart';
import 'package:kolko_yosh/domain/holidays.dart';
import 'package:kolko_yosh/domain/work_rules.dart';
import 'package:kolko_yosh/domain/work_session.dart';

void main() {
  const rules = WorkRules();
  final christmas = DateTime(2026, 12, 25); // A Friday.
  final saturday = DateTime(2026, 12, 26); // Also Sveti Stjepan.
  final thursday = DateTime(2026, 12, 24);

  group('kindOf', () {
    test('a weekday is a workday and a weekend day is a day off', () {
      expect(rules.kindOf(thursday, {}), DayKind.workday);
      expect(rules.kindOf(DateTime(2026, 12, 27), {}), DayKind.dayOff);
    });

    test('a public holiday on a weekday expects no hours', () {
      expect(rules.kindOf(christmas, {}), DayKind.holiday);
      expect(rules.expectedOn(christmas, {}), Duration.zero);
    });

    test('a public holiday on a weekend is still a holiday', () {
      expect(rules.kindOf(saturday, {}), DayKind.holiday);
    });

    test('a day the user marked beats a public holiday', () {
      final overrides = {christmas: DayKind.workday};
      expect(rules.kindOf(christmas, overrides), DayKind.workday);
      expect(rules.expectedOn(christmas, overrides), const Duration(hours: 8));
    });

    test('a day the user marked beats the weekday', () {
      final overrides = {thursday: DayKind.vacation};
      expect(rules.kindOf(thursday, overrides), DayKind.vacation);
      expect(rules.expectedOn(thursday, overrides), Duration.zero);
    });

    test('defaultKindOf ignores what the user marked', () {
      expect(rules.defaultKindOf(christmas), DayKind.holiday);
      expect(rules.defaultKindOf(thursday), DayKind.workday);
      expect(rules.defaultKindOf(DateTime(2026, 12, 27)), DayKind.dayOff);
    });

    test('holidays can be switched off', () {
      const everyWeekday = WorkRules(holidayOn: noHolidays);
      expect(everyWeekday.kindOf(christmas, {}), DayKind.workday);
    });
  });

  group('workdaysIn', () {
    test('skips weekends and public holidays', () {
      // Mon 21 Dec to Sun 3 Jan: Christmas, Sveti Stjepan, New Year and two
      // weekends fall inside.
      expect(
        rules.workdaysIn(
          first: DateTime(2026, 12, 21),
          last: DateTime(2027, 1, 3),
        ),
        [
          for (final day in [21, 22, 23, 24, 28, 29, 30, 31])
            DateTime(2026, 12, day),
        ],
      );
    });

    test('a weekend alone has no workdays', () {
      expect(
        rules.workdaysIn(
          first: DateTime(2026, 12, 12),
          last: DateTime(2026, 12, 13),
        ),
        isEmpty,
      );
    });
  });

  test('Christmas week needs 32h, not 40h', () {
    // Mon 21 to Thu 24 December, 8h each, then Christmas off.
    final sessions = [
      for (var day = 21; day <= 24; day++)
        WorkSession(
          start: DateTime(2026, 12, day, 8),
          end: DateTime(2026, 12, day, 16),
        ),
    ];
    final s = const BalanceCalculator(rules).snapshot(
      periodStart: DateTime(2026, 12, 21),
      now: DateTime(2026, 12, 27, 12), // The Sunday after.
      sessions: sessions,
    );
    expect(s.balance, Duration.zero);
  });
}
