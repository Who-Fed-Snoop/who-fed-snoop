import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:who_fed_snoop/data/services/auth_account_service.dart';
import 'package:who_fed_snoop/data/services/pack_session_store.dart';

void main() {
  group('PackSessionStore', () {
    test(
        'SharedPreferencesPackSessionStore persists active pack, deduped known list, and sitter token',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPreferencesPackSessionStore(prefs);

      expect(store.getActiveHouseholdId(), isNull);
      expect(store.getKnownHouseholdIds(), isEmpty);
      expect(store.getActiveSitterToken(), isNull);

      await store.setActiveHouseholdId('pack_a');
      await store.addKnownHouseholdId('pack_a');
      await store.addKnownHouseholdId('pack_b');
      await store.addKnownHouseholdId('pack_a');
      await store.setActiveSitterToken('SNOOPSITTER1');

      expect(store.getActiveHouseholdId(), equals('pack_a'));
      expect(store.getKnownHouseholdIds(), equals(<String>['pack_a', 'pack_b']));
      expect(store.getActiveSitterToken(), equals('SNOOPSITTER1'));

      // Caps list at 20 unique entries.
      await store.saveKnownHouseholdIds(List<String>.generate(25, (i) => 'pack_$i'));
      expect(store.getKnownHouseholdIds().length, equals(20));

      await store.removeKnownHouseholdId('pack_0');
      expect(store.getKnownHouseholdIds(), isNot(contains('pack_0')));

      await store.setActiveSitterToken('   ');
      expect(store.getActiveSitterToken(), isNull);

      await store.clear();
      expect(store.getActiveHouseholdId(), isNull);
      expect(store.getKnownHouseholdIds(), isEmpty);
      expect(store.getActiveSitterToken(), isNull);
    });

    test('InMemoryPackSessionStore mirrors active pack, known list, sitter token, and clear',
        () async {
      final store = InMemoryPackSessionStore(
        initialActiveHouseholdId: ' pack_1 ',
        initialKnownHouseholdIds: const <String>['pack_1', 'pack_1', 'pack_2'],
      );
      expect(store.getActiveHouseholdId(), equals('pack_1'));
      expect(store.getKnownHouseholdIds(), equals(<String>['pack_1', 'pack_2']));

      await store.addKnownHouseholdId('pack_3');
      expect(store.getKnownHouseholdIds(), equals(<String>['pack_3', 'pack_1', 'pack_2']));

      await store.setActiveSitterToken('TOKEN1234567');
      expect(store.getActiveSitterToken(), equals('TOKEN1234567'));

      await store.clear();
      expect(store.getActiveHouseholdId(), isNull);
      expect(store.getKnownHouseholdIds(), isEmpty);
      expect(store.getActiveSitterToken(), isNull);
    });
  });

  group('InMemoryAuthAccountService', () {
    test('supports deferred anonymous sign-in, Google upgrade, cancel, and config error', () async {
      final auth = InMemoryAuthAccountService(anonymousUid: 'uid_anon_1');
      expect(auth.currentStatus.isSignedIn, isFalse);

      final anon = await auth.ensureSignedIn();
      expect(anon.isSignedIn, isTrue);
      expect(anon.isAnonymous, isTrue);
      expect(anon.uid, equals('uid_anon_1'));

      // Idempotent once signed in.
      final again = await auth.ensureSignedIn();
      expect(again.uid, equals('uid_anon_1'));

      // Cancelled dialog preserves anonymous session.
      auth.cancelNextGoogleSignIn = true;
      final cancelled = await auth.linkOrSignInWithGoogle();
      expect(cancelled, isA<GoogleLinkCancelled>());
      expect(auth.currentStatus.isAnonymous, isTrue);

      // Missing OAuth config surfaces actionable message.
      auth.requiresConfigMessage = 'Enable Google in Firebase Console.';
      final needsConfig = await auth.linkOrSignInWithGoogle();
      expect(needsConfig, isA<GoogleLinkRequiresConfig>());
      expect(
        (needsConfig as GoogleLinkRequiresConfig).message,
        contains('Firebase Console'),
      );
      auth.requiresConfigMessage = null;

      // Linking upgrades same UID in place.
      final linked = await auth.linkOrSignInWithGoogle();
      expect(linked, isA<GoogleLinkLinkedCurrent>());
      final linkedStatus = (linked as GoogleLinkLinkedCurrent).status;
      expect(linkedStatus.uid, equals('uid_anon_1'));
      expect(linkedStatus.isGoogleLinked, isTrue);
      expect(linkedStatus.isAnonymous, isFalse);
    });

    test('restores existing Google account and handles recent-login reauth on delete', () async {
      const existingGoogle = AccountStatus(
        isSignedIn: true,
        uid: 'uid_existing_google',
        isGoogleLinked: true,
        email: 'keni@whofedsnoop.com',
        displayName: 'Keni',
      );
      final auth = InMemoryAuthAccountService(
        anonymousUid: 'uid_temp_anon',
        existingGoogleStatus: existingGoogle,
      );
      await auth.ensureSignedIn();

      final restored = await auth.linkOrSignInWithGoogle();
      expect(restored, isA<GoogleLinkSignedInExisting>());
      final result = restored as GoogleLinkSignedInExisting;
      expect(result.previousUid, equals('uid_temp_anon'));
      expect(result.status.uid, equals('uid_existing_google'));

      auth.simulateRequiresRecentLogin = true;
      await auth.deleteCurrentAuthAccount();
      expect(auth.reauthCalls, equals(1));
      expect(auth.currentStatus.isSignedIn, isFalse);

      // Non-Google account with stale login throws cleanly.
      await auth.ensureSignedIn();
      auth.simulateRequiresRecentLogin = true;
      await expectLater(auth.deleteCurrentAuthAccount(), throwsStateError);
      expect(auth.currentStatus.isSignedIn, isTrue);

      await auth.signOut();
      expect(auth.signOutCalls, equals(1));
      expect(auth.currentStatus.isSignedIn, isFalse);
    });
  });
}
