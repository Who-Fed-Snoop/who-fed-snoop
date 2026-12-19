import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/models/household.dart';
import '../../domain/models/meal_reminder_plan.dart';
import 'notification_prefs_store.dart';

typedef MealReminderPlatformInvoker = Future<Object?> Function(
  String method,
  Object? arguments,
);

/// Coordinates local-first missed-meal cutoff reminders across Dart's
/// [MealReminderPlanner] and Android's native `MealReminderScheduler`.
///
/// Zero Firestore reads and zero backend Cloud Tasks:
/// - Schedules local `AlarmManager` cutoffs per enabled reminder window.
/// - Sends `fedWindowKeys` and `scheduleJson` over the shared Android platform
///   channel so native alarms + FCM auto-cancel stay synchronized offline and
///   while the app is closed.
class MealReminderService {
  MealReminderService({
    NotificationPrefsStore? prefsStore,
    bool useEmulator = const bool.fromEnvironment('USE_FIREBASE_EMULATOR'),
    bool? isSupportedPlatformOverride,
    MealReminderPlatformInvoker? platformInvoker,
  })  : _prefsStore = prefsStore,
        _useEmulator = useEmulator,
        _isSupportedPlatformOverride = isSupportedPlatformOverride,
        _platformInvoker = platformInvoker;

  static const MethodChannel _platformChannel = MethodChannel(
    'com.whofedsnoop.who_fed_snoop/platform',
  );

  final NotificationPrefsStore? _prefsStore;
  final bool _useEmulator;
  final bool? _isSupportedPlatformOverride;
  final MealReminderPlatformInvoker? _platformInvoker;

  bool _fallbackEnabled = true;
  List<MealReminderOccurrence> _latestPlannedReminders = const <MealReminderOccurrence>[];

  bool get isSupportedPlatform =>
      _isSupportedPlatformOverride ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  bool get missedMealRemindersEnabled =>
      _prefsStore?.getMissedMealRemindersEnabled() ?? _fallbackEnabled;

  List<MealReminderOccurrence> get latestPlannedReminders => _latestPlannedReminders;

  Future<void> setMissedMealRemindersEnabled(bool enabled) async {
    _fallbackEnabled = enabled;
    final store = _prefsStore;
    if (store != null) {
      await store.setMissedMealRemindersEnabled(enabled);
    }
  }

  /// Computes upcoming unfed cutoff reminders for [household] and synchronizes
  /// native Android `AlarmManager` state when running on Android.
  Future<List<MealReminderOccurrence>> syncHouseholdReminders({
    required Household household,
    required DateTime now,
    required String memberName,
  }) async {
    final enabledOnDevice = missedMealRemindersEnabled;
    final planned = enabledOnDevice
        ? MealReminderPlanner.planNextReminders(household: household, now: now)
        : const <MealReminderOccurrence>[];
    _latestPlannedReminders = planned;

    if (isSupportedPlatform) {
      final payload = buildPlatformPayload(
        household: household,
        memberName: memberName,
        remindersEnabledOnDevice: enabledOnDevice,
      );
      try {
        final invoker = _platformInvoker;
        if (invoker != null) {
          await invoker('syncMealReminders', payload);
        } else {
          await _platformChannel.invokeMethod<bool>('syncMealReminders', payload);
        }
      } on MissingPluginException {
        // Ignored in unit/widget test environments.
      } on PlatformException {
        // Ignored if native alarm scheduler is unavailable.
      } on FlutterError {
        // Ignored in pure Dart unit tests where ServicesBinding is uninitialized.
      }
    }

    return planned;
  }

  /// Collects deduplicated regular-meal keys (`YYYY-MM-DD_windowId`), ignoring
  /// bonus scoops (`isExtraMeal: true`) and treats.
  static List<String> collectFedWindowKeys(Household household) {
    final keys = <String>{
      for (final meal in household.todayMeals.values)
        if (!meal.isExtraMeal) '${meal.windowDate}_${meal.effectiveWindowId}',
      if (household.lastFeeding != null && !household.lastFeeding!.isExtraMeal)
        '${household.lastFeeding!.windowDate}_${household.lastFeeding!.effectiveWindowId}',
    };
    final sorted = keys.toList()..sort();
    return List<String>.unmodifiable(sorted);
  }

  /// Builds the platform-channel payload persisted into Android
  /// `who_fed_snoop_reminder_prefs`.
  @visibleForTesting
  Map<String, Object?> buildPlatformPayload({
    required Household household,
    required String memberName,
    required bool remindersEnabledOnDevice,
  }) {
    final cleanMember = memberName.trim().isEmpty ? 'Someone' : memberName.trim();
    return <String, Object?>{
      'householdId': household.id,
      'petName': household.petName,
      'memberName': cleanMember,
      'scheduleJson': jsonEncode(household.schedule.toJson()),
      'fedWindowKeys': collectFedWindowKeys(household),
      'remindersEnabledOnDevice': remindersEnabledOnDevice,
      'useEmulator': _useEmulator,
    };
  }
}
