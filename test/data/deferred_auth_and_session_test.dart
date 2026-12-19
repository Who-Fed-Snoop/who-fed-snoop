import 'package:flutter_test/flutter_test.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/services/auth_account_service.dart';
import 'package:who_fed_snoop/data/services/notification_prefs_store.dart';
import 'package:who_fed_snoop/data/services/pack_session_store.dart';
import 'package:who_fed_snoop/data/services/scoop_holder_store.dart';
import 'package:who_fed_snoop/data/services/widget_sync_service.dart';
import 'package:who_fed_snoop/domain/models/household.dart';
import 'package:who_fed_snoop/domain/models/pet_avatar.dart';
import 'package:who_fed_snoop/domain/models/treat_event.dart';
import 'package:who_fed_snoop/ui/features/feeder/view_models/feeder_view_model.dart';

import '../helpers/controllable_household_repository.dart';

/// Tracks `watchHousehold` subscriptions to prove Welcome mode performs zero reads.
class _CountingWatchRepository extends ControllableHouseholdRepository {
  _CountingWatchRepository(super.delegate);

  int watchHouseholdCalls = 0;

  @override
  Stream<Household?> watchHousehold(String householdId) {
    watchHouseholdCalls += 1;
    return super.watchHousehold(householdId);
  }
}

