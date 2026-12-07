import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/ui/quota_dialog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// Opens the quota dialog from a button, and returns a function that
  /// gives what the dialog closed with.
  Future<Duration? Function()> openDialog(
    WidgetTester tester, {
    Duration? current,
    Duration? regular,
  }) async {
    Duration? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showQuotaDialog(
              context,
              current: current,
              regular: regular,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => result;
  }

  testWidgets('cancelling closes it cleanly and returns nothing', (
    tester,
  ) async {
    // This used to fail: the text field's controller was disposed while the
    // dialog was still fading out.
    final result = await openDialog(tester, current: const Duration(hours: 10));
    await tester.tap(find.text('Odustani'));
    await tester.pumpAndSettle();

    expect(find.byType(QuotaDialog), findsNothing);
    expect(result(), isNull);
  });

  testWidgets('saving returns the hours typed', (tester) async {
    final result = await openDialog(tester);
    await tester.enterText(find.byType(TextField), '12,5');
    await tester.tap(find.text('Spremi'));
    await tester.pumpAndSettle();

    expect(result(), const Duration(hours: 12, minutes: 30));
  });

  testWidgets('shows the current quota the way it would be typed', (
    tester,
  ) async {
    await openDialog(tester, current: const Duration(hours: 10));
    expect(find.text('10'), findsOneWidget);
  });

  testWidgets('mentions the month\'s regular hours as a guide', (tester) async {
    await openDialog(tester, regular: const Duration(hours: 176));
    expect(find.text('Redovno ovaj mjesec: 176h'), findsOneWidget);
  });

  testWidgets('stays open and says so when the input is not a number', (
    tester,
  ) async {
    final result = await openDialog(tester);
    await tester.enterText(find.byType(TextField), 'puno');
    await tester.tap(find.text('Spremi'));
    await tester.pumpAndSettle();

    expect(find.text('Upiši broj sati, npr. 180 ili 172,5.'), findsOneWidget);
    expect(find.byType(QuotaDialog), findsOneWidget);
    expect(result(), isNull);
  });
}
