import 'package:flutter/material.dart';

import '../../../../domain/models/feeding_event.dart';
import '../../../../domain/models/treat_event.dart';
import '../../../core/app_theme.dart';
import '../../../core/snoop_mascot.dart';
import '../view_models/feeder_view_model.dart';

class _HistoryCardShell extends StatelessWidget {
  const _HistoryCardShell({
    required this.backgroundColor,
    required this.leading,
    required this.title,
    required this.subtitle,
  });

  final Color backgroundColor;
  final Widget leading;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: palette.comicCardDecoration(
        color: backgroundColor,
        borderRadius: 16,
        borderWidth: 2,
        shadowOffset: 2,
      ),
      child: ListTile(
        leading: leading,
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: palette.inkPrimary,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: palette.inkMuted,
          ),
        ),
      ),
    );
  }
}

/// Comic history row displaying a logged meal event inside the Belly Log.
class MealHistoryCard extends StatelessWidget {
  const MealHistoryCard({super.key, required this.petName, required this.event});

  final String petName;
  final FeedingEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return _HistoryCardShell(
      backgroundColor: palette.cardSurface,
      leading: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          const SnoopMiniAvatar(size: 38, isHappy: true),
          Positioned(
            right: -4,
            bottom: -4,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: palette.collarGold,
                shape: BoxShape.circle,
                border: Border.all(color: palette.strongBorderColor, width: 1.5),
              ),
              child: Text(
                event.effectiveEmoji,
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ),
        ],
      ),
      title:
          '${event.fedByName} fed $petName ${event.effectiveLabel}${event.isExtraMeal ? " (Bonus)" : ""}',
      subtitle: '${event.windowDate} • ${FeederViewModel.formatTimeOfDay(event.fedAt)}',
    );
  }
}

/// Comic history row displaying a logged treat event inside the Belly Log.
class TreatHistoryCard extends StatelessWidget {
  const TreatHistoryCard({super.key, required this.petName, required this.treat});

  final String petName;
  final TreatEvent treat;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final qtyPrefix = treat.quantity > 1 ? '${treat.quantity}x ' : '';
    final trimmedNote = treat.note?.trim();
    final noteSuffix = (trimmedNote != null && trimmedNote.isNotEmpty) ? ' • “$trimmedNote”' : '';

    return _HistoryCardShell(
      backgroundColor: palette.subtleSurface,
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: palette.collarGold.withValues(alpha: 0.28),
          shape: BoxShape.circle,
          border: Border.all(color: palette.borderColor, width: 1.8),
        ),
        child: Text(treat.emoji, style: const TextStyle(fontSize: 18)),
      ),
      title: '${treat.givenByName} gave $petName $qtyPrefix${treat.label}',
      subtitle:
          '${treat.logicalDate} • ${FeederViewModel.formatTimeOfDay(treat.givenAt)} • ${treat.totalCalories} kcal$noteSuffix',
    );
  }
}