void main() {
  group('Deferred Auth Bootstrap, Demo Mode & Session Persistence', () {
    test('startOnWelcome performs 0 auth calls and 0 household stream subscriptions', () async {
      final inner = InMemoryHouseholdRepository();
      final repo = _CountingWatchRepository(inner);
      final auth = InMemoryAuthAccountService();
      final packStore = InMemoryPackSessionStore();
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: packStore,
        authAccountService: auth,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
      );
      addTearDown(() {
        vm.dispose();
        inner.dispose();
      });
      await flushMicrotasks();

      expect(vm.isWelcomeMode, isTrue);
      expect(vm.isLoading, isFalse);
      expect(vm.household, isNull);
      expect(vm.isDemoMode, isFalse);
      expect(auth.ensureSignedInCalls, equals(0));
      expect(repo.watchHouseholdCalls, equals(0));
      expect(vm.knownHouseholdIds, isEmpty);
    });

    test('enterDemoMode loads classic Snoop with 0 auth calls and exitDemoMode returns cleanly',
        () async {
      final fixedNow = DateTime(2026, 11, 8, 9, 0);
      final primaryInner = InMemoryHouseholdRepository(initialClock: fixedNow);
      final primaryRepo = _CountingWatchRepository(primaryInner);
      final auth = InMemoryAuthAccountService();
      final packStore = InMemoryPackSessionStore();
      final scoopStore = InMemoryScoopHolderStore();
      final vm = FeederViewModel(
        repository: primaryRepo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: packStore,
        scoopHolderStore: scoopStore,
        authAccountService: auth,
        demoRepositoryFactory: () => InMemoryHouseholdRepository(initialClock: fixedNow),
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
        clock: () => fixedNow,
      );
      addTearDown(() {
        vm.dispose();
        primaryInner.dispose();
      });

      await vm.enterDemoMode();
      await flushMicrotasks();

      expect(vm.isDemoMode, isTrue);
      expect(vm.isWelcomeMode, isFalse);
      expect(
        vm.household?.id,
        equals(InMemoryHouseholdRepository.defaultHouseholdId),
      );
      expect(vm.household?.petName, equals('Snoop'));
      expect(auth.ensureSignedInCalls, equals(0));
      expect(primaryRepo.watchHouseholdCalls, equals(0));
      expect(packStore.getActiveHouseholdId(), isNull);
      expect(scoopStore.getMemberName(), isNull);
      expect(vm.widgetSnapshot, isNull);
      expect(vm.plannedReminders, isEmpty);

      await vm.exitDemoMode();
      await flushMicrotasks();

      expect(vm.isDemoMode, isFalse);
      expect(vm.isWelcomeMode, isTrue);
      expect(vm.household, isNull);
      expect(auth.ensureSignedInCalls, equals(0));
    });

    test('createNewHousehold, joinHousehold, and cold restart persist and restore active household',
        () async {
      final fixedNow = DateTime(2026, 11, 8, 9, 0);
      final inner = InMemoryHouseholdRepository(initialClock: fixedNow);
      final repo = ControllableHouseholdRepository(inner);
      final auth = InMemoryAuthAccountService(anonymousUid: 'uid_owner_1');
      final packStore = InMemoryPackSessionStore();
      final scoopStore = InMemoryScoopHolderStore();

      final vm1 = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: packStore,
        scoopHolderStore: scoopStore,
        authAccountService: auth,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
        clock: () => fixedNow,
      );

      await vm1.createNewHousehold(
        memberName: 'Jordan',
        petName: 'Mochi',
        petAvatar: PetAvatar.corgi,
        petSubtitle: 'Red Shiba',
        weightLbs: 22,
        careNotes: 'Warm water splash',
      );
      await flushMicrotasks();

      final mochiId = vm1.household!.id;
      expect(auth.ensureSignedInCalls, equals(1));
      expect(vm1.isWelcomeMode, isFalse);
      expect(vm1.currentMemberUid, equals('uid_owner_1'));
      expect(vm1.household?.petName, equals('Mochi'));
      expect(vm1.household?.petAvatar, equals(PetAvatar.corgi));
      expect(vm1.household?.weightLbs, equals(22));
      expect(vm1.household?.careNotes, equals('Warm water splash'));
      expect(packStore.getActiveHouseholdId(), equals(mochiId));
      expect(packStore.getKnownHouseholdIds(), equals(<String>[mochiId]));
      expect(vm1.knownHouseholdIds, equals(<String>[mochiId]));

      // Join a second pack via joinHousehold
      await vm1.joinHousehold(joinCode: 'SNOOP4', memberName: 'Jordan');
      await flushMicrotasks();
      expect(
        packStore.getActiveHouseholdId(),
        equals(InMemoryHouseholdRepository.defaultHouseholdId),
      );
      expect(
        packStore.getKnownHouseholdIds(),
        containsAll(<String>[
          mochiId,
          InMemoryHouseholdRepository.defaultHouseholdId,
        ]),
      );
      vm1.dispose();

      // Cold restart restores persisted active household
      final vm2 = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: packStore,
        scoopHolderStore: scoopStore,
        authAccountService: auth,
        initialHouseholdId: packStore.getActiveHouseholdId()!,
        initialMemberUid: auth.currentStatus.uid!,
        initialMemberName: scoopStore.getMemberName()!,
        clock: () => fixedNow,
      );
      addTearDown(() {
        vm2.dispose();
        inner.dispose();
      });
      await flushMicrotasks();

      expect(
        vm2.household?.id,
        equals(InMemoryHouseholdRepository.defaultHouseholdId),
      );
      expect(vm2.currentMemberUid, equals('uid_owner_1'));
      expect(vm2.isWelcomeMode, isFalse);
    });

    test('deep links /join, /s, /t, /h lazily call ensureSignedIn and persist sitter token',
        () async {
      final fixedNow = DateTime(2026, 11, 8, 9, 0);
      final inner = InMemoryHouseholdRepository(initialClock: fixedNow);
      addTearDown(inner.dispose);

      // /join lazily signs in
      final joinAuth = InMemoryAuthAccountService(
        anonymousUid: 'uid_join_link',
      );
      final joinPackStore = InMemoryPackSessionStore();
      final joinVm = FeederViewModel(
        repository: inner,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: joinPackStore,
        authAccountService: joinAuth,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
        clock: () => fixedNow,
      );
      addTearDown(joinVm.dispose);
      await joinVm.handleIncomingUri(
        Uri.parse('https://whofedsnoop.com/join/SNOOP4'),
      );
      await flushMicrotasks();
      expect(joinAuth.ensureSignedInCalls, greaterThanOrEqualTo(1));
      expect(
        joinPackStore.getActiveHouseholdId(),
        equals(InMemoryHouseholdRepository.defaultHouseholdId),
      );

      // /s lazily signs in and persists activeSitterToken
      final sitterAuth = InMemoryAuthAccountService(
        anonymousUid: 'uid_sitter_link',
      );
      final sitterPackStore = InMemoryPackSessionStore();
      final sitterVm = FeederViewModel(
        repository: inner,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: sitterPackStore,
        authAccountService: sitterAuth,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
        clock: () => fixedNow,
      );
      addTearDown(sitterVm.dispose);
      await sitterVm.handleIncomingUri(
        Uri.parse('https://whofedsnoop.com/s/SNOOPSITTER1'),
      );
      await flushMicrotasks();
      expect(sitterAuth.ensureSignedInCalls, greaterThanOrEqualTo(1));
      expect(sitterVm.isSitterMode, isTrue);
      expect(sitterPackStore.getActiveSitterToken(), equals('SNOOPSITTER1'));
      expect(
        sitterPackStore.getActiveHouseholdId(),
        equals(InMemoryHouseholdRepository.defaultHouseholdId),
      );

      // /h lazily signs in (and reports clean missing/non-member error)
      final openAuth = InMemoryAuthAccountService(
        anonymousUid: 'uid_open_link',
      );
      final openVm = FeederViewModel(
        repository: inner,
        widgetSyncService: WidgetSyncService(),
        authAccountService: openAuth,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
        clock: () => fixedNow,
      );
      addTearDown(openVm.dispose);
      await openVm.handleIncomingUri(
        Uri.parse(
          'https://whofedsnoop.com/h/${InMemoryHouseholdRepository.defaultHouseholdId}',
        ),
      );
      expect(openAuth.ensureSignedInCalls, equals(1));
      expect(openVm.errorMessage, isNotNull);

      // /t lazily signs in for an existing member UID on cold start
      final tapAuth = InMemoryAuthAccountService(
        initialStatus: const AccountStatus(
          isSignedIn: true,
          uid: InMemoryHouseholdRepository.keniUid,
          isAnonymous: true,
        ),
      );
      final tapVm = FeederViewModel(
        repository: inner,
        widgetSyncService: WidgetSyncService(),
        scoopHolderStore: InMemoryScoopHolderStore(
          initialName: 'Keni',
          initialUid: InMemoryHouseholdRepository.keniUid,
        ),
        authAccountService: tapAuth,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
        clock: () => fixedNow,
      );
      addTearDown(tapVm.dispose);
      await tapVm.handleIncomingUri(
        Uri.parse('https://whofedsnoop.com/t/SNOOPBIN0001'),
      );
      await flushMicrotasks();
      expect(tapAuth.ensureSignedInCalls, equals(1));
      expect(
        tapVm.household?.id,
        equals(InMemoryHouseholdRepository.defaultHouseholdId),
      );
      expect(tapVm.isCurrentWindowFed, isTrue);
    });
  });

  group('Google Backup, Leave Pack, Delete Account & Sitter Scopes', () {
    test('Google link upgrades current UID and restores existing UID packs from /users/{uid}',
        () async {
      final fixedNow = DateTime(2026, 11, 8, 9, 0);
      final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
      addTearDown(repo.dispose);

      // Seed an existing Google user pack
      final existingPack = await repo.createHousehold(
        memberUid: 'uid_google_existing',
        memberName: 'Sam',
        petName: 'Waffles',
      );

      // 1. Upgrade anonymous UID in-place
      final linkAuth = InMemoryAuthAccountService(
        initialStatus: const AccountStatus(
          isSignedIn: true,
          uid: 'uid_anon_1',
          isAnonymous: true,
        ),
      );
      final linkStore = InMemoryPackSessionStore();
      final linkVm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: linkStore,
        authAccountService: linkAuth,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: 'uid_anon_1',
        initialMemberName: 'Sam',
        clock: () => fixedNow,
      );
      addTearDown(linkVm.dispose);
      await linkVm.createNewHousehold(memberName: 'Sam', petName: 'Biscuit');
      final biscuitId = linkVm.household!.id;

      final linkResult = await linkVm.linkOrSignInWithGoogle();
      expect(linkResult, isA<GoogleLinkLinkedCurrent>());
      expect(linkVm.accountStatus.isGoogleLinked, isTrue);
      expect(linkVm.currentMemberUid, equals('uid_anon_1'));
      expect(linkStore.getKnownHouseholdIds(), contains(biscuitId));

      // Cancelled Google prompt shows no error banner
      linkAuth.cancelNextGoogleSignIn = true;
      linkVm.dismissError();
      final cancelled = await linkVm.linkOrSignInWithGoogle();
      expect(cancelled, isA<GoogleLinkCancelled>());
      expect(linkVm.errorMessage, isNull);

      // 2. Restore existing Google account on a new device
      final restoreAuth = InMemoryAuthAccountService(
        existingGoogleStatus: const AccountStatus(
          isSignedIn: true,
          uid: 'uid_google_existing',
          isGoogleLinked: true,
          email: 'sam@whofedsnoop.com',
        ),
      );
      final restoreStore = InMemoryPackSessionStore();
      final restoreVm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: restoreStore,
        authAccountService: restoreAuth,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
        clock: () => fixedNow,
      );
      addTearDown(restoreVm.dispose);

      final restored = await restoreVm.linkOrSignInWithGoogle();
      await flushMicrotasks();
      expect(restored, isA<GoogleLinkSignedInExisting>());
      expect(restoreVm.currentMemberUid, equals('uid_google_existing'));
      expect(restoreVm.household?.id, equals(existingPack.id));
      expect(restoreVm.household?.petName, equals('Waffles'));
      expect(restoreStore.getActiveHouseholdId(), equals(existingPack.id));
      expect(
        restoreStore.getKnownHouseholdIds(),
        equals(<String>[existingPack.id]),
      );
    });

    test('leaveActiveHousehold switches to remaining pack or returns to Welcome mode', () async {
      final fixedNow = DateTime(2026, 11, 8, 9, 0);
      final inner = InMemoryHouseholdRepository(initialClock: fixedNow);
      final repo = ControllableHouseholdRepository(inner);
      final auth = InMemoryAuthAccountService(anonymousUid: 'uid_multi_pack');
      final packStore = InMemoryPackSessionStore();
      final notifStore = InMemoryNotificationPrefsStore();
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: packStore,
        authAccountService: auth,
        notificationPrefsStore: notifStore,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
        clock: () => fixedNow,
      );
      addTearDown(() {
        vm.dispose();
        inner.dispose();
      });

      await vm.createNewHousehold(memberName: 'Alex', petName: 'Pack One');
      final pack1Id = vm.household!.id;
      await vm.createNewHousehold(memberName: 'Alex', petName: 'Pack Two');
      final pack2Id = vm.household!.id;

      await vm.leaveActiveHousehold();
      await flushMicrotasks();
      expect(repo.removeDeviceCalls, equals(1));
      expect(repo.leaveHouseholdCalls, equals(1));
      expect(vm.household?.id, equals(pack1Id));
      expect(packStore.getActiveHouseholdId(), equals(pack1Id));
      expect(packStore.getKnownHouseholdIds(), equals(<String>[pack1Id]));
      expect(packStore.getKnownHouseholdIds(), isNot(contains(pack2Id)));

      await vm.leaveActiveHousehold();
      await flushMicrotasks();
      expect(vm.isWelcomeMode, isTrue);
      expect(vm.household, isNull);
      expect(packStore.getActiveHouseholdId(), isNull);
      expect(packStore.getKnownHouseholdIds(), isEmpty);
    });

    test('deleteAccountAndData cleans devices, packs, profile, stores, auth with 0 extra logins',
        () async {
      final fixedNow = DateTime(2026, 11, 8, 9, 0);
      final inner = InMemoryHouseholdRepository(initialClock: fixedNow);
      final repo = ControllableHouseholdRepository(inner);
      final auth = InMemoryAuthAccountService(anonymousUid: 'uid_delete_me');
      final packStore = InMemoryPackSessionStore();
      final scoopStore = InMemoryScoopHolderStore();
      final notifStore = InMemoryNotificationPrefsStore();
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        packSessionStore: packStore,
        scoopHolderStore: scoopStore,
        authAccountService: auth,
        notificationPrefsStore: notifStore,
        startOnWelcome: true,
        initialHouseholdId: '',
        initialMemberUid: '',
        initialMemberName: '',
        clock: () => fixedNow,
      );
      addTearDown(() {
        vm.dispose();
        inner.dispose();
      });

      await vm.createNewHousehold(memberName: 'Pat', petName: 'Nova');
      final novaId = vm.household!.id;
      await vm.joinHousehold(joinCode: 'SNOOP4', memberName: 'Pat');
      final callsBeforeDelete = auth.ensureSignedInCalls;

      await vm.deleteAccountAndData();
      await flushMicrotasks();

      expect(repo.removeDeviceCalls, greaterThanOrEqualTo(2));
      expect(repo.leaveHouseholdCalls, greaterThanOrEqualTo(2));
      expect(repo.deleteUserProfileCalls, equals(1));
      expect(auth.deleteCalls, equals(1));
      expect(auth.currentStatus.isSignedIn, isFalse);
      expect(auth.ensureSignedInCalls, equals(callsBeforeDelete));
      expect(packStore.getActiveHouseholdId(), isNull);
      expect(packStore.getKnownHouseholdIds(), isEmpty);
      expect(packStore.getActiveSitterToken(), isNull);
      expect(scoopStore.getMemberName(), isNull);
      expect(vm.isWelcomeMode, isTrue);
      expect(vm.household, isNull);
      expect(await inner.watchHousehold(novaId).first, isNull);
    });

    test(
      'sitter mode blocks settings edits and enforces own <10m undo window',
      () async {
        final now = DateTime(2026, 11, 8, 9, 0);
        final repo = InMemoryHouseholdRepository(initialClock: now);
        addTearDown(repo.dispose);

        // Owner rotates sitter pass first
        final ownerVm = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          clock: () => now,
        );
        addTearDown(ownerVm.dispose);
        await flushMicrotasks();
        final rotatedPass = await ownerVm.createOrRotateSitterPass(
          expiresIn: const Duration(hours: 24),
        );
        expect(rotatedPass, isNotNull);
        expect(ownerVm.activeSitterPass?.token, equals(rotatedPass!.token));

        // Sitter joins via rotated pass token (must NOT trigger member-only push/device sync)
        var realSessionActivations = 0;
        final sitterAuth = InMemoryAuthAccountService(
          anonymousUid: 'uid_sitter_scope',
        );
        final sitterStore = InMemoryPackSessionStore();
        final sitterVm = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          packSessionStore: sitterStore,
          authAccountService: sitterAuth,
          onRealSessionActivated: (_, __) => realSessionActivations += 1,
          startOnWelcome: true,
          initialHouseholdId: '',
          initialMemberUid: '',
          initialMemberName: '',
          clock: () => now,
        );
        addTearDown(sitterVm.dispose);

        await sitterVm.joinAsSitter(sitterToken: rotatedPass.token);
        await flushMicrotasks();

        expect(realSessionActivations, equals(0));
        expect(sitterVm.isSitterMode, isTrue);
        expect(sitterVm.canEditSettings, isFalse);
        expect(
          await sitterVm.updateHouseholdSettings(petName: 'Nope'),
          isFalse,
        );
        expect(sitterVm.errorMessage, contains('sitters cannot edit'));

        // Own log <10m is deletable; partner log and >10m log are not
        expect(
          sitterVm.canDeleteEntry(
            'uid_sitter_scope',
            now.subtract(const Duration(minutes: 9)),
          ),
          isTrue,
        );
        expect(
          sitterVm.canDeleteEntry(
            'uid_sitter_scope',
            now.subtract(const Duration(minutes: 10)),
          ),
          isFalse,
        );
        expect(
          sitterVm.canDeleteEntry(
            InMemoryHouseholdRepository.keniUid,
            now.subtract(const Duration(minutes: 1)),
          ),
          isFalse,
        );

        // Sitter can still log a treat
        final treat = await sitterVm.logQuickTreat(TreatPreset.trainingTreat);
        expect(treat, isNotNull);

        // Owner revokes sitter pass -> sitter loses active access
        await ownerVm.revokeSitterPass();
        await flushMicrotasks();
        expect(ownerVm.activeSitterPass, isNull);
      },
    );
  });
}
