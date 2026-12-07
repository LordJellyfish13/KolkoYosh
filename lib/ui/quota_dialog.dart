import 'package:material_ui/material_ui.dart';

import 'format.dart';

/// Asks for the month's quota: all the hours the user means to work this
/// month, overtime included. Starts from [current], and mentions the month's
/// [regular] hours as a guide. Returns the new quota, or null if the user
/// cancelled.
Future<Duration?> showQuotaDialog(
  BuildContext context, {
  Duration? current,
  Duration? regular,
}) => showDialog<Duration>(
  context: context,
  builder: (_) => QuotaDialog(current: current, regular: regular),
);

class QuotaDialog extends StatefulWidget {
  const QuotaDialog({super.key, this.current, this.regular});

  /// The quota so far, shown for editing; null if none was set.
  final Duration? current;

  /// The hours the month's workdays expect, like 176h: what a quota with no
  /// overtime would be. Shown under the field; null shows nothing.
  final Duration? regular;

  @override
  State<QuotaDialog> createState() => _QuotaDialogState();
}

class _QuotaDialogState extends State<QuotaDialog> {
  // The dialog owns its controller and disposes it with itself. showDialog
  // returns as soon as the dialog starts closing, while it is still fading
  // out with the text field in it; disposing the controller then would pull
  // it out from under the text field.
  late final _controller = TextEditingController(
    text: switch (widget.current) {
      null => '',
      final current => formatHoursInput(current),
    },
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final quota = parseHours(_controller.text);
    if (quota == null) {
      setState(() => _error = 'Upiši broj sati, npr. 180 ili 172,5.');
      return;
    }
    Navigator.pop(context, quota);
  }

  @override
  Widget build(BuildContext context) {
    final regular = widget.regular;
    return AlertDialog(
      title: const Text('Kvota sati za mjesec'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const .numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Ukupno sati, s prekovremenima',
          suffixText: 'h',
          helperText: regular == null
              ? null
              : 'Redovno ovaj mjesec: ${formatHoursShort(regular)}',
          errorText: _error,
        ),
        // The keyboard's done key saves too.
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Odustani'),
        ),
        TextButton(onPressed: _save, child: const Text('Spremi')),
      ],
    );
  }
}
