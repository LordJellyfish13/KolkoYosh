import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'scene/scene_script.dart';

/// The hours worked this month against the quota: a bar that fills up to a
/// flag at the quota, with the quota written by it, and in red past it. The
/// red part is full once [worked] is [fireMargin] over the quota, when the
/// monitor catches fire.
class QuotaBar extends StatelessWidget {
  const QuotaBar({super.key, required this.worked, required this.quota});

  /// All hours worked this month, overtime or not.
  final Duration worked;

  /// The hours the user means to work this month.
  final Duration quota;

  /// Where the flag stands, as a share of the bar's width. The two sides are
  /// scaled apart: the way to the quota gets most of the bar, going over it
  /// the rest, so the flag stays put whatever the quota.
  static const flagAt = 0.8;

  /// How much of the bar [worked] fills, from 0 to 1: up to [flagAt] on the
  /// way to [quota], and beyond it when over.
  static double filled({required Duration worked, required Duration quota}) {
    final minutes = worked.inMinutes;
    if (minutes <= 0) return 0;
    if (minutes < quota.inMinutes) return flagAt * minutes / quota.inMinutes;
    final over = (minutes - quota.inMinutes) / fireMargin(quota).inMinutes;
    return min(1, flagAt + (1 - flagAt) * over);
  }

  static const _barHeight = 10.0;
  static const _flagSize = 20.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final filled = QuotaBar.filled(worked: worked, quota: quota);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final flagX = width * flagAt;
        return SizedBox(
          height: _flagSize + _barHeight,
          child: Stack(
            children: [
              // The bar: teal up to the flag, red past it.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: _barHeight,
                child: ClipRRect(
                  borderRadius: .circular(_barHeight / 2),
                  child: ColoredBox(
                    color: scheme.secondaryContainer,
                    child: Row(
                      crossAxisAlignment: .stretch,
                      children: [
                        SizedBox(
                          width: width * min(filled, flagAt),
                          child: ColoredBox(color: scheme.primary),
                        ),
                        if (filled > flagAt)
                          SizedBox(
                            width: width * (filled - flagAt),
                            child: ColoredBox(color: scheme.error),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // The quota, just left of the flag's pole and above the bar.
              Positioned(
                right: width - flagX + 4,
                top: 0,
                child: Text(
                  formatHoursShort(quota),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              // A line across the bar where the quota is, joining the flag.
              Positioned(
                left: flagX - 1,
                top: _flagSize - 4,
                bottom: 0,
                width: 2,
                child: ColoredBox(color: scheme.onSurface),
              ),
              // In the flag icon, the pole's middle is a quarter of the way
              // in from the left, so the icon starts that much left of the
              // line.
              Positioned(
                left: flagX - _flagSize / 4,
                top: 0,
                child: Icon(
                  Icons.flag,
                  size: _flagSize,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
