// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
// drift's isNull builds SQL; the test needs the matcher.
import 'package:drift/drift.dart' hide isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:kolko_yosh/data/database.dart';
import 'package:kolko_yosh/data/work_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  /// Fills version [from] of the database with [fill], then opens it as the
  /// app does, which upgrades it to the newest version, and checks the
  /// tables came out right.
  Future<AppDatabase> upgradeFrom<Old extends GeneratedDatabase>(
    int from,
    Old Function(QueryExecutor) openOld,
    Future<void> Function(Old db) fill,
  ) async {
    final schema = await verifier.schemaAt(from);
    final oldDb = openOld(schema.newConnection());
    await fill(oldDb);
    await oldDb.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, db.schemaVersion);
    addTearDown(db.close);
    return db;
  }

  // Versions 1 and 2 stored times as seconds since 1970, drift's default.
  int seconds(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;

  group('from v1 (before the tracking start and notes)', () {
    test('tracking starts on the day of the first session', () async {
      final db = await upgradeFrom(1, v1.DatabaseAtV1.new, (old) {
        return old.batch(
          (batch) => batch.insertAll(old.workSessions, [
            v1.WorkSessionsData(
              id: 1,
              startedAt: seconds(DateTime(2026, 12, 7, 8)),
              endedAt: seconds(DateTime(2026, 12, 7, 12)),
            ),
            // Added later, but it started earlier.
            v1.WorkSessionsData(
              id: 2,
              startedAt: seconds(DateTime(2026, 12, 6, 10)),
              endedAt: seconds(DateTime(2026, 12, 6, 19)),
            ),
          ]),
        );
      });
      final repo = WorkRepository(db);
      expect(await repo.trackingStart(), DateTime(2026, 12, 6));
      // The sessions themselves come through untouched, with no note.
      final sessions = await repo.watchSessionsSince(DateTime(2026)).first;
      expect(sessions.map((s) => (s.start, s.note)), [
        (DateTime(2026, 12, 6, 10), null),
        (DateTime(2026, 12, 7, 8), null),
      ]);
    });

    test('without sessions, nothing is tracked yet', () async {
      final db = await upgradeFrom(1, v1.DatabaseAtV1.new, (_) async {});
      expect(await WorkRepository(db).trackingStart(), isNull);
    });
  });

  group('from v2 (before notes)', () {
    test('sessions and the tracking start are kept, notes work', () async {
      final db = await upgradeFrom(2, v2.DatabaseAtV2.new, (old) {
        return old.batch((batch) {
          batch.insert(
            old.workSessions,
            v2.WorkSessionsData(
              id: 1,
              startedAt: seconds(DateTime(2026, 12, 7, 8)),
              endedAt: seconds(DateTime(2026, 12, 7, 12)),
            ),
          );
          batch.insert(
            old.settings,
            const v2.SettingsData(key: 'trackingStart', value: '2026-11-27'),
          );
        });
      });
      final repo = WorkRepository(db);
      expect(await repo.trackingStart(), DateTime(2026, 11, 27));

      final [session] = await repo.watchSessionsSince(DateTime(2026)).first;
      expect(
        (session.start, session.end, session.note),
        (DateTime(2026, 12, 7, 8), DateTime(2026, 12, 7, 12), null),
      );

      // The new column takes notes.
      await repo.updateSession(
        session.id!,
        start: session.start,
        end: session.end,
        note: 'od kuće',
      );
      final [fixed] = await repo.watchSessionsSince(DateTime(2026)).first;
      expect(fixed.note, 'od kuće');
    });
  });
}
