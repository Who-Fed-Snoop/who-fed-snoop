import 'dart:math';

import 'package:flutter/foundation.dart';

import 'active_meal_window.dart';
import 'household.dart';
import 'meal_period.dart';

/// A scheduled local missed-meal cutoff reminder for one specific meal window occurrence.
@immutable
class MealReminderOccurrence {
  const MealReminderOccurrence({
    required this.windowId,
    required this.windowDate,
    required this.mealPeriod,
    required this.windowLabel,
    required this.windowEmoji,
    required this.triggerAt,
    required this.windowEndsAt,
  });

  final String windowId;
  final String windowDate;
  final MealPeriod mealPeriod;
  final String windowLabel;
  final String windowEmoji;
  final DateTime triggerAt;
  final DateTime windowEndsAt;

  /// Deterministic regular-meal ID (`{windowDate}_{windowId}`) satisfied if logged.
  String get deterministicId => '${windowDate}_$windowId';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MealReminderOccurrence &&
          windowId == other.windowId &&
          windowDate == other.windowDate &&
          mealPeriod == other.mealPeriod &&
          windowLabel == other.windowLabel &&
          windowEmoji == other.windowEmoji &&
          triggerAt == other.triggerAt &&
          windowEndsAt == other.windowEndsAt;

  @override
  int get hashCode => Object.hash(
        windowId,
        windowDate,
        mealPeriod,
        windowLabel,
        windowEmoji,
        triggerAt,
        windowEndsAt,
      );
}

/// Pure-Dart circular-span reminder validator, default suggester, and planner.
///
/// Mirrors Kotlin `MealReminderPlanner` so Dart validation, UI previews, tests,
/// and Android `AlarmManager` scheduling agree on every boundary and midnight wrap.
abstract final class MealReminderPlanner {
  /// Returns the circular duration in minutes between [enabledSorted] at [index]
  /// and the next enabled window (`1440` for a single-window 24h schedule).
  static int spanMinutesForIndex(
    List<MealWindowConfig> enabledSorted,
    int index,
  ) {
    if (enabledSorted.length <= 1) return 1440;
    final current = enabledSorted[index];
    final next = enabledSorted[(index + 1) % enabledSorted.length];
    return (next.startMinutesOfDay - current.startMinutesOfDay + 1440) % 1440;
  }

  /// Suggests a valid cutoff `(hour, minute)` strictly inside [window]'s span.
  static ({int hour, int minute}) suggestReminderTime(
    MealWindowConfig window,
    List<MealWindowConfig> enabledSorted,
  ) {
    final index = enabledSorted.indexWhere((w) => w.id == window.id);
    final span = index == -1 ? 360 : spanMinutesForIndex(enabledSorted, index);
    final start = window.startMinutesOfDay;

    final existing = window.reminderMinutesOfDay;
    if (existing != null && _isWithinSpan(existing, start, span)) {
      return (hour: existing ~/ 60, minute: existing % 60);
    }

    final presetHour = window.period.defaultReminderHour;
    final presetMinute = window.period.defaultReminderMinute;
    if (presetHour != null && presetMinute != null) {
      final presetTotal = presetHour * 60 + presetMinute;
      if (_isWithinSpan(presetTotal, start, span)) {
        return (hour: presetHour, minute: presetMinute);
      }
    }

    final offset = span <= 1 ? 0 : min<int>(120, max<int>(1, span ~/ 2));
    final fallback = (start + offset) % 1440;
    return (hour: fallback ~/ 60, minute: fallback % 60);
  }

  /// Validates [window]'s optional reminder clock fields and circular-span fit.
  static String? validateReminderInSpan(
    MealWindowConfig window,
    List<MealWindowConfig> enabledSorted,
  ) {
    final hour = window.reminderHour;
    if (hour != null && (hour < 0 || hour > 23)) {
      return 'Reminder hour for "${window.label}" must be between 0 and 23.';
    }
    final minute = window.reminderMinute;
    if (minute != null && (minute < 0 || minute > 59)) {
      return 'Reminder minute for "${window.label}" must be between 0 and 59.';
    }

    if (!window.enabled || !window.reminderEnabled) {
      return null;
    }
    if (hour == null) {
      return 'Choose a reminder time for "${window.label}".';
    }

    final index = enabledSorted.indexWhere((w) => w.id == window.id);
    if (index == -1) {
      return null;
    }

    final span = spanMinutesForIndex(enabledSorted, index);
    final remMinutes = hour * 60 + (minute ?? 0);
    if (!_isWithinSpan(remMinutes, window.startMinutesOfDay, span)) {
      final int endMinutes = (window.startMinutesOfDay + max<int>(1, span - 1)) % 1440;
      return 'Reminder time for "${window.label}" must fall inside its active '
          'window (${formatClockMinutes(window.startMinutesOfDay)} – '
          '${formatClockMinutes(endMinutes)}).';
    }
    return null;
  }

