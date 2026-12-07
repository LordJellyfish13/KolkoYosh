import 'package:material_ui/material_ui.dart';

import '../data/work_repository.dart';
import '../domain/dates.dart';
import '../domain/work_session.dart';
import 'edit_session_dialog.dart';
import 'format.dart';

/// This month's work sessions, newest day first. Tapping one opens it for
/// fixing.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.repository});

  final WorkRepository repository;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  // Made once, not in build(): a new stream on every rebuild would restart
  // the query each time.
  late final Stream<List<WorkSession>> _sessions = widget.repository
      .watchSessionsSince(YearMonth.of(DateTime.now()).firstDay);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Evidencija')),
      body: StreamBuilder(
        stream: _sessions,
        builder: (context, snapshot) {
          final sessions = snapshot.data;
          if (sessions == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (sessions.isEmpty) {
            return const Center(child: Text('Ovaj mjesec još nema zapisa.'));
          }
          final now = DateTime.now();
          return ListView(
            children: [
              for (final (:day, sessions: daySessions) in _byDayNewestFirst(
                sessions,
              )) ...[
                _DayHeader(
                  day: day,
                  worked: daySessions.fold(
                    Duration.zero,
                    (sum, s) => sum + s.durationAt(now),
                  ),
                ),
                for (final session in daySessions)
                  ListTile(
                    leading: Icon(
                      session.isRunning ? Icons.timelapse : Icons.schedule,
                    ),
                    title: Text(
                      formatSpan(context, session.start, session.end),
                    ),
                    trailing: Text(formatDuration(session.durationAt(now))),
                    onTap: () => showEditSessionDialog(
                      context,
                      widget.repository,
                      session,
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Groups [sessions] (oldest first) by day: newest day first, and each day's
/// sessions in the order they happened.
List<({DateTime day, List<WorkSession> sessions})> _byDayNewestFirst(
  List<WorkSession> sessions,
) {
  final byDay = <DateTime, List<WorkSession>>{};
  for (final session in sessions) {
    byDay.putIfAbsent(session.day, () => []).add(session);
  }
  return [
    for (final MapEntry(key: day, value: sessions) in byDay.entries)
      (day: day, sessions: sessions),
  ].reversed.toList();
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.worked});

  final DateTime day;
  final Duration worked;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall
        ?.copyWith(color: Theme.of(context).colorScheme.primary);
    return Padding(
      padding: const .fromLTRB(16, 20, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              MaterialLocalizations.of(context).formatMediumDate(day),
              style: style,
            ),
          ),
          Text(formatDuration(worked), style: style),
        ],
      ),
    );
  }
}
