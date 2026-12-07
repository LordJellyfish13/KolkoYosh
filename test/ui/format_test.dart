import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/ui/format.dart';

void main() {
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

  test('parseHours accepts a decimal comma or point', () {
    expect(parseHours('12,5'), const Duration(hours: 12, minutes: 30));
    expect(parseHours(' 20 '), const Duration(hours: 20));
    expect(parseHours('1.25'), const Duration(hours: 1, minutes: 15));
    expect(parseHours('abc'), isNull);
    expect(parseHours('-3'), isNull);
  });
}
