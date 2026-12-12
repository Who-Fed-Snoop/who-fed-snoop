import 'package:flutter/material.dart';

import '../../../../domain/models/feeding_event.dart';
import '../../../../domain/models/treat_event.dart';
import '../../../core/app_theme.dart';
import 'belly_log_cards.dart';

enum _BellyLogFilter { all, meals, treats }

class _BellyLogEntry {
  const _BellyLogEntry.meal(this.meal) : treat = null;
  const _BellyLogEntry.treat(this.treat) : meal = null;

  final FeedingEvent? meal;
  final TreatEvent? treat;

  String get logicalDate => meal != null ? meal!.windowDate : treat!.logicalDate;
  DateTime get timestamp => meal != null ? meal!.fedAt : treat!.givenAt;
}

/// Expandable 7-day Belly Log showing combined meal & treat history with filters.
class RecentHistorySection extends StatefulWidget {
  const RecentHistorySection({
    super.key,
    required this.petName,
    required this.isExpanded,
    this.isLoadingHistory = false,
    this.isLoadingMore = false,
    this.canLoadMore = false,
    required this.onToggleExpanded,
    this.onLoadMore,
    required this.mealEvents,
    required this.treatEvents,
    required this.currentLogicalDate,
    this.yesterdayLogicalDate,
  });

  static const Key toggleButtonKey = Key('toggle_history_button');
  static const Key loadingCardKey = Key('history_loading_card');
  static const Key loadMoreButtonKey = Key('history_load_more_button');
  static const Key filterAllKey = Key('history_filter_all');
  static const Key filterMealsKey = Key('history_filter_meals');
  static const Key filterTreatsKey = Key('history_filter_treats');

  final String petName;
  final bool isExpanded;
  final bool isLoadingHistory;
  final bool isLoadingMore;
  final bool canLoadMore;
  final VoidCallback onToggleExpanded;
  final VoidCallback? onLoadMore;
  final List<FeedingEvent> mealEvents;
  final List<TreatEvent> treatEvents;
  final String currentLogicalDate;
  final String? yesterdayLogicalDate;

  @override
  State<RecentHistorySection> createState() => _RecentHistorySectionState();
}

class _RecentHistorySectionState extends State<RecentHistorySection> {
  _BellyLogFilter _filter = _BellyLogFilter.all;

  String _formatDateHeader(String date) {
    if (date == widget.currentLogicalDate) {
      return '📅 Today ($date)';
    }
    if (widget.yesterdayLogicalDate != null && date == widget.yesterdayLogicalDate) {
      return '📅 Yesterday ($date)';
    }
    return '📅 $date';
  }

