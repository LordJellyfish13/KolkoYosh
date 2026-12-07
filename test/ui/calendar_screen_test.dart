import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/data/database.dart';
import 'package:kolko_yosh/data/work_repository.dart';
import 'package:kolko_yosh/domain/work_rules.dart';
import 'package:kolko_yosh/ui/calendar_screen.dart';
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

  // The tests run on Monday 7 December 2026 at 18:00, whatever day it is.
  DateTime dec(int day, [int hour = 0, int minute = 0]) =>
      DateTime(2026, 12, day, hour, minute);
  final now = dec(7, 18);

  /// The calendar on a phone-sized screen, set up like the real app.
  Future<void> openCalendar(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('hr'),
        supportedLocales: const [Locale('hr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: CalendarScreen(repository: repo, clock: () => now),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> work(DateTime start, DateTime end) async {
    await repo.clockIn(start);
    await repo.clockOut(end);
  }

  testWidgets('shows the month and today\'s sessions', (tester) async {
    await work(dec(7, 8), dec(7, 12));
    await work(dec(7, 13), dec(7, 16, 30));
    await openCalendar(tester);

    expect(find.text('Prosinac 2026.'), findsOneWidget);
    expect(find.text('Ponedjeljak, 7. prosinca 2026.'), findsOneWidget);
    expect(find.text('Radni dan'), findsOneWidget);
    expect(find.text('08:00 – 12:00'), findsOneWidget);
    expect(find.text('13:00 – 16:30'), findsOneWidget);
    expect(find.text('7h 30m'), findsOneWidget); // The day's total.
    expect(find.text('7h30'), findsOneWidget); // In the day's cell.
  });

  testWidgets('tapping a day shows that day', (tester) async {
    await work(dec(7, 8), dec(7, 12));
    await openCalendar(tester);

    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();

    expect(find.text('Utorak, 8. prosinca 2026.'), findsOneWidget);
    expect(find.text('Nema zapisa.'), findsOneWidget);
    expect(find.text('08:00 – 12:00'), findsNothing);
  });

  testWidgets('names holidays, weekends and marked days', (tester) async {
    await repo.setDayKind(dec(22), DayKind.vacation);
    await openCalendar(tester);

    for (final (day, label) in [
      ('25', 'Božić'),
      ('26', 'Sveti Stjepan'),
      ('27', 'Vikend'),
      ('22', 'Godišnji odmor'),
    ]) {
      await tester.tap(find.text(day));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget, reason: day);
    }
  });

  testWidgets('the arrows move between months', (tester) async {
    // Mon 30 Nov: 10h, the first day ever worked.
    await work(DateTime(2026, 11, 30, 8), DateTime(2026, 11, 30, 18));
    await openCalendar(tester);
    expect(find.byTooltip('Danas'), findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();

    expect(find.text('Studeni 2026.'), findsOneWidget);
    expect(find.text('Stanje: +2h 00m'), findsOneWidget);
    expect(find.text('10h'), findsOneWidget);

    await tester.tap(find.text('30'));
    await tester.pumpAndSettle();
    expect(find.text('08:00 – 18:00'), findsOneWidget);

    // 'Danas' jumps back to this month.
    await tester.tap(find.byTooltip('Danas'));
    await tester.pumpAndSettle();
    expect(find.text('Prosinac 2026.'), findsOneWidget);
  });

  testWidgets('a future month has no balance yet', (tester) async {
    await openCalendar(tester);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();

    expect(find.text('Siječanj 2027.'), findsOneWidget);
    expect(find.textContaining('Stanje'), findsNothing);
  });

  testWidgets('a session can be deleted after confirming', (tester) async {
    await work(dec(7, 8), dec(7, 12));
    await openCalendar(tester);

    await tester.tap(find.text('08:00 – 12:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Obriši'));
    await tester.pumpAndSettle();
    expect(find.text('Obrisati zapis?'), findsOneWidget);

    // Both dialogs have a 'Obriši' button now; the confirmation is on top.
    await tester.tap(find.text('Obriši').last);
    await tester.pumpAndSettle();

    expect(find.text('Nema zapisa.'), findsOneWidget);
  });
}
