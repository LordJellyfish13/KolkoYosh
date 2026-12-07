import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/ui/quota_bar.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const quota = Duration(hours: 168); // Catches fire 21h past it.

  double filled(Duration worked) =>
      QuotaBar.filled(worked: worked, quota: quota);

  group('filled', () {
    test('is empty before any work', () {
      expect(filled(Duration.zero), 0);
    });

    test('reaches the flag at the quota', () {
      expect(filled(const Duration(hours: 84)), closeTo(0.4, 1e-9));
      expect(filled(quota), closeTo(QuotaBar.flagAt, 1e-9));
    });

    test('past the flag, is full where the monitor catches fire', () {
      expect(
        filled(const Duration(hours: 178, minutes: 30)),
        closeTo(0.9, 1e-9),
      );
      expect(filled(const Duration(hours: 189)), 1);
      expect(filled(const Duration(hours: 250)), 1);
    });

    test('a small quota still has 5h to go past it', () {
      final half = QuotaBar.filled(
        worked: const Duration(hours: 6, minutes: 30),
        quota: const Duration(hours: 4),
      );
      expect(half, closeTo(0.9, 1e-9));
    });
  });

  testWidgets('writes the quota by the flag', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: QuotaBar(worked: Duration(hours: 100), quota: quota),
        ),
      ),
    );
    expect(find.text('168h'), findsOneWidget);
  });

  group('the red part', () {
    final theme = ThemeData(colorScheme: .fromSeed(seedColor: Colors.teal));

    Future<Iterable<Color>> colours(WidgetTester tester, Duration w) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: QuotaBar(worked: w, quota: quota),
          ),
        ),
      );
      return tester
          .widgetList<ColoredBox>(find.byType(ColoredBox))
          .map((box) => box.color);
    }

    testWidgets('only shows past the quota', (tester) async {
      final red = theme.colorScheme.error;
      expect(
        await colours(tester, const Duration(hours: 167)),
        isNot(contains(red)),
      );
      expect(await colours(tester, const Duration(hours: 169)), contains(red));
    });
  });
}
