import 'package:drift/drift.dart';

import '../domain/dates.dart';
import '../domain/work_rules.dart';
import '../domain/work_session.dart';
import 'database.dart';

/// Everything the app reads from and writes to its local database.
class WorkRepository {
  WorkRepository(this._db);

  final AppDatabase _db;

  // Work sessions

  /// Sessions that started at or after [from], oldest first.
  Stream<List<WorkSession>> watchSessionsSince(DateTime from) =>
      _watchSessions(from, null);

  /// Sessions that started at or after [from] and before [until], oldest
  /// first. For a month: from its first day until the next month's.
  Stream<List<WorkSession>> watchSessionsBetween(
    DateTime from,
    DateTime until,
  ) => _watchSessions(from, until);

  Stream<List<WorkSession>> _watchSessions(DateTime from, DateTime? until) {
    final query = _db.select(_db.workSessions)
      ..where((s) => s.startedAt.isBiggerOrEqualValue(from))
      ..orderBy([(s) => OrderingTerm.asc(s.startedAt)]);
    // A second `where` adds to the first (both must hold).
    if (until != null) {
      query.where((s) => s.startedAt.isSmallerThanValue(until));
    }
    return query.watch().map((rows) => rows.map(_toSession).toList());
  }

  /// The session the user is clocked in to, or null.
  Stream<WorkSession?> watchRunningSession() => _runningQuery()
      .watchSingleOrNull()
      .map((row) => row == null ? null : _toSession(row));

  /// Starts a session at [at]. Throws [StateError] if one is already running.
  Future<void> clockIn(DateTime at) => _db.transaction(() async {
    if (await _runningQuery().getSingleOrNull() != null) {
      throw StateError('Already clocked in');
    }
    await _db
        .into(_db.workSessions)
        .insert(WorkSessionsCompanion.insert(startedAt: at));
    await _startTracking(at);
  });

  /// Ends the running session at [at]. Throws [StateError] if none is
  /// running, and [ArgumentError] if [at] is before the session started.
  Future<void> clockOut(DateTime at) => _db.transaction(() async {
    final running = await _runningQuery().getSingleOrNull();
    if (running == null) throw StateError('Not clocked in');
    if (at.isBefore(running.startedAt)) {
      throw ArgumentError.value(at, 'at', 'Before the session started');
    }
    await (_db.update(_db.workSessions)..where((s) => s.id.equals(running.id)))
        .write(WorkSessionsCompanion(endedAt: Value(at)));
  });

  /// Adds a finished session, for time worked without clocking in: a
  /// forgotten day, or work from home after hours.
  ///
  /// A session before the tracking start is a one-off: its hours are all
  /// overtime, and the days around it still expect nothing. With
  /// [startTracking], tracking moves back to its day instead: the user has
  /// worked regularly since, so from then on a workday without hours counts
  /// as missed. The first session ever starts tracking either way.
  ///
  /// A [note] like 'od kuće' is kept with it (see [_cleanNote]).
  ///
  /// Throws [ArgumentError] if [end] isn't after [start], and
  /// [OverlapException] if the session would share time with another.
  Future<void> addSession({
    required DateTime start,
    required DateTime end,
    String? note,
    bool startTracking = false,
  }) => _db.transaction(() async {
    _checkEndAfterStart(start, end);
    await _refuseOverlap(start, end);
    await _db
        .into(_db.workSessions)
        .insert(
          WorkSessionsCompanion.insert(
            startedAt: start,
            endedAt: Value(end),
            note: Value(_cleanNote(note)),
          ),
        );
    await _startTracking(start, moveBack: startTracking);
  });

