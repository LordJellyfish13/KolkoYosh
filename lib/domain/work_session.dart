import 'dates.dart';

/// One stretch of work, from clocking in to clocking out.
class WorkSession {
  const WorkSession({this.id, required this.start, this.end});

  final int? id;
  final DateTime start;

  /// Null while the session is running (clocked in, not yet out).
  final DateTime? end;

  bool get isRunning => end == null;

  /// The calendar day this session counts toward: the day it started, even if
  /// it runs past midnight.
  DateTime get day => dateOnly(start);

  /// How long the session lasted, or has lasted so far at [now] if it is
  /// still running.
  Duration durationAt(DateTime now) {
    final d = (end ?? now).difference(start);
    return d.isNegative ? Duration.zero : d;
  }
}
