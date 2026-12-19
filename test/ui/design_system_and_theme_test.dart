import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/services/scoop_holder_store.dart';
import 'package:who_fed_snoop/data/services/theme_mode_store.dart';
import 'package:who_fed_snoop/data/services/widget_sync_service.dart';
import 'package:who_fed_snoop/domain/models/meal_window.dart';
import 'package:who_fed_snoop/domain/models/pet_avatar.dart';
import 'package:who_fed_snoop/main.dart';
import 'package:who_fed_snoop/ui/core/app_theme.dart';
import 'package:who_fed_snoop/ui/core/comic_celebration.dart';
import 'package:who_fed_snoop/ui/core/comic_pressable.dart';
import 'package:who_fed_snoop/ui/core/snoop_art.dart';
import 'package:who_fed_snoop/ui/core/snoop_loading_scaffold.dart';
import 'package:who_fed_snoop/ui/core/snoop_mascot.dart';
import 'package:who_fed_snoop/ui/features/feeder/view_models/feeder_view_model.dart';
import 'package:who_fed_snoop/ui/features/feeder/views/feeder_view.dart';
import 'package:who_fed_snoop/ui/features/feeder/widgets/sitter_care_notes_banner.dart';
import 'package:who_fed_snoop/ui/features/onboarding/views/onboarding_sheet.dart';
import 'package:who_fed_snoop/ui/features/settings/views/household_settings_sheet.dart';
import 'package:who_fed_snoop/ui/features/treats/views/treat_jar_card.dart';

