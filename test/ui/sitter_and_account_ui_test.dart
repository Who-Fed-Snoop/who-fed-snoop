import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/services/auth_account_service.dart';
import 'package:who_fed_snoop/data/services/meal_reminder_service.dart';
import 'package:who_fed_snoop/data/services/pack_session_store.dart';
import 'package:who_fed_snoop/data/services/scoop_holder_store.dart';
import 'package:who_fed_snoop/data/services/widget_sync_service.dart';
import 'package:who_fed_snoop/domain/models/deep_link_route.dart';
import 'package:who_fed_snoop/domain/models/pet_avatar.dart';
import 'package:who_fed_snoop/ui/core/app_theme.dart';
import 'package:who_fed_snoop/ui/core/comic_speech_bubble.dart';
import 'package:who_fed_snoop/ui/features/feeder/view_models/feeder_view_model.dart';
import 'package:who_fed_snoop/ui/features/feeder/widgets/home_widget_preview_card.dart';
import 'package:who_fed_snoop/ui/features/onboarding/views/onboarding_sheet.dart';

import '../helpers/onboarding_test_harness.dart';

Future<void> _mountPackHq(
  WidgetTester tester,
  FeederViewModel viewModel, {
  bool dark = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      home: OnboardingTestHostScreen(viewModel: viewModel),
    ),
  );
  await tester.pumpAndSettle();
  viewModel.cancelWindowTransitionTimer();
  await tester.tap(find.byKey(OnboardingTestHostScreen.openPackHqButtonKey));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'PackHqSitterPassCard creates, copies, rotates, and revokes a revocable /s/{token} pass',
    (WidgetTester tester) async {
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map<Object?, Object?>?)?['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final fixedNow = DateTime(2026, 11, 8, 9, 30);
      final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
      final pack = await repo.createHousehold(
        memberUid: 'uid_owner',
        memberName: 'Jordan',
        petName: 'Mochi',
        petAvatar: PetAvatar.cat,
      );
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        initialHouseholdId: pack.id,
        initialMemberUid: 'uid_owner',
        initialMemberName: 'Jordan',
        clock: () => fixedNow,
      );
      addTearDown(() {
        vm.dispose();
        repo.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: SingleChildScrollView(child: PackHqSitterPassCard(viewModel: vm))),
        ),
      );
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();

      await tester.tap(find.byKey(PackHqSitterPassCard.expiryChipKey('7d')));
      await tester.pump();
      await tester.tap(find.byKey(PackHqSitterPassCard.createButtonKey));
      await tester.pumpAndSettle();

      final firstPass = vm.activeSitterPass;
      expect(firstPass, isNotNull);
      expect(firstPass!.token.length, greaterThanOrEqualTo(12));
      expect(firstPass.expiresAt, isNotNull);

      await tester.tap(find.byKey(PackHqSitterPassCard.copyPassCardKey));
      await tester.pumpAndSettle();
      expect(copiedText, contains('/s/${firstPass.token}'));
      expect(find.byKey(PackHqSitterPassCard.copiedBannerKey), findsOneWidget);

      await tester.tap(find.byKey(PackHqSitterPassCard.rotateButtonKey));
      await tester.pumpAndSettle();
      expect(vm.activeSitterPass?.token, isNot(equals(firstPass.token)));

      await tester.tap(find.byKey(PackHqSitterPassCard.revokeButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(PackHqSitterPassCard.confirmRevokeButtonKey));
      await tester.pumpAndSettle();
      expect(vm.activeSitterPass, isNull);
    },
  );

  testWidgets(
    'PackHqSmartLinksSection omits static /s/{joinCode} card even when optional sitterUri is passed',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: PackHqSmartLinksSection(
              joinUri: WhofedsnoopDeepLink.buildJoinUri('SNOOP4'),
              sitterUri: WhofedsnoopDeepLink.buildSitterPassUri('SNOOP4'),
              onCopyLink: (_, __) {},
            ),
          ),
        ),
      );
      expect(find.text('Partner Invite Link'), findsOneWidget);
      expect(find.text('Dog Sitter Web Pass'), findsNothing);
    },
  );

  testWidgets(
    'OnboardingSheet in sitter mode shows active banner + care notes, hides member controls, masks joinCode, and leaves session',
    (WidgetTester tester) async {
      final fixedNow = DateTime(2026, 11, 8, 9, 30);
      final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
      final ownerPack = await repo.createHousehold(
        memberUid: 'uid_owner',
        memberName: 'Jordan',
        petName: 'Biscuit',
        petAvatar: PetAvatar.corgi,
        careNotes: 'Give half scoop with warm water.',
      );
      final pass = await repo.createOrRotateSitterPass(
        householdId: ownerPack.id,
        requestingUid: 'uid_owner',
        expiresIn: const Duration(days: 2),
      );
      final auth = InMemoryAuthAccountService(
        initialStatus: const AccountStatus(isSignedIn: true, uid: 'uid_sitter', isAnonymous: true),
      );
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: InMemoryPackSessionStore(),
        scoopHolderStore: InMemoryScoopHolderStore(),
        authAccountService: auth,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: 'uid_sitter',
        initialMemberName: 'Alex',
        clock: () => fixedNow,
      );
      addTearDown(() {
        vm.dispose();
        repo.dispose();
      });

      await vm.joinAsSitter(sitterToken: pass.token, sitterName: 'Alex');
      await _mountPackHq(tester, vm);

      expect(vm.isSitterMode, isTrue);
      expect(find.byKey(PackHqSitterModeBanner.bannerKey), findsOneWidget);
      expect(find.text('Dog Sitter Pass Active'), findsOneWidget);
      expect(find.textContaining('Give half scoop with warm water.'), findsOneWidget);
      expect(find.textContaining(ownerPack.joinCode), findsNothing);
      expect(find.byKey(OnboardingSheet.scoopHolderCardKey), findsNothing);
      expect(find.byKey(OnboardingSheet.scheduleSettingsCardKey), findsNothing);
      expect(find.byKey(OnboardingSheet.nfcWriterCardKey), findsNothing);
      expect(find.byKey(PackHqSitterPassCard.cardKey), findsNothing);
      expect(find.text('Partner Invite Link'), findsNothing);
      expect(find.byType(SnoopTraitBadges), findsNothing);
      expect(find.byKey(OnboardingSheet.petProfileSummaryKey), findsOneWidget);

      await tester.tap(find.byKey(PackHqSitterModeBanner.leaveButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingSheet), findsNothing);
      expect(vm.isWelcomeMode, isTrue);
    },
  );

  testWidgets(
    'OnboardingSheet hides HomeWidgetPreviewCard on non-Android platforms and hides SnoopTraitBadges on non-Snoop packs',
    (WidgetTester tester) async {
      final originalPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final repo = InMemoryHouseholdRepository(initialClock: DateTime(2026, 11, 8, 9, 30));
        final pack = await repo.createHousehold(
          memberUid: 'uid_maya',
          memberName: 'Maya',
          petName: 'Mochi',
          petAvatar: PetAvatar.cat,
          petSubtitle: 'Calico Chaos',
          careNotes: 'Wet food at 6pm.',
        );
        final vm = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          initialHouseholdId: pack.id,
          initialMemberUid: 'uid_maya',
          initialMemberName: 'Maya',
          clock: () => DateTime(2026, 11, 8, 9, 30),
        );
        addTearDown(() {
          vm.dispose();
          repo.dispose();
        });

        await _mountPackHq(tester, vm);
        expect(find.byType(HomeWidgetPreviewCard), findsNothing);
        expect(find.byType(SnoopTraitBadges), findsNothing);
        expect(find.byKey(OnboardingSheet.petProfileSummaryKey), findsOneWidget);
        expect(find.textContaining('Calico Chaos'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = originalPlatform;
      }
    },
  );

  testWidgets(
    'PackHqAccountCard handles Demo exit, Google config error + link, Leave Pack, and Delete Account at 360x640 Dark',
    (WidgetTester tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;

      final repo = InMemoryHouseholdRepository(initialClock: DateTime(2026, 11, 8, 9, 30));
      final auth = InMemoryAuthAccountService(
        initialStatus: const AccountStatus(isSignedIn: true, uid: 'uid_owner', isAnonymous: true),
        requiresConfigMessage: 'OAuth SHA-1 missing.',
      );
      final pack = await repo.createHousehold(
        memberUid: 'uid_owner',
        memberName: 'Jordan',
        petName: 'Biscuit',
        petAvatar: PetAvatar.retriever,
      );
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: InMemoryPackSessionStore(),
        scoopHolderStore: InMemoryScoopHolderStore(),
        authAccountService: auth,
        mealReminderService: MealReminderService(isSupportedPlatformOverride: false),
        initialHouseholdId: pack.id,
        initialMemberUid: 'uid_owner',
        initialMemberName: 'Jordan',
        clock: () => DateTime(2026, 11, 8, 9, 30),
      );
      addTearDown(() {
        vm.dispose();
        repo.dispose();
      });

      await _mountPackHq(tester, vm, dark: true);
      expect(tester.takeException(), isNull);

      final googleBtn = find.byKey(PackHqAccountCard.googleSignInButtonKey);
      await tester.ensureVisible(googleBtn);
      await tester.tap(googleBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('OAuth SHA-1 missing.'), findsOneWidget);
      expect(find.text('Sign in with Apple coming in iOS v1.0'), findsOneWidget);

      auth.requiresConfigMessage = null;
      await tester.tap(googleBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(PackHqAccountCard.googleLinkedBadgeKey), findsOneWidget);
      expect(find.text('pack@whofedsnoop.com'), findsOneWidget);

      // Verify Delete Account confirmation dialog returns to Welcome mode
      final deleteBtn = find.byKey(PackHqAccountCard.deleteAccountButtonKey);
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(PackHqAccountCard.confirmDeleteButtonKey));
      await tester.pumpAndSettle();
      expect(
        vm.isWelcomeMode,
        isTrue,
        reason: 'busy=${vm.isAccountBusy}, err=${vm.errorMessage}, deleteCalls=${auth.deleteCalls}',
      );
      expect(auth.deleteCalls, equals(1));

      // Enter Demo Mode and verify Demo card exits back to Welcome
      await vm.enterDemoMode();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: PackHqAccountCard(viewModel: vm)),
        ),
      );
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();
      expect(find.byKey(PackHqAccountCard.demoCardKey), findsOneWidget);
      await tester.tap(find.byKey(PackHqAccountCard.exitDemoButtonKey));
      await tester.pumpAndSettle();
      expect(vm.isDemoMode, isFalse);
      expect(vm.isWelcomeMode, isTrue);
    },
  );

  testWidgets(
    'PackHqAccountCard Leave Pack confirmation dialog leaves active pack and returns to Welcome',
    (WidgetTester tester) async {
      final repo = InMemoryHouseholdRepository(initialClock: DateTime(2026, 11, 8, 9, 30));
      final pack = await repo.createHousehold(
        memberUid: 'uid_owner',
        memberName: 'Jordan',
        petName: 'Biscuit',
        petAvatar: PetAvatar.retriever,
      );
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: InMemoryPackSessionStore(),
        mealReminderService: MealReminderService(isSupportedPlatformOverride: false),
        initialHouseholdId: pack.id,
        initialMemberUid: 'uid_owner',
        initialMemberName: 'Jordan',
        clock: () => DateTime(2026, 11, 8, 9, 30),
      );
      addTearDown(() {
        vm.dispose();
        repo.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: PackHqAccountCard(viewModel: vm)),
        ),
      );
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();

      await tester.tap(find.byKey(PackHqAccountCard.leavePackButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(PackHqAccountCard.confirmLeaveButtonKey));
      await tester.pumpAndSettle();
      expect(vm.isWelcomeMode, isTrue);
      expect(vm.household, isNull);
    },
  );
}
