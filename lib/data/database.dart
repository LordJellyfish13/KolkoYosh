import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/dates.dart';
import '../domain/work_rules.dart';
import 'database.steps.dart';

part 'database.g.dart';

@DataClassName('WorkSessionRow')
class WorkSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get startedAt => dateTime()();

  /// Null while the session is running.
  DateTimeColumn get endedAt => dateTime().nullable()();

  /// What the user wrote about it, like 'od kuće'; null if nothing.
  TextColumn get note => text().nullable()();
}

/// Days whose kind differs from the weekday default: a holiday, vacation, a
/// worked Saturday.
@DataClassName('DayOverrideRow')
class DayOverrides extends Table {
  /// The calendar date as 'YYYY-MM-DD', so it stays the same day even if the
  /// phone's time zone changes.
  TextColumn get day => text()();
  TextColumn get kind => textEnum<DayKind>()();

  @override
  Set<Column> get primaryKey => {day};
}

/// Single values the app keeps under a fixed key, like when the user started
/// tracking. Later settings (the daily target, say) can live here too
/// without a new table each.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// The overtime quota the user set for a month.
@DataClassName('MonthlyQuotaRow')
class MonthlyQuotas extends Table {
  IntColumn get year => integer()();
  IntColumn get month => integer()();
  IntColumn get minutes => integer()();

  @override
  Set<Column> get primaryKey => {year, month};
}

@DriftDatabase(tables: [WorkSessions, DayOverrides, MonthlyQuotas, Settings])
class AppDatabase extends _$AppDatabase {
  /// Opens the app's database file, or [executor] if given (tests pass an
  /// in-memory one).
  AppDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'kolko_yosh',
              native: const DriftNativeOptions(
                databaseDirectory: getApplicationSupportDirectory,
              ),
            ),
      );

  /// Bump this with every change to the tables, then run
  /// `dart run drift_dev make-migrations` and write the new step below.
  @override
  int get schemaVersion => 3;

  /// How a database made by an older version of the app gets to this one:
  /// one step per version, each seeing the tables as they were then, so a
  /// later change can't break an earlier step.
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: stepByStep(
      from1To2: (m, schema) async {
        await m.createTable(schema.settings);
        // Until now, tracking started on the day of the first session; keep
        // that, so the balance doesn't change with the update. Plain SQL,
        // because the Dart tables describe the newest schema, not this one.
        final row = await customSelect(
          'SELECT MIN(started_at) AS first FROM work_sessions',
        ).getSingle();
        if (row.readNullable<DateTime>('first') case final first?) {
          await customStatement(
            'INSERT INTO settings (key, value) VALUES (?, ?)',
            [trackingStartKey, dayKey(first)],
          );
        }
      },
      // Notes on sessions. Existing sessions get none.
      from2To3: (m, schema) async {
        await m.addColumn(schema.workSessions, schema.workSessions.note);
      },
    ),
  );
}

/// The [Settings] key for the day the user started tracking, as a [dayKey].
const trackingStartKey = 'trackingStart';

/// [day] as stored in the database: 'YYYY-MM-DD'. These keys sort like the
/// days they stand for, so comparing the text compares the days.
String dayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// The day a [dayKey] stands for, at midnight local time.
DateTime parseDayKey(String key) => dateOnly(DateTime.parse(key));