void main() {
  group('ThemeModeStore & ThemeModeController', () {
    test('InMemoryThemeModeStore defaults to system and persists updates', () async {
      final store = InMemoryThemeModeStore();
      expect(store.getThemeMode(), ThemeMode.system);

      final controller = ThemeModeController(store);
      addTearDown(controller.dispose);
      await controller.setThemeMode(ThemeMode.dark);
      expect(controller.themeMode, ThemeMode.dark);
      expect(store.getThemeMode(), ThemeMode.dark);
    });

    test('SharedPreferencesThemeModeStore round-trips system/light/dark', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPreferencesThemeModeStore(prefs);
      expect(store.getThemeMode(), ThemeMode.system);

      await store.saveThemeMode(ThemeMode.dark);
      expect(store.getThemeMode(), ThemeMode.dark);

      await store.saveThemeMode(ThemeMode.light);
      expect(store.getThemeMode(), ThemeMode.light);
    });
  });

  group('SnoopMoodResolver & SnoopQuoteEngine', () {
    test('resolves hungry, fed, lateNightSleepy, and nfcBoop moods', () {
      const schedule = MealSchedule();
      expect(
        SnoopMoodResolver.resolve(
          isFed: false,
          now: DateTime(2026, 11, 8, 9, 30),
          schedule: schedule,
        ),
        SnoopMood.hungry,
      );
      expect(
        SnoopMoodResolver.resolve(
          isFed: false,
          now: DateTime(2026, 11, 8, 1, 30),
          schedule: schedule,
        ),
        SnoopMood.lateNightSleepy,
      );
      expect(
        SnoopMoodResolver.resolve(
          isFed: true,
          now: DateTime(2026, 11, 8, 9, 30),
          schedule: schedule,
        ),
        SnoopMood.fed,
      );
      expect(
        SnoopMoodResolver.resolve(
          isFed: true,
          now: DateTime(2026, 11, 8, 9, 30),
          schedule: schedule,
          recentNfcTap: true,
        ),
        SnoopMood.nfcBoop,
      );
    });

    test('rotates quotes deterministically across distinct dates', () {
      final quotes = <String>{
        for (var day = 1; day <= 20; day++)
          SnoopQuoteEngine.quoteFor(
            isFed: false,
            mood: SnoopMood.hungry,
            mealLabel: 'Dinner',
            windowDate: '2026-12-${day.toString().padLeft(2, '0')}',
            windowId: 'dinner',
          ),
      };
      expect(quotes.length, greaterThanOrEqualTo(3));

      final classic = SnoopQuoteEngine.quoteFor(
        isFed: false,
        mood: SnoopMood.hungry,
        mealLabel: 'Breakfast',
        windowDate: '2026-11-08',
        windowId: 'breakfast',
      );
      expect(
        classic,
        equals('I can hear the scoop from anywhere. Is it breakfast yet?'),
      );
    });
  });

  group('Design System Widgets & Dark Mode Layout', () {
    testWidgets('SnoopLoadingScaffold renders branded card safely under pumpAndSettle',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: const SnoopLoadingScaffold(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Waking up Snoop...'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ComicPressable and ComicCelebrationBurst settle cleanly',
        (WidgetTester tester) async {
      var tapCount = 0;
      var tick = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: Center(
                  child: ComicCelebrationBurst(
                    celebrationTick: tick,
                    child: ComicPressable(
                      onTap: () => setState(() {
                        tapCount++;
                        tick++;
                      }),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: const Text('Boop Snoop'),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Boop Snoop'));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(tapCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('PackHqAppearanceCard switches Auto -> Dark -> Light live and persists',
        (WidgetTester tester) async {
      final fixedNow = DateTime(2026, 11, 8, 9, 30);
      final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        scoopHolderStore: InMemoryScoopHolderStore(initialName: 'Keni'),
        clock: () => fixedNow,
      );
      addTearDown(vm.dispose);

      final themeStore = InMemoryThemeModeStore();
      final themeController = ThemeModeController(themeStore);
      addTearDown(themeController.dispose);

      await tester.pumpWidget(
        WhoFedSnoopApp(viewModel: vm, themeModeController: themeController),
      );
      await tester.pumpAndSettle();

      MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app().themeMode, ThemeMode.system);

      await tester.tap(find.byKey(FeederView.openPackHqButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(PackHqAppearanceCard.cardKey), findsOneWidget);
      await tester.ensureVisible(find.byKey(PackHqAppearanceCard.themeDarkChipKey));
      await tester.tap(find.byKey(PackHqAppearanceCard.themeDarkChipKey));
      await tester.pumpAndSettle();

      expect(themeController.themeMode, ThemeMode.dark);
      expect(themeStore.getThemeMode(), ThemeMode.dark);
      expect(app().themeMode, ThemeMode.dark);

      await tester.tap(find.byKey(PackHqAppearanceCard.themeLightChipKey));
      await tester.pumpAndSettle();

      expect(themeController.themeMode, ThemeMode.light);
      expect(themeStore.getThemeMode(), ThemeMode.light);
      expect(app().themeMode, ThemeMode.light);
    });

    testWidgets('Dark Mode renders zero overflow at 360x800 and 800x600 across views/modals',
        (WidgetTester tester) async {
      const sizes = <Size>[Size(360, 800), Size(800, 600)];
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final size in sizes) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        final fixedNow = DateTime(2026, 11, 8, 9, 30);
        final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
        final vm = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          scoopHolderStore: InMemoryScoopHolderStore(initialName: 'Keni'),
          clock: () => fixedNow,
        );
        addTearDown(vm.dispose);

        final themeController = ThemeModeController(
          InMemoryThemeModeStore(initialMode: ThemeMode.dark),
        );
        addTearDown(themeController.dispose);

        await tester.pumpWidget(
          WhoFedSnoopApp(viewModel: vm, themeModeController: themeController),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('today_meal_dots_strip')), findsOneWidget);
        expect(find.byKey(const Key('meal_dot_breakfast')), findsOneWidget);
        expect(find.byKey(const Key('meal_dot_dinner')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.byType(TreatJarCard),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.byType(TreatJarCard), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.byKey(FeederView.openScheduleButtonKey),
          -180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(FeederView.openScheduleButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(HouseholdSettingsSheet), findsOneWidget);
        expect(tester.takeException(), isNull);

        Navigator.of(tester.element(find.byType(HouseholdSettingsSheet))).pop();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(FeederView.openPackHqButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(OnboardingSheet), findsOneWidget);
        expect(tester.takeException(), isNull);

        Navigator.of(tester.element(find.byType(OnboardingSheet))).pop();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('TodayMealDotsStrip shows fed, active, and upcoming pills on multi-window schedule',
        (WidgetTester tester) async {
      final fixedNow = DateTime(2026, 11, 8, 12, 30);
      final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
      await repo.updateHouseholdSettings(
        householdId: InMemoryHouseholdRepository.defaultHouseholdId,
        requestingUid: InMemoryHouseholdRepository.keniUid,
        schedule: MealSchedule.fromWindows(const <MealWindowConfig>[
          MealWindowConfig(
            id: 'breakfast',
            period: MealPeriod.breakfast,
            label: 'Breakfast',
            emoji: '🥣',
            startHour: 6,
          ),
          MealWindowConfig(
            id: 'lunch',
            period: MealPeriod.lunch,
            label: 'Lunch',
            emoji: '🍲',
            startHour: 12,
          ),
          MealWindowConfig(
            id: 'dinner',
            period: MealPeriod.dinner,
            label: 'Dinner',
            emoji: '🍖',
            startHour: 18,
          ),
          MealWindowConfig(
            id: 'lateSnack',
            period: MealPeriod.lateSnack,
            label: 'Late Snack',
            emoji: '🌙',
            startHour: 21,
          ),
        ]),
      );

      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        scoopHolderStore: InMemoryScoopHolderStore(initialName: 'Keni'),
        clock: () => fixedNow,
      );
      addTearDown(vm.dispose);

      await tester.pumpWidget(WhoFedSnoopApp(viewModel: vm));
      await tester.pumpAndSettle();

      expect(find.text('🥣 Breakfast ⏳'), findsNothing);
      expect(find.text('🍲 Lunch ⏳'), findsOneWidget);
      expect(find.text('🍖 Dinner'), findsOneWidget);
      expect(find.text('🌙 Late Snack'), findsOneWidget);

      await tester.tap(find.byKey(FeederView.heroFeedButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('🍲 Lunch ✅'), findsOneWidget);

      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('Desktop/Web viewport (1280x900) centers main column to <=520px',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fixedNow = DateTime(2026, 11, 8, 9, 30);
      final vm = FeederViewModel(
        repository: InMemoryHouseholdRepository(initialClock: fixedNow),
        widgetSyncService: WidgetSyncService(),
        scoopHolderStore: InMemoryScoopHolderStore(initialName: 'Keni'),
        clock: () => fixedNow,
      );
      addTearDown(vm.dispose);

      await tester.pumpWidget(WhoFedSnoopApp(viewModel: vm));
      await tester.pumpAndSettle();

      final heroSize = tester.getSize(find.byType(HeroStatusAndFeedCard));
      expect(heroSize.width, lessThanOrEqualTo(520));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Mascot and care notes render cleanly at compact 360x640 Light and Dark',
        (WidgetTester tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;

      for (final mode in const <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: <Widget>[
                    SnoopMascotIllustration(
                      isFed: false,
                      mealLabel: 'Dinner',
                      petName: 'Mochi',
                      petAvatar: PetAvatar.cat,
                      isClassicSnoop: false,
                      compact: true,
                    ),
                    SizedBox(height: 12),
                    SitterCareNotesBanner(
                      petName: 'Mochi',
                      careNotes: 'Give 1 scoop dry food and fresh water.',
                      compact: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(SitterCareNotesBanner.bannerKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
