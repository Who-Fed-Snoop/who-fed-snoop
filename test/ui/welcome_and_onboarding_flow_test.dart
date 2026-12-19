import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/services/auth_account_service.dart';
import 'package:who_fed_snoop/data/services/pack_session_store.dart';
import 'package:who_fed_snoop/data/services/scoop_holder_store.dart';
import 'package:who_fed_snoop/data/services/widget_sync_service.dart';
import 'package:who_fed_snoop/domain/models/pet_avatar.dart';
import 'package:who_fed_snoop/ui/core/app_theme.dart';
import 'package:who_fed_snoop/ui/features/feeder/view_models/feeder_view_model.dart';
import 'package:who_fed_snoop/ui/features/onboarding/views/onboarding_sheet.dart';
import 'package:who_fed_snoop/ui/features/onboarding/views/scoop_holder_prompt_dialog.dart';
import 'package:who_fed_snoop/ui/features/onboarding/views/welcome_pack_screen.dart';

FeederViewModel _createWelcomeVm({
  InMemoryHouseholdRepository? repo,
  InMemoryAuthAccountService? auth,
  String? bootstrapError,
}) {
  final vm = FeederViewModel(
    repository: repo ?? InMemoryHouseholdRepository(),
    widgetSyncService: WidgetSyncService(),
    packSessionStore: InMemoryPackSessionStore(),
    authAccountService: auth ?? InMemoryAuthAccountService(),
    startOnWelcome: true,
    initialHouseholdId: '',
    initialMemberUid: '',
    initialMemberName: '',
    bootstrapError: bootstrapError,
    clock: () => DateTime(2026, 11, 8, 9, 30),
  );
  vm.cancelWindowTransitionTimer();
  return vm;
}

Widget _wrapApp(Widget child, {bool dark = false}) {
  return MaterialApp(
    theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
    home: child,
  );
}

