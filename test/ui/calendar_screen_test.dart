import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/data/database.dart';
import 'package:kolko_yosh/data/work_repository.dart';
import 'package:kolko_yosh/domain/work_rules.dart';
import 'package:kolko_yosh/ui/calendar_screen.dart';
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

  Finder chip(String name) => find.widgetWithText(ChoiceChip, name);

  bool isChosen(WidgetTester tester, String name) =>
      tester.widget<ChoiceChip>(chip(name)).selected;

  Future<void> tapChip(WidgetTester tester, String name) async {
    await tester.tap(chip(name));
    await tester.pumpAndSettle();
  }

  Future<void> selectDay(WidgetTester tester, int day) async {
    await tester.tap(find.text('$day'));
    await tester.pumpAndSettle();
  }

  /// Scrolls [finder] into view and taps it, as a user would: a tap on
  /// something below the screen's edge would miss.
  Future<void> tapInView(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The days marked in the database. Widget tests run on fake time that
  /// only moves when the test pumps, so reading a database stream directly
  /// would wait forever; runAsync runs it on real time instead.
  Future<Map<DateTime, DayKind>> marked(WidgetTester tester) async =>
      (await tester.runAsync(() => repo.watchDayKindsSince(dec(1)).first))!;

  testWidgets('shows the month and today\'s sessions', (tester) async {
    await work(dec(7, 8), dec(7, 12));
    await work(dec(7, 13), dec(7, 16, 30));
    await openCalendar(tester);

    expect(find.text('Prosinac 2026.'), findsOneWidget);
    expect(find.text('Ponedjeljak, 7. prosinca 2026.'), findsOneWidget);
    expect(isChosen(tester, 'Radni dan'), isTrue);
    expect(find.text('08:00 – 12:00'), findsOneWidget);
    expect(find.text('13:00 – 16:30'), findsOneWidget);
    expect(find.text('7h 30m'), findsOneWidget); // The day's total.
    expect(find.text('7h30'), findsOneWidget); // In the day's cell.
  });

  testWidgets('a session\'s note shows under its times', (tester) async {
    await repo.addSession(start: dec(7, 8), end: dec(7, 12), note: 'od kuće');
    await openCalendar(tester);

    final tile = find.widgetWithText(ListTile, '08:00 – 12:00');
    expect(
      find.descendant(of: tile, matching: find.text('od kuće')),
      findsOneWidget,
    );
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

    // Below the fold on a phone: scroll to it first, as a user would. The
    // list moves on the next frame, hence the pump.
    await tester.ensureVisible(find.text('08:00 – 12:00'));
    await tester.pump();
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

  group('marking a day', () {
    testWidgets('changes its kind, and can be undone', (tester) async {
      await openCalendar(tester);
      await selectDay(tester, 22);
      expect(find.text('Vrati na zadano'), findsNothing);

      await tapChip(tester, 'Godišnji');
      expect(find.text('Godišnji odmor'), findsOneWidget);
      expect(isChosen(tester, 'Godišnji'), isTrue);
      expect(await marked(tester), {dec(22): DayKind.vacation});

      await tester.tap(find.text('Vrati na zadano'));
      await tester.pumpAndSettle();
      expect(isChosen(tester, 'Radni dan'), isTrue);
      expect(find.text('Vrati na zadano'), findsNothing);
      expect(await marked(tester), isEmpty);
    });

    testWidgets('choosing the kind the day has anyway removes the mark', (
      tester,
    ) async {
      await openCalendar(tester);
      await selectDay(tester, 25);
      await tapChip(tester, 'Godišnji');
      expect(await marked(tester), {dec(25): DayKind.vacation});

      await tapChip(tester, 'Praznik');
      expect(find.text('Božić'), findsOneWidget);
      expect(await marked(tester), isEmpty);
    });

    testWidgets('a public holiday can be marked as a workday', (tester) async {
      await openCalendar(tester);
      await selectDay(tester, 25);

      await tapChip(tester, 'Radni dan');
      expect(isChosen(tester, 'Radni dan'), isTrue);
      expect(find.text('Vrati na zadano'), findsOneWidget);
      expect(await marked(tester), {dec(25): DayKind.workday});
    });

    testWidgets('updates the month balance', (tester) async {
      await work(dec(7, 8), dec(7, 12));
      await openCalendar(tester);
      // 4h of today's 8h: 4h short so far.
      expect(find.text('Stanje: -4h\u00A000m'), findsOneWidget);

      // On vacation nothing is expected, so all 4h are overtime.
      await tapChip(tester, 'Godišnji');
      expect(find.text('Stanje: +4h\u00A000m'), findsOneWidget);
    });
  });

  group('marking several days', () {
    Future<void> tapDay(WidgetTester tester, int day) =>
        tapInView(tester, find.text('$day'));

    Future<void> markSeveral(WidgetTester tester) =>
        tapInView(tester, find.text('Označi više dana'));

    testWidgets('the button, then tapping the last day', (tester) async {
      await repo.setDayKind(dec(22), DayKind.sickLeave);
      await openCalendar(tester);
      await tapDay(tester, 21);
      await markSeveral(tester);
      expect(find.textContaining('Dodirni zadnji dan'), findsOneWidget);

      // Mon 21 to Thu 31: Christmas, Sveti Stjepan and a weekend are skipped.
      await tapDay(tester, 31);
      expect(find.textContaining('8 radnih dana'), findsOneWidget);

      await tapInView(tester, find.widgetWithText(ActionChip, 'Godišnji'));
      expect(find.text('Godišnji: 8 radnih dana'), findsOneWidget);
      expect(await marked(tester), {
        for (final day in [21, 22, 23, 24, 28, 29, 30, 31])
          dec(day): DayKind.vacation,
      });
      // Back to one day: the one tapped last.
      expect(find.text('Četvrtak, 31. prosinca 2026.'), findsOneWidget);
    });

    testWidgets('a period can run into the next month', (tester) async {
      await openCalendar(tester);
      await tapDay(tester, 28);
      await markSeveral(tester);
      await tapInView(tester, find.byIcon(Icons.chevron_right));
      await tapDay(tester, 8);

      // 28 Dec to 8 Jan: New Year, Sveta tri kralja and a weekend are off.
      expect(find.textContaining('8 radnih dana'), findsOneWidget);
      await tapInView(tester, find.widgetWithText(ActionChip, 'Godišnji'));
      expect(await marked(tester), {
        for (final day in [28, 29, 30, 31]) dec(day): DayKind.vacation,
        for (final day in [4, 5, 7, 8])
          DateTime(2027, 1, day): DayKind.vacation,
      });
    });

    testWidgets('holding a day and dragging', (tester) async {
      await openCalendar(tester);

      final finger = await tester.startGesture(
        tester.getCenter(find.text('21')),
      );
      // Held long enough to count as a long press.
      await tester.pump(const Duration(milliseconds: 600));
      await finger.moveTo(tester.getCenter(find.text('24')));
      await tester.pump();
      await finger.up();
      await tester.pumpAndSettle();

      expect(find.textContaining('4 radna dana'), findsOneWidget);
    });

    testWidgets('Odustani goes back to one day', (tester) async {
      await openCalendar(tester);
      await tapDay(tester, 21);
      await markSeveral(tester);
      await tapDay(tester, 25);

      await tapInView(tester, find.text('Odustani'));
      expect(find.text('Petak, 25. prosinca 2026.'), findsOneWidget);
      expect(find.text('Označi više dana'), findsOneWidget);
      expect(await marked(tester), isEmpty);
    });

    testWidgets('back to default clears every day of it', (tester) async {
      await repo.setDayKind(dec(21), DayKind.vacation);
      await repo.setDayKind(dec(27), DayKind.workday); // A worked Sunday.
      await repo.setDayKind(dec(28), DayKind.vacation); // After the period.
      await openCalendar(tester);
      await tapDay(tester, 21);
      await markSeveral(tester);
      await tapDay(tester, 27);

      await tapInView(tester, find.text('Vrati na zadano'));
      expect(find.text('Razdoblje je vraćeno na zadano.'), findsOneWidget);
      expect(await marked(tester), {dec(28): DayKind.vacation});
    });
  });

  group('the tracking start', () {
    final trackFrom = find.text('Prati od ovog dana');

    /// Scrolls back up to the month's balance. Scrolled just out of view,
    /// it's still built, but finders skip what isn't on screen.
    Future<void> backToTop(WidgetTester tester) async {
      await tester.ensureVisible(
        find.text('Prosinac 2026.', skipOffstage: false),
      );
      await tester.pumpAndSettle();
    }

    /// How opaque day [day]'s number is in the grid, from 0 to 1.
    double opacityOf(WidgetTester tester, int day) =>
        tester.widget<Text>(find.text('$day')).style!.color!.a;

    testWidgets('days before it are greyed out and say so', (tester) async {
      await work(dec(6, 10), dec(6, 19)); // Tracking starts on Sunday.
      await openCalendar(tester);

      expect(opacityOf(tester, 4), closeTo(0.38, 0.01));
      expect(opacityOf(tester, 8), 1);

      await selectDay(tester, 4);
      expect(find.text('Prije praćenja: sati su prekovremeni.'), findsOne);
      expect(trackFrom, findsOne);

      await selectDay(tester, 6);
      expect(find.text('Ovdje počinje praćenje.'), findsOne);
      expect(trackFrom, findsNothing); // It already does.

      await selectDay(tester, 8);
      expect(trackFrom, findsNothing); // A day still to come.
    });

    testWidgets('moving it later stops the days before it counting, and '
        'Poništi puts it back', (tester) async {
      // Like the real phone: stuck on 2 November from a deleted session,
      // while the work started on Sunday 6 December.
      await repo.setTrackingStart(DateTime(2026, 11, 2));
      await work(dec(6, 10), dec(6, 19));
      await openCalendar(tester);
      // 9h, minus 8h for each of Tuesday 1 to Monday 7 but the weekend.
      expect(find.text('Stanje: -31h\u00A000m'), findsOne);

      await selectDay(tester, 6);
      await tapInView(tester, trackFrom);
      expect(find.text('Praćenje od 6.\u00A012.'), findsOne);
      expect(find.text('Ovdje počinje praćenje.'), findsOne);
      await backToTop(tester);
      expect(find.text('Stanje: +1h\u00A000m'), findsOne);

      await tester.tap(find.text('Poništi'));
      await tester.pumpAndSettle();
      expect(find.text('Stanje: -31h\u00A000m'), findsOne);
      expect(await tester.runAsync(repo.trackingStart), DateTime(2026, 11, 2));
    });
  });

  group('past months', () {
    /// Like the real phone: tracking started on Sunday 6 December with 9h.
    /// Monday the 7th has nothing yet, so December stands at +9h - 8h.
    Future<void> openFromSunday(WidgetTester tester) async {
      await work(dec(6, 10), dec(6, 19));
      await openCalendar(tester);
      expect(find.text('Stanje: +1h\u00A000m'), findsOneWidget);
    }

    Future<void> goTo(WidgetTester tester, IconData arrow) async {
      await tester.tap(find.byIcon(arrow));
      await tester.pumpAndSettle();
    }

    /// Holds a day without hours and adds the suggested 08:00 to 16:00.
    Future<void> addEightHours(WidgetTester tester, int day) async {
      await tester.longPress(find.text('$day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dodaj'));
      await tester.pumpAndSettle();
    }

    testWidgets('a one-off only adds to its own month', (tester) async {
      await openFromSunday(tester);
      await goTo(tester, Icons.chevron_left);
      expect(find.text('Stanje: 0h\u00A000m'), findsOneWidget); // Untracked.

      await addEightHours(tester, 27);
      await tester.tap(find.text('Jednokratno'));
      await tester.pumpAndSettle();

      // All overtime: none of November's workdays count as missed.
      expect(find.text('Stanje: +8h\u00A000m'), findsOneWidget);
      await goTo(tester, Icons.chevron_right);
      expect(find.text('Stanje: +1h\u00A000m'), findsOneWidget);
    });

    testWidgets('working regularly counts every workday since', (tester) async {
      await openFromSunday(tester);
      await goTo(tester, Icons.chevron_left);

      await addEightHours(tester, 27);
      await tester.tap(find.text('Redovno'));
      await tester.pumpAndSettle();

      // Friday's 8h are what it expects; Monday 30 November had nothing.
      expect(find.text('Stanje: -8h\u00A000m'), findsOneWidget);
      // And so did Tuesday 1 to Friday 4 December: 4 x 8h.
      await goTo(tester, Icons.chevron_right);
      expect(find.text('Stanje: -31h\u00A000m'), findsOneWidget);
    });

    testWidgets('fixing a session in a past month updates its total', (
      tester,
    ) async {
      // Mon 30 November, the first day ever worked: 10h, so +2h.
      await work(DateTime(2026, 11, 30, 8), DateTime(2026, 11, 30, 18));
      await openCalendar(tester);
      await goTo(tester, Icons.chevron_left);
      expect(find.text('Stanje: +2h\u00A000m'), findsOneWidget);

      await tester.longPress(find.text('30'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('18:00')); // The end.
      await tester.pumpAndSettle();
      // The time picker opens on 18:00; switch to typing and enter 20:00.
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      // The picker's hour field; the dialog behind it has a field too.
      final hour = find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(hour.first, '20');
      await tester.tap(find.text('U REDU')); // Croatian OK, in capitals.
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spremi'));
      await tester.pumpAndSettle();

      expect(find.text('Stanje: +4h\u00A000m'), findsOneWidget);
    });
  });

  group('entering hours', () {
    Future<void> hold(WidgetTester tester, int day) async {
      await tester.longPress(find.text('$day'));
      await tester.pumpAndSettle();
    }

    testWidgets('holding a day without hours adds a session to it', (
      tester,
    ) async {
      await openCalendar(tester);
      await hold(tester, 4); // Friday, nothing worked.

      expect(find.textContaining('Novi zapis'), findsOneWidget);
      await tester.tap(find.text('Dodaj'));
      await tester.pumpAndSettle();

      expect(find.byType(SessionDialog), findsNothing);
      expect(find.text('8h'), findsOneWidget); // In the day's cell.
      expect(find.text('08:00 – 16:00'), findsOneWidget); // In the panel.
    });

    testWidgets('holding a day with one session opens it to fix', (
      tester,
    ) async {
      await work(dec(7, 8), dec(7, 12));
      await openCalendar(tester);
      await hold(tester, 7);

      expect(find.byType(SessionDialog), findsOneWidget);
      expect(find.text('Obriši'), findsOneWidget);
      expect(find.text('Spremi'), findsOneWidget);
    });

    testWidgets('holding a day still to come just selects it', (tester) async {
      await openCalendar(tester);
      await hold(tester, 10);

      expect(find.byType(SessionDialog), findsNothing);
      expect(find.text('Četvrtak, 10. prosinca 2026.'), findsOneWidget);
      expect(find.text('Dodaj zapis'), findsNothing);
    });

    testWidgets('"Dodaj zapis" adds after the day\'s last session', (
      tester,
    ) async {
      await work(dec(7, 8), dec(7, 12));
      await openCalendar(tester);

      await tester.ensureVisible(find.text('Dodaj zapis'));
      await tester.pump();
      await tester.tap(find.text('Dodaj zapis'));
      await tester.pumpAndSettle();
      expect(find.text('12:00'), findsOneWidget);
      expect(find.text('13:00'), findsOneWidget);

      await tester.tap(find.text('Dodaj'));
      await tester.pumpAndSettle();
      expect(find.text('12:00 – 13:00'), findsOneWidget);
    });
  });
}
