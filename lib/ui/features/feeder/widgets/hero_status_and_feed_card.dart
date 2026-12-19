import 'package:flutter/material.dart';

import '../../../../domain/models/feeding_event.dart';
import '../../../../domain/models/household.dart';
import '../../../../domain/models/meal_window.dart';
import '../../../core/app_theme.dart';
import '../../../core/comic_pressable.dart';
import '../../../core/snoop_art.dart';
import '../../../core/snoop_mascot.dart';
import '../view_models/feeder_view_model.dart';
import 'today_meal_dots_strip.dart';

/// Primary hero card showing the active meal window, today's meal-dots strip,
/// Snoop's state, and 1-tap feed CTA.
class HeroStatusAndFeedCard extends StatelessWidget {
  const HeroStatusAndFeedCard({
    super.key,
    required this.household,
    required this.window,
    required this.currentFeeding,
    required this.isFed,
    required this.isLoggingMeal,
    required this.isCompactHeight,
    required this.activeMemberName,
    this.yesterdayLogicalDate,
    this.mood,
    this.quoteText,
    this.celebrationTick = 0,
    this.canEditSettings = true,
    required this.onTapFeed,
    required this.onTapExtraMeal,
    required this.onOpenSchedule,
  });

  static const Key feedButtonKey = Key('hero_feed_button');
  static const Key openScheduleButtonKey = Key('open_schedule_button');
  static const Key bonusMealButtonKey = Key('bonus_meal_button');

  final Household household;
  final ActiveMealWindow window;
  final FeedingEvent? currentFeeding;
  final bool isFed;
  final bool isLoggingMeal;
  final bool isCompactHeight;
  final String activeMemberName;
  final String? yesterdayLogicalDate;
  final SnoopMood? mood;
  final String? quoteText;
  final int celebrationTick;
  final bool canEditSettings;
  final VoidCallback onTapFeed;
  final VoidCallback onTapExtraMeal;
  final VoidCallback onOpenSchedule;

  String _formatLastFedSubtitle(FeedingEvent last) {
    final timeStr = FeederViewModel.formatTimeOfDay(last.fedAt);
    final label = last.effectiveLabel;
    if (last.windowDate == window.windowDate) {
      return 'Last fed: $label by ${last.fedByName} at $timeStr';
    }
    if (yesterdayLogicalDate != null && last.windowDate == yesterdayLogicalDate) {
      return 'Last fed: $label by ${last.fedByName} yesterday at $timeStr';
    }
    return 'Last fed: $label by ${last.fedByName} on ${last.windowDate} at $timeStr';
  }

