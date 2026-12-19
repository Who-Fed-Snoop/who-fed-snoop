import 'package:flutter/material.dart';

import '../../../../domain/models/meal_window.dart';
import '../../../core/app_theme.dart';
import 'cycle_preview_card.dart';

/// Compact Neo-Brutalist sub-row inside an enabled `WindowConfigCard` for
/// enabling, customizing, or turning off a window's missed-meal cutoff reminder.
class WindowReminderRow extends StatelessWidget {
  const WindowReminderRow({
    super.key,
    required this.config,
    required this.suggestedTimeLabel,
    required this.onEnableReminder,
    required this.onPickReminderTime,
    required this.onDisableReminder,
  });

  final MealWindowConfig config;
  final String suggestedTimeLabel;
  final VoidCallback onEnableReminder;
  final VoidCallback onPickReminderTime;
  final VoidCallback onDisableReminder;

  static ValueKey<String> addButtonKey(String id) => ValueKey<String>('window_reminder_add_$id');

  static ValueKey<String> timeButtonKey(String id) => ValueKey<String>('window_reminder_time_$id');

  static ValueKey<String> clearButtonKey(String id) =>
      ValueKey<String>('window_reminder_clear_$id');

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final reminderMinutes = config.reminderMinutesOfDay;

    if (!config.reminderEnabled || reminderMinutes == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: addButtonKey(config.id),
          onPressed: onEnableReminder,
          style: OutlinedButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.padded,
            minimumSize: const Size(48, 44),
            backgroundColor: palette.subtleSurface,
            foregroundColor: palette.inkPrimary,
            side: BorderSide(color: palette.borderColor, width: 1.4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          icon: Icon(
            Icons.notifications_active_outlined,
            size: 15,
            color: palette.inkMuted,
          ),
          label: Text(
            'Add reminder ($suggestedTimeLabel)',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        OutlinedButton.icon(
          key: timeButtonKey(config.id),
          onPressed: onPickReminderTime,
          style: OutlinedButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.padded,
            minimumSize: const Size(48, 44),
            backgroundColor: palette.hungrySurface,
            foregroundColor: palette.inkPrimary,
            side: BorderSide(color: palette.hungryPrimary, width: 1.6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          icon: Icon(
            Icons.alarm,
            size: 15,
            color: palette.hungryPrimary,
          ),
          label: Text(
            'Remind if unfed by ${formatMinutesOfDay(reminderMinutes)}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        IconButton(
          key: clearButtonKey(config.id),
          onPressed: onDisableReminder,
          tooltip: 'Turn off reminder',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: Icon(
            Icons.notifications_off_outlined,
            size: 18,
            color: palette.inkMuted,
          ),
        ),
      ],
    );
  }
}