  List<_BellyLogEntry> _filteredEntries() {
    final includeMeals = _filter != _BellyLogFilter.treats;
    final includeTreats = _filter != _BellyLogFilter.meals;
    return <_BellyLogEntry>[
      if (includeMeals)
        for (final meal in widget.mealEvents) _BellyLogEntry.meal(meal),
      if (includeTreats)
        for (final treat in widget.treatEvents) _BellyLogEntry.treat(treat),
    ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final entries = _filteredEntries();
    final groupedByDate = <String, List<_BellyLogEntry>>{};
    for (final entry in entries) {
      groupedByDate.putIfAbsent(entry.logicalDate, () => <_BellyLogEntry>[]).add(entry);
    }
    final sortedDates = groupedByDate.keys.toList()..sort((a, b) => b.compareTo(a));

    final mealCountByDate = <String, int>{};
    for (final meal in widget.mealEvents) {
      mealCountByDate[meal.windowDate] = (mealCountByDate[meal.windowDate] ?? 0) + 1;
    }
    final treatUnitsByDate = <String, int>{};
    final treatCaloriesByDate = <String, int>{};
    for (final treat in widget.treatEvents) {
      treatUnitsByDate[treat.logicalDate] =
          (treatUnitsByDate[treat.logicalDate] ?? 0) + treat.quantity;
      treatCaloriesByDate[treat.logicalDate] =
          (treatCaloriesByDate[treat.logicalDate] ?? 0) + treat.totalCalories;
    }

    final emptyMessage = switch (_filter) {
      _BellyLogFilter.all =>
        'No meals or treats logged yet — ${widget.petName} is awaiting kibble!',
      _BellyLogFilter.meals => 'No meals logged in the 7-day Belly Log yet.',
      _BellyLogFilter.treats => 'No treats logged in the 7-day Belly Log yet.',
    };

    final filterSpecs = <(_BellyLogFilter, Key, String)>[
      (
        _BellyLogFilter.all,
        RecentHistorySection.filterAllKey,
        'All (${widget.mealEvents.length + widget.treatEvents.length})',
      ),
      (
        _BellyLogFilter.meals,
        RecentHistorySection.filterMealsKey,
        '🥣 Meals (${widget.mealEvents.length})',
      ),
      (
        _BellyLogFilter.treats,
        RecentHistorySection.filterTreatsKey,
        '🦴 Treats (${widget.treatEvents.length})',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OutlinedButton.icon(
          key: RecentHistorySection.toggleButtonKey,
          onPressed: widget.onToggleExpanded,
          style: OutlinedButton.styleFrom(
            backgroundColor: palette.cardSurface,
            foregroundColor: palette.inkPrimary,
            tapTargetSize: MaterialTapTargetSize.padded,
            minimumSize: const Size(0, 48),
            side: BorderSide(color: palette.borderColor, width: 2),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: Icon(widget.isExpanded ? Icons.expand_less : Icons.history),
          label: Text(
            widget.isExpanded
                ? "Hide ${widget.petName}'s 7-Day Belly Log"
                : "Show ${widget.petName}'s 7-Day Belly Log",
            style: AppTheme.displayStyle(
              fontSize: 14,
              color: palette.inkPrimary,
            ),
          ),
        ),
        if (widget.isExpanded) ...<Widget>[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              for (final (filterValue, chipKey, label) in filterSpecs)
                ChoiceChip(
                  key: chipKey,
                  label: Text(label),
                  selected: _filter == filterValue,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (_) => setState(() => _filter = filterValue),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (widget.isLoadingHistory && entries.isEmpty)
            Container(
              key: RecentHistorySection.loadingCardKey,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: palette.comicCardDecoration(
                color: palette.cardSurface,
                borderRadius: 16,
                borderWidth: 2,
                shadowOffset: 2,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    Icons.hourglass_top,
                    size: 18,
                    color: palette.inkMuted,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      "Loading ${widget.petName}'s 7-day Belly Log...",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: palette.inkPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                emptyMessage,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: palette.inkMuted,
                ),
              ),
            )
          else ...<Widget>[
            for (final date in sortedDates) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: 6, top: 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      _formatDateHeader(date),
                      style: AppTheme.displayStyle(
                        fontSize: 13,
                        color: palette.inkPrimary,
                      ),
                    ),
                    Text(
                      _buildDailySummaryBadge(
                        meals: mealCountByDate[date] ?? 0,
                        treats: treatUnitsByDate[date] ?? 0,
                        kcal: treatCaloriesByDate[date] ?? 0,
                      ),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 11.5,
                        color: palette.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              for (final entry in groupedByDate[date]!)
                entry.meal != null
                    ? MealHistoryCard(
                        petName: widget.petName,
                        event: entry.meal!,
                      )
                    : TreatHistoryCard(
                        petName: widget.petName,
                        treat: entry.treat!,
                      ),
            ],
            if (widget.canLoadMore && widget.onLoadMore != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: OutlinedButton.icon(
                  key: RecentHistorySection.loadMoreButtonKey,
                  onPressed: widget.isLoadingMore ? null : widget.onLoadMore,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: palette.subtleSurface,
                    foregroundColor: palette.inkPrimary,
                    minimumSize: const Size(0, 44),
                    side: BorderSide(color: palette.borderColor, width: 1.8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: Icon(
                    widget.isLoadingMore ? Icons.hourglass_top : Icons.expand_more,
                    size: 18,
                  ),
                  label: Text(
                    widget.isLoadingMore ? 'Loading more...' : 'Load More History',
                    style: AppTheme.displayStyle(
                      fontSize: 13,
                      color: palette.inkPrimary,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ],
    );
  }

  static String _buildDailySummaryBadge({
    required int meals,
    required int treats,
    required int kcal,
  }) {
    final mealPart = '$meals ${meals == 1 ? 'meal' : 'meals'}';
    final treatPart = '$treats ${treats == 1 ? 'treat' : 'treats'}';
    if (treats > 0 && kcal > 0) {
      return '$mealPart • $treatPart ($kcal kcal)';
    }
    return '$mealPart • $treatPart';
  }
}
