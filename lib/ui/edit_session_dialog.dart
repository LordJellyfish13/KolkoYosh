import 'package:material_ui/material_ui.dart';

import '../data/work_repository.dart';
import '../domain/dates.dart';
import '../domain/work_session.dart';
import 'format.dart';

/// Opens a dialog for fixing when [session] started and ended, or deleting
/// it. Saving writes straight to [repository].
Future<void> showEditSessionDialog(
  BuildContext context,
  WorkRepository repository,
  WorkSession session,
) => showDialog<void>(
  context: context,
  builder: (_) => EditSessionDialog(repository: repository, session: session),
);

class EditSessionDialog extends StatefulWidget {
  const EditSessionDialog({
    super.key,
    required this.repository,
    required this.session,
  });

  final WorkRepository repository;
  final WorkSession session;

  @override
  State<EditSessionDialog> createState() => _EditSessionDialogState();
}

class _EditSessionDialogState extends State<EditSessionDialog> {
  // The times being edited. Null [_end] means still running.
  late DateTime _start = widget.session.start;
  late DateTime? _end = widget.session.end;
  String? _error;

  Future<void> _pickStart() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start),
    );
    if (time == null) return; // Cancelled.
    setState(() {
      _start = atTime(widget.session.day, time.hour, time.minute);
      // Keep the end's clock time, but make sure it still comes after the start.
      if (_end case final end?) _end = nextAtTime(_start, end.hour, end.minute);
      _error = null;
    });
  }

  Future<void> _pickEnd() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_end ?? DateTime.now()),
    );
    if (time == null) return;
    setState(() {
      _end = nextAtTime(_start, time.hour, time.minute);
      _error = null;
    });
  }

  Future<void> _save() async {
    // Time that hasn't happened yet can't have been worked.
    if ((_end ?? _start).isAfter(DateTime.now())) {
      setState(
        () => _error = _end == null
            ? 'Početak ne može biti u budućnosti.'
            : 'Kraj ne može biti u budućnosti.',
      );
      return;
    }
    try {
      await widget.repository.updateSession(
        widget.session.id!,
        start: _start,
        end: _end,
      );
    } on OverlapException catch (e) {
      if (!mounted) return;
      final message = overlapMessage(context, e.other, day: widget.session.day);
      setState(() => _error = message);
      return;
    }
    // The dialog may have been closed while saving.
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Obrisati zapis?'),
        content: Text(formatSpan(context, _start, _end)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Odustani'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Obriši'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await widget.repository.deleteSession(widget.session.id!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Bigger than a tile's default trailing text, so the times read as
    // something to tap.
    final timeStyle = Theme.of(context).textTheme.titleMedium;
    final end = _end;
    final days = end == null ? 0 : calendarDaysBetween(_start, end);

    return AlertDialog(
      scrollable: true,
      title: Text(
        MaterialLocalizations.of(context).formatMediumDate(widget.session.day),
      ),
      content: Column(
        mainAxisSize: .min,
        children: [
          ListTile(
            contentPadding: .zero,
            title: const Text('Početak'),
            trailing: Text(formatClock(context, _start), style: timeStyle),
            onTap: _pickStart,
          ),
          ListTile(
            contentPadding: .zero,
            title: const Text('Kraj'),
            trailing: Text(
              end == null
                  ? 'u tijeku'
                  : '${formatClock(context, end)}${days > 0 ? ' (+$days)' : ''}',
              style: timeStyle,
            ),
            onTap: _pickEnd,
          ),
          Text(
            'Ukupno: ${formatDuration((end ?? DateTime.now()).difference(_start))}',
          ),
          if (_error case final error?)
            Padding(
              padding: const .only(top: 8),
              child: Text(error, style: TextStyle(color: colors.error)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _delete,
          style: TextButton.styleFrom(foregroundColor: colors.error),
          child: const Text('Obriši'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Odustani'),
        ),
        FilledButton(onPressed: _save, child: const Text('Spremi')),
      ],
    );
  }
}

/// Says which session [other] a new or changed one would overlap, with its
/// date too when it isn't on the same day as [day]: 'Preklapa se sa zapisom
/// 08:00 – 12:00.'
String overlapMessage(
  BuildContext context,
  WorkSession other, {
  required DateTime day,
}) {
  final span = formatSpan(context, other.start, other.end);
  final date = other.day == dateOnly(day)
      ? ''
      : '${MaterialLocalizations.of(context).formatMediumDate(other.day)}, ';
  return 'Preklapa se sa zapisom $date$span.';
}
