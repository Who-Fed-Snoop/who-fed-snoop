import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/services/meal_reminder_service.dart';
import 'package:who_fed_snoop/data/services/notification_prefs_store.dart';
import 'package:who_fed_snoop/data/services/widget_sync_service.dart';
import 'package:who_fed_snoop/domain/models/feeding_event.dart';
import 'package:who_fed_snoop/domain/models/household.dart';
import 'package:who_fed_snoop/domain/models/meal_window.dart';
import 'package:who_fed_snoop/ui/features/feeder/view_models/feeder_view_model.dart';

import '../helpers/controllable_household_repository.dart';

Household _buildReminderHousehold({
  required MealSchedule schedule,
  Map<String, FeedingEvent> todayMeals = const <String, FeedingEvent>{},
  FeedingEvent? lastFeeding,
}) {
  return Household(
    id: 'household_snoop_01',
    joinCode: 'SNOOP4',
    petName: 'Snoop',
    createdAt: DateTime(2026, 12, 1),
    schedule: schedule,
    members: <String, HouseholdMember>{
      'uid_keni': HouseholdMember(
        uid: 'uid_keni',
        name: 'Keni',
        joinedAt: DateTime(2026, 12, 1),
      ),
    },
    todayMeals: todayMeals,
    lastFeeding: lastFeeding,
  );
}

MealSchedule _reminderSchedule({
  bool breakfastReminder = true,
  int? breakfastHour = 9,
  int? breakfastMinute = 30,
  bool dinnerReminder = true,
  int? dinnerHour = 19,
  int? dinnerMinute = 30,
}) {
  return MealSchedule.fromWindows(<MealWindowConfig>[
    MealWindowConfig(
      id: 'breakfast',
      period: MealPeriod.breakfast,
      label: 'Breakfast',
      emoji: '🥣',
      startHour: 4,
      startMinute: 0,
      reminderEnabled: breakfastReminder,
      reminderHour: breakfastHour,
      reminderMinute: breakfastMinute,
    ),
    MealWindowConfig(
      id: 'dinner',
      period: MealPeriod.dinner,
      label: 'Dinner',
      emoji: '🍖',
      startHour: 14,
      startMinute: 0,
      reminderEnabled: dinnerReminder,
      reminderHour: dinnerHour,
      reminderMinute: dinnerMinute,
    ),
  ]);
}

