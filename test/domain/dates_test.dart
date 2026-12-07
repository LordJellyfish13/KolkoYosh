import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/domain/dates.dart';

void main() {
  group('nextAtTime', () {
    final tenPm = DateTime(2026, 12, 7, 22);

    test('later the same day', () {
      expect(
        nextAtTime(DateTime(2026, 12, 7, 8), 16, 30),
        DateTime(2026, 12, 7, 16, 30),
      );
    });

    test('rolls over to the next morning', () {
      expect(nextAtTime(tenPm, 2, 0), DateTime(2026, 12, 8, 2));
    });

    test('the same time means a full day later, never a zero-length shift', () {
      expect(nextAtTime(tenPm, 22, 0), DateTime(2026, 12, 8, 22));
    });

    test('rolls over the end of a month and a year', () {
      expect(
        nextAtTime(DateTime(2026, 12, 31, 23), 1, 0),
        DateTime(2027, 1, 1, 1),
      );
    });
  });

  group('calendarDaysBetween', () {
    test('ignores the time of day', () {
      expect(
        calendarDaysBetween(
          DateTime(2026, 12, 7, 23, 59),
          DateTime(2026, 12, 8, 0, 1),
        ),
        1,
      );
      expect(
        calendarDaysBetween(
          DateTime(2026, 12, 7, 1),
          DateTime(2026, 12, 7, 23),
        ),
        0,
      );
    });

    test('counts across the spring clock change', () {
      // In Croatia the clocks go forward on 2027-03-28, a 23-hour day.
      expect(
        calendarDaysBetween(DateTime(2027, 3, 28), DateTime(2027, 3, 29)),
        1,
      );
    });
  });

  group('YearMonth', () {
    const december = YearMonth(2026, 12);

    test('next and previous step across the year boundary', () {
      expect(december.next, const YearMonth(2027, 1));
      expect(const YearMonth(2027, 1).previous, december);
    });

    test('next and previous within a year', () {
      expect(december.previous, const YearMonth(2026, 11));
      expect(const YearMonth(2026, 1).next, const YearMonth(2026, 2));
    });

    test('fromIndex reverses index', () {
      for (var month = 1; month <= 12; month++) {
        final m = YearMonth(2026, month);
        expect(YearMonth.fromIndex(m.index), m);
      }
    });

    test("next month's first day ends this month", () {
      expect(december.next.firstDay, DateTime(2027, 1, 1));
    });
  });

  group('daysFromTo', () {
    test('includes both the first and the last day', () {
      expect(daysFromTo(DateTime(2026, 12, 30), DateTime(2027, 1, 2)), [
        DateTime(2026, 12, 30),
        DateTime(2026, 12, 31),
        DateTime(2027, 1, 1),
        DateTime(2027, 1, 2),
      ]);
    });

    test('ignores the time of day', () {
      expect(daysFromTo(DateTime(2026, 12, 7, 18), DateTime(2026, 12, 7, 9)), [
        DateTime(2026, 12, 7),
      ]);
    });

    test('is empty when the last day comes first', () {
      expect(daysFromTo(DateTime(2026, 12, 8), DateTime(2026, 12, 7)), isEmpty);
    });

    test('steps across a daylight-saving change', () {
      // The clocks go forward on 28 March 2027.
      expect(daysFromTo(DateTime(2027, 3, 27), DateTime(2027, 3, 29)), [
        DateTime(2027, 3, 27),
        DateTime(2027, 3, 28),
        DateTime(2027, 3, 29),
      ]);
    });
  });
}
