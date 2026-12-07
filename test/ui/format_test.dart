import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/ui/format.dart';

void main() {
  test('formatHoursInput writes hours as a user would type them', () {
    expect(formatHoursInput(const Duration(hours: 10)), '10');
    expect(formatHoursInput(const Duration(hours: 100)), '100');
    expect(formatHoursInput(const Duration(hours: 12, minutes: 30)), '12,5');
    expect(formatHoursInput(const Duration(hours: 12, minutes: 20)), '12,33');
    expect(formatHoursInput(Duration.zero), '0');
  });

  test('parseHours reads back what formatHoursInput writes', () {
    for (final minutes in [0, 30, 60, 600, 740, 750, 6000]) {
      final quota = Duration(minutes: minutes);
      expect(parseHours(formatHoursInput(quota)), quota, reason: '$minutes');
    }
  });

  test('formatHoursShort', () {
    expect(formatHoursShort(const Duration(hours: 8)), '8h');
    expect(formatHoursShort(const Duration(hours: 7, minutes: 30)), '7h30');
    expect(formatHoursShort(const Duration(hours: 10, minutes: 5)), '10h05');
  });

  test('formatDuration', () {
    expect(formatDuration(const Duration(hours: 7, minutes: 5)), '7h\u00A005m');
    expect(
      formatDuration(const Duration(hours: 4), signed: true),
      '+4h\u00A000m',
    );
    expect(
      formatDuration(const Duration(hours: -1, minutes: -30), signed: true),
      '-1h\u00A030m',
    );
    expect(
      formatDuration(const Duration(seconds: -40), signed: true),
      '0h\u00A000m',
    );
  });

  test('formatDayMonth writes the day the Croatian way', () {
    expect(formatDayMonth(DateTime(2026, 11, 27)), '27.\u00A011.');
    expect(formatDayMonth(DateTime(2027, 1, 6)), '6.\u00A01.');
  });

  test('parseHours accepts a decimal comma or point', () {
    expect(parseHours('12,5'), const Duration(hours: 12, minutes: 30));
    expect(parseHours(' 20 '), const Duration(hours: 20));
    expect(parseHours('1.25'), const Duration(hours: 1, minutes: 15));
    expect(parseHours('abc'), isNull);
    expect(parseHours('-3'), isNull);
  });
}