  /// Changes when session [id] started and ended, to fix a forgotten clock-in
  /// or clock-out. A null [end] keeps the running session running.
  ///
  /// [note] replaces the session's note; null removes it. It's required, like
  /// [end], so that no edit removes a note by forgetting to pass it.
  ///
  /// Throws [ArgumentError] if [end] isn't after [start], or if [end] is null
  /// for a session that has already ended (only one may run at a time); and
  /// [OverlapException] if it would then share time with another session.
  Future<void> updateSession(
    int id, {
    required DateTime start,
    required DateTime? end,
    required String? note,
  }) => _db.transaction(() async {
    if (end != null) _checkEndAfterStart(start, end);
    final row = await (_db.select(
      _db.workSessions,
    )..where((s) => s.id.equals(id))).getSingle();
    if (end == null && row.endedAt != null) {
      throw ArgumentError.value(end, 'end', 'The session has already ended');
    }
    await _refuseOverlap(start, end, except: id);
    await (_db.update(_db.workSessions)..where((s) => s.id.equals(id))).write(
      WorkSessionsCompanion(
        startedAt: Value(start),
        endedAt: Value(end),
        note: Value(_cleanNote(note)),
      ),
    );
  });

  /// [note] without spaces around it, or null if nothing is left: a note
  /// that was typed and then erased is no note.
  static String? _cleanNote(String? note) {
    final trimmed = note?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static void _checkEndAfterStart(DateTime start, DateTime end) {
    if (!end.isAfter(start)) {
      throw ArgumentError.value(end, 'end', 'Not after the start');
    }
  }

  /// Throws [OverlapException] with the earliest session, other than
  /// [except], that shares time with [start] to [end], or with everything
  /// after [start] if [end] is null (a running session).
  ///
  /// Two sessions overlap when each starts before the other ends; a running
  /// one hasn't ended. Called inside the transaction that then writes, so no
  /// other write can slip in between the check and the write.
  Future<void> _refuseOverlap(
    DateTime start,
    DateTime? end, {
    int? except,
  }) async {
    final query = _db.select(_db.workSessions)
      // The other one ends after this one starts (or hasn't ended)…
      ..where((s) => s.endedAt.isNull() | s.endedAt.isBiggerThanValue(start))
      ..orderBy([(s) => OrderingTerm.asc(s.startedAt)])
      ..limit(1);
    // …and starts before this one ends.
    if (end != null) query.where((s) => s.startedAt.isSmallerThanValue(end));
    // A session being edited doesn't overlap itself.
    if (except != null) query.where((s) => s.id.equals(except).not());

    final other = await query.getSingleOrNull();
    if (other != null) throw OverlapException(_toSession(other));
  }

  /// The notes written on sessions so far, each once, the most recently
  /// written first, and at most [limit] of them: the ones to offer with one
  /// tap. "Most recently written" goes by the session's id, which counts up
  /// as sessions are added, so hours added today for last month still count
  /// as recent.
  Future<List<String>> recentNotes({int limit = 5}) {
    final note = _db.workSessions.note;
    // Like SQL: SELECT note FROM work_sessions WHERE note IS NOT NULL
    // GROUP BY note ORDER BY MAX(id) DESC LIMIT 5.
    final query = _db.selectOnly(_db.workSessions)
      ..addColumns([note])
      ..where(note.isNotNull())
      ..groupBy([note])
      ..orderBy([OrderingTerm.desc(_db.workSessions.id.max())])
      ..limit(limit);
    return query.map((row) => row.read(note)!).get();
  }

  /// Deletes session [id]. Deleting the running session clocks out without
  /// recording any time.
  Future<void> deleteSession(int id) =>
      (_db.delete(_db.workSessions)..where((s) => s.id.equals(id))).go();

  SimpleSelectStatement<$WorkSessionsTable, WorkSessionRow> _runningQuery() =>
      _db.select(_db.workSessions)
        ..where((s) => s.endedAt.isNull())
        ..limit(1);

  static WorkSession _toSession(WorkSessionRow row) => WorkSession(
    id: row.id,
    start: row.startedAt,
    end: row.endedAt,
    note: row.note,
  );

  // Tracking start

  /// The day the user started tracking, or null before their first session.
  /// Days before it expect no hours: anything worked then was a one-off, so
  /// it is all overtime.
  Stream<DateTime?> watchTrackingStart() =>
      _trackingStartQuery().watchSingleOrNull().map(_toTrackingStart);

  /// The day the user started tracking, read once.
  Future<DateTime?> trackingStart() =>
      _trackingStartQuery().getSingleOrNull().then(_toTrackingStart);

  /// Sets the day tracking starts on, earlier or later than before: for the
  /// user to fix it in Kalendar. Null forgets it, so the next clock-in starts
  /// tracking again.
  Future<void> setTrackingStart(DateTime? day) async {
    if (day == null) {
      await (_db.delete(
        _db.settings,
      )..where((s) => s.key.equals(trackingStartKey))).go();
      return;
    }
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(key: trackingStartKey, value: dayKey(day)),
        );
  }