  /// Plans the next upcoming unfed cutoff occurrence per enabled active-reminder
  /// window in [household] relative to [now].
  static List<MealReminderOccurrence> planNextReminders({
    required Household household,
    required DateTime now,
  }) {
    final localNow = now.toLocal();
    final schedule = household.schedule;
    final enabled = schedule.enabledWindows;
    final active = ActiveMealWindow.forTime(localNow, schedule: schedule);
    final baseDate =
        _parseDate(active.windowDate) ?? DateTime(localNow.year, localNow.month, localNow.day);

    final fedKeys = <String>{
      for (final meal in household.todayMeals.values)
        if (!meal.isExtraMeal) '${meal.windowDate}_${meal.effectiveWindowId}',
      if (household.lastFeeding != null && !household.lastFeeding!.isExtraMeal)
        '${household.lastFeeding!.windowDate}_${household.lastFeeding!.effectiveWindowId}',
    };

    final occurrences = <MealReminderOccurrence>[];
    for (var i = 0; i < enabled.length; i++) {
      final w = enabled[i];
      if (!w.hasActiveReminder) continue;

      final remHour = w.reminderHour!.clamp(0, 23);
      final remMinute = (w.reminderMinute ?? 0).clamp(0, 59);
      final remMinutes = remHour * 60 + remMinute;
      final spanMinutes = spanMinutesForIndex(enabled, i);
      final wrapsPastMidnight = remMinutes < w.startMinutesOfDay;

      for (var dayOffset = 0; dayOffset <= 2; dayOffset++) {
        final logicalDay = DateTime(
          baseDate.year,
          baseDate.month,
          baseDate.day + dayOffset,
        );
        final windowDateStr = ActiveMealWindow.formatDate(logicalDay);
        final cutoffDay = wrapsPastMidnight
            ? DateTime(logicalDay.year, logicalDay.month, logicalDay.day + 1)
            : logicalDay;
        final triggerAt = DateTime(
          cutoffDay.year,
          cutoffDay.month,
          cutoffDay.day,
          remHour,
          remMinute,
        );

        if (!triggerAt.isAfter(localNow)) {
          continue;
        }
        if (fedKeys.contains('${windowDateStr}_${w.id}')) {
          continue;
        }

        final windowStart = DateTime(
          logicalDay.year,
          logicalDay.month,
          logicalDay.day,
          w.startHour,
          w.startMinute,
        );
        final windowEndsAt = windowStart.add(Duration(minutes: spanMinutes));

        occurrences.add(
          MealReminderOccurrence(
            windowId: w.id,
            windowDate: windowDateStr,
            mealPeriod: w.period,
            windowLabel: w.label,
            windowEmoji: w.emoji,
            triggerAt: triggerAt,
            windowEndsAt: windowEndsAt,
          ),
        );
        break;
      }
    }

    occurrences.sort((a, b) => a.triggerAt.compareTo(b.triggerAt));
    return List<MealReminderOccurrence>.unmodifiable(occurrences);
  }

  /// Formats `minutesOfDay` (`0..1439`) into a 12-hour clock label like `9:30 AM`.
  static String formatClockMinutes(int minutesOfDay) {
    final normalized = ((minutesOfDay % 1440) + 1440) % 1440;
    final hour24 = normalized ~/ 60;
    final minute = normalized % 60;
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final minuteStr = minute.toString().padLeft(2, '0');
    final suffix = hour24 >= 12 ? 'PM' : 'AM';
    return '$hour12:$minuteStr $suffix';
  }

  static bool _isWithinSpan(int candidateMinutes, int startMinutes, int spanMinutes) {
    final offset = (candidateMinutes - startMinutes + 1440) % 1440;
    return offset >= 1 && offset < spanMinutes;
  }

  static DateTime? _parseDate(String yyyyMmDd) {
    final parts = yyyyMmDd.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }
}
