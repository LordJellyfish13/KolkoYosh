import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/domain/holidays.dart';
import 'package:kolko_yosh/domain/work_rules.dart';
import 'package:kolko_yosh/ui/day_text.dart';

void main() {
  final thursday = DateTime(2026, 12, 24, 10);
  final christmas = DateTime(2026, 12, 25, 10);
  final sunday = DateTime(2026, 12, 27, 10);
  const fiveHours = Duration(hours: 5);

  String headline(
    DateTime today, {
    Map<DateTime, DayKind> overrides = const {},
    Duration remaining = fiveHours,
    WorkRules rules = const WorkRules(),
  }) => todayHeadline(
    today: today,
    overrides: overrides,
    remaining: remaining,
    rules: rules,
  );

  group('on a workday', () {
    test('says how much is left', () {
      expect(headline(thursday), 'Kolko još: 5h 00m');
    });

    test('says when the day is done', () {
      expect(
        headline(thursday, remaining: Duration.zero),
        'Za danas si gotov ✓',
      );
    });
  });

  group('on a day that expects no hours, names the day instead of nagging', () {
    test('a public holiday', () {
      expect(headline(christmas), 'Danas je Božić');
    });

    test('a weekend', () {
      expect(headline(sunday), 'Vikend je – odmori se!');
    });

    test('vacation', () {
      final overrides = {DateTime(2026, 12, 24): DayKind.vacation};
      expect(
        headline(thursday, overrides: overrides),
        'Godišnji odmor – uživaj!',
      );
    });

    test('sick leave', () {
      final overrides = {DateTime(2026, 12, 24): DayKind.sickLeave};
      expect(
        headline(thursday, overrides: overrides),
        'Bolovanje – brzo ozdravi!',
      );
    });

    test('a weekday marked as a day off', () {
      final overrides = {DateTime(2026, 12, 24): DayKind.dayOff};
      expect(
        headline(thursday, overrides: overrides),
        'Slobodan dan – odmori se!',
      );
    });

    test('a day marked as a holiday that is not a public one', () {
      final overrides = {DateTime(2026, 12, 24): DayKind.holiday};
      expect(headline(thursday, overrides: overrides), 'Danas je praznik');
    });
  });

  test('a public holiday marked as a workday asks for hours again', () {
    final overrides = {DateTime(2026, 12, 25): DayKind.workday};
    expect(headline(christmas, overrides: overrides), 'Kolko još: 5h 00m');
  });

  test('with holidays switched off, Christmas is an ordinary Friday', () {
    expect(
      headline(christmas, rules: const WorkRules(holidayOn: noHolidays)),
      'Kolko još: 5h 00m',
    );
  });

  group('dayLabel', () {
    String label(DateTime day, [Map<DateTime, DayKind> overrides = const {}]) =>
        dayLabel(day, overrides);

    test('names each kind of day', () {
      expect(label(thursday), 'Radni dan');
      expect(label(christmas), 'Božić');
      expect(label(sunday), 'Vikend');
      expect(
        label(thursday, {DateTime(2026, 12, 24): DayKind.vacation}),
        'Godišnji odmor',
      );
      expect(
        label(thursday, {DateTime(2026, 12, 24): DayKind.sickLeave}),
        'Bolovanje',
      );
      expect(
        label(thursday, {DateTime(2026, 12, 24): DayKind.dayOff}),
        'Slobodan dan',
      );
      expect(
        label(thursday, {DateTime(2026, 12, 24): DayKind.holiday}),
        'Praznik',
      );
    });
  });

  test('workdaysText uses the right Croatian plural', () {
    final expected = {
      0: '0 radnih dana',
      1: '1 radni dan',
      2: '2 radna dana',
      4: '4 radna dana',
      5: '5 radnih dana',
      11: '11 radnih dana',
      12: '12 radnih dana',
      14: '14 radnih dana',
      21: '21 radni dan',
      22: '22 radna dana',
      25: '25 radnih dana',
      111: '111 radnih dana',
    };
    for (final MapEntry(key: count, value: text) in expected.entries) {
      expect(workdaysText(count), text);
    }
  });
}
