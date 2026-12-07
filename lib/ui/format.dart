/// Formats [d] as hours and minutes, like '7h 05m'. With [signed], adds '+'
/// or '-' to nonzero values, like '+4h 00m'. Seconds are dropped.
String formatDuration(Duration d, {bool signed = false}) {
  final totalMinutes = d.inMinutes;
  final abs = totalMinutes.abs();
  final text = '${abs ~/ 60}h ${(abs % 60).toString().padLeft(2, '0')}m';
  if (!signed || totalMinutes == 0) return text;
  return totalMinutes > 0 ? '+$text' : '-$text';
}

/// Parses hours typed by the user, accepting a decimal comma ('12,5') as well
/// as a point. Returns null if [input] isn't a number of zero or more.
Duration? parseHours(String input) {
  final hours = double.tryParse(input.trim().replaceAll(',', '.'));
  if (hours == null || !hours.isFinite || hours < 0) return null;
  return Duration(minutes: (hours * 60).round());
}
