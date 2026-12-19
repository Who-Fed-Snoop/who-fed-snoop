import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/services/pack_session_store.dart';
import 'package:who_fed_snoop/data/services/scoop_holder_store.dart';
import 'package:who_fed_snoop/data/services/widget_sync_service.dart';
import 'package:who_fed_snoop/domain/models/pet_avatar.dart';
import 'package:who_fed_snoop/domain/models/treat_event.dart';
import 'package:who_fed_snoop/main.dart';
import 'package:who_fed_snoop/ui/features/feeder/view_models/feeder_view_model.dart';
import 'package:who_fed_snoop/ui/features/feeder/views/feeder_view.dart';
import 'package:who_fed_snoop/ui/features/feeder/widgets/sitter_care_notes_banner.dart';
import 'package:who_fed_snoop/ui/features/onboarding/views/scoop_holder_prompt_dialog.dart';
import 'package:who_fed_snoop/ui/features/onboarding/views/welcome_pack_screen.dart';
import 'package:who_fed_snoop/ui/features/settings/views/household_settings_sheet.dart';
import 'package:who_fed_snoop/ui/features/treats/views/treat_jar_card.dart';

import '../helpers/controllable_household_repository.dart';

void main() {
  Future<void> bringIntoView(WidgetTester tester, Finder target) async {
    final scrollableFinder = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    if (target.evaluate().isEmpty && scrollableFinder.evaluate().isNotEmpty) {
      final state = tester.state<ScrollableState>(scrollableFinder.first);
      if (state.position.pixels > 0) {
        state.position.jumpTo(0);
        await tester.pump();
      }
      if (target.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          target,
          160,
          scrollable: scrollableFinder.first,
        );
      }
    }
    await tester.ensureVisible(target);
    await tester.pump();
  }

  testWidgets(
    'TreatJarCard logs treats orthogonally to meals, triggers Chonk Alert over limit, and stacks LIFO Undo with meals',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fixedNow = DateTime(2026, 11, 8, 9, 30); // Breakfast window
      final repository = InMemoryHouseholdRepository(initialClock: fixedNow);
      final widgetSyncService = WidgetSyncService();
      final viewModel = FeederViewModel(
        repository: repository,
        widgetSyncService: widgetSyncService,
        clock: () => fixedNow,
      );
      addTearDown(viewModel.dispose);

      await tester.pumpWidget(WhoFedSnoopApp(viewModel: viewModel));
      await tester.pumpAndSettle();

      // Lower daily treat limit to 2 after initial household stream loads so we can test Chonk Alert cleanly
      await viewModel.updateHouseholdSettings(dailyTreatLimit: 2);
      await tester.pump();

      // 1. Logging a treat while unfed NEVER marks Breakfast as Fed!
      final trainingChip = find.byKey(
        TreatJarCard.presetChipKey(TreatPreset.trainingTreat),
      );
      await bringIntoView(tester, trainingChip);
      await tester.tap(trainingChip);
      await tester.pump();

      expect(viewModel.isCurrentWindowFed, isFalse);
      expect(find.textContaining('1 / 2 TREATS'), findsOneWidget);

      // Undo that first treat so we start clean for stacked Meal + Treat LIFO Undo
      final undoBtn = find.byKey(FeederView.undoFeedButtonKey);
      await bringIntoView(tester, undoBtn);
      await tester.tap(undoBtn);
      await tester.pump();
      expect(viewModel.todayTreatCount, equals(0));
      expect(viewModel.canUndo, isFalse);

      // 2. Log Breakfast meal, then immediately log PB Kong treat -> LIFO Undo stack!
      final heroBtn = find.byKey(FeederView.heroFeedButtonKey);
      await bringIntoView(tester, heroBtn);
      await tester.tap(heroBtn);
      await tester.pump();
      expect(find.text('✅ Snoop is Fed!'), findsOneWidget);
      expect(find.textContaining('🥣 Logged Breakfast!'), findsOneWidget);

      final pbKongChip = find.byKey(
        TreatJarCard.presetChipKey(TreatPreset.peanutButterKong),
      );
      await bringIntoView(tester, pbKongChip);
      await tester.tap(pbKongChip);
      await tester.pump();

      // Top of Undo stack is PB Kong (+1 more for Breakfast underneath)
      await bringIntoView(tester, undoBtn);
      expect(find.textContaining('🥜 Logged PB Kong!'), findsOneWidget);
      expect(find.textContaining('(+1 more)'), findsOneWidget);
      expect(viewModel.isCurrentWindowFed, isTrue);
      expect(viewModel.todayTreatCount, equals(1));

      // First tap on Undo reverts ONLY PB Kong treat; Breakfast stays Fed and surfaces next!
      await tester.tap(undoBtn);
      await tester.pump();

      expect(viewModel.todayTreatCount, equals(0));
      expect(viewModel.isCurrentWindowFed, isTrue);
      expect(find.textContaining('🥣 Logged Breakfast!'), findsOneWidget);

      // Second tap on Undo reverts Breakfast meal back to Hungry!
      await tester.tap(undoBtn);
      await tester.pump();
      expect(viewModel.isCurrentWindowFed, isFalse);
      expect(viewModel.canUndo, isFalse);
      await bringIntoView(tester, heroBtn);
      expect(find.text('Snoop needs Breakfast'), findsOneWidget);

      // 3. Exceed dailyTreatLimit (3 > 2) -> soft Chonk Alert banner appears without blocking
      await bringIntoView(tester, trainingChip);
      await tester.tap(trainingChip);
      await tester.pump();
      await bringIntoView(tester, trainingChip);
      await tester.tap(trainingChip);
      await tester.pump();
      expect(find.byKey(TreatJarCard.overLimitBannerKey), findsNothing);

      await bringIntoView(tester, trainingChip);
      await tester.tap(trainingChip);
      await tester.pump();
      await bringIntoView(
        tester,
        find.byKey(TreatJarCard.overLimitBannerKey),
      );
      expect(find.byKey(TreatJarCard.overLimitBannerKey), findsOneWidget);
      expect(find.textContaining('CHONK ALERT!'), findsOneWidget);

      // Clear 10s Undo countdown before teardown
      await tester.pump(const Duration(seconds: 10));
    },
  );

  testWidgets(
    '7-Day Belly Log filters Meals vs Treats, ErrorBanner dismisses cleanly, and rich states fit 360x800 & 412x915 without overflow',
    (WidgetTester tester) async {
      const sizes = <Size>[Size(360, 800), Size(412, 915)];

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final size in sizes) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        final fixedNow = DateTime(2026, 11, 8, 9, 30);
        final repository = InMemoryHouseholdRepository(initialClock: fixedNow);
        final widgetSyncService = WidgetSyncService();
        final viewModel = FeederViewModel(
          repository: repository,
          widgetSyncService: widgetSyncService,
          clock: () => fixedNow,
        );
        addTearDown(viewModel.dispose);

        await tester.pumpWidget(
          WhoFedSnoopApp(key: ValueKey<Size>(size), viewModel: viewModel),
        );
        await tester.pumpAndSettle();
        await viewModel.updateHouseholdSettings(dailyTreatLimit: 1);
        await tester.pump();

        // Log a meal + 2 treats, then trigger an error so Fed card + Undo bar + Chonk Alert + ErrorBanner render simultaneously!
        final heroBtn = find.byKey(FeederView.heroFeedButtonKey);
        await bringIntoView(tester, heroBtn);
        await tester.tap(heroBtn);
        await tester.pump();

        final biscuitChip = find.byKey(
          TreatJarCard.presetChipKey(TreatPreset.crunchyBiscuit),
        );
        await bringIntoView(tester, biscuitChip);
        await tester.tap(biscuitChip);
        await tester.pump();
        await bringIntoView(tester, biscuitChip);
        await tester.tap(biscuitChip);
        await tester.pump();
        expect(find.byKey(TreatJarCard.overLimitBannerKey), findsOneWidget);

        // Trigger an error via mismatched widget feed household ID -> ErrorBanner renders & dismisses cleanly
        await viewModel.handleWidgetFeedAction('unknown_household_99');
        await tester.pump();
        final dismissErrBtn = find.byKey(FeederView.dismissErrorButtonKey);
        await bringIntoView(tester, dismissErrBtn);
        expect(find.byKey(FeederView.errorBannerKey), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(dismissErrBtn);
        await tester.pump();
        expect(find.byKey(FeederView.errorBannerKey), findsNothing);
        expect(viewModel.errorMessage, isNull);

        // Expand 7-Day Belly Log and verify All / Meals / Treats filter chips
        final historyToggle = find.byKey(FeederView.toggleHistoryButtonKey);
        await bringIntoView(tester, historyToggle);
        await tester.tap(historyToggle);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final allFilter = find.byKey(FeederView.historyFilterAllKey);
        await bringIntoView(tester, allFilter);

        expect(find.textContaining('Today (2026-11-08)'), findsOneWidget);
        expect(
          find.textContaining('Keni fed Snoop Breakfast'),
          findsWidgets,
        );
        expect(
          find.textContaining('Keni gave Snoop Crunchy Biscuit'),
          findsWidgets,
        );

        // Filter to Meals only -> treat history cards hide, meal cards (today + seeded yesterday) stay
        final mealsFilter = find.byKey(FeederView.historyFilterMealsKey);
        await bringIntoView(tester, mealsFilter);
        await tester.tap(mealsFilter);
        await tester.pump();
        expect(
          find.text('Keni gave Snoop Crunchy Biscuit'),
          findsNothing,
        );
        expect(
          find.text('Keni fed Snoop Breakfast'),
          findsNWidgets(2),
        );
        expect(find.textContaining('Yesterday (2026-11-07)'), findsOneWidget);

        // Filter to Treats only -> meal history cards hide, treat cards show
        final treatsFilter = find.byKey(FeederView.historyFilterTreatsKey);
        await bringIntoView(tester, treatsFilter);
        await tester.tap(treatsFilter);
        await tester.pump();
        expect(find.text('Keni fed Snoop Breakfast'), findsNothing);
        expect(
          find.text('Keni gave Snoop Crunchy Biscuit'),
          findsNWidgets(2),
        );

        // Filter back to All
        await bringIntoView(tester, allFilter);
        await tester.tap(allFilter);
        await tester.pump();
        expect(find.text('Keni fed Snoop Breakfast'), findsNWidgets(2));
        expect(
          find.text('Keni gave Snoop Crunchy Biscuit'),
          findsNWidgets(2),
        );
        expect(tester.takeException(), isNull);

        // Drain 10s Undo timer cleanly before next iteration / teardown
        await tester.pump(const Duration(seconds: 10));
      }
    },
  );

  testWidgets(
    'Unbound device prompts "Who holds this phone?" once, persists Ashley across cold restart, and renders cleanly at 360x640 & 360x800',
    (WidgetTester tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Test prompt validation + overflow at compact height <680 (360x640) and 360x800
      for (final size in const <Size>[Size(360, 640), Size(360, 800)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final store = SharedPreferencesScoopHolderStore(prefs);
        final fixedNow = DateTime(2026, 11, 8, 9, 30);
        final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
        addTearDown(repo.dispose);

        final vm1 = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          scoopHolderStore: store,
          clock: () => fixedNow,
        );
        addTearDown(vm1.dispose);

        await tester.pumpWidget(
          WhoFedSnoopApp(key: ValueKey<String>('cold_1_$size'), viewModel: vm1),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Prompt appears once on unbound device
        expect(find.byKey(ScoopHolderPromptDialog.dialogKey), findsOneWidget);
        expect(find.text('Who holds this phone?'), findsOneWidget);

        // Empty custom submit shows inline validation error without overflow
        await tester.tap(find.byKey(ScoopHolderPromptDialog.customSubmitButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(ScoopHolderPromptDialog.errorTextKey), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Ashley taps "🐾 Ashley" -> binds device & closes prompt cleanly
        await tester.tap(find.byKey(ScoopHolderPromptDialog.ashleyButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(ScoopHolderPromptDialog.dialogKey), findsNothing);
        expect(vm1.isDeviceBound, isTrue);
        expect(vm1.currentMemberName, equals('Ashley'));
        expect(find.textContaining('1 tap logs as Ashley'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Cold restart with a fresh ViewModel reading the same SharedPreferences
        final storeAfterRestart = SharedPreferencesScoopHolderStore(prefs);
        final vm2 = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          scoopHolderStore: storeAfterRestart,
          clock: () => fixedNow,
        );
        addTearDown(vm2.dispose);

        await tester.pumpWidget(
          WhoFedSnoopApp(key: ValueKey<String>('cold_2_$size'), viewModel: vm2),
        );
        await tester.pumpAndSettle();

        // Never re-prompts on bound cold start, and keeps Ashley as active Scoop Holder
        expect(find.byKey(ScoopHolderPromptDialog.dialogKey), findsNothing);
        expect(vm2.currentMemberName, equals('Ashley'));
        expect(find.textContaining('1 tap logs as Ashley'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Scrolled Dental Chew permission-denied stays visible via pinned ErrorBanner + SnackBar, CustomTreatSheet & ScoopHolderPrompt stay open on error, and history/startup errors recover',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fixedNow = DateTime(2026, 11, 8, 9, 30);
      final inner = InMemoryHouseholdRepository(initialClock: fixedNow);
      final controlled = ControllableHouseholdRepository(inner)
        ..logTreatError = StateError('[cloud_firestore/permission-denied] denied')
        ..recentHistoryGate = Completer<void>();
      addTearDown(inner.dispose);

      final vm = FeederViewModel(
        repository: controlled,
        widgetSyncService: WidgetSyncService(),
        clock: () => fixedNow,
      );
      addTearDown(vm.dispose);

      await tester.pumpWidget(WhoFedSnoopApp(viewModel: vm));
      await tester.pumpAndSettle();

      // 1. Scroll down to TreatJarCard and tap Dental Chew when gated -> finite 'Logging...' state,
      // then failure shows pinned ErrorBanner + SnackBar WITHOUT scrolling back up!
      controlled.logTreatGate = Completer<void>();
      final dentalChip = find.byKey(
        TreatJarCard.presetChipKey(TreatPreset.dentalChew),
      );
      await bringIntoView(tester, dentalChip);
      await tester.tap(dentalChip);
      await tester.pump();
      expect(find.text('Logging...'), findsOneWidget);

      controlled.logTreatGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(FeederView.errorBannerKey), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.textContaining('Permission denied'), findsWidgets);

      // Dismiss ErrorBanner cleanly
      await tester.tap(find.byKey(FeederView.dismissErrorButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(FeederView.errorBannerKey), findsNothing);

      // 2. CustomTreatSheet keeps sheet open + preserves input on repository failure
      controlled.logTreatGate = null;
      final customBtn = find.byKey(TreatJarCard.customTreatButtonKey);
      await bringIntoView(tester, customBtn);
      await tester.tap(customBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(CustomTreatSheet.labelFieldKey),
        'Salmon Jerky',
      );
      final submitCustom = find.byKey(CustomTreatSheet.submitButtonKey);
      await tester.ensureVisible(submitCustom);
      await tester.tap(submitCustom);
      await tester.pumpAndSettle();

      expect(find.byType(CustomTreatSheet), findsOneWidget);
      expect(find.textContaining('Permission denied'), findsOneWidget);
      expect(find.text('Salmon Jerky'), findsOneWidget);
      expect(vm.errorMessage, isNull);
      Navigator.of(tester.element(find.byType(CustomTreatSheet))).pop();
      await tester.pumpAndSettle();

      // 3. RecentHistorySection shows finite loading card while streams are pending
      final toggleHistory = find.byKey(FeederView.toggleHistoryButtonKey);
      await bringIntoView(tester, toggleHistory);
      await tester.tap(toggleHistory);
      await tester.pumpAndSettle();
      expect(find.byKey(RecentHistorySection.loadingCardKey), findsOneWidget);

      controlled.recentHistoryGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(RecentHistorySection.loadingCardKey), findsNothing);

      // 4. Startup household == null error renders ErrorBanner + Retry and recovers on retry
      final startupRepo = ControllableHouseholdRepository(inner)
        ..watchHouseholdError = StateError('[cloud_firestore/permission-denied] denied');
      final vmStartup = FeederViewModel(
        repository: startupRepo,
        widgetSyncService: WidgetSyncService(),
        clock: () => fixedNow,
      );
      addTearDown(vmStartup.dispose);

      await tester.pumpWidget(
        WhoFedSnoopApp(key: const ValueKey<String>('startup_err'), viewModel: vmStartup),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(FeederView.errorBannerKey), findsOneWidget);
      expect(find.byKey(FeederView.retryHouseholdButtonKey), findsOneWidget);

      startupRepo.watchHouseholdError = null;
      await tester.tap(find.byKey(FeederView.retryHouseholdButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('Snoop needs Breakfast'), findsOneWidget);
    },
  );

  testWidgets(
    'FeederView switches Welcome -> Demo Mode banner -> Welcome, shows sitter care notes + guards treat deletes, and saves/clears profile fields',
    (WidgetTester tester) async {
      final fixedNow = DateTime(2026, 11, 8, 9, 30);
      final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
      addTearDown(repo.dispose);

      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: InMemoryPackSessionStore(),
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: 'uid_owner',
        initialMemberName: 'Jordan',
        clock: () => fixedNow,
      );
      addTearDown(vm.dispose);

      // 1. WelcomePackScreen renders when isWelcomeMode && household == null
      await tester.pumpWidget(WhoFedSnoopApp(viewModel: vm));
      await tester.pumpAndSettle();
      expect(find.byKey(WelcomePackScreen.screenKey), findsOneWidget);

      // 2. Demo Mode banner renders and exits cleanly back to WelcomePackScreen
      await tester.ensureVisible(find.byKey(WelcomePackScreen.tryDemoButtonKey));
      await tester.tap(find.byKey(WelcomePackScreen.tryDemoButtonKey));
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();
      expect(find.byKey(FeederView.demoModeBannerKey), findsOneWidget);
      expect(find.text('Demo Mode — logs stay on this device'), findsOneWidget);
      expect(find.textContaining('• Demo'), findsOneWidget);

      await tester.tap(find.byKey(FeederView.startRealPackButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(WelcomePackScreen.screenKey), findsOneWidget);

      // 3. Create a pack with care notes, clear optional fields via HouseholdSettingsSheet
      final pack = await repo.createHousehold(
        memberUid: 'uid_owner',
        memberName: 'Jordan',
        petName: 'Mochi',
        petAvatar: PetAvatar.cat,
        petSubtitle: 'Calico Chaos',
        weightLbs: 11,
        careNotes: 'Warm water in wet food.',
      );
      final ownerTreat = await repo.logTreat(
        householdId: pack.id,
        givenByUid: 'uid_owner',
        givenByName: 'Jordan',
        preset: TreatPreset.trainingTreat,
        now: fixedNow,
      );
      final pass = await repo.createOrRotateSitterPass(
        householdId: pack.id,
        requestingUid: 'uid_owner',
        expiresIn: const Duration(days: 2),
      );
      await vm.switchHouseholdById(pack.id);
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();

      // Non-Snoop Cat pack renders decoupled quotes (never classic Snoop '90 lb'/'doodle' copy)
      expect(find.textContaining('90 lb'), findsNothing);
      expect(find.textContaining('89.9 lb'), findsNothing);
      expect(find.textContaining('doodle'), findsNothing);

      await tester.tap(find.byKey(FeederView.openScheduleButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(HouseholdSettingsSheet.petProfileCardKey), findsOneWidget);
      await tester.enterText(find.byKey(HouseholdSettingsSheet.petSubtitleFieldKey), '');
      await tester.enterText(find.byKey(HouseholdSettingsSheet.weightLbsFieldKey), '');
      final saveBtn = find.byKey(HouseholdSettingsSheet.saveButtonKey);
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();
      expect(vm.household?.petSubtitle, isNull);
      expect(vm.household?.weightLbs, isNull);

      // 4. Sitter mode shows VIP SITTER + SitterCareNotesBanner, hides schedule, guards treat delete
      final sitterVm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: InMemoryPackSessionStore(),
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: 'uid_sitter',
        initialMemberName: 'Alex',
        clock: () => fixedNow,
      );
      addTearDown(sitterVm.dispose);
      await sitterVm.joinAsSitter(sitterToken: pass.token, sitterName: 'Alex');
      await tester.pumpWidget(
        WhoFedSnoopApp(key: const ValueKey<String>('sitter_host'), viewModel: sitterVm),
      );
      await tester.pumpAndSettle();
      sitterVm.cancelWindowTransitionTimer();

      expect(find.text('VIP SITTER'), findsOneWidget);
      expect(find.byKey(SitterCareNotesBanner.bannerKey), findsOneWidget);
      expect(find.textContaining('Warm water in wet food.'), findsOneWidget);
      expect(find.byKey(FeederView.openScheduleButtonKey), findsNothing);

      final drawerToggle = find.byKey(TreatJarCard.drawerToggleKey);
      await bringIntoView(tester, drawerToggle);
      await tester.tap(drawerToggle);
      await tester.pumpAndSettle();
      final deleteOwnerTreatBtn = find.byKey(TreatJarCard.deleteTreatButtonKey(ownerTreat.id));
      await bringIntoView(tester, deleteOwnerTreatBtn);
      await tester.tap(deleteOwnerTreatBtn);
      await tester.pumpAndSettle();
      expect(sitterVm.todayTreats.any((t) => t.id == ownerTreat.id), isTrue);
    },
  );
}
