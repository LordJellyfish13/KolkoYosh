import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/work_repository.dart';
import '../domain/balance.dart';
import '../domain/dates.dart';
import '../domain/work_rules.dart';
import '../domain/work_session.dart';
import 'day_text.dart';
import 'edit_session_dialog.dart';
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
  late DateTime _selected;

  /// The shown month's sessions; null until they load.
  List<WorkSession>? _sessions;
  Map<DateTime, DayKind> _dayKinds = const {};
  DateTime? _firstClockIn;

  late final StreamSubscription<DateTime?> _firstClockInSubscription;
  List<StreamSubscription<Object?>> _monthSubscriptions = const [];

  @override
  void initState() {
    super.initState();
    _firstClockInSubscription = widget.repository.watchFirstClockIn().listen(
      (v) => setState(() => _firstClockIn = v),
    );
    _showMonth(YearMonth.of(widget.clock()));
  }

  @override
  void dispose() {
    _firstClockInSubscription.cancel();
    for (final s in _monthSubscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  /// Switches to [month], selecting today if it's in that month and the 1st
  /// otherwise, and starts loading the month's sessions and day kinds.
  ///
  /// Only sets fields, so callers wrap it in setState (except initState,
  /// which runs before the first build anyway).
  void _showMonth(YearMonth month) {
    for (final s in _monthSubscriptions) {
      s.cancel();
    }
    final today = dateOnly(widget.clock());
    _month = month;
    _selected = YearMonth.of(today) == month ? today : month.firstDay;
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

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final thisMonth = YearMonth.of(now);
    final sessions = _sessions;
    final rules = _calculator.rules;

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
                        firstClockIn: _firstClockIn,
                        sessions: sessions,
                        overrides: _dayKinds,
                      ),
                onPrevious: () => setState(() => _showMonth(_month.previous)),
                onNext: () => setState(() => _showMonth(_month.next)),
              ),
              const _WeekdayRow(),
              _MonthGrid(
                month: _month,
                today: dateOnly(now),
                selected: _selected,
                worked: _calculator.workedPerDay(sessions ?? const [], now),
                kindOf: (day) => rules.kindOf(day, _dayKinds),
                onSelect: (day) => setState(() => _selected = day),
              ),
              const _Legend(),
              const Divider(height: 32),
              _DayPanel(
                day: _selected,
                label: dayLabel(_selected, _dayKinds, rules: rules),
                sessions: sessions?.where((s) => s.day == _selected).toList(),
                now: now,
                onTap: (session) =>
                    showEditSessionDialog(context, widget.repository, session),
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

/// The days of [month] in rows of seven, each under its weekday.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.today,
    required this.selected,
    required this.worked,
    required this.kindOf,
    required this.onSelect,
  });

  final YearMonth month;
  final DateTime today;
  final DateTime selected;
  final Map<DateTime, Duration> worked;
  final DayKind Function(DateTime day) kindOf;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final firstDayOfWeek = MaterialLocalizations.of(context)
        .firstDayOfWeekIndex;
    // Empty cells before the 1st, so it lands under its weekday. DateTime
    // counts Monday as 1 and Sunday as 7, so `% 7` turns Sunday into 0 to
    // match firstDayOfWeekIndex. In Dart, % never gives a negative number:
    // -1 % 7 is 6.
    final blanks = (month.firstDay.weekday % 7 - firstDayOfWeek) % 7;

    return GridView.count(
      crossAxisCount: 7,
      // The grid sits inside the screen's scrolling list: it takes only the
      // height its rows need, and leaves scrolling to the list.
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // Without this, the grid would add the phone's safe-area padding (room
      // for the home bar) below its last row; the screen handles that itself.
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
            isSelected: day == selected,
            onTap: () => onSelect(day),
          ),
      ],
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
    required this.isSelected,
    required this.onTap,
  });

  final DateTime day;
  final DayKind kind;
  final Duration? worked;
  final bool isToday;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final foreground = isSelected ? scheme.onPrimary : scheme.onSurface;
    final worked = this.worked;

    return Padding(
      padding: const .all(2),
      // Material gives the cell its colour and rounded shape; InkWell adds
      // the ripple when it's tapped, clipped to that shape.
      child: Material(
        color: isSelected
            ? scheme.primary
            : _kindColor(kind) ?? Colors.transparent,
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
                      color: foreground,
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

/// What the day colours mean.
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall;
    return Padding(
      padding: const .only(top: 8),
      child: Wrap(
        alignment: .center,
        spacing: 12,
        runSpacing: 4,
        children: [
          for (final (kind, label) in const [
            (DayKind.dayOff, 'Slobodno'),
            (DayKind.holiday, 'Praznik'),
            (DayKind.vacation, 'Godišnji'),
            (DayKind.sickLeave, 'Bolovanje'),
          ])
            Row(
              mainAxisSize: .min,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: _kindColor(kind),
                    borderRadius: .circular(3),
                  ),
                ),
                const SizedBox(width: 4),
                Text(label, style: style),
              ],
            ),
        ],
      ),
    );
  }
}

/// The selected day: its date and kind, and its sessions to tap and fix.
class _DayPanel extends StatelessWidget {
  const _DayPanel({
    required this.day,
    required this.label,
    required this.sessions,
    required this.now,
    required this.onTap,
  });

  final DateTime day;

  /// What kind of day it is, like 'Božić' or 'Vikend'.
  final String label;

  /// The day's sessions, oldest first; null while loading.
  final List<WorkSession>? sessions;
  final DateTime now;
  final ValueChanged<WorkSession> onTap;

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
          child: Text(
            label,
            style: text.bodyMedium?.copyWith(color: scheme.primary),
          ),
        ),
        const SizedBox(height: 8),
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
              trailing: Text(formatDuration(session.durationAt(now))),
              onTap: () => onTap(session),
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

/// [s] with its first letter capitalized: the language writes month and day
/// names in lowercase ('prosinac 2026.'), but they start a heading here.
String _capitalized(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
