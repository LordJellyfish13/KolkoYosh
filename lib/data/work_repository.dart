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

  /// When the user first ever clocked in, or null if they never have.
  Stream<DateTime?> watchFirstClockIn() {
    final query = _db.select(_db.workSessions)
      ..orderBy([(s) => OrderingTerm.asc(s.startedAt)])
      ..limit(1);
    return query.watchSingleOrNull().map((row) => row?.startedAt);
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

  /// Changes when session [id] started and ended, to fix a forgotten clock-in
  /// or clock-out. A null [end] keeps the running session running.
  ///
  /// Throws [ArgumentError] if [end] isn't after [start], or if [end] is null
  /// for a session that has already ended (only one may run at a time).
  Future<void> updateSession(
    int id, {
    required DateTime start,
    required DateTime? end,
  }) => _db.transaction(() async {
    if (end != null && !end.isAfter(start)) {
      throw ArgumentError.value(end, 'end', 'Not after the start');
    }
    final row = await (_db.select(
      _db.workSessions,
    )..where((s) => s.id.equals(id))).getSingle();
    if (end == null && row.endedAt != null) {
      throw ArgumentError.value(end, 'end', 'The session has already ended');
    }
    await (_db.update(_db.workSessions)..where((s) => s.id.equals(id))).write(
      WorkSessionsCompanion(startedAt: Value(start), endedAt: Value(end)),
    );
  });

  /// Deletes session [id]. Deleting the running session clocks out without
  /// recording any time.
  Future<void> deleteSession(int id) =>
      (_db.delete(_db.workSessions)..where((s) => s.id.equals(id))).go();

  SimpleSelectStatement<$WorkSessionsTable, WorkSessionRow> _runningQuery() =>
      _db.select(_db.workSessions)
        ..where((s) => s.endedAt.isNull())
        ..limit(1);

  static WorkSession _toSession(WorkSessionRow row) =>
      WorkSession(id: row.id, start: row.startedAt, end: row.endedAt);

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
      ..where((d) => d.day.isBiggerOrEqualValue(_dayKey(from)));
    if (until != null) {
      query.where((d) => d.day.isSmallerThanValue(_dayKey(until)));
    }
    return query.watch().map(
      (rows) => {for (final row in rows) _parseDayKey(row.day): row.kind},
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
    final keys = {for (final day in days) _dayKey(day)};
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

  static String _dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  static DateTime _parseDayKey(String key) => dateOnly(DateTime.parse(key));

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
