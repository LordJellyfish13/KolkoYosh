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

  group('from v1 to v2', () {
    /// Fills a version 1 database with [sessions], upgrades it to version 2
    /// the way the app would, and checks the tables came out right.
    Future<AppDatabase> upgrade(List<v1.WorkSessionsData> sessions) async {
      final schema = await verifier.schemaAt(1);
      final oldDb = v1.DatabaseAtV1(schema.newConnection());
      await oldDb.batch(
        (batch) => batch.insertAll(oldDb.workSessions, sessions),
      );
      await oldDb.close();

      final db = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, 2);
      addTearDown(db.close);
      return db;
    }

    // Version 1 stored times as seconds since 1970, as drift does by default.
    int seconds(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;

    test('tracking starts on the day of the first session', () async {
      final db = await upgrade([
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
      ]);
      final repo = WorkRepository(db);
      expect(await repo.trackingStart(), DateTime(2026, 12, 6));
      // The sessions themselves come through untouched.
      final sessions = await repo.watchSessionsSince(DateTime(2026)).first;
      expect(sessions.map((s) => s.start), [
        DateTime(2026, 12, 6, 10),
        DateTime(2026, 12, 7, 8),
      ]);
    });

    test('without sessions, nothing is tracked yet', () async {
      final db = await upgrade([]);
      expect(await WorkRepository(db).trackingStart(), isNull);
    });
  });
}