void main() {
  testWidgets(
    'WelcomePackScreen renders cleanly in Light/Dark at 360x640, 360x800, and 1280x800 with 0 auth calls',
    (WidgetTester tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final auth = InMemoryAuthAccountService();
      final vm = _createWelcomeVm(auth: auth);
      addTearDown(vm.dispose);

      for (final scenario in const <(Size, bool)>[
        (Size(360, 640), false),
        (Size(360, 800), true),
        (Size(1280, 800), false),
      ]) {
        tester.view.physicalSize = scenario.$1;
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(_wrapApp(WelcomePackScreen(viewModel: vm), dark: scenario.$2));
        await tester.pumpAndSettle();

        expect(find.byKey(WelcomePackScreen.screenKey), findsOneWidget);
        expect(find.text('Who Fed Snoop?'), findsOneWidget);
        expect(find.byKey(WelcomePackScreen.modeStartTabKey), findsOneWidget);
        expect(find.byKey(WelcomePackScreen.modeJoinTabKey), findsOneWidget);
        expect(find.byKey(WelcomePackScreen.googleRestoreButtonKey), findsOneWidget);
        expect(find.byKey(WelcomePackScreen.tryDemoButtonKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      final cardWidth = tester.getSize(find.byKey(WelcomePackFormCard.cardKey)).width;
      expect(cardWidth, lessThanOrEqualTo(520));
      expect(auth.ensureSignedInCalls, equals(0));
    },
  );

  testWidgets(
    'Start My Pet\'s Pack validates fields, selects PetAvatar, and creates non-Snoop pack',
    (WidgetTester tester) async {
      final auth = InMemoryAuthAccountService(anonymousUid: 'uid_maya');
      final repo = InMemoryHouseholdRepository(initialClock: DateTime(2026, 11, 8, 9, 30));
      final vm = _createWelcomeVm(repo: repo, auth: auth);
      addTearDown(() {
        vm.dispose();
        repo.dispose();
      });

      await tester.pumpWidget(_wrapApp(WelcomePackScreen(viewModel: vm)));
      await tester.pumpAndSettle();

      // Empty submit displays inline validation error without calling auth
      await tester.ensureVisible(find.byKey(WelcomePackScreen.submitButtonKey));
      await tester.tap(find.byKey(WelcomePackScreen.submitButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(WelcomePackScreen.formErrorBannerKey), findsOneWidget);
      expect(auth.ensureSignedInCalls, equals(0));

      await tester.enterText(find.byKey(WelcomePackScreen.memberNameFieldKey), 'Maya');
      await tester.enterText(find.byKey(WelcomePackScreen.petNameFieldKey), 'Mochi');
      final catTile = find.byKey(const ValueKey<String>('pet_archetype_cat'));
      await tester.ensureVisible(catTile);
      await tester.tap(catTile);
      await tester.pumpAndSettle();

      final submit = find.byKey(WelcomePackScreen.submitButtonKey);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();

      expect(auth.ensureSignedInCalls, equals(1));
      expect(vm.isWelcomeMode, isFalse);
      expect(vm.household?.petName, equals('Mochi'));
      expect(vm.household?.petAvatar, equals(PetAvatar.cat));
      expect(vm.household?.isClassicSnoopHousehold, isFalse);
    },
  );

  testWidgets(
    'Join Partner\'s Pack uppercases code, shows invalid code error, and joins SNOOP4',
    (WidgetTester tester) async {
      final auth = InMemoryAuthAccountService(anonymousUid: 'uid_partner');
      final repo = InMemoryHouseholdRepository(initialClock: DateTime(2026, 11, 8, 9, 30));
      final vm = _createWelcomeVm(repo: repo, auth: auth);
      addTearDown(() {
        vm.dispose();
        repo.dispose();
      });

      await tester.pumpWidget(_wrapApp(WelcomePackScreen(viewModel: vm)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(WelcomePackScreen.modeJoinTabKey));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(WelcomePackScreen.memberNameFieldKey), 'Sam');
      await tester.enterText(find.byKey(WelcomePackScreen.joinCodeFieldKey), 'bad999');
      await tester.pump();
      final field = tester.widget<TextField>(find.byKey(WelcomePackScreen.joinCodeFieldKey));
      expect(field.controller?.text, equals('BAD999'));

      final submit = find.byKey(WelcomePackScreen.submitButtonKey);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.byKey(WelcomePackScreen.formErrorBannerKey), findsOneWidget);

      await tester.enterText(find.byKey(WelcomePackScreen.joinCodeFieldKey), 'snoop4');
      await tester.pump();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();

      expect(vm.household?.joinCode, equals('SNOOP4'));
      expect(vm.currentMemberName, equals('Sam'));
    },
  );

  testWidgets(
    'bootstrapError banner shows Retry and Try Demo Mode (0 auth UIDs); Google config error renders inline',
    (WidgetTester tester) async {
      var retryCount = 0;
      final auth = InMemoryAuthAccountService(
        requiresConfigMessage: 'Google Sign-In needs SHA-1 setup.',
      );
      final vm = _createWelcomeVm(
        auth: auth,
        bootstrapError: 'Firebase initialization timed out.',
      );
      addTearDown(vm.dispose);

      await tester.pumpWidget(
        _wrapApp(
          WelcomePackScreen(
            viewModel: vm,
            onRetryBootstrap: () => retryCount += 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(WelcomePackScreen.bootstrapErrorBannerKey), findsOneWidget);
      expect(find.textContaining('Firebase initialization timed out.'), findsOneWidget);

      await tester.tap(find.byKey(WelcomePackScreen.retryBootstrapButtonKey));
      await tester.pump();
      expect(retryCount, equals(1));

      final restoreBtn = find.byKey(WelcomePackScreen.googleRestoreButtonKey);
      await tester.ensureVisible(restoreBtn);
      await tester.tap(restoreBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(WelcomePackScreen.actionFeedbackBannerKey), findsOneWidget);
      expect(find.textContaining('Google Sign-In needs SHA-1 setup.'), findsOneWidget);

      final demoBtn = find.byKey(WelcomePackScreen.errorTryDemoButtonKey);
      await tester.ensureVisible(demoBtn);
      await tester.tap(demoBtn);
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();

      expect(vm.isDemoMode, isTrue);
      expect(auth.ensureSignedInCalls, equals(0));
    },
  );

  testWidgets(
    'Non-Snoop pack renders dynamic member chips and hides hardcoded Keni/Ashley chips in ScoopHolderCard and PromptDialog',
    (WidgetTester tester) async {
      final repo = InMemoryHouseholdRepository(initialClock: DateTime(2026, 11, 8, 9, 30));
      final created = await repo.createHousehold(
        memberUid: 'uid_maya',
        memberName: 'Maya',
        petName: 'Mochi',
        petAvatar: PetAvatar.cat,
      );
      await repo.joinHouseholdByCode(
        joinCode: created.joinCode,
        memberUid: 'uid_leo',
        memberName: 'Leo',
      );
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        scoopHolderStore: InMemoryScoopHolderStore(),
        initialHouseholdId: created.id,
        initialMemberUid: 'uid_maya',
        initialMemberName: 'Maya',
        clock: () => DateTime(2026, 11, 8, 9, 30),
      );
      addTearDown(() {
        vm.dispose();
        repo.dispose();
      });

      await tester.pumpWidget(_wrapApp(Scaffold(body: ScoopHolderPromptDialog(viewModel: vm))));
      await tester.pumpAndSettle();
      vm.cancelWindowTransitionTimer();

      expect(find.byKey(ScoopHolderPromptDialog.keniButtonKey), findsNothing);
      expect(find.byKey(ScoopHolderPromptDialog.ashleyButtonKey), findsNothing);
      expect(find.byKey(const ValueKey<String>('scoop_holder_prompt_member_uid_maya')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey<String>('scoop_holder_prompt_member_uid_leo')), findsOneWidget);

      await tester.pumpWidget(
        _wrapApp(
          Scaffold(
            body: SingleChildScrollView(
              child: ScoopHolderCard(
                viewModel: vm,
                enabled: true,
                onSelectMember: ({required uid, required name}) =>
                    vm.switchActiveMember(uid: uid, name: name),
                onCustomName: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(OnboardingSheet.keniPersonaChipKey), findsNothing);
      expect(find.byKey(OnboardingSheet.ashleyPersonaChipKey), findsNothing);
      expect(find.byKey(const ValueKey<String>('pack_hq_member_chip_uid_maya')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('pack_hq_member_chip_uid_leo')), findsOneWidget);
      expect(find.byKey(OnboardingSheet.customPersonaButtonKey), findsOneWidget);
    },
  );
}
