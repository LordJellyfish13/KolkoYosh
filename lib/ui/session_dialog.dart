import 'package:material_ui/material_ui.dart';

import '../data/work_repository.dart';
import '../domain/dates.dart';
import '../domain/work_rules.dart';
import '../domain/work_session.dart';
import 'format.dart';

/// Opens a dialog for fixing when [session] started and ended, or deleting
/// it. Saving writes straight to [repository].
Future<void> showEditSessionDialog(
  BuildContext context,
  WorkRepository repository,
  WorkSession session, {
  DateTime Function() clock = DateTime.now,
}) => showDialog<void>(
  context: context,
  builder: (_) => SessionDialog.edit(
    repository: repository,
    session: session,
    clock: clock,
  ),
);

/// Opens a dialog for adding a session on [day]: time worked without
/// clocking in. It starts at 08:00, or at [after] (where the day's last
/// session ended) for work added on top. Saving writes straight to
/// [repository].
Future<void> showAddSessionDialog(
  BuildContext context,
  WorkRepository repository,
  DateTime day, {
  DateTime? after,
  DateTime Function() clock = DateTime.now,
}) => showDialog<void>(
  context: context,
  builder: (_) => SessionDialog.add(
    repository: repository,
    day: day,
    after: after,
    clock: clock,
  ),
);

/// Edits or adds one work session: its start and end time, picked on a
/// clock.
class SessionDialog extends StatefulWidget {
  /// Fixes when [session] started and ended, or deletes it.
  SessionDialog.edit({
    super.key,
    required this.repository,
    required WorkSession this.session,
    this.clock = DateTime.now,
  }) : day = session.day,
       after = null;

  /// Adds a session on [day], starting at 08:00 or at [after].
  SessionDialog.add({
    super.key,
    required this.repository,
    required DateTime day,
    this.after,
    this.clock = DateTime.now,
  }) : session = null,
       day = dateOnly(day);

  final WorkRepository repository;

  /// The session being fixed; null when adding one.
  final WorkSession? session;

  /// The day the session counts toward: the day it starts.
  final DateTime day;

  /// When adding: where the day's last session ended, so the new one can
  /// start there instead of overlapping it.
  final DateTime? after;

  /// Tells the current time. Tests pass a fixed one.
  final DateTime Function() clock;

  bool get isAdding => session == null;

  @override
  State<SessionDialog> createState() => _SessionDialogState();
}

class _SessionDialogState extends State<SessionDialog> {
  // The times being chosen. A null [_end] means still running, which only a
  // session being fixed can be.
  late DateTime _start = switch ((widget.session, widget.after)) {
    (final session?, _) => session.start,
    (null, final after?) => after,
    (null, null) => atTime(widget.day, 8, 0),
  };
  late DateTime? _end = switch ((widget.session, widget.after)) {
    (final session?, _) => session.end,
    (null, final after?) => _upToNow(after.add(const Duration(hours: 1))),
    (null, null) => _upToNow(atTime(widget.day, 16, 0)),
  };

  /// A suggested [end], or now if that comes first: hours being added have
  /// already happened, so the suggestion shouldn't run into the future. Now
  /// is cut to the minute, like a time from the picker.
  DateTime _upToNow(DateTime end) {
    final now = widget.clock();
    final thisMinute = atTime(dateOnly(now), now.hour, now.minute);
    return end.isAfter(thisMinute) && thisMinute.isAfter(_start)
        ? thisMinute
        : end;
  }

  String? _error;

  /// The note being written: the session's own when fixing one. The State
  /// made it, so the State disposes of it.
  late final _note = TextEditingController(text: widget.session?.note);

