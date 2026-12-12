import 'package:flutter/material.dart';

import '../../../../data/services/widget_sync_service.dart';
import '../../../core/app_theme.dart';
import '../../../core/comic_pressable.dart';
import '../../../core/snoop_mascot.dart';

/// Live preview of the Android Home Screen Widget synced via [WidgetSyncService].
class HomeWidgetPreviewCard extends StatelessWidget {
  const HomeWidgetPreviewCard({
    super.key,
    required this.snapshot,
    required this.isLoggingMeal,
    required this.onTapFeed,
  });

  final HomeWidgetSnapshot? snapshot;
  final bool isLoggingMeal;
  final VoidCallback onTapFeed;

  @override
  Widget build(BuildContext context) {
    final current = snapshot;
    if (current == null) return const SizedBox.shrink();

    final palette = context.snoopPalette;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: palette.comicCardDecoration(
        color: palette.darkCardSurface,
        borderColor: palette.collarGold,
        borderRadius: 20,
        borderWidth: 2.5,
        shadowOffset: 4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.widgets_outlined,
                color: palette.collarGold,
                size: 15,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'SNOOP-CAM • ANDROID HOME WIDGET PREVIEW',
                  style: AppTheme.displayStyle(
                    fontSize: 10.5,
                    color: palette.collarGold,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.darkCardSecondary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'LIVE SYNC',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              SnoopMiniAvatar(size: 34, isHappy: current.isFed),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      current.headline,
                      style: AppTheme.displayStyle(
                        fontSize: 14,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      current.subheadline,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (!current.isFed)
                ComicPressable(
                  onTap: isLoggingMeal ? null : onTapFeed,
                  enabled: !isLoggingMeal,
                  hapticKind: ComicHapticKind.medium,
                  color: palette.collarGold,
                  borderColor: Colors.white,
                  shadowColor: Colors.black,
                  borderRadius: 999,
                  borderWidth: 1.5,
                  shadowOffset: 2,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        isLoggingMeal ? Icons.hourglass_top : Icons.pets,
                        size: 14,
                        color: palette.onCollarGold,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isLoggingMeal ? 'Logging...' : 'Feed',
                        style: AppTheme.displayStyle(
                          fontSize: 12.5,
                          color: palette.onCollarGold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
