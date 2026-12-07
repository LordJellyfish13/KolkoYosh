import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/data/database.dart';
import 'package:kolko_yosh/data/work_repository.dart';
import 'package:kolko_yosh/domain/dates.dart';
import 'package:kolko_yosh/ui/home_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late AppDatabase db;
  late WorkRepository repo;

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    repo = WorkRepository(db);
  });

  tearDown(() => db.close());

  // The tests run on Monday 7 December 2026 at 21:00, whatever day it is.
  DateTime today(int hour, [int minute = 0]) =>
      DateTime(2026, 12, 7, hour, minute);
  final now = today(21);

  /// Lets the database answer and dialogs finish opening or closing. The
  /// office scene animates forever, so pumpAndSettle, which waits for all
  /// animations to stop, would never return.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// The home screen on a phone-sized screen, set up like the real app, with
  /// the clock at [at] (Monday 21:00 unless given).
  Future<void> openHome(WidgetTester tester, {DateTime? at}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('hr'),
        supportedLocales: const [Locale('hr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: HomeScreen(repository: repo, clock: () => at ?? now),
      ),
    );
    await settle(tester);
  }

  Future<void> work(DateTime start, DateTime end) async {
    await repo.clockIn(start);
    await repo.clockOut(end);
  }

  final addOvertime = find.text('Dodaj prekovremene');

  testWidgets('suggests the hour that just ended, and adds it to today', (
    tester,
  ) async {
    await work(today(8), today(16));
    await openHome(tester);
    expect(find.text('8h\u00A000m'), findsOneWidget); // Worked today.

    await tester.tap(addOvertime);
    await settle(tester);
    expect(find.textContaining('Novi zapis'), findsOneWidget);
    expect(find.text('20:00'), findsOneWidget);
    expect(find.text('21:00'), findsOneWidget);

    await tester.tap(find.text('Dodaj'));
    await settle(tester);
    expect(find.text('9h\u00A000m'), findsOneWidget);
    expect(find.text('+1h\u00A000m'), findsOneWidget); // The month.
  });

  testWidgets('starts at the last clock-out if that was sooner', (
    tester,
  ) async {
    await work(today(8), today(20, 30));
    await openHome(tester);

    await tester.tap(addOvertime);
    await settle(tester);
    expect(find.text('20:30'), findsOneWidget);
    expect(find.text('21:00'), findsOneWidget);
  });

  group('the quota counts every hour worked', () {
    const december = YearMonth(2026, 12);

    testWidgets('hours added afterwards too', (tester) async {
      // Tuesday to Friday, 8h each, added after the fact; 7h30m on Saturday.
      for (var day = 1; day <= 4; day++) {
        await repo.addSession(
          start: DateTime(2026, 12, day, 8),
          end: DateTime(2026, 12, day, 16),
          startTracking: true,
        );
      }
      await repo.addSession(
        start: DateTime(2026, 12, 5, 8),
        end: DateTime(2026, 12, 5, 15, 30),
      );
      await repo.setQuota(december, const Duration(hours: 40));
      await openHome(tester);

      expect(
        find.text('Odrađeno 39h\u00A030m · još 0h\u00A030m'),
        findsOneWidget,
      );
      expect(find.text('40h'), findsOneWidget); // By the flag.
      // Overtime is apart: Monday's 8h are still to come.
      expect(find.text('-0h\u00A030m'), findsOneWidget);
    });

    testWidgets('and says how far past the quota the month is', (tester) async {
      await work(DateTime(2026, 12, 6, 8), DateTime(2026, 12, 6, 18)); // Sun.
      await work(today(8), today(16));
      await repo.setQuota(december, const Duration(hours: 15));
      await openHome(tester);

      expect(
        find.text('Odrađeno 18h\u00A000m · 3h\u00A000m preko'),
        findsOneWidget,
      );
      expect(find.text('+10h\u00A000m'), findsOneWidget); // Sunday's.
    });

    testWidgets('shows the hours without a quota as well', (tester) async {
      await work(today(8), today(16));
      await openHome(tester);

      expect(find.text('Odrađeno 8h\u00A000m'), findsOneWidget);
      expect(find.text('Postavi kvotu'), findsOneWidget);
    });
  });

  testWidgets('working past midnight does not drop the month by 8h', (
    tester,
  ) async {
    await repo.clockIn(today(15));
    await openHome(tester, at: DateTime(2026, 12, 8, 0, 30));

    // 9h30m on Monday, its 8h expected; Tuesday expects nothing until 06:00.
    expect(find.text('+1h\u00A030m'), findsOneWidget);
  });

  testWidgets('is not there while at work', (tester) async {
    await repo.clockIn(today(9));
    await openHome(tester);

    expect(addOvertime, findsNothing);
    expect(find.text('Na poslu od 09:00'), findsOneWidget);
  });
}
