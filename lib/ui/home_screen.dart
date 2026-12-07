import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/work_repository.dart';
import '../domain/balance.dart';
import '../domain/dates.dart';
import '../domain/work_rules.dart';
import '../domain/work_session.dart';
import 'calendar_screen.dart';
import 'day_text.dart';
import 'edit_session_dialog.dart';
import 'format.dart';
import 'scene/office_scene.dart';
import 'scene/scene_script.dart';

/// The first screen: the office scene, where the month stands, and the
/// clock in/out button.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.repository});

  final WorkRepository repository;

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
  DateTime? _firstClockIn;
  Duration? _quota;

  @override
  void initState() {
    super.initState();
    _subscribe(YearMonth.of(DateTime.now()));
    // Refreshes the running time; also moves to the new month at month end.
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      final month = YearMonth.of(DateTime.now());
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
      repo.watchFirstClockIn().listen((v) => setState(() => _firstClockIn = v)),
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
    final now = DateTime.now();
    if (_running == null) {
      await widget.repository.clockIn(now);
    } else {
      await widget.repository.clockOut(now);
    }
  }

  Future<void> _editQuota() async {
    final controller = TextEditingController(
      text: _quota == null ? '' : (_quota!.inMinutes / 60).toString(),
    );
    final hours = await showDialog<Duration>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kvota za mjesec'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const .numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: 'h'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Odustani'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, parseHours(controller.text)),
            child: const Text('Spremi'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (hours != null) await widget.repository.setQuota(_month, hours);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final snapshot = _calculator.snapshot(
      periodStart: countingStart(
        periodStart: _month.firstDay,
        firstClockIn: _firstClockIn,
        now: now,
      ),
      now: now,
      sessions: _sessions,
      overrides: _dayKinds,
    );
    final text = Theme.of(context).textTheme;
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
                builder: (_) => CalendarScreen(repository: widget.repository),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const .symmetric(horizontal: 16),
          child: Center(
            child: Column(
              children: [
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: .circular(12),
                  // A new scene once the clock state loads, so an already
                  // running session starts at the desk instead of walking in.
                  child: OfficeScene(
                    key: ValueKey(_runningLoaded),
                    clockedIn: running != null,
                    mood: moodFor(balance: snapshot.balance, quota: _quota),
                  ),
                ),
                if (running != null &&
                    now.difference(running.start) > _forgotAfter)
                  Padding(
                    padding: const .only(top: 12),
                    child: Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: ListTile(
                        leading: const Icon(Icons.warning_amber),
                        title: Text(
                          'Prijavljen si već '
                          '${formatDuration(now.difference(running.start))}.',
                        ),
                        subtitle: const Text('Zaboravio si se odjaviti?'),
                        trailing: TextButton(
                          onPressed: () => showEditSessionDialog(
                            context,
                            widget.repository,
                            running,
                          ),
                          child: const Text('Popravi'),
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                Text('Stanje ovaj mjesec', style: text.titleMedium),
                Text(
                  formatDuration(snapshot.balance, signed: true),
                  style: text.displayLarge,
                ),
                const SizedBox(height: 16),
                Text('Danas odrađeno: ${formatDuration(snapshot.workedToday)}'),
                Text(
                  todayHeadline(
                    today: now,
                    overrides: _dayKinds,
                    remaining: snapshot.remainingToday,
                    rules: _calculator.rules,
                  ),
                  style: text.titleLarge,
                  textAlign: .center,
                ),
                TextButton(
                  onPressed: _editQuota,
                  child: Text(
                    _quota == null
                        ? 'Postavi kvotu'
                        : 'Kvota: ${formatDuration(_quota!)}',
                  ),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _toggleClock,
                  icon: Icon(running == null ? Icons.login : Icons.logout),
                  label: Text(running == null ? 'Dolazak' : 'Odlazak'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(220, 64),
                    textStyle: text.titleLarge,
                  ),
                ),
                SizedBox(
                  height: 32,
                  child: running == null
                      ? null
                      : Center(
                          child: Text(
                            'Na poslu od '
                            '${TimeOfDay.fromDateTime(running.start).format(context)}',
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
