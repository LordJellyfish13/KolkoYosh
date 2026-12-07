import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/work_repository.dart';
import '../domain/balance.dart';
import '../domain/dates.dart';
import '../domain/work_rules.dart';
import '../domain/work_session.dart';
import 'calendar_screen.dart';
import 'day_text.dart';
import 'session_dialog.dart';
import 'format.dart';
import 'quota_bar.dart';
import 'quota_dialog.dart';
import 'scene/office_scene.dart';
import 'scene/scene_script.dart';

/// The first screen: the office scene, where the month stands, and the
/// clock in/out button.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repository,
    this.clock = DateTime.now,
  });

  final WorkRepository repository;

  /// Tells the current time. Tests pass a fixed one, so they don't depend on
  /// the day they run.
  final DateTime Function() clock;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _calculator = BalanceCalculator();

  /// Clocked in for longer than this probably means a forgotten clock-out.
  static const _forgotAfter = Duration(hours: 12);

  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _ticker;

  late YearMonth _month;
  List<WorkSession> _sessions = const [];
  Map<DateTime, DayKind> _dayKinds = const {};
  WorkSession? _running;

  /// Whether [_running] has been read from the database yet. Until then the
  /// scene can't tell an empty desk from one it just hasn't loaded.
  bool _runningLoaded = false;
  DateTime? _trackingStart;
  Duration? _quota;

  @override
  void initState() {
    super.initState();
    _subscribe(YearMonth.of(widget.clock()));
    // Refreshes the running time; also moves to the new month at month end.
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      final month = YearMonth.of(widget.clock());
      if (month != _month) _subscribe(month);
      setState(() {});
    });
  }

  void _subscribe(YearMonth month) {
    for (final s in _subscriptions) {
      s.cancel();
    }
    _subscriptions.clear();
    _month = month;
    final repo = widget.repository;
    _subscriptions.addAll([
      repo
          .watchSessionsSince(month.firstDay)
          .listen((v) => setState(() => _sessions = v)),
      repo
          .watchDayKindsSince(month.firstDay)
          .listen((v) => setState(() => _dayKinds = v)),
      repo.watchRunningSession().listen(
        (v) => setState(() {
          _running = v;
          _runningLoaded = true;
        }),
      ),
      repo.watchTrackingStart().listen(
        (v) => setState(() => _trackingStart = v),
      ),
      repo.watchQuotaFor(month).listen((v) => setState(() => _quota = v)),
    ]);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _toggleClock() async {
    final now = widget.clock();
    if (_running == null) {
      await widget.repository.clockIn(now);
    } else {
      await widget.repository.clockOut(now);
    }
  }

  /// Adds hours worked today without clocking in, like an evening of work
  /// from home. It suggests the hour that just ended, or the time since the
  /// last clock-out if that was sooner, so it doesn't overlap it.
  void _addOvertime() {
    final now = widget.clock();
    final today = dateOnly(now);
    final hourAgo = atTime(
      today,
      now.hour,
      now.minute,
    ).subtract(const Duration(hours: 1));
    // `?` leaves the last end out of the list when there is none.
    final starts = [today, hourAgo, ?_sessions.lastOrNull?.end];
    showAddSessionDialog(
      context,
      widget.repository,
      today,
      after: starts.reduce((a, b) => a.isAfter(b) ? a : b),
      clock: widget.clock,
    );
  }

  Future<void> _editQuota() async {
    final quota = await showQuotaDialog(
      context,
      current: _quota,
      regular: _calculator.expectedBetween(
        from: _month.firstDay,
        until: _month.next.firstDay,
        overrides: _dayKinds,
      ),
    );
    if (quota != null) await widget.repository.setQuota(_month, quota);
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final snapshot = _calculator.snapshot(
      periodStart: _month.firstDay,
      now: now,
      sessions: _sessions,
      overrides: _dayKinds,
      // Before the first session, only today counts.
      expectedFrom: _trackingStart ?? now,
    );
    // What the quota counts: every hour this month, overtime or not.
    final worked = _calculator.workedBetween(
      from: _month.firstDay,
      until: _month.next.firstDay,
      sessions: _sessions,
      now: now,
    );
    final running = _running;

    return Scaffold(
      appBar: AppBar(
        title: const Text('KolkoYosh'),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month),
            tooltip: 'Kalendar',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => CalendarScreen(
                  repository: widget.repository,
                  clock: widget.clock,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Everything but the clock button scrolls, in case it doesn't
            // fit (a small phone, or the warning showing); the button stays
            // at the bottom, always within reach.
            Expanded(
              child: SingleChildScrollView(
                padding: const .fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: .stretch,
                  children: [
                    ClipRRect(
                      borderRadius: .circular(16),
                      // A new scene once the clock state loads, so an already
                      // running session starts at the desk instead of walking
                      // in.
                      child: OfficeScene(
                        key: ValueKey(_runningLoaded),
                        clockedIn: running != null,
                        mood: moodFor(
                          balance: snapshot.balance,
                          worked: worked,
                          quota: _quota,
                        ),
                      ),
                    ),
                    if (running != null &&
                        now.difference(running.start) > _forgotAfter)
                      Padding(
                        padding: const .only(top: 12),
                        child: _ForgotClockOutCard(
                          since: now.difference(running.start),
                          onFix: () => showEditSessionDialog(
                            context,
                            widget.repository,
                            running,
                            clock: widget.clock,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    _BalanceCard(
                      balance: snapshot.balance,
                      worked: worked,
                      quota: _quota,
                      onEditQuota: _editQuota,
                    ),
                    const SizedBox(height: 12),
                    _TodayCard(
                      worked: snapshot.workedToday,
                      headline: todayHeadline(
                        today: now,
                        overrides: _dayKinds,
                        remaining: snapshot.remainingToday,
                        rules: _calculator.rules,
                      ),
                      atWorkSince: running?.start,
                      // Only once the clock state has loaded, and only when
                      // clocked out: at work, the clock counts the hours.
                      onAddOvertime: _runningLoaded && running == null
                          ? _addOvertime
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const .fromLTRB(16, 0, 16, 16),
              child: _ClockButton(
                clockedIn: running != null,
                onPressed: _toggleClock,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where the month stands: the overtime balance, big, and below it the
/// hours worked, against the quota once there is one.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.worked,
    required this.quota,
    required this.onEditQuota,
  });

  /// Overtime: hours worked minus the hours the days so far expect.
  final Duration balance;

  /// All hours worked this month: what the quota counts.
  final Duration worked;
  final Duration? quota;
  final VoidCallback onEditQuota;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final quota = this.quota;

    return Card.filled(
      margin: .zero,
      child: Padding(
        padding: const .fromLTRB(20, 16, 12, 8),
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Text(
              'Stanje ovaj mjesec',
              style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
            ),
            Text(
              formatDuration(balance, signed: true),
              style: text.displayMedium?.copyWith(
                // Teal once there's overtime; plain while there's none yet,
                // as on a workday morning, which is no reason for alarm.
                color: balance > Duration.zero ? scheme.primary : null,
                fontWeight: .w500,
              ),
            ),
            if (quota == null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Odrađeno ${formatDuration(worked)}',
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onEditQuota,
                    icon: const Icon(Icons.flag_outlined),
                    label: const Text('Postavi kvotu'),
                  ),
                ],
              )
            else ...[
              Padding(
                padding: const .only(top: 4, right: 8),
                child: QuotaBar(worked: worked, quota: quota),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      // compareTo gives a negative number, zero or a
                      // positive one: under, exactly on, or over the quota.
                      switch (worked.compareTo(quota)) {
                        < 0 =>
                          'Odrađeno ${formatDuration(worked)} · '
                              'još ${formatDuration(quota - worked)}',
                        // The bar reaching the flag says it's the quota.
                        0 => 'Odrađeno ${formatDuration(worked)} ✓',
                        _ =>
                          'Odrađeno ${formatDuration(worked)} · '
                              '${formatDuration(worked - quota)} preko',
                      },
                      style: text.bodyMedium?.copyWith(
                        // Red past the quota, like the bar.
                        color: worked > quota
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: onEditQuota,
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Promijeni kvotu',
                    visualDensity: .compact,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Today: hours worked, what's left, and adding hours worked without
/// clocking in, or since when the user is at work.
class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.worked,
    required this.headline,
    required this.atWorkSince,
    required this.onAddOvertime,
  });

  final Duration worked;

  /// 'Kolko još: 3h 20m', 'Danas je Božić'…
  final String headline;

  /// When the running session started; null when clocked out.
  final DateTime? atWorkSince;

  /// Adds after-hours work; null hides the button.
  final VoidCallback? onAddOvertime;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final since = atWorkSince;
    final onAddOvertime = this.onAddOvertime;

    return Card.filled(
      margin: .zero,
      child: Padding(
        padding: const .fromLTRB(20, 16, 20, 16),
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Danas odrađeno',
                    style: text.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (since != null) _AtWorkBadge(since: since),
              ],
            ),
            Text(formatDuration(worked), style: text.headlineMedium),
            const SizedBox(height: 4),
            Text(headline, style: text.titleMedium),
            if (onAddOvertime != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: onAddOvertime,
                icon: const Icon(Icons.more_time),
                label: const Text('Dodaj prekovremene'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// '● Na poslu od 09:00', a small pill in the today card's corner.
class _AtWorkBadge extends StatelessWidget {
  const _AtWorkBadge({required this.since});

  final DateTime since;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: .circular(16),
      ),
      child: Padding(
        padding: const .symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: .min,
          children: [
            Icon(Icons.circle, size: 8, color: scheme.primary),
            const SizedBox(width: 6),
            Text(
              'Na poslu od ${formatClock(context, since)}',
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: scheme.onPrimaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}

/// The warning after a long time clocked in: probably a forgotten clock-out.
class _ForgotClockOutCard extends StatelessWidget {
  const _ForgotClockOutCard({required this.since, required this.onFix});

  /// How long the user has been clocked in.
  final Duration since;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: .zero,
      color: Theme.of(context).colorScheme.errorContainer,
      child: ListTile(
        leading: const Icon(Icons.warning_amber),
        title: Text('Već si prijavljen ${formatDuration(since)}.'),
        subtitle: const Text('Zaboravio si se odjaviti?'),
        trailing: TextButton(onPressed: onFix, child: const Text('Popravi')),
      ),
    );
  }
}

/// Dolazak or Odlazak: the screen's main button, full width.
class _ClockButton extends StatelessWidget {
  const _ClockButton({required this.clockedIn, required this.onPressed});

  final bool clockedIn;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(clockedIn ? Icons.logout : Icons.login),
      label: Text(clockedIn ? 'Odlazak' : 'Dolazak'),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(64),
        textStyle: Theme.of(context).textTheme.titleLarge,
      ),
    );
  }
}