  Widget _buildHeaderRow(BuildContext context, Color accentColor) {
    final palette = context.snoopPalette;
    final nextResetStr = FeederViewModel.formatTimeOfDay(
      window.nextTransitionTime,
    );
    final pillPadding = EdgeInsets.symmetric(
      horizontal: 10,
      vertical: isCompactHeight ? 3 : 5,
    );
    final labelSize = isCompactHeight ? 11.0 : 12.0;

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: isCompactHeight ? 3 : 5,
          ),
          decoration: palette.comicPillDecoration(
            color: accentColor.withValues(alpha: palette.isDark ? 0.24 : 0.18),
            borderColor: palette.borderColor,
            borderWidth: 1.8,
          ),
          child: Text(
            '${window.emoji} ${window.label.toUpperCase()} WINDOW',
            style: AppTheme.displayStyle(
              fontSize: labelSize,
              color: palette.inkPrimary,
              letterSpacing: 0.5,
            ),
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Container(
              padding: pillPadding,
              decoration: BoxDecoration(
                color: palette.cardSurface.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: palette.borderColor.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                '⏰ Resets at $nextResetStr',
                style: TextStyle(
                  color: palette.inkMuted,
                  fontSize: labelSize,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (canEditSettings)
              Material(
                color: Colors.transparent,
                child: InkWell(
                  key: openScheduleButtonKey,
                  borderRadius: BorderRadius.circular(999),
                  onTap: onOpenSchedule,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 44,
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      child: Container(
                        padding: pillPadding,
                        decoration: palette.comicPillDecoration(
                          color: palette.cardSurface,
                          borderColor: palette.borderColor,
                          borderWidth: 1.6,
                        ),
                        child: Text(
                          '⚙️ Schedule',
                          style: AppTheme.displayStyle(
                            fontSize: labelSize,
                            color: palette.inkPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildFedSection(BuildContext context, FeedingEvent feeding) {
    final palette = context.snoopPalette;
    final headlineStyle = AppTheme.displayStyle(
      fontSize: isCompactHeight ? 21 : 26,
      letterSpacing: -0.4,
      height: 1.15,
      color: palette.inkPrimary,
    );

    return <Widget>[
      Text(
        '✅ ${household.petName} is Fed!',
        textAlign: TextAlign.center,
        style: headlineStyle,
      ),
      SizedBox(height: isCompactHeight ? 2 : 6),
      Text(
        '${feeding.fedByName} fed ${household.petName} ${window.label} at ${FeederViewModel.formatTimeOfDay(feeding.fedAt)}',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: isCompactHeight ? 12.5 : 14.5,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: palette.inkMuted,
        ),
      ),
      SizedBox(height: isCompactHeight ? 6 : 14),
      FilledButton.icon(
        key: feedButtonKey,
        onPressed: null,
        icon: const Icon(Icons.check_circle_outline, size: 18),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'ALREADY FED (${feeding.fedByName.toUpperCase()})',
            style: AppTheme.displayStyle(fontSize: 15, letterSpacing: 0.5),
          ),
        ),
        style: FilledButton.styleFrom(
          visualDensity: isCompactHeight ? VisualDensity.compact : VisualDensity.standard,
          disabledBackgroundColor: palette.fedPrimary.withValues(alpha: 0.2),
          disabledForegroundColor: palette.inkPrimary,
          padding: EdgeInsets.symmetric(
            vertical: isCompactHeight ? 10 : 16,
            horizontal: 16,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: palette.borderColor, width: 2),
          ),
        ),
      ),
      SizedBox(height: isCompactHeight ? 0 : 6),
      TextButton(
        key: bonusMealButtonKey,
        onPressed: isLoggingMeal ? null : onTapExtraMeal,
        style: TextButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
          minimumSize: const Size(48, 44),
          foregroundColor: palette.inkPrimary,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            isLoggingMeal
                ? '🥣 Logging bonus meal...'
                : '🥣 Gave an extra scoop of kibble? Log bonus meal',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: isCompactHeight ? 12 : 13,
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildHungrySection(BuildContext context) {
    final palette = context.snoopPalette;
    final petName = household.petName;
    final subtitle = household.lastFeeding != null
        ? _formatLastFedSubtitle(household.lastFeeding!)
        : 'No meals logged yet today';

    return <Widget>[
      Text(
        '$petName needs ${window.label}',
        textAlign: TextAlign.center,
        style: AppTheme.displayStyle(
          fontSize: isCompactHeight ? 21 : 26,
          letterSpacing: -0.4,
          height: 1.15,
          color: palette.inkPrimary,
        ),
      ),
      SizedBox(height: isCompactHeight ? 2 : 6),
      Text(
        subtitle,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: isCompactHeight ? 12.5 : 14.5,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: palette.inkMuted,
        ),
      ),
      SizedBox(height: isCompactHeight ? 8 : 16),
      ComicPressable(
        key: feedButtonKey,
        onTap: isLoggingMeal ? null : onTapFeed,
        enabled: !isLoggingMeal,
        hapticKind: ComicHapticKind.medium,
        color: palette.hungryPrimary,
        borderColor: palette.strongBorderColor,
        borderRadius: 18,
        borderWidth: 2.5,
        shadowOffset: 4,
        padding: EdgeInsets.symmetric(
          vertical: isCompactHeight ? 12 : 18,
          horizontal: 16,
        ),
        semanticLabel: 'I fed $petName ${window.label}',
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              isLoggingMeal ? Icons.hourglass_top : Icons.pets,
              size: isCompactHeight ? 20 : 24,
              color: palette.onHungryPrimary,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isLoggingMeal
                      ? 'LOGGING ${window.label.toUpperCase()}...'
                      : 'I FED ${petName.toUpperCase()} ${window.label.toUpperCase()}',
                  style: AppTheme.displayStyle(
                    fontSize: isCompactHeight ? 16 : 17.5,
                    color: palette.onHungryPrimary,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      SizedBox(height: isCompactHeight ? 4 : 8),
      Text(
        '🐾 1 tap logs as $activeMemberName & alerts the pack',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: isCompactHeight ? 11 : 12.5,
          fontWeight: FontWeight.w700,
          color: palette.inkMuted,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final surfaceColor = isFed ? palette.fedSurface : palette.hungrySurface;
    final accentColor = isFed ? palette.fedPrimary : palette.hungryPrimary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: isCompactHeight
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 10)
          : const EdgeInsets.all(20),
      decoration: palette.comicCardDecoration(
        color: surfaceColor,
        borderColor: palette.borderColor,
        borderRadius: 24,
        borderWidth: 2.5,
        shadowOffset: 4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildHeaderRow(context, accentColor),
          SizedBox(height: isCompactHeight ? 4 : 8),
          TodayMealDotsStrip(
            household: household,
            activeWindow: window,
            isCompact: isCompactHeight,
          ),
          SizedBox(height: isCompactHeight ? 4 : 10),
          SnoopMascotIllustration(
            isFed: isFed,
            mealLabel: window.label,
            petName: household.petName,
            petAvatar: household.petAvatar,
            weightLbs: household.weightLbs,
            isClassicSnoop: household.isClassicSnoopHousehold,
            fedByName: currentFeeding?.fedByName,
            compact: isCompactHeight,
            mood: mood,
            quoteText: quoteText,
            celebrationTick: celebrationTick,
          ),
          SizedBox(height: isCompactHeight ? 4 : 12),
          if (currentFeeding != null)
            ..._buildFedSection(context, currentFeeding!)
          else
            ..._buildHungrySection(context),
        ],
      ),
    );
  }
}
