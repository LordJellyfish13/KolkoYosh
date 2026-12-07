import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/work_repository.dart';
import '../domain/balance.dart';
import '../domain/dates.dart';
import '../domain/work_rules.dart';
import '../domain/work_session.dart';
import 'day_text.dart';
import 'session_dialog.dart';
import 'format.dart';

/// A month at a glance: each day coloured by its kind, with the hours worked.
/// Below it, the selected day's sessions, which open for fixing when tapped.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    required this.repository,
    this.clock = DateTime.now,
  });

  final WorkRepository repository;

  /// Tells the current time. Tests pass a fixed one, so they don't depend on
  /// the day they run.
  final DateTime Function() clock;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static const _calculator = BalanceCalculator();

  late YearMonth _month;

  /// The selected day; while choosing several days, where the period starts.
  late DateTime _selected;

  /// While choosing several days: where the period ends, before or after
  /// [_selected] and maybe in another month. Null when one day is selected.
  DateTime? _periodEnd;

  /// Whether a finger is holding a day right now.
  bool _holding = false;

  /// The period's first and last day, in order, whichever way it was chosen.
  (DateTime, DateTime) get _period {
    final end = _periodEnd ?? _selected;
    return end.isBefore(_selected) ? (end, _selected) : (_selected, end);
  }

  /// The shown month's sessions; null until they load.
  List<WorkSession>? _sessions;
  Map<DateTime, DayKind> _dayKinds = const {};
  DateTime? _trackingStart;

  late final StreamSubscription<DateTime?> _trackingStartSubscription;
  List<StreamSubscription<Object?>> _monthSubscriptions = const [];

  @override
  void initState() {
    super.initState();
    _trackingStartSubscription = widget.repository.watchTrackingStart().listen(
      (v) => setState(() => _trackingStart = v),
    );
    _showMonth(YearMonth.of(widget.clock()));
  }

  @override
  void dispose() {
    _trackingStartSubscription.cancel();
    for (final s in _monthSubscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  /// Switches to [month] and starts loading its sessions and day kinds. It
  /// selects today if it's in that month and the 1st otherwise, unless
  /// several days are being chosen: a vacation can run into the next month.
  ///
  /// Only sets fields, so callers wrap it in setState (except initState,
  /// which runs before the first build anyway).
  void _showMonth(YearMonth month) {
    for (final s in _monthSubscriptions) {
      s.cancel();
    }
    final today = dateOnly(widget.clock());
    _month = month;
    if (_periodEnd == null) {
      _selected = YearMonth.of(today) == month ? today : month.firstDay;
    }
    _sessions = null;
    _dayKinds = const {};

    final from = month.firstDay;
    final until = month.next.firstDay;
    _monthSubscriptions = [
      widget.repository
          .watchSessionsBetween(from, until)
          .listen((v) => setState(() => _sessions = v)),
      widget.repository
          .watchDayKindsBetween(from, until)
          .listen((v) => setState(() => _dayKinds = v)),
    ];
  }

  /// Marks the selected day as [kind]. Choosing the kind the day has anyway
  /// (a weekday as a workday, Christmas as a holiday) removes the mark
  /// instead of storing one that changes nothing.
  ///
  /// No setState: the day kinds stream sees the change and updates the
  /// screen.
  Future<void> _mark(DayKind kind) {
    final isDefault = kind == _calculator.rules.defaultKindOf(_selected);
    return widget.repository.setDayKind(_selected, isDefault ? null : kind);
  }

  /// Takes the selected day back to its default kind.
  Future<void> _unmark() => widget.repository.setDayKind(_selected, null);

  /// A tap on a day: selects it, or while choosing several days, makes it
  /// the period's other end.
  void _tapDay(DateTime day) => setState(() {
    if (_periodEnd == null) {
      _selected = day;
    } else {
      _periodEnd = day;
    }
  });

  /// Starts choosing several days from the selected one.
  void _startPeriod() => setState(() => _periodEnd = _selected);

  /// Holding a day starts a period there; dragging moves its end. Letting go
  /// without leaving the day opens its hours instead (see [_releaseHold]).
  void _holdDay(DateTime day) => setState(() {
    _holding = true;
    _selected = day;
    _periodEnd = day;
  });

  void _dragPeriodTo(DateTime day) {
    if (day != _periodEnd) setState(() => _periodEnd = day);
  }

  /// The finger lifted after holding. If it never moved on to another day,
  /// the user wanted that day's hours rather than several days.
  void _releaseHold() {
    if (!_holding) return; // The hold started over an empty cell.
    _holding = false;
    if (_periodEnd != _selected) return; // Dragged: keep the period.
    setState(() => _periodEnd = null);
    _openHours(_selected);
  }

  /// Opens [day]'s hours: its session to fix if it has exactly one, and
  /// otherwise a new one to add. Days still to come have no hours yet.
  void _openHours(DateTime day) {
    if (day.isAfter(widget.clock())) return;
    final daySessions = _sessionsOn(day);
    if (daySessions.length == 1) {
      showEditSessionDialog(
        context,
        widget.repository,
        daySessions.single,
        clock: widget.clock,
      );
    } else {
      _addSession(day);
    }
  }

  /// Opens a new session on [day], starting where the day's last session
  /// ended (if it has ended), so work added on top doesn't overlap it.
  void _addSession(DateTime day) => showAddSessionDialog(
    context,
    widget.repository,
    day,
    after: _sessionsOn(day).lastOrNull?.end,
    clock: widget.clock,
  );

  /// The shown month's sessions that count toward [day], oldest first.
  List<WorkSession> _sessionsOn(DateTime day) => [
    for (final session in _sessions ?? const <WorkSession>[])
      if (session.day == day) session,
  ];

  /// Starts tracking on [day], with "Poništi" to put the start back where it
  /// was.
  Future<void> _trackFrom(DateTime day) async {
    final before = _trackingStart;
    // Taken before the await: the screen may be gone after it.
    final messenger = ScaffoldMessenger.of(context);
    await widget.repository.setTrackingStart(day);
    messenger
      // A second tap shouldn't wait behind the first one's message.
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Praćenje od ${formatDayMonth(day)}'),
          action: SnackBarAction(
            label: 'Poništi',
            onPressed: () => widget.repository.setTrackingStart(before),
          ),
          // With an action, a snack bar stays until tapped unless told not
          // to; an undo nobody needs shouldn't sit there.
          persist: false,
          duration: const Duration(seconds: 6),
        ),
      );
  }

  /// Leaves the period, back to one selected day: the one tapped last, which
  /// is always in the shown month.
  void _endPeriod() => setState(() {
    _selected = _periodEnd ?? _selected;
    _periodEnd = null;
  });

  /// Marks the period's workdays as [kind]; weekends and public holidays need
  /// no vacation day. A null [kind] takes every day of the period back to
  /// its default instead, weekends included.
  Future<void> _markPeriod(DayKind? kind) async {
    final (first, last) = _period;
    final workdays = _calculator.rules.workdaysIn(first: first, last: last);
    // Taken before the await: the screen may be gone after it.
    final messenger = ScaffoldMessenger.of(context);
    if (kind == null) {
      await widget.repository.setDayKinds(daysFromTo(first, last), null);
    } else {
      await widget.repository.setDayKinds(workdays, kind);
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (kind) {
          null => 'Razdoblje je vraćeno na zadano.',
          _ when workdays.isEmpty => 'U tom razdoblju nema radnih dana.',
          _ => '${_kindName(kind)}: ${workdaysText(workdays.length)}',
        }),
      ),
    );
    if (mounted) _endPeriod();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final thisMonth = YearMonth.of(now);
    final sessions = _sessions;
    final rules = _calculator.rules;
    final today = dateOnly(now);
    // Before the first session, only today counts, as on the home screen.
    final countsFrom = _trackingStart ?? today;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kalendar'),
        actions: [
          if (_month != thisMonth)
            IconButton(
              icon: const Icon(Icons.today),
              tooltip: 'Danas',
              onPressed: () => setState(() => _showMonth(thisMonth)),
            ),
        ],
      ),
      // On a wide screen (a tablet, a phone on its side) the month stays
      // phone-sized instead of stretching every day into a huge square.
      body: Align(
        alignment: .topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const .fromLTRB(8, 0, 8, 24),
            children: [
              _MonthHeader(
                month: _month,
                balance: sessions == null
                    ? null
                    : _calculator.monthBalance(
                        month: _month,
                        now: now,
                        sessions: sessions,
                        overrides: _dayKinds,
                        expectedFrom: countsFrom,
                      ),
                onPrevious: () => setState(() => _showMonth(_month.previous)),
                onNext: () => setState(() => _showMonth(_month.next)),
              ),
              const _WeekdayRow(),
              _MonthGrid(
                month: _month,
                today: today,
                countsFrom: countsFrom,
                selected: _periodEnd == null ? (_selected, _selected) : _period,
                worked: _calculator.workedPerDay(sessions ?? const [], now),
                kindOf: (day) => rules.kindOf(day, _dayKinds),
                onTap: _tapDay,
                onLongPress: _holdDay,
                onDrag: _dragPeriodTo,
                onRelease: _releaseHold,
              ),
              const Divider(height: 32),
              if (_periodEnd == null)
                _DayPanel(
                  day: _selected,
                  label: dayLabel(_selected, _dayKinds, rules: rules),
                  kind: rules.kindOf(_selected, _dayKinds),
                  isMarked: _dayKinds.containsKey(_selected),
                  onMark: _mark,
                  onUnmark: _unmark,
                  onMarkSeveral: _startPeriod,
                  tracking: switch (_selected) {
                    final day when day.isBefore(countsFrom) =>
                      'Prije praćenja: sati su prekovremeni.',
                    final day when day == _trackingStart =>
                      'Ovdje počinje praćenje.',
                    _ => null,
                  },
                  // Not on the start itself, nor on a day still to come.
                  onTrackFrom:
                      _selected == _trackingStart || _selected.isAfter(today)
                      ? null
                      : () => _trackFrom(_selected),
                  sessions: sessions == null ? null : _sessionsOn(_selected),
                  now: now,
                  onTap: (session) => showEditSessionDialog(
                    context,
                    widget.repository,
                    session,
                    clock: widget.clock,
                  ),
                  // Days still to come have no hours yet.
                  onAdd: _selected.isAfter(now)
                      ? null
                      : () => _addSession(_selected),
                )
              else
                _PeriodPanel(
                  period: _period,
                  workdays: rules
                      .workdaysIn(first: _period.$1, last: _period.$2)
                      .length,
                  onMark: _markPeriod,
                  onCancel: _endPeriod,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ‹ Prosinac 2026. › with the month's balance below the name.
class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.month,
    required this.balance,
    required this.onPrevious,
    required this.onNext,
  });

  final YearMonth month;

  /// Null for a month that hasn't started yet, or while loading.
  final Duration? balance;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final localizations = MaterialLocalizations.of(context);
    final balance = this.balance;
    return Padding(
      padding: const .symmetric(vertical: 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: localizations.previousMonthTooltip,
            onPressed: onPrevious,
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  _capitalized(localizations.formatMonthYear(month.firstDay)),
                  style: text.titleLarge,
                ),
                // An empty line without a balance, so the grid doesn't jump.
                Text(
                  balance == null
                      ? ''
                      : 'Stanje: ${formatDuration(balance, signed: true)}',
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: localizations.nextMonthTooltip,
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

/// The weekday initials above the grid's columns.
class _WeekdayRow extends StatelessWidget {
  const _WeekdayRow();

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    // narrowWeekdays starts on Sunday; the row starts on the language's first
    // day of the week instead (Monday in Croatian).
    final names = localizations.narrowWeekdays;
    final first = localizations.firstDayOfWeekIndex;
    final style = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const .only(bottom: 4),
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(
                names[(first + i) % 7],
                textAlign: .center,
                style: style,
              ),
            ),
        ],
      ),
    );
  }
}

