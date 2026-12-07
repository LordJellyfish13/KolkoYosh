import 'dates.dart';

/// One stretch of work, from clocking in to clocking out.
class WorkSession {
  const WorkSession({this.id, required this.start, this.end, this.note});

  final int? id;
  final DateTime start;

  /// Null while the session is running (clocked in, not yet out).
  final DateTime? end;

  /// What the user wrote about it, like 'od kuće'; null if nothing.
  final String? note;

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

/// Thrown when a session would share time with [other], which would count
/// those hours twice.
///
/// Sessions overlap when each starts before the other ends. One that ends
/// just as another starts doesn't overlap it; a running session hasn't ended,
/// so everything after its start overlaps it.
class OverlapException implements Exception {
  const OverlapException(this.other);

  /// The existing session it would overlap.
  final WorkSession other;

  @override
  String toString() =>
      'OverlapException: overlaps the session from ${other.start} '
      'to ${other.end ?? 'now'}';
}
