import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_theme.dart';
import '../../../core/comic_pressable.dart';
import '../../feeder/view_models/feeder_view_model.dart';

/// Pack HQ notifications card allowing household members to inspect Android push alert status
/// and toggle calm notifications for Treat Jar updates (meals & undos always alert).
class PackHqNotificationsCard extends StatelessWidget {
  const PackHqNotificationsCard({
    super.key,
    required this.viewModel,
  });

  static const Key cardKey = ValueKey<String>('pack_hq_notifications_card');
  static const Key treatAlertsToggleKey = ValueKey<String>('treat_alerts_toggle');
  static const Key missedMealRemindersToggleKey = ValueKey<String>('missed_meal_reminders_toggle');
  static const Key enablePushButtonKey = ValueKey<String>('enable_push_alerts_button');

  final FeederViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final supported = viewModel.supportsPushNotifications;
    final granted = viewModel.pushPermissionGranted;
    final treatAlertsEnabled = viewModel.treatAlertsEnabled;
    final remindersEnabled = viewModel.missedMealRemindersEnabled;

    final String statusText;
    final Color statusBg;
    final Color statusFg;
    if (!supported) {
      statusText = 'Android App Only';
      statusBg = palette.subtleSurface;
      statusFg = palette.inkMuted;
    } else if (granted) {
      statusText = 'Live';
      statusBg = palette.fedSurface;
      statusFg = palette.fedPrimary;
    } else {
      statusText = 'Paused';
      statusBg = palette.hungrySurface;
      statusFg = palette.hungryPrimary;
    }

    return Container(
      key: cardKey,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: palette.comicCardDecoration(
        color: palette.cardSurface,
        borderRadius: 20,
        borderWidth: 2,
        shadowOffset: 3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                '🔔 Partner Push Alerts',
                style: AppTheme.displayStyle(
                  fontSize: 15,
                  color: palette.inkPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: palette.borderColor, width: 1.5),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: statusFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            supported
                ? 'Meals & 10s Undo alerts arrive immediately and refresh your Home Widget. Treats stay quiet unless opted in below.'
                : 'Partner meal & Undo push alerts run on the Android app (Web Push arrives in Phase 2). Your treat preference still saves locally.',
            style: TextStyle(
              fontSize: 12,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: palette.inkMuted,
            ),
          ),
          if (supported && !granted) ...<Widget>[
            const SizedBox(height: 10),
            ComicPressable(
              key: enablePushButtonKey,
              onTap: () {
                HapticFeedback.selectionClick();
                viewModel.requestPushPermission();
              },
              color: palette.collarGold,
              borderColor: palette.borderColor,
              borderRadius: 14,
              borderWidth: 2,
              shadowOffset: 2,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Text(
                '🔔 Enable Android Push Alerts',
                textAlign: TextAlign.center,
                style: AppTheme.displayStyle(
                  fontSize: 13,
                  color: palette.onCollarGold,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.subtleSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.borderColor, width: 1.6),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '🦴 Treat Jar Alerts (Quiet)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: palette.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        treatAlertsEnabled
                            ? 'Low-priority alert when partner logs treats'
                            : 'Silent Home Widget update only (no ping)',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: palette.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch.adaptive(
                  key: treatAlertsToggleKey,
                  value: treatAlertsEnabled,
                  onChanged: (enabled) {
                    HapticFeedback.selectionClick();
                    viewModel.setTreatAlertsEnabled(enabled);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.subtleSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.borderColor, width: 1.6),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '⏰ Missed-Meal Reminders',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: palette.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        remindersEnabled
                            ? 'Local cutoff alert if unfed (auto-cancels when partner feeds)'
                            : 'Paused on this phone only (pack schedule unchanged)',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: palette.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch.adaptive(
                  key: missedMealRemindersToggleKey,
                  value: remindersEnabled,
                  onChanged: (enabled) {
                    HapticFeedback.selectionClick();
                    viewModel.setMissedMealRemindersEnabled(enabled);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