/// The days of [month] in rows of seven, each under its weekday. Tapping a
/// day selects it; holding one and dragging selects several.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.today,
    required this.countsFrom,
    required this.selected,
    required this.worked,
    required this.kindOf,
    required this.onTap,
    required this.onLongPress,
    required this.onDrag,
    required this.onRelease,
  });

  final YearMonth month;
  final DateTime today;

  /// The first day that expects hours; the days before it are greyed out.
  final DateTime countsFrom;

  /// The first and last selected day: the same day when only one is.
  final (DateTime, DateTime) selected;
  final Map<DateTime, Duration> worked;
  final DayKind Function(DateTime day) kindOf;
  final ValueChanged<DateTime> onTap;
  final ValueChanged<DateTime> onLongPress;

  /// The finger moved onto another day while holding.
  final ValueChanged<DateTime> onDrag;

  /// The finger let go after holding.
  final VoidCallback onRelease;

  @override
  Widget build(BuildContext context) {
    final firstDayOfWeek = MaterialLocalizations.of(context)
        .firstDayOfWeekIndex;
    // Empty cells before the 1st, so it lands under its weekday. DateTime
    // counts Monday as 1 and Sunday as 7, so `% 7` turns Sunday into 0 to
    // match firstDayOfWeekIndex. In Dart, % never gives a negative number:
    // -1 % 7 is 6.
    final blanks = (month.firstDay.weekday % 7 - firstDayOfWeek) % 7;
    final (first, last) = selected;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Every cell is a square, a seventh of the grid's width.
        final width = constraints.maxWidth;
        final cell = width / 7;

        /// The day under [position] (measured from the grid's top left), or
        /// null over an empty cell.
        DateTime? dayAt(Offset position) {
          if (position.dx < 0 || position.dy < 0 || position.dx >= width) {
            return null;
          }
          final row = position.dy ~/ cell;
          final column = position.dx ~/ cell;
          final index = row * 7 + column - blanks;
          final day = DateTime(month.year, month.month, index + 1);
          return index >= 0 && YearMonth.of(day) == month ? day : null;
        }

        return GestureDetector(
          // A long press wins over the list's scrolling once the finger has
          // held still long enough; moving sooner scrolls as usual.
          onLongPressStart: (details) {
            final day = dayAt(details.localPosition);
            if (day == null) return;
            Feedback.forLongPress(context);
            onLongPress(day);
          },
          onLongPressMoveUpdate: (details) {
            final day = dayAt(details.localPosition);
            if (day != null) onDrag(day);
          },
          onLongPressEnd: (_) => onRelease(),
          child: GridView.count(
            crossAxisCount: 7,
            // The grid sits inside the screen's scrolling list: it takes only
            // the height its rows need, and leaves scrolling to the list.
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            // Without this, the grid would add the phone's safe-area padding
            // (room for the home bar) below its last row; the screen handles
            // that itself.
            padding: .zero,
            children: [
              for (var i = 0; i < blanks; i++) const SizedBox.shrink(),
              for (
                var day = month.firstDay;
                YearMonth.of(day) == month;
                day = nextDay(day)
              )
                _DayCell(
                  day: day,
                  kind: kindOf(day),
                  worked: worked[day],
                  isToday: day == today,
                  isBeforeTracking: day.isBefore(countsFrom),
                  isSelected: day == first || day == last,
                  isInPeriod: day.isAfter(first) && day.isBefore(last),
                  onTap: () => onTap(day),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One day in the grid: its number, the hours worked, coloured by its kind.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.kind,
    required this.worked,
    required this.isToday,
    required this.isBeforeTracking,
    required this.isSelected,
    required this.isInPeriod,
    required this.onTap,
  });

  final DateTime day;
  final DayKind kind;
  final Duration? worked;
  final bool isToday;

  /// Before the tracking start: the day expects no hours, so its number is
  /// greyed out. Its hours still count, as overtime, so they aren't.
  final bool isBeforeTracking;

  /// The selected day, or the first or last day of a selected period.
  final bool isSelected;

  /// Between the first and last day of a selected period.
  final bool isInPeriod;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final (background, foreground) = isSelected
        ? (scheme.primary, scheme.onPrimary)
        : isInPeriod
        ? (scheme.primaryContainer, scheme.onPrimaryContainer)
        : (_kindColor(kind) ?? Colors.transparent, scheme.onSurface);
    final worked = this.worked;

    return Padding(
      padding: const .all(2),
      // Material gives the cell its colour and rounded shape; InkWell adds
      // the ripple when it's tapped, clipped to that shape.
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: .circular(8),
          side: isToday && !isSelected
              ? BorderSide(color: scheme.primary, width: 2)
              : BorderSide.none,
        ),
        clipBehavior: .antiAlias,
        child: InkWell(
          onTap: onTap,
          // Shrinks the text rather than overflowing when the phone's font
          // size is set large.
          child: Center(
            child: FittedBox(
              fit: .scaleDown,
              child: Column(
                mainAxisSize: .min,
                children: [
                  Text(
                    '${day.day}',
                    style: text.bodyLarge?.copyWith(
                      // 38% is Material's opacity for something that's
                      // there but doesn't apply. A selected day keeps its
                      // full colour, to stand out on its background.
                      color: isBeforeTracking && !isSelected && !isInPeriod
                          ? foreground.withValues(alpha: 0.38)
                          : foreground,
                      fontWeight: isToday ? FontWeight.bold : null,
                    ),
                  ),
                  if (worked != null && worked.inMinutes > 0)
                    Text(
                      formatHoursShort(worked),
                      style: text.labelSmall?.copyWith(color: foreground),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Chips for choosing what kind of day the selected day is. Each has the
/// day's colour, so together they also explain the calendar's colours.
class _DayKindPicker extends StatelessWidget {
  const _DayKindPicker({required this.selected, required this.onSelected});

  final DayKind selected;
  final ValueChanged<DayKind> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final kind in DayKind.values)
          ChoiceChip(
            avatar: _KindDot(kind),
            label: Text(_kindName(kind)),
            selected: kind == selected,
            selectedColor: _kindColor(kind),
            // Tapping the chip that is already selected changes nothing.
            onSelected: (_) {
              if (kind != selected) onSelected(kind);
            },
          ),
      ],
    );
  }
}

/// A small circle in the colour of [kind], outlined so a light colour still
/// shows.
class _KindDot extends StatelessWidget {
  const _KindDot(this.kind);

  final DayKind kind;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SizedBox.square(
        dimension: 14,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _kindColor(kind) ?? scheme.surface,
            shape: BoxShape.circle,
            border: Border.all(color: scheme.outline),
          ),
        ),
      ),
    );
  }
}

/// The selected day: its date and kind, and its sessions to tap and fix.
class _DayPanel extends StatelessWidget {
  const _DayPanel({
    required this.day,
    required this.label,
    required this.kind,
    required this.isMarked,
    required this.onMark,
    required this.onUnmark,
    required this.onMarkSeveral,
    required this.tracking,
    required this.onTrackFrom,
    required this.sessions,
    required this.now,
    required this.onTap,
    required this.onAdd,
  });

  final DateTime day;

  /// What kind of day it is, like 'Božić' or 'Vikend'.
  final String label;
  final DayKind kind;

  /// Whether the user marked the day, rather than it having its default kind.
  final bool isMarked;
  final ValueChanged<DayKind> onMark;
  final VoidCallback onUnmark;

  /// Starts choosing several days, beginning with this one.
  final VoidCallback onMarkSeveral;

  /// How the day stands with the tracking start: before it, or on it; null
  /// for the days after it.
  final String? tracking;

  /// Starts tracking on this day; null hides the button.
  final VoidCallback? onTrackFrom;

  /// The day's sessions, oldest first; null while loading.
  final List<WorkSession>? sessions;
  final DateTime now;
  final ValueChanged<WorkSession> onTap;

  /// Adds a session to the day; null for a day still to come.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final sessions = this.sessions;
    final total = sessions?.fold(
      Duration.zero,
      (sum, s) => sum + s.durationAt(now),
    );

    return Column(
      crossAxisAlignment: .stretch,
      children: [
        Padding(
          padding: const .symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _capitalized(
                    MaterialLocalizations.of(context).formatFullDate(day),
                  ),
                  style: text.titleMedium,
                ),
              ),
              if (total != null && total > Duration.zero)
                Text(formatDuration(total), style: text.titleMedium),
            ],
          ),
        ),
        Padding(
          padding: const .symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: text.bodyMedium?.copyWith(color: scheme.primary),
                ),
              ),
              if (isMarked)
                TextButton(
                  onPressed: onUnmark,
                  style: TextButton.styleFrom(visualDensity: .compact),
                  child: const Text('Vrati na zadano'),
                ),
            ],
          ),
        ),
        if (tracking case final tracking?)
          Padding(
            padding: const .symmetric(horizontal: 16),
            child: Text(
              tracking,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        Padding(
          padding: const .fromLTRB(16, 8, 16, 0),
          child: _DayKindPicker(selected: kind, onSelected: onMark),
        ),
        Padding(
          padding: const .symmetric(horizontal: 8),
          // A Wrap puts the second button under the first when they don't
          // fit side by side.
          child: Wrap(
            children: [
              TextButton.icon(
                onPressed: onMarkSeveral,
                icon: const Icon(Icons.date_range),
                label: const Text('Označi više dana'),
              ),
              if (onTrackFrom != null)
                TextButton.icon(
                  onPressed: onTrackFrom,
                  icon: const Icon(Icons.start),
                  label: const Text('Prati od ovog dana'),
                ),
            ],
          ),
        ),
        Padding(
          padding: const .fromLTRB(16, 0, 16, 8),
          child: Text(
            'Savjet: drži dan za upis sati, ili drži i povuci za više dana.',
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        if (sessions == null)
          const SizedBox.shrink()
        else if (sessions.isEmpty)
          Padding(
            padding: const .all(16),
            child: Text(
              'Nema zapisa.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          )
        else
          for (final session in sessions)
            ListTile(
              leading: Icon(
                session.isRunning ? Icons.timelapse : Icons.schedule,
              ),
              title: Text(formatSpan(context, session.start, session.end)),
              subtitle: switch (session.note) {
                final note? => Text(note, maxLines: 2, overflow: .ellipsis),
                null => null,
              },
              trailing: Text(formatDuration(session.durationAt(now))),
              onTap: () => onTap(session),
            ),
        if (onAdd != null)
          Padding(
            padding: const .symmetric(horizontal: 8),
            child: Align(
              alignment: .centerLeft,
              child: TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: const Text('Dodaj zapis'),
              ),
            ),
          ),
      ],
    );
  }
}

/// Shown instead of the day panel while several days are selected: the
/// period, how many workdays it has, and what to mark them as.
class _PeriodPanel extends StatelessWidget {
  const _PeriodPanel({
    required this.period,
    required this.workdays,
    required this.onMark,
    required this.onCancel,
  });

  /// The first and last day.
  final (DateTime, DateTime) period;

  /// How many of the period's days are workdays, the ones that get marked.
  final int workdays;

  /// Marks the workdays as the given kind, or with null, takes every day
  /// back to its default.
  final ValueChanged<DayKind?> onMark;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final (first, last) = period;
    final from = localizations.formatMediumDate(first);
    final to = localizations.formatMediumDate(last);

    return Column(
      crossAxisAlignment: .stretch,
      children: [
        Padding(
          padding: const .symmetric(horizontal: 16),
          child: Text(
            first == last ? from : '$from – $to',
            style: text.titleMedium,
          ),
        ),
        Padding(
          padding: const .symmetric(horizontal: 16),
          child: Text(
            first == last
                ? 'Dodirni zadnji dan (može i u drugom mjesecu).'
                : workdays == 0
                ? 'Nema radnih dana: vikendi i praznici se preskaču.'
                : '${workdaysText(workdays)}; vikendi i praznici se '
                      'preskaču.',
            style: text.bodyMedium?.copyWith(color: scheme.primary),
          ),
        ),
        Padding(
          padding: const .fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final kind in const [
                DayKind.vacation,
                DayKind.sickLeave,
                DayKind.dayOff,
                DayKind.holiday,
              ])
                ActionChip(
                  avatar: _KindDot(kind),
                  label: Text(_kindName(kind)),
                  onPressed: workdays == 0 ? null : () => onMark(kind),
                ),
            ],
          ),
        ),
        // Side by side when they fit, one under the other when they don't.
        OverflowBar(
          alignment: .spaceBetween,
          children: [
            TextButton.icon(
              onPressed: () => onMark(null),
              icon: const Icon(Icons.undo),
              label: const Text('Vrati na zadano'),
            ),
            TextButton(onPressed: onCancel, child: const Text('Odustani')),
          ],
        ),
      ],
    );
  }
}

/// The fill colour for each kind of day; workdays have none.
Color? _kindColor(DayKind kind) => switch (kind) {
  DayKind.workday => null,
  DayKind.dayOff => Colors.grey.shade200,
  DayKind.holiday => Colors.red.shade100,
  DayKind.vacation => Colors.green.shade100,
  DayKind.sickLeave => Colors.orange.shade100,
};

/// The name on each kind's chip.
String _kindName(DayKind kind) => switch (kind) {
  DayKind.workday => 'Radni dan',
  DayKind.dayOff => 'Slobodan dan',
  DayKind.holiday => 'Praznik',
  DayKind.vacation => 'Godišnji',
  DayKind.sickLeave => 'Bolovanje',
};

/// [s] with its first letter capitalized: the language writes month and day
/// names in lowercase ('prosinac 2026.'), but they start a heading here.
String _capitalized(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