  /// Starts tracking on [at]'s day if nothing is tracked yet; with
  /// [moveBack], also if that day comes before the current start. Unlike
  /// [setTrackingStart], it never moves later, so days already tracked stay
  /// tracked.
  Future<void> _startTracking(DateTime at, {bool moveBack = false}) async {
    final current = await trackingStart();
    final moves =
        current == null || (moveBack && dateOnly(at).isBefore(current));
    if (moves) await setTrackingStart(at);
  }

  SimpleSelectStatement<$SettingsTable, SettingRow> _trackingStartQuery() =>
      _db.select(_db.settings)..where((s) => s.key.equals(trackingStartKey));

  static DateTime? _toTrackingStart(SettingRow? row) =>
      row == null ? null : parseDayKey(row.value);

  // Day kinds

  /// The days on or after [from] marked as a different kind than their
  /// weekday default.
  Stream<Map<DateTime, DayKind>> watchDayKindsSince(DateTime from) =>
      _watchDayKinds(from, null);

  /// The days on or after [from] and before [until] marked as a different
  /// kind than their weekday default.
  Stream<Map<DateTime, DayKind>> watchDayKindsBetween(
    DateTime from,
    DateTime until,
  ) => _watchDayKinds(from, until);

  Stream<Map<DateTime, DayKind>> _watchDayKinds(
    DateTime from,
    DateTime? until,
  ) {
    // Day keys sort like the dates they stand for ('2026-12-25' comes before
    // '2027-01-01'), so comparing the text compares the days.
    final query = _db.select(_db.dayOverrides)
      ..where((d) => d.day.isBiggerOrEqualValue(dayKey(from)));
    if (until != null) {
      query.where((d) => d.day.isSmallerThanValue(dayKey(until)));
    }
    return query.watch().map(
      (rows) => {for (final row in rows) parseDayKey(row.day): row.kind},
    );
  }

  /// Marks [day] as [kind], or back to its weekday default if [kind] is null.
  Future<void> setDayKind(DateTime day, DayKind? kind) =>
      setDayKinds([day], kind);

  /// Marks every one of [days] as [kind], or back to its weekday default if
  /// [kind] is null: a whole vacation at once.
  ///
  /// Either every day changes or, if something fails, none does: the batch
  /// runs as one transaction. It also changes the table only once, so screens
  /// watching it update once instead of once per day.
  Future<void> setDayKinds(Iterable<DateTime> days, DayKind? kind) {
    final keys = {for (final day in days) dayKey(day)};
    if (keys.isEmpty) return Future.value();
    return _db.batch((batch) {
      if (kind == null) {
        batch.deleteWhere(_db.dayOverrides, (d) => d.day.isIn(keys));
      } else {
        batch.insertAllOnConflictUpdate(_db.dayOverrides, [
          for (final key in keys)
            DayOverridesCompanion.insert(day: key, kind: kind),
        ]);
      }
    });
  }

  // Monthly quotas

  /// Sets the overtime quota for [month].
  Future<void> setQuota(YearMonth month, Duration quota) => _db
      .into(_db.monthlyQuotas)
      .insertOnConflictUpdate(
        MonthlyQuotasCompanion.insert(
          year: month.year,
          month: month.month,
          minutes: quota.inMinutes,
        ),
      );

  /// The quota that applies to [month]: the one set for it, or else the most
  /// recent one set before it, or null if none was ever set.
  Stream<Duration?> watchQuotaFor(YearMonth month) {
    final query = _db.select(_db.monthlyQuotas)
      ..where(
        (q) => (q.year * const Constant(12) + q.month - const Constant(1))
            .isSmallerOrEqualValue(month.index),
      )
      ..orderBy([
        (q) => OrderingTerm.desc(q.year),
        (q) => OrderingTerm.desc(q.month),
      ])
      ..limit(1);
    return query.watchSingleOrNull().map(
      (row) => row == null ? null : Duration(minutes: row.minutes),
    );
  }
}
