import 'package:material_ui/material_ui.dart';

import '../domain/dates.dart';

/// Formats [d] as hours and minutes, like '7h 05m'. With [signed], adds '+'
/// or '-' to nonzero values, like '+4h 00m'. Seconds are dropped.
///
/// The space is a non-breaking one (\u00A0), so a duration never wraps onto
/// two lines.
String formatDuration(Duration d, {bool signed = false}) {
  final totalMinutes = d.inMinutes;
  final abs = totalMinutes.abs();
  final text = '${abs ~/ 60}h\u00A0${(abs % 60).toString().padLeft(2, '0')}m';
  if (!signed || totalMinutes == 0) return text;
  return totalMinutes > 0 ? '+$text' : '-$text';
}

/// A duration for tight spaces such as a calendar cell, like '8h' or '7h30'.
String formatHoursShort(Duration d) {
  final minutes = d.inMinutes;
  final rest = minutes % 60;
  return rest == 0
      ? '${minutes ~/ 60}h'
      : '${minutes ~/ 60}h${rest.toString().padLeft(2, '0')}';
}

/// Parses hours typed by the user, accepting a decimal comma ('12,5') as well
/// as a point. Returns null if [input] isn't a number of zero or more.
Duration? parseHours(String input) {
  final hours = double.tryParse(input.trim().replaceAll(',', '.'));
  if (hours == null || !hours.isFinite || hours < 0) return null;
  return Duration(minutes: (hours * 60).round());
}

/// [d] in hours the way a user would type them, with a decimal comma and no
/// needless zeros: '10', '12,5', '12,33'. [parseHours] reads it back.
String formatHoursInput(Duration d) => (d.inMinutes / 60)
    .toStringAsFixed(2)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceAll('.', ',');

/// A day the Croatian way, without the year: '27. 11.'. The space doesn't
/// break, so the date stays on one line.
String formatDayMonth(DateTime day) => '${day.day}.\u00A0${day.month}.';

/// [t]'s time of day the way the app's language writes it, like '16:30'.
String formatClock(BuildContext context, DateTime t) =>
    TimeOfDay.fromDateTime(t).format(context);

/// When a session ran, like '08:00 – 16:30', or '22:00 – 02:00 (+1)' when it
/// ended on a later day, or '08:00 – sada' while it is still running.
String formatSpan(BuildContext context, DateTime start, DateTime? end) {
  final from = formatClock(context, start);
  if (end == null) return '$from – sada';
  final days = calendarDaysBetween(start, end);
  return '$from – ${formatClock(context, end)}${days > 0 ? ' (+$days)' : ''}';
}
