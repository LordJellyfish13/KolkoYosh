import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/domain/holidays.dart';

void main() {
  group('easterSunday', () {
    // Known dates, including the earliest (22 Mar) and latest (25 Apr) Easter
    // can fall on.
    final known = {
      2000: DateTime(2000, 4, 23),
      2008: DateTime(2008, 3, 23),
      2019: DateTime(2019, 4, 21),
      2024: DateTime(2024, 3, 31),
      2025: DateTime(2025, 4, 20),
      2026: DateTime(2026, 4, 5),
      2027: DateTime(2027, 3, 28),
      2028: DateTime(2028, 4, 16),
      2038: DateTime(2038, 4, 25),
      2285: DateTime(2285, 3, 22),
    };
    for (final MapEntry(key: year, value: easter) in known.entries) {
      test('$year', () => expect(easterSunday(year), easter));
    }

    test('is always a Sunday', () {
      for (var year = 1990; year <= 2100; year++) {
        expect(easterSunday(year).weekday, DateTime.sunday, reason: '$year');
      }
    });
  });

  group('croatianHolidays', () {
    test('has the 14 holidays of 2026', () {
      expect(croatianHolidays(2026), {
        DateTime(2026, 1, 1): 'Nova godina',
        DateTime(2026, 1, 6): 'Sveta tri kralja',
        DateTime(2026, 4, 5): 'Uskrs',
        DateTime(2026, 4, 6): 'Uskrsni ponedjeljak',
        DateTime(2026, 5, 1): 'Praznik rada',
        DateTime(2026, 5, 30): 'Dan državnosti',
        DateTime(2026, 6, 4): 'Tijelovo',
        DateTime(2026, 6, 22): 'Dan antifašističke borbe',
        DateTime(2026, 8, 5): 'Dan pobjede',
        DateTime(2026, 8, 15): 'Velika Gospa',
        DateTime(2026, 11, 1): 'Svi sveti',
        DateTime(2026, 11, 18): 'Dan sjećanja',
        DateTime(2026, 12, 25): 'Božić',
        DateTime(2026, 12, 26): 'Sveti Stjepan',
      });
    });

    test('moves the Easter holidays with Easter', () {
      final holidays = croatianHolidays(2027);
      expect(holidays[DateTime(2027, 3, 29)], 'Uskrsni ponedjeljak');
      expect(holidays[DateTime(2027, 5, 27)], 'Tijelovo');
      expect(holidays, hasLength(14));
    });

    test('Tijelovo is always a Thursday', () {
      for (var year = 1990; year <= 2100; year++) {
        final tijelovo = croatianHolidays(year).entries
            .singleWhere((e) => e.value.contains('Tijelovo'))
            .key;
        expect(tijelovo.weekday, DateTime.thursday, reason: '$year');
      }
    });

    test('two holidays on the same day keep both names', () {
      // Easter 2024 was 31 March, so Tijelovo fell on Dan državnosti.
      final holidays = croatianHolidays(2024);
      expect(holidays[DateTime(2024, 5, 30)], 'Dan državnosti i Tijelovo');
      expect(holidays, hasLength(13));

      // Easter 2000 was 23 April, so Tijelovo fell on 22 June.
      expect(
        croatianHolidays(2000)[DateTime(2000, 6, 22)],
        'Tijelovo i Dan antifašističke borbe',
      );
    });
  });

  group('croatianHolidayOn', () {
    test('finds a holiday at any time of day', () {
      expect(croatianHolidayOn(DateTime(2026, 12, 25)), 'Božić');
      expect(croatianHolidayOn(DateTime(2026, 12, 25, 23, 59)), 'Božić');
    });

    test('is null on an ordinary day', () {
      expect(croatianHolidayOn(DateTime(2026, 12, 24)), isNull);
    });
  });
}
