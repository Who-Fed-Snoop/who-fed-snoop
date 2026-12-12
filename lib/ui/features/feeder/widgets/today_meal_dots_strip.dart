import 'package:flutter/material.dart';

import '../../../../domain/models/household.dart';
import '../../../../domain/models/meal_window.dart';
import '../../../core/app_theme.dart';

/// Compact wrapping pill strip showing today's enabled meal windows inside the Hero Card.
class TodayMealDotsStrip extends StatelessWidget {
  const TodayMealDotsStrip({
    super.key,
    required this.household,
    required this.activeWindow,
    required this.isCompact,
  });

  final Household household;
  final ActiveMealWindow activeWindow;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final windows = household.schedule.enabledWindows;
    if (windows.isEmpty) return const SizedBox.shrink();

    final palette = context.snoopPalette;

    return Wrap(
      key: const Key('today_meal_dots_strip'),
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: windows.map((window) {
        final isActive = window.id == activeWindow.windowId;
        final feeding = _findFeedingForWindow(window);
        final isFed = feeding != null;

        final Color bgColor;
        final Color borderColor;
        final Color textColor;
        final String statusSuffix;

        if (isFed) {
          bgColor = palette.fedSurface;
          borderColor = palette.fedPrimary;
          textColor = palette.inkPrimary;
          statusSuffix = ' ✅';
        } else if (isActive) {
          bgColor = palette.collarGold.withValues(alpha: palette.isDark ? 0.25 : 0.42);
          borderColor = palette.hungryPrimary;
          textColor = palette.inkPrimary;
          statusSuffix = ' ⏳';
        } else {
          bgColor = palette.cardSurface.withValues(alpha: 0.7);
          borderColor = palette.borderColor.withValues(alpha: 0.45);
          textColor = palette.inkMuted;
          statusSuffix = '';
        }

        return Container(
          key: Key('meal_dot_${window.id}'),
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 8 : 10,
            vertical: isCompact ? 2.5 : 4,
          ),
          decoration: palette.comicPillDecoration(
            color: bgColor,
            borderColor: borderColor,
            borderWidth: isActive || isFed ? 1.8 : 1.4,
          ),
          child: Text(
            '${window.emoji} ${window.label}$statusSuffix',
            style: TextStyle(
              fontFamily: isActive || isFed ? AppTheme.displayFontFamily : AppTheme.bodyFontFamily,
              fontSize: isCompact ? 10.5 : 11.5,
              fontWeight: isActive || isFed ? FontWeight.w700 : FontWeight.w700,
              color: textColor,
            ),
          ),
        );
      }).toList(),
    );
  }

  Object? _findFeedingForWindow(MealWindowConfig window) {
    final deterministicId = '${activeWindow.windowDate}_${window.id}';
    final direct = household.todayMeals[deterministicId];
    if (direct != null) return direct;

    // Fallback for legacy/period-keyed breakfast/dinner docs matching the logical date.
    final last = household.lastFeeding;
    if (last != null &&
        !last.isExtraMeal &&
        last.windowDate == activeWindow.windowDate &&
        last.effectiveWindowId == window.id) {
      return last;
    }
    return null;
  }
}
