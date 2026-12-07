import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/data/database.dart';
import 'package:kolko_yosh/data/work_repository.dart';
import 'package:kolko_yosh/domain/work_session.dart';
import 'package:kolko_yosh/ui/edit_session_dialog.dart';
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

  DateTime nov(int day, int hour) => DateTime(2026, 11, day, hour);

  /// Saves a session straight into the database, past the repository's
  /// checks: like one saved before overlaps were checked.
  Future<WorkSession> saved(DateTime start, DateTime end) async {
    final id = await db
        .into(db.workSessions)
        .insert(
          WorkSessionsCompanion.insert(startedAt: start, endedAt: Value(end)),
        );
    return WorkSession(id: id, start: start, end: end);
  }

  Future<void> openDialog(WidgetTester tester, WorkSession session) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('hr'),
        supportedLocales: const [Locale('hr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showEditSessionDialog(context, repo, session),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('says which session a change would overlap', (tester) async {
    await saved(nov(30, 8), nov(30, 12));
    final afternoon = await saved(nov(30, 11), nov(30, 13));
    await openDialog(tester, afternoon);

    await tester.tap(find.text('Spremi'));
    await tester.pumpAndSettle();

    expect(find.text('Preklapa se sa zapisom 08:00 – 12:00.'), findsOneWidget);
    expect(find.byType(EditSessionDialog), findsOneWidget); // Still open.
  });

  testWidgets('names the day of an overlapping session from another day', (
    tester,
  ) async {
    // A night shift from the 29th that ran into the 30th.
    await saved(nov(29, 22), nov(30, 2));
    final early = await saved(nov(30, 1), nov(30, 5));
    await openDialog(tester, early);

    await tester.tap(find.text('Spremi'));
    await tester.pumpAndSettle();

    expect(find.textContaining('29.'), findsOneWidget);
    expect(find.textContaining('22:00 – 02:00 (+1).'), findsOneWidget);
  });
}
