import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/data/database.dart';
import 'package:kolko_yosh/data/work_repository.dart';
import 'package:kolko_yosh/domain/dates.dart';
import 'package:kolko_yosh/domain/work_rules.dart';
import 'package:kolko_yosh/domain/work_session.dart';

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

  group('clock in/out', () {
    final nine = DateTime(2026, 12, 7, 9);
    final five = DateTime(2026, 12, 7, 17);

    test('records a finished session', () async {
      await repo.clockIn(nine);
      expect((await repo.watchRunningSession().first)?.start, nine);

      await repo.clockOut(five);
      expect(await repo.watchRunningSession().first, isNull);

      final sessions = await repo.watchSessionsSince(DateTime(2026, 12)).first;
      expect(sessions, hasLength(1));
      expect(sessions.single.start, nine);
      expect(sessions.single.end, five);
    });

    test('refuses a second clock-in while one is running', () async {
      await repo.clockIn(nine);
      expect(repo.clockIn(five), throwsStateError);
    });

    test('refuses to clock out when not clocked in', () {
      expect(repo.clockOut(five), throwsStateError);
    });

    test('refuses a clock-out before the clock-in', () async {
      await repo.clockIn(five);
      expect(repo.clockOut(nine), throwsArgumentError);
    });

    test('lists only sessions from the given start', () async {
      await repo.clockIn(DateTime(2026, 11, 30, 9));
      await repo.clockOut(DateTime(2026, 11, 30, 17));
      await repo.clockIn(nine);
      await repo.clockOut(five);

      final december = await repo.watchSessionsSince(DateTime(2026, 12)).first;
      expect(december.map((s) => s.start), [nine]);
    });

    test('lists only the sessions of one month', () async {
      final sessions = [
        (DateTime(2026, 11, 30, 9), DateTime(2026, 11, 30, 17)),
        (DateTime(2026, 12, 1), DateTime(2026, 12, 1, 8)),
        // Runs past midnight into January, but started in December.
        (DateTime(2026, 12, 31, 22), DateTime(2027, 1, 1, 2)),
        (DateTime(2027, 1, 1, 9), DateTime(2027, 1, 1, 17)),
      ];
      for (final (start, end) in sessions) {
        await repo.clockIn(start);
        await repo.clockOut(end);
      }

      const december = YearMonth(2026, 12);
      final listed = await repo
          .watchSessionsBetween(december.firstDay, december.next.firstDay)
          .first;
      expect(listed.map((s) => s.start), [
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 31, 22),
      ]);
    });
  });

  group('tracking start', () {
    final sunday = DateTime(2026, 12, 6);
    final friday = DateTime(2026, 11, 27);

    /// A finished 4h session on [day], from 08:00.
    Future<void> addOn(DateTime day, {bool startTracking = false}) =>
        repo.addSession(
          start: atTime(day, 8, 0),
          end: atTime(day, 12, 0),
          startTracking: startTracking,
        );

    test('the first clock-in starts tracking, later ones do not', () async {
      expect(await repo.trackingStart(), isNull);
      await repo.clockIn(atTime(sunday, 9, 0));
      await repo.clockOut(atTime(sunday, 17, 0));
      await repo.clockIn(DateTime(2026, 12, 7, 9));
      expect(await repo.watchTrackingStart().first, sunday);
    });

    test('the first session ever starts tracking, even when added', () async {
      await addOn(friday);
      expect(await repo.trackingStart(), friday);
    });

    test('a one-off before the start leaves it where it was', () async {
      await addOn(sunday);
      await addOn(friday);
      expect(await repo.trackingStart(), sunday);
    });

    test('working regularly moves it back to the day', () async {
      await addOn(sunday);
      await addOn(friday, startTracking: true);
      expect(await repo.trackingStart(), friday);
    });

    test('never moves it later', () async {
      await addOn(friday);
      await addOn(sunday, startTracking: true);
      expect(await repo.trackingStart(), friday);
    });

    test('a refused session changes nothing', () async {
      await addOn(sunday);
      await addOn(friday);
      await expectLater(
        addOn(friday, startTracking: true),
        throwsA(isA<OverlapException>()),
      );
      expect(await repo.trackingStart(), sunday);
    });

    test('deleting sessions keeps it', () async {
      await repo.clockIn(atTime(sunday, 9, 0));
      final session = (await repo.watchRunningSession().first)!;
      await repo.deleteSession(session.id!);
      expect(await repo.trackingStart(), sunday);
    });

    group('set by the user', () {
      test('can move it later, past the sessions before it', () async {
        await addOn(friday);
        await repo.setTrackingStart(atTime(sunday, 15, 30));
        // Kept as a day, without the time.
        expect(await repo.trackingStart(), sunday);
      });

      test('can move it earlier, with no session there', () async {
        await addOn(sunday);
        await repo.setTrackingStart(friday);
        expect(await repo.trackingStart(), friday);
      });

      test('stays where the user put it after clocking in', () async {
        await addOn(friday);
        await repo.setTrackingStart(sunday);
        await repo.clockIn(DateTime(2026, 12, 7, 9));
        expect(await repo.trackingStart(), sunday);
      });

      test('null forgets it, and the next clock-in starts it again', () async {
        await addOn(friday);
        await repo.setTrackingStart(null);
        expect(await repo.trackingStart(), isNull);

        await repo.clockIn(DateTime(2026, 12, 7, 9));
        expect(await repo.trackingStart(), DateTime(2026, 12, 7));
      });
    });
  });

  group('fixing sessions', () {
    final nine = DateTime(2026, 12, 7, 9);
    final five = DateTime(2026, 12, 7, 17);
    final nextMorning = DateTime(2026, 12, 8, 8);

    /// The only session in December.
    Future<({DateTime start, DateTime? end})> onlySession() async {
      final session =
          (await repo.watchSessionsSince(DateTime(2026, 12)).first).single;
      return (start: session.start, end: session.end);
    }

    Future<int> onlySessionId() async =>
        (await repo.watchSessionsSince(DateTime(2026, 12)).first).single.id!;

    test('a forgotten clock-out can be moved back', () async {
      await repo.clockIn(nine);
      await repo.clockOut(nextMorning);

      await repo.updateSession(
        await onlySessionId(),
        start: nine,
        end: five,
        note: null,
      );
      expect(await onlySession(), (start: nine, end: five));
    });

    test('the running session can start earlier and keep running', () async {
      await repo.clockIn(DateTime(2026, 12, 7, 10));

      await repo.updateSession(
        await onlySessionId(),
        start: nine,
        end: null,
        note: null,
      );
      expect(await onlySession(), (start: nine, end: null));
      expect((await repo.watchRunningSession().first)?.start, nine);
    });

    test('refuses an end that is not after the start', () async {
      await repo.clockIn(nine);
      await repo.clockOut(five);
      final id = await onlySessionId();

      expect(
        repo.updateSession(id, start: five, end: nine, note: null),
        throwsArgumentError,
      );
      expect(
        repo.updateSession(id, start: five, end: five, note: null),
        throwsArgumentError,
      );
    });

    test('refuses to make a finished session run again', () async {
      await repo.clockIn(nine);
      await repo.clockOut(five);

      expect(
        repo.updateSession(
          await onlySessionId(),
          start: nine,
          end: null,
          note: null,
        ),
        throwsArgumentError,
      );
    });

    test('deleting the running session clocks out', () async {
      await repo.clockIn(nine);
      await repo.deleteSession(await onlySessionId());

      expect(await repo.watchRunningSession().first, isNull);
      expect(await repo.watchSessionsSince(DateTime(2026, 12)).first, isEmpty);
    });
  });

  group('notes', () {
    DateTime at(int hour) => DateTime(2026, 12, 7, hour);

    Future<String?> note() async =>
        (await repo.watchSessionsSince(DateTime(2026, 12)).first).single.note;

    test('a session can have one, without spaces around it', () async {
      await repo.addSession(start: at(8), end: at(12), note: '  od kuće ');
      expect(await note(), 'od kuće');
    });

    test('a blank one is no note', () async {
      await repo.addSession(start: at(8), end: at(12), note: '   ');
      expect(await note(), isNull);
    });

    test('a clocked session has none', () async {
      await repo.clockIn(at(8));
      expect(await note(), isNull);
    });

    test('the recent ones: each once, the latest first', () async {
      await repo.addSession(start: at(6), end: at(7), note: 'od kuće');
      await repo.addSession(start: at(7), end: at(8));
      await repo.addSession(start: at(8), end: at(9), note: 'teren');
      await repo.addSession(start: at(9), end: at(10), note: 'od kuće');
      // Added last, though it was earlier that day.
      await repo.addSession(start: at(5), end: at(6), note: 'dežurstvo');

      expect(await repo.recentNotes(), ['dežurstvo', 'od kuće', 'teren']);
      expect(await repo.recentNotes(limit: 2), ['dežurstvo', 'od kuće']);
    });

    test('fixing a session changes or removes it', () async {
      await repo.addSession(start: at(8), end: at(12), note: 'od kuće');
      final id = (await repo.watchSessionsSince(at(0)).first).single.id!;

      await repo.updateSession(id, start: at(8), end: at(12), note: 'teren');
      expect(await note(), 'teren');

      await repo.updateSession(id, start: at(8), end: at(12), note: null);
      expect(await note(), isNull);
    });
  });

  group('adding sessions', () {
    DateTime at(int hour) => DateTime(2026, 12, 7, hour);

    Future<List<(DateTime, DateTime?)>> sessions() async => [
      for (final s in await repo.watchSessionsSince(DateTime(2026, 12)).first)
        (s.start, s.end),
    ];

    /// Refused because it would overlap the session that started at [hour].
    Matcher overlapsSessionAt(int hour) => throwsA(
      isA<OverlapException>().having((e) => e.other.start, 'other', at(hour)),
    );

    test('adds a finished session', () async {
      await repo.addSession(start: at(8), end: at(12));
      expect(await sessions(), [(at(8), at(12))]);
      expect(await repo.watchRunningSession().first, isNull);
    });

    test('refuses an end that is not after the start', () {
      expect(repo.addSession(start: at(12), end: at(8)), throwsArgumentError);
      expect(repo.addSession(start: at(8), end: at(8)), throwsArgumentError);
    });

    test('sessions that only touch are fine', () async {
      await repo.addSession(start: at(8), end: at(12));
      await repo.addSession(start: at(12), end: at(16));
      await repo.addSession(start: at(6), end: at(8));
      expect(await sessions(), hasLength(3));
    });

    test('refuses one that shares any time with another', () async {
      await repo.addSession(start: at(9), end: at(17));

      for (final (start, end) in [
        (10, 11), // Inside.
        (8, 18), // Around.
        (8, 10), // Over the start.
        (16, 18), // Over the end.
        (9, 17), // The same.
      ]) {
        expect(
          repo.addSession(start: at(start), end: at(end)),
          overlapsSessionAt(9),
          reason: '$start–$end',
        );
      }
      // Nothing was added.
      expect(await sessions(), [(at(9), at(17))]);
    });

    test('nothing can be added after a running session started', () async {
      await repo.clockIn(at(9));

      expect(repo.addSession(start: at(10), end: at(11)), overlapsSessionAt(9));
      // Before it is fine.
      await repo.addSession(start: at(7), end: at(8));
    });
  });

  group('overlaps when fixing sessions', () {
    DateTime at(int hour) => DateTime(2026, 12, 7, hour);

    Future<int> idOfSessionAt(int hour) async =>
        (await repo.watchSessionsSince(DateTime(2026, 12)).first)
            .singleWhere((s) => s.start == at(hour))
            .id!;

    test('refuses to stretch a session over another', () async {
      await repo.addSession(start: at(8), end: at(12));
      await repo.addSession(start: at(13), end: at(17));
      final afternoon = await idOfSessionAt(13);

      expect(
        repo.updateSession(afternoon, start: at(11), end: at(17), note: null),
        throwsA(isA<OverlapException>()),
      );
      // Up to where the morning ends is fine.
      await repo.updateSession(
        afternoon,
        start: at(12),
        end: at(17),
        note: null,
      );
    });

    test('a session does not overlap itself', () async {
      await repo.addSession(start: at(9), end: at(17));
      await repo.updateSession(
        await idOfSessionAt(9),
        start: at(9),
        end: at(18),
        note: null,
      );
    });

    test('the running session cannot move back over a finished one', () async {
      await repo.addSession(start: at(8), end: at(12));
      await repo.clockIn(at(13));

      expect(
        repo.updateSession(
          await idOfSessionAt(13),
          start: at(11),
          end: null,
          note: null,
        ),
        throwsA(isA<OverlapException>()),
      );
    });
  });

  group('monthly quota', () {
    const nov = YearMonth(2026, 11);
    const dec = YearMonth(2026, 12);

    test('is null until one is set', () async {
      expect(await repo.watchQuotaFor(dec).first, isNull);
    });

    test('falls back to the most recent earlier month', () async {
      await repo.setQuota(nov, const Duration(hours: 20));
      expect(await repo.watchQuotaFor(dec).first, const Duration(hours: 20));
      expect(
        await repo.watchQuotaFor(const YearMonth(2027, 1)).first,
        const Duration(hours: 20),
      );
      expect(await repo.watchQuotaFor(const YearMonth(2026, 10)).first, isNull);
    });

    test('can be changed for a month at any time', () async {
      await repo.setQuota(nov, const Duration(hours: 20));
      await repo.setQuota(dec, const Duration(hours: 10));
      await repo.setQuota(dec, const Duration(hours: 12, minutes: 30));
      expect(
        await repo.watchQuotaFor(dec).first,
        const Duration(hours: 12, minutes: 30),
      );
      expect(await repo.watchQuotaFor(nov).first, const Duration(hours: 20));
    });
  });

  group('day kinds', () {
    final monday = DateTime(2026, 12, 7);

    test('can be set and cleared', () async {
      await repo.setDayKind(monday, DayKind.vacation);
      expect(await repo.watchDayKindsSince(DateTime(2026, 12)).first, {
        monday: DayKind.vacation,
      });

      await repo.setDayKind(monday, null);
      expect(await repo.watchDayKindsSince(DateTime(2026, 12)).first, isEmpty);
    });

    test('lists only days from the given start', () async {
      await repo.setDayKind(DateTime(2026, 11, 30), DayKind.sickLeave);
      await repo.setDayKind(monday, DayKind.holiday);
      expect(await repo.watchDayKindsSince(DateTime(2026, 12)).first, {
        monday: DayKind.holiday,
      });
    });

    test('lists only the days of one month', () async {
      for (final day in [
        DateTime(2026, 11, 30),
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 31),
        DateTime(2027, 1, 1),
      ]) {
        await repo.setDayKind(day, DayKind.vacation);
      }

      const december = YearMonth(2026, 12);
      expect(
        await repo
            .watchDayKindsBetween(december.firstDay, december.next.firstDay)
            .first,
        {
          DateTime(2026, 12, 1): DayKind.vacation,
          DateTime(2026, 12, 31): DayKind.vacation,
        },
      );
    });
  });

  group('marking many days', () {
    // Christmas week, Monday to Thursday.
    final week = [for (var day = 21; day <= 24; day++) DateTime(2026, 12, day)];
    Future<Map<DateTime, DayKind>> marked() =>
        repo.watchDayKindsSince(DateTime(2026, 12)).first;

    test('marks every day', () async {
      await repo.setDayKinds(week, DayKind.vacation);
      expect(await marked(), {for (final day in week) day: DayKind.vacation});
    });

    test('changes days that were already marked', () async {
      await repo.setDayKind(week.first, DayKind.sickLeave);
      await repo.setDayKinds(week, DayKind.vacation);
      expect((await marked())[week.first], DayKind.vacation);
    });

    test('null clears only the given days', () async {
      final otherDay = DateTime(2026, 12, 7);
      await repo.setDayKind(otherDay, DayKind.sickLeave);
      await repo.setDayKinds(week, DayKind.vacation);

      await repo.setDayKinds(week, null);
      expect(await marked(), {otherDay: DayKind.sickLeave});
    });

    test('ignores the time of day and repeated days', () async {
      await repo.setDayKinds([
        DateTime(2026, 12, 21, 9),
        DateTime(2026, 12, 21, 17),
      ], DayKind.vacation);
      expect(await marked(), {DateTime(2026, 12, 21): DayKind.vacation});
    });

    test('does nothing for no days', () async {
      await repo.setDayKinds([], DayKind.vacation);
      await repo.setDayKinds([], null);
      expect(await marked(), isEmpty);
    });
  });
}
