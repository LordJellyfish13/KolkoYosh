import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/work_rules.dart';

part 'database.g.dart';

@DataClassName('WorkSessionRow')
class WorkSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get startedAt => dateTime()();

  /// Null while the session is running.
  DateTimeColumn get endedAt => dateTime().nullable()();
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

/// The overtime quota the user set for a month.
@DataClassName('MonthlyQuotaRow')
class MonthlyQuotas extends Table {
  IntColumn get year => integer()();
  IntColumn get month => integer()();
  IntColumn get minutes => integer()();

  @override
  Set<Column> get primaryKey => {year, month};
}

@DriftDatabase(tables: [WorkSessions, DayOverrides, MonthlyQuotas])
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

  @override
  int get schemaVersion => 1;
}
