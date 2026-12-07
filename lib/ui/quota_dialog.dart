import 'package:material_ui/material_ui.dart';

import 'format.dart';

/// Asks for the month's overtime quota in hours, starting from [current].
/// Returns the new quota, or null if the user cancelled.
Future<Duration?> showQuotaDialog(BuildContext context, {Duration? current}) =>
    showDialog<Duration>(
      context: context,
      builder: (_) => QuotaDialog(current: current),
    );

class QuotaDialog extends StatefulWidget {
  const QuotaDialog({super.key, this.current});

  /// The quota so far, shown for editing; null if none was set.
  final Duration? current;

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
      setState(() => _error = 'Upiši broj sati, npr. 10 ili 12,5.');
      return;
    }
    Navigator.pop(context, quota);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Kvota za mjesec'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const .numberWithOptions(decimal: true),
        decoration: InputDecoration(suffixText: 'h', errorText: _error),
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
