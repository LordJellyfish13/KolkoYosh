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
  Future<WorkSession> saved(
    DateTime start,
    DateTime end, {
    String? note,
  }) async {
    final id = await db
        .into(db.workSessions)
        .insert(
          WorkSessionsCompanion.insert(
            startedAt: start,
            endedAt: Value(end),
            note: Value(note),
          ),
        );
    return WorkSession(id: id, start: start, end: end, note: note);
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

  /// The notes of the sessions in the database.
  Future<List<String?>> notes(WidgetTester tester) async {
    final sessions = await tester.runAsync(
      () => repo.watchSessionsSince(DateTime(2026)).first,
    );
    return [for (final s in sessions!) s.note];
  }

  Finder noteField() => find.widgetWithText(TextField, 'Bilješka');

  testWidgets('shows the session\'s note, and saves a new one', (tester) async {
    final session = await saved(nov(30, 8), nov(30, 16), note: 'od kuće');
    await openDialog(tester, session);
    expect(find.widgetWithText(TextField, 'od kuće'), findsOneWidget);

    await tester.enterText(noteField(), 'teren');
    await tester.tap(find.text('Spremi'));
    await tester.pumpAndSettle();

    expect(await notes(tester), ['teren']);
  });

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

    testWidgets('keeps a note', (tester) async {
      await openAdd(tester, DateTime(2026, 11, 30));
      await tester.enterText(noteField(), 'vikend dežurstvo');
      await tester.tap(find.text('Dodaj'));
      await tester.pumpAndSettle();

      expect(await notes(tester), ['vikend dežurstvo']);
    });

    testWidgets('starts where the day\'s last session ended', (tester) async {
      await openAdd(tester, DateTime(2026, 11, 30), after: nov(30, 17));

      expect(find.text('17:00'), findsOneWidget);
      expect(find.text('18:00'), findsOneWidget);
    });

    testWidgets('today, the suggestion ends now at the latest', (tester) async {
      // 17:30 to 18:30 would end in the future, at 18:00.
      await openAdd(
        tester,
        DateTime(2026, 12, 7),
        after: DateTime(2026, 12, 7, 17, 30),
      );

      expect(find.text('17:30'), findsOneWidget);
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

  group('note chips', () {
    Finder chip(String note) => find.widgetWithText(ChoiceChip, note);

    bool isChosen(WidgetTester tester, String note) =>
        tester.widget<ChoiceChip>(chip(note)).selected;

    testWidgets('none before any note was written', (tester) async {
      await saved(nov(2, 8), nov(2, 16));
      await openAdd(tester, DateTime(2026, 11, 30));
      expect(find.byType(ChoiceChip), findsNothing);
    });

    testWidgets('a tap writes a note used before', (tester) async {
      await saved(nov(2, 8), nov(2, 16), note: 'od kuće');
      await saved(nov(3, 8), nov(3, 16), note: 'teren');
      await openAdd(tester, DateTime(2026, 11, 30));
      expect(chip('od kuće'), findsOneWidget);

      await tester.tap(chip('teren'));
      await tester.pump();
      expect(isChosen(tester, 'teren'), isTrue);
      expect(isChosen(tester, 'od kuće'), isFalse);

      await tester.tap(find.text('Dodaj'));
      await tester.pumpAndSettle();
      expect(await notes(tester), ['od kuće', 'teren', 'teren']);
    });

    testWidgets('typing a note chooses its chip', (tester) async {
      await saved(nov(2, 8), nov(2, 16), note: 'od kuće');
      await openAdd(tester, DateTime(2026, 11, 30));

      await tester.enterText(noteField(), 'od kuće');
      await tester.pump();
      expect(isChosen(tester, 'od kuće'), isTrue);
    });

    testWidgets('tapping the chosen one clears the note', (tester) async {
      final session = await saved(nov(30, 8), nov(30, 16), note: 'od kuće');
      await openDialog(tester, session);
      expect(isChosen(tester, 'od kuće'), isTrue);

      await tester.tap(chip('od kuće'));
      await tester.tap(find.text('Spremi'));
      await tester.pumpAndSettle();
      expect(await notes(tester), [null]);
    });
  });

  group('adding before tracking started', () {
    // Tracking started on Sunday 6 December; the new hours are for Friday
    // 27 November.
    final sunday = DateTime(2026, 12, 6);
    final friday = DateTime(2026, 11, 27);
    final question = find.text('Radiš li redovno od 27.\u00A011.?');

    Future<void> startTracking() => repo.addSession(
      start: DateTime(2026, 12, 6, 10),
      end: DateTime(2026, 12, 6, 19),
    );

    Future<DateTime?> trackingStart(WidgetTester tester) =>
        tester.runAsync(repo.trackingStart).then((start) => start);

    Future<void> add(WidgetTester tester) async {
      await openAdd(tester, friday);
      await tester.tap(find.text('Dodaj'));
      await tester.pumpAndSettle();
    }

    testWidgets('a one-off adds the hours and keeps the start', (tester) async {
      await startTracking();
      await add(tester);
      expect(question, findsOneWidget);

      await tester.tap(find.text('Jednokratno'));
      await tester.pumpAndSettle();

      expect(find.byType(SessionDialog), findsNothing);
      expect(await stored(tester), hasLength(2));
      expect(await trackingStart(tester), sunday);
    });

    testWidgets('working regularly moves the start back', (tester) async {
      await startTracking();
      await add(tester);

      await tester.tap(find.text('Redovno'));
      await tester.pumpAndSettle();

      expect(find.byType(SessionDialog), findsNothing);
      expect(await trackingStart(tester), friday);
    });

    testWidgets('backing out saves nothing and goes back to the times', (
      tester,
    ) async {
      await startTracking();
      await add(tester);

      await tester.tapAt(const Offset(10, 10)); // Outside the question.
      await tester.pumpAndSettle();

      expect(question, findsNothing);
      expect(find.byType(SessionDialog), findsOneWidget);
      expect(await stored(tester), hasLength(1));
    });

    testWidgets('a day already tracked is added without asking', (
      tester,
    ) async {
      await repo.addSession(
        start: DateTime(2026, 11, 2, 8),
        end: DateTime(2026, 11, 2, 16),
      );
      await add(tester);

      expect(question, findsNothing);
      expect(find.byType(SessionDialog), findsNothing);
      expect(await stored(tester), hasLength(2));
    });
  });
}
