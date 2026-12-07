import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/data/database.dart';
import 'package:kolko_yosh/data/work_repository.dart';
import 'package:kolko_yosh/domain/work_session.dart';
import 'package:kolko_yosh/ui/session_dialog.dart';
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

  /// Opens a dialog with [show], from a button in an app set up like the
  /// real one.
  Future<void> open(
    WidgetTester tester,
    Future<void> Function(BuildContext context) show,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('hr'),
        supportedLocales: const [Locale('hr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => show(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(WidgetTester tester, WorkSession session) =>
      open(tester, (context) => showEditSessionDialog(context, repo, session));

  // The tests run on Monday 7 December 2026 at 18:00.
  DateTime now() => DateTime(2026, 12, 7, 18);

  Future<void> openAdd(WidgetTester tester, DateTime day, {DateTime? after}) =>
      open(
        tester,
        (context) =>
            showAddSessionDialog(context, repo, day, after: after, clock: now),
      );

  /// The sessions in the database, as start and end. Widget tests run on
  /// fake time, so the database stream is read on real time.
  Future<List<(DateTime, DateTime?)>> stored(WidgetTester tester) async {
    final sessions = await tester.runAsync(
      () => repo.watchSessionsSince(DateTime(2026)).first,
    );
    return [for (final s in sessions!) (s.start, s.end)];
  }

  testWidgets('says which session a change would overlap', (tester) async {
    await saved(nov(30, 8), nov(30, 12));
    final afternoon = await saved(nov(30, 11), nov(30, 13));
    await openDialog(tester, afternoon);

    await tester.tap(find.text('Spremi'));
    await tester.pumpAndSettle();

    expect(find.text('Preklapa se sa zapisom 08:00 – 12:00.'), findsOneWidget);
    expect(find.byType(SessionDialog), findsOneWidget); // Still open.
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

  group('adding', () {
    testWidgets('starts as a workday, 08:00 to 16:00, and adds it', (
      tester,
    ) async {
      await openAdd(tester, DateTime(2026, 11, 30));

      expect(find.textContaining('Novi zapis'), findsOneWidget);
      expect(find.text('08:00'), findsOneWidget);
      expect(find.text('16:00'), findsOneWidget);
      expect(find.text('Obriši'), findsNothing); // Nothing to delete yet.

      await tester.tap(find.text('Dodaj'));
      await tester.pumpAndSettle();

      expect(find.byType(SessionDialog), findsNothing);
      expect(await stored(tester), [(nov(30, 8), nov(30, 16))]);
    });

    testWidgets('starts where the day\'s last session ended', (tester) async {
      await openAdd(tester, DateTime(2026, 11, 30), after: nov(30, 17));

      expect(find.text('17:00'), findsOneWidget);
      expect(find.text('18:00'), findsOneWidget);
    });

    testWidgets('refuses hours that have not happened yet', (tester) async {
      await openAdd(tester, DateTime(2026, 12, 8)); // Tomorrow.

      await tester.tap(find.text('Dodaj'));
      await tester.pumpAndSettle();

      expect(find.text('Kraj ne može biti u budućnosti.'), findsOneWidget);
      expect(await stored(tester), isEmpty);
    });

    testWidgets('says which session it would overlap', (tester) async {
      await saved(nov(30, 8), nov(30, 12));
      await openAdd(tester, DateTime(2026, 11, 30));

      await tester.tap(find.text('Dodaj'));
      await tester.pumpAndSettle();

      expect(
        find.text('Preklapa se sa zapisom 08:00 – 12:00.'),
        findsOneWidget,
      );
      expect(find.byType(SessionDialog), findsOneWidget);
    });
  });
}