  /// The notes used before, to pick with one tap. Asked for once, when the
  /// dialog opens: a FutureBuilder handed a new future on every build would
  /// ask the database again each time and flicker.
  late final _recentNotes = widget.repository.recentNotes();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start),
    );
    if (time == null) return; // Cancelled.
    setState(() {
      _start = atTime(widget.day, time.hour, time.minute);
      // Keep the end's clock time, but make sure it still comes after the start.
      if (_end case final end?) _end = nextAtTime(_start, end.hour, end.minute);
      _error = null;
    });
  }

  Future<void> _pickEnd() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_end ?? widget.clock()),
    );
    if (time == null) return;
    setState(() {
      _end = nextAtTime(_start, time.hour, time.minute);
      _error = null;
    });
  }

  Future<void> _save() async {
    // Time that hasn't happened yet can't have been worked.
    if ((_end ?? _start).isAfter(widget.clock())) {
      setState(
        () => _error = _end == null
            ? 'Početak ne može biti u budućnosti.'
            : 'Kraj ne može biti u budućnosti.',
      );
      return;
    }
    try {
      if (widget.session case final session?) {
        await widget.repository.updateSession(
          session.id!,
          start: _start,
          end: _end,
          note: _note.text,
        );
      } else {
        final regular = await _askIfRegular();
        if (regular == null) return; // Backed out: keep choosing the times.
        await widget.repository.addSession(
          start: _start,
          end: _end!,
          note: _note.text,
          startTracking: regular,
        );
      }
    } on OverlapException catch (e) {
      if (!mounted) return;
      final message = overlapMessage(context, e.other, day: widget.day);
      setState(() => _error = message);
      return;
    }
    // The dialog may have been closed while saving.
    if (mounted) Navigator.pop(context);
  }

  /// For a session added before the day tracking started: asks whether the
  /// user has worked regularly since then (true) or only that once (false),
  /// or null if they backed out. A day already tracked needs no answer.
  Future<bool?> _askIfRegular() async {
    final trackingStart = await widget.repository.trackingStart();
    if (trackingStart == null || !widget.day.isBefore(trackingStart)) {
      return false;
    }
    if (!mounted) return null;
    return showDialog<bool>(
      context: context,
      builder: (_) =>
          RegularOrOneOffDialog(day: widget.day, trackingStart: trackingStart),
    );
  }

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Obrisati zapis?'),
        content: Text(
          [
            formatSpan(context, _start, _end),
            widget.session?.note,
          ].nonNulls.join('\n'),
        ),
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
    await widget.repository.deleteSession(widget.session!.id!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Bigger than a tile's default trailing text, so the times read as
    // something to tap.
    final timeStyle = Theme.of(context).textTheme.titleMedium;
    final date = MaterialLocalizations.of(context).formatMediumDate(widget.day);
    final end = _end;
    final days = end == null ? 0 : calendarDaysBetween(_start, end);

    return AlertDialog(
      scrollable: true,
      title: Text(widget.isAdding ? 'Novi zapis – $date' : date),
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
            'Ukupno: ${formatDuration((end ?? widget.clock()).difference(_start))}',
          ),
          TextField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Bilješka',
              hintText: 'npr. od kuće, dežurstvo',
            ),
            textCapitalization: .sentences,
          ),
          FutureBuilder(
            future: _recentNotes,
            builder: (context, snapshot) =>
                _NoteChips(notes: snapshot.data ?? const [], controller: _note),
          ),
          if (_error case final error?)
            Padding(
              padding: const .only(top: 8),
              child: Text(error, style: TextStyle(color: colors.error)),
            ),
        ],
      ),
      actions: [
        if (!widget.isAdding)
          TextButton(
            onPressed: _delete,
            style: TextButton.styleFrom(foregroundColor: colors.error),
            child: const Text('Obriši'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Odustani'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(widget.isAdding ? 'Dodaj' : 'Spremi'),
        ),
      ],
    );
  }
}

/// The notes used before, as chips under the note field: tapping one writes
/// it in, and tapping the chosen one again clears the note.
class _NoteChips extends StatelessWidget {
  const _NoteChips({required this.notes, required this.controller});

  final List<String> notes;
  final TextEditingController controller;

  /// Replaces the note with [text], with the cursor after it, so typing
  /// carries on from there.
  void _write(String text) => controller.value = TextEditingValue(
    text: text,
    selection: .collapsed(offset: text.length),
  );

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) return const SizedBox.shrink();
    // A TextEditingController tells its listeners when the text changes, so
    // this rebuilds the chips (and only them) as the user types: the chosen
    // chip always matches what's in the field.
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Align(
        alignment: .centerLeft,
        child: Padding(
          padding: const .only(top: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final note in notes)
                ChoiceChip(
                  label: Text(note, maxLines: 1, overflow: .ellipsis),
                  selected: controller.text.trim() == note,
                  onSelected: (selected) => _write(selected ? note : ''),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks about hours added on [day], before [trackingStart]: has the user
/// worked regularly since, or was it a one-off? Pops true for regularly and
/// false for a one-off.
///
/// The answer tells a missed day from one that was never meant to be worked:
/// a 9–5 worker filling in last week, or someone noting one Saturday job.
class RegularOrOneOffDialog extends StatelessWidget {
  const RegularOrOneOffDialog({
    super.key,
    required this.day,
    required this.trackingStart,
  });

  final DateTime day;
  final DateTime trackingStart;

  @override
  Widget build(BuildContext context) {
    final from = formatDayMonth(day);
    final missed = formatHoursShort(const WorkRules().dailyTarget);
    const bold = TextStyle(fontWeight: .bold);
    return AlertDialog(
      title: Text('Radiš li redovno od $from?'),
      content: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text:
                  'Praćenje zasad počinje ${formatDayMonth(trackingStart)}\n\n',
            ),
            const TextSpan(text: 'Redovno: ', style: bold),
            TextSpan(
              text:
                  'brojanje kreće od $from, a radni dani bez upisanih sati '
                  'računaju se kao propušteni (-$missed).\n\n',
            ),
            const TextSpan(text: 'Jednokratno: ', style: bold),
            const TextSpan(text: 'sati se samo dodaju kao prekovremeni.'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Jednokratno'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Redovno'),
        ),
      ],
    );
  }
}

/// Says which session [other] a new or changed one on [day] would overlap,
/// with its date when that's another day: 'Preklapa se sa zapisom 08:00 –
/// 12:00.'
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
