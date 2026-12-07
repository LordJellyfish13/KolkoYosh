import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/data/database.dart';
import 'package:kolko_yosh/data/work_repository.dart';
import 'package:kolko_yosh/ui/history_screen.dart';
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

  /// The history screen, set up like the real app.
  Widget app() => MaterialApp(
    locale: const Locale('hr'),
    supportedLocales: const [Locale('hr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: HistoryScreen(repository: repo),
  );

  // Sessions today, so they are always in the month the screen shows.
  DateTime today(int hour, [int minute = 0]) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  testWidgets('says so when the month has no sessions', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text('Ovaj mjesec još nema zapisa.'), findsOneWidget);
  });

  testWidgets('lists sessions with their times and the day total', (
    tester,
  ) async {
    await repo.clockIn(today(8));
    await repo.clockOut(today(12));
    await repo.clockIn(today(13));
    await repo.clockOut(today(16, 30));

    await tester.pumpWidget(app());
    await tester.pump();

    expect(find.text('08:00 – 12:00'), findsOneWidget);
    expect(find.text('13:00 – 16:30'), findsOneWidget);
    expect(find.text('7h\u00A030m'), findsOneWidget); // The day's total.
  });

  testWidgets('a session can be deleted after confirming', (tester) async {
    await repo.clockIn(today(8));
    await repo.clockOut(today(12));

    await tester.pumpWidget(app());
    await tester.pump();

    await tester.tap(find.text('08:00 – 12:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Obriši'));
    await tester.pumpAndSettle();
    expect(find.text('Obrisati zapis?'), findsOneWidget);

    // Both dialogs have a 'Obriši' button now; the confirmation is on top.
    await tester.tap(find.text('Obriši').last);
    await tester.pumpAndSettle();

    expect(find.text('Ovaj mjesec još nema zapisa.'), findsOneWidget);
  });
}