void main() {
  group('MealWindowConfig reminder JSON & validation', () {
    test('omits unset reminder keys on legacy windows and round-trips configured reminders', () {
      const legacy = MealWindowConfig(
        id: 'breakfast',
        period: MealPeriod.breakfast,
        label: 'Breakfast',
        emoji: '🥣',
        startHour: 4,
      );
      final legacyJson = legacy.toJson();
      expect(legacyJson.containsKey('reminderEnabled'), isFalse);
      expect(legacyJson.containsKey('reminderHour'), isFalse);
      expect(MealWindowConfig.fromJson(legacyJson), equals(legacy));

      final withReminder = legacy.copyWith(
        reminderEnabled: true,
        reminderHour: 9,
        reminderMinute: 30,
      );
      final roundTripped = MealWindowConfig.fromJson(withReminder.toJson());
      expect(roundTripped, equals(withReminder));
      expect(roundTripped.hasActiveReminder, isTrue);
      expect(roundTripped.reminderMinutesOfDay, equals(9 * 60 + 30));

      // MealSchedule serializes reminders into sibling `reminders` map & omits them from 7-key `windows`.
      final schedule =
          _reminderSchedule(dinnerReminder: false, dinnerHour: null, dinnerMinute: null);
      final scheduleJson = schedule.toJson();
      final windowsJson = scheduleJson['windows']! as List<Object?>;
      expect((windowsJson[0]! as Map<String, Object?>).containsKey('reminderEnabled'), isFalse);
      expect(
          scheduleJson['reminders'],
          equals(<String, Object?>{
            'breakfast': <String, Object?>{'enabled': true, 'hour': 9, 'minute': 30},
          }));
      expect(MealSchedule.fromJson(scheduleJson), equals(schedule));

      // Unconfigured schedule omits `reminders` entirely.
      expect(const MealSchedule().toJson().containsKey('reminders'), isFalse);
    });

    test('MealSchedule.validate enforces circular span fits, wrap-around, and raw ranges', () {
      expect(_reminderSchedule().validate(), isNull);

      // Breakfast runs 4:00 AM -> 1:59 PM when Dinner is at 2:00 PM; 3:00 PM is invalid.
      expect(
        _reminderSchedule(breakfastHour: 15, breakfastMinute: 0).validate(),
        contains('Breakfast'),
      );

      // Wrap-around past midnight (12:30 AM) fits cleanly inside Dinner (2:00 PM -> 3:59 AM).
      expect(
        _reminderSchedule(dinnerHour: 0, dinnerMinute: 30).validate(),
        isNull,
      );

      // Single-window 24h schedule accepts any minute != startMinute.
      final single24h = MealSchedule.fromWindows(const <MealWindowConfig>[
        MealWindowConfig(
          id: 'all_day',
          period: MealPeriod.custom,
          label: 'Main Bowl',
          emoji: '🐾',
          startHour: 6,
          startMinute: 0,
          reminderEnabled: true,
          reminderHour: 5,
          reminderMinute: 45,
        ),
      ]);
      expect(single24h.validate(), isNull);

      // Disabled windows still reject out-of-range hour/minute for firestore.rules safety.
      final badDisabled = MealSchedule.fromWindows(const <MealWindowConfig>[
        MealWindowConfig(
          id: 'breakfast',
          period: MealPeriod.breakfast,
          label: 'Breakfast',
          emoji: '🥣',
          startHour: 4,
        ),
        MealWindowConfig(
          id: 'lunch',
          period: MealPeriod.lunch,
          label: 'Lunch',
          emoji: '🍲',
          startHour: 12,
          enabled: false,
          reminderEnabled: false,
          reminderHour: 24,
          reminderMinute: 0,
        ),
      ]);
      expect(badDisabled.validate(), contains('0 and 23'));
    });

    test('suggestReminderTime picks preset defaults or clamps inside narrow spans', () {
      const breakfast = MealWindowConfig(
        id: 'breakfast',
        period: MealPeriod.breakfast,
        label: 'Breakfast',
        emoji: '🥣',
        startHour: 4,
      );
      const earlyLunch = MealWindowConfig(
        id: 'lunch',
        period: MealPeriod.lunch,
        label: 'Early Lunch',
        emoji: '🍲',
        startHour: 6,
      );
      final narrowSuggested = MealReminderPlanner.suggestReminderTime(
        breakfast,
        const <MealWindowConfig>[breakfast, earlyLunch],
      );
      expect(narrowSuggested, equals((hour: 5, minute: 0)));

      final defaultSchedule = const MealSchedule().enabledWindows;
      expect(
        MealReminderPlanner.suggestReminderTime(defaultSchedule[0], defaultSchedule),
        equals((hour: 9, minute: 30)),
      );
      expect(
        MealReminderPlanner.suggestReminderTime(defaultSchedule[1], defaultSchedule),
        equals((hour: 19, minute: 30)),
      );
    });
  });

  group('MealReminderPlanner.planNextReminders', () {
    test('skips fed regular meals to tomorrow, keeps reminder on bonus scoops, and wraps overnight',
        () {
      final schedule = _reminderSchedule();
      final nowMorning = DateTime(2026, 12, 13, 8, 0);

      // Both unfed today -> both schedule today
      final bothUnfed = MealReminderPlanner.planNextReminders(
        household: _buildReminderHousehold(schedule: schedule),
        now: nowMorning,
      );
      expect(bothUnfed.length, equals(2));
      expect(bothUnfed[0].deterministicId, equals('2026-12-13_breakfast'));
      expect(bothUnfed[0].triggerAt, equals(DateTime(2026, 12, 13, 9, 30)));
      expect(bothUnfed[0].windowEndsAt, equals(DateTime(2026, 12, 13, 14, 0)));
      expect(bothUnfed[1].deterministicId, equals('2026-12-13_dinner'));

      // Breakfast bonus scoop does NOT cancel regular Breakfast reminder
      final bonusOnly = FeedingEvent(
        id: '2026-12-13_breakfast_extra_1',
        mealPeriod: MealPeriod.breakfast,
        windowId: 'breakfast',
        windowDate: '2026-12-13',
        fedByUid: 'uid_keni',
        fedByName: 'Keni',
        fedAt: DateTime(2026, 12, 13, 7, 15),
        isExtraMeal: true,
      );
      final afterBonus = MealReminderPlanner.planNextReminders(
        household: _buildReminderHousehold(
          schedule: schedule,
          lastFeeding: bonusOnly,
        ),
        now: nowMorning,
      );
      expect(afterBonus[0].deterministicId, equals('2026-12-13_breakfast'));

      // Regular Breakfast logged -> Breakfast pushes to Dec 14 9:30 AM
      final regularBreakfast = FeedingEvent(
        id: '2026-12-13_breakfast',
        mealPeriod: MealPeriod.breakfast,
        windowId: 'breakfast',
        windowDate: '2026-12-13',
        fedByUid: 'uid_ashley',
        fedByName: 'Ashley',
        fedAt: DateTime(2026, 12, 13, 8, 10),
        isExtraMeal: false,
      );
      final afterBreakfast = MealReminderPlanner.planNextReminders(
        household: _buildReminderHousehold(
          schedule: schedule,
          todayMeals: <String, FeedingEvent>{regularBreakfast.id: regularBreakfast},
          lastFeeding: regularBreakfast,
        ),
        now: nowMorning,
      );
      expect(afterBreakfast.map((e) => e.deterministicId).toList(), <String>[
        '2026-12-13_dinner',
        '2026-12-14_breakfast',
      ]);

      // Overnight wrap: Dinner reminder at 12:30 AM checked at 12:15 AM Dec 14 maps to Dec 13
      final overnightSchedule = _reminderSchedule(
        breakfastReminder: false,
        dinnerHour: 0,
        dinnerMinute: 30,
      );
      final overnight = MealReminderPlanner.planNextReminders(
        household: _buildReminderHousehold(schedule: overnightSchedule),
        now: DateTime(2026, 12, 14, 0, 15),
      );
      expect(overnight.single.deterministicId, equals('2026-12-13_dinner'));
      expect(overnight.single.triggerAt, equals(DateTime(2026, 12, 14, 0, 30)));
      expect(overnight.single.windowEndsAt, equals(DateTime(2026, 12, 14, 4, 0)));
    });
  });

  group('MealReminderService & FeederViewModel sync', () {
    test('persists local mute toggle and dispatches syncMealReminders payload cleanly', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final prefsStore = SharedPreferencesNotificationPrefsStore(prefs);
      expect(prefsStore.getMissedMealRemindersEnabled(), isTrue);

      final calls = <({String method, Map<String, Object?> args})>[];
      final reminderService = MealReminderService(
        prefsStore: prefsStore,
        isSupportedPlatformOverride: true,
        platformInvoker: (method, arguments) async {
          calls.add((
            method: method,
            args: Map<String, Object?>.from(arguments! as Map<Object?, Object?>),
          ));
          return true;
        },
      );

      final now = DateTime(2026, 12, 13, 8, 0);
      final repo = InMemoryHouseholdRepository(initialClock: now);
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        mealReminderService: reminderService,
        clock: () => now,
      );
      addTearDown(vm.dispose);

      await flushMicrotasks();
      expect(vm.supportsMissedMealReminders, isTrue);
      expect(vm.missedMealRemindersEnabled, isTrue);

      final saved = await vm.updateHouseholdSettings(schedule: _reminderSchedule());
      expect(saved, isTrue);
      await flushMicrotasks();

      expect(vm.plannedReminders.length, equals(2));
      expect(calls.last.method, equals('syncMealReminders'));
      expect(calls.last.args['memberName'], equals('Keni'));
      expect(calls.last.args['remindersEnabledOnDevice'], isTrue);

      await vm.markPetFed();
      await flushMicrotasks();
      expect(
        calls.last.args['fedWindowKeys'],
        contains('2026-12-13_breakfast'),
      );
      expect(
        vm.plannedReminders.map((e) => e.deterministicId).toList(),
        equals(<String>['2026-12-13_dinner', '2026-12-14_breakfast']),
      );

      // Muting reminders locally clears device alarms without editing household schedule
      await vm.setMissedMealRemindersEnabled(false);
      await flushMicrotasks();
      expect(prefsStore.getMissedMealRemindersEnabled(), isFalse);
      expect(vm.missedMealRemindersEnabled, isFalse);
      expect(vm.plannedReminders, isEmpty);
      expect(calls.last.args['remindersEnabledOnDevice'], isFalse);
      expect(vm.schedule.enabledWindows.every((w) => w.hasActiveReminder), isTrue);
    });
  });
}
