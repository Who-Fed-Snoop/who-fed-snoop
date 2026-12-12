import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:who_fed_snoop/data/repositories/firestore_offline_feeding_helper.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/services/notification_prefs_store.dart';
import 'package:who_fed_snoop/data/services/push_notification_service.dart';
import 'package:who_fed_snoop/data/services/widget_sync_service.dart';
import 'package:who_fed_snoop/ui/core/app_theme.dart';
import 'package:who_fed_snoop/ui/features/feeder/view_models/feeder_view_model.dart';
import 'package:who_fed_snoop/ui/features/onboarding/widgets/pack_hq_notifications_card.dart';

import '../helpers/controllable_household_repository.dart';

class _FakePushMessagingClient implements PushMessagingClient {
  _FakePushMessagingClient({
    this.token = 'fcm_tok_initial',
    this.initialData = const <String, Object?>{},
  });

  final bool permissionGranted = true;
  String? token;
  Map<String, Object?> initialData;
  int requestCalls = 0;

  final StreamController<String> tokenRefreshController = StreamController<String>.broadcast();
  final StreamController<Map<String, Object?>> openedAppController =
      StreamController<Map<String, Object?>>.broadcast();

  @override
  Future<bool> requestPermission() async {
    requestCalls += 1;
    return permissionGranted;
  }

  @override
  Future<String?> getToken() async => token;

  @override
  Stream<String> get onTokenRefresh => tokenRefreshController.stream;

  @override
  Future<Map<String, Object?>> getInitialMessageData() async => initialData;

  @override
  Stream<Map<String, Object?>> get onMessageOpenedAppData => openedAppController.stream;

  Future<void> dispose() async {
    await tokenRefreshController.close();
    await openedAppController.close();
  }
}

void main() {
  group('/h/{householdId} View-Only Notification Deep Link', () {
    test('opens or switches household without ever logging a meal', () async {
      final clock = DateTime(2026, 12, 12, 9, 0);
      final baseRepo = InMemoryHouseholdRepository(initialClock: clock);
      final secondHousehold = await baseRepo.createHousehold(
        memberUid: InMemoryHouseholdRepository.keniUid,
        memberName: 'Keni',
        petName: 'Biscuit',
      );
      final controllableRepo = ControllableHouseholdRepository(baseRepo);
      final vm = FeederViewModel(
        repository: controllableRepo,
        widgetSyncService: WidgetSyncService(),
        clock: () => clock,
      );
      addTearDown(vm.dispose);

      await flushMicrotasks();
      expect(vm.household?.petName, 'Snoop');
      expect(controllableRepo.logFeedingCalls, 0);

      await vm.handleIncomingUri(
        Uri.parse('https://whofedsnoop.com/h/${secondHousehold.id}'),
      );
      await flushMicrotasks();

      expect(vm.household?.id, secondHousehold.id);
      expect(vm.household?.petName, 'Biscuit');
      expect(vm.isCurrentWindowFed, isFalse);
      expect(controllableRepo.logFeedingCalls, 0);
    });
  });

  group('PushNotificationService & NotificationPrefsStore', () {
    test('SharedPreferencesNotificationPrefsStore persists installationId & treat opt-in',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPreferencesNotificationPrefsStore(prefs);

      final firstId = store.getOrCreateInstallationId();
      expect(firstId, startsWith('dev_'));
      expect(firstId.length, greaterThanOrEqualTo(8));
      expect(store.getOrCreateInstallationId(), firstId);
      expect(store.getTreatAlertsEnabled(), isFalse);

      await store.setTreatAlertsEnabled(true);
      expect(store.getTreatAlertsEnabled(), isTrue);
    });

    test('registers token, handles refresh, household switch, treat opt-in & deep link tap',
        () async {
      final repo = InMemoryHouseholdRepository();
      final prefs = InMemoryNotificationPrefsStore(installationId: 'dev_test_001');
      final client = _FakePushMessagingClient(
        token: 'tok_alpha',
        initialData: const <String, Object?>{
          'deepLink': 'https://whofedsnoop.com/h/household_snoop_01',
        },
      );
      addTearDown(client.dispose);

      final service = PushNotificationService(
        repository: repo,
        prefsStore: prefs,
        messagingClient: client,
        isSupportedPlatformOverride: true,
      );
      addTearDown(service.dispose);

      final openedUris = <Uri>[];
      await service.initialize(
        householdId: InMemoryHouseholdRepository.defaultHouseholdId,
        memberUid: InMemoryHouseholdRepository.keniUid,
        onDeepLink: (uri) async => openedUris.add(uri),
      );

      expect(service.isPermissionGranted, isTrue);
      expect(service.treatAlertsEnabled, isFalse);
      expect(openedUris.single.path, '/h/household_snoop_01');

      var devices = repo.devicesForHousehold(InMemoryHouseholdRepository.defaultHouseholdId);
      expect(devices['dev_test_001']?['token'], 'tok_alpha');
      expect(devices['dev_test_001']?['treatAlertsEnabled'], isFalse);

      await service.setTreatAlertsEnabled(true);
      devices = repo.devicesForHousehold(InMemoryHouseholdRepository.defaultHouseholdId);
      expect(devices['dev_test_001']?['treatAlertsEnabled'], isTrue);

      client.tokenRefreshController.add('tok_beta');
      await flushMicrotasks();
      devices = repo.devicesForHousehold(InMemoryHouseholdRepository.defaultHouseholdId);
      expect(devices['dev_test_001']?['token'], 'tok_beta');

      await service.syncActiveHousehold(
        householdId: 'household_other_02',
        memberUid: InMemoryHouseholdRepository.keniUid,
      );
      expect(
        repo.devicesForHousehold(InMemoryHouseholdRepository.defaultHouseholdId),
        isEmpty,
      );
      expect(
        repo.devicesForHousehold('household_other_02')['dev_test_001']?['token'],
        'tok_beta',
      );
    });
  });

  group('FirestoreOfflineFeedingHelper.isOfflineTransactionError', () {
    test('detects offline/timeout errors while never swallowing permission errors', () {
      expect(
        FirestoreOfflineFeedingHelper.isOfflineTransactionError(
          TimeoutException('timed out'),
        ),
        isTrue,
      );
      expect(
        FirestoreOfflineFeedingHelper.isOfflineTransactionError(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        ),
        isTrue,
      );
      expect(
        FirestoreOfflineFeedingHelper.isOfflineTransactionError(
          FirebaseException(plugin: 'cloud_firestore', code: 'deadline-exceeded'),
        ),
        isTrue,
      );
      expect(
        FirestoreOfflineFeedingHelper.isOfflineTransactionError(
          FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
        ),
        isFalse,
      );
      expect(
        FirestoreOfflineFeedingHelper.isOfflineTransactionError(StateError('bad')),
        isFalse,
      );
    });
  });

  group('Belly Log Default Limit (20) & Pagination', () {
    test('defaults history stream to 20 entries and steps to 40 on loadMoreHistory', () async {
      final startClock = DateTime(2026, 12, 12, 9, 0);
      final repo = InMemoryHouseholdRepository(initialClock: startClock);
      for (var i = 0; i < 25; i += 1) {
        await repo.logFeeding(
          householdId: InMemoryHouseholdRepository.defaultHouseholdId,
          fedByUid: InMemoryHouseholdRepository.keniUid,
          fedByName: 'Keni',
          now: startClock.subtract(Duration(minutes: i * 10)),
          isExtraMeal: true,
        );
      }

      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        clock: () => startClock,
      );
      addTearDown(vm.dispose);

      await flushMicrotasks();
      vm.toggleHistoryExpanded();
      await flushMicrotasks();

      expect(vm.historyLimit, 20);
      expect(vm.history.length, 20);
      expect(vm.canLoadMoreHistory, isTrue);

      vm.loadMoreHistory();
      await flushMicrotasks();

      expect(vm.historyLimit, 40);
      expect(vm.history.length, 27); // 25 extra meals + 2 seeded meals
      expect(vm.canLoadMoreHistory, isFalse);
    });
  });

  group('PackHqNotificationsCard Layout & Toggle (Light + Dark)', () {
    testWidgets('toggles Treat Jar Alerts without overflow at 360x800 in Dark Mode',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryHouseholdRepository();
      final prefs = InMemoryNotificationPrefsStore();
      final client = _FakePushMessagingClient();
      addTearDown(client.dispose);
      final pushService = PushNotificationService(
        repository: repo,
        prefsStore: prefs,
        messagingClient: client,
        isSupportedPlatformOverride: true,
      );
      addTearDown(pushService.dispose);
      final vm = FeederViewModel(
        repository: repo,
        widgetSyncService: WidgetSyncService(),
        pushNotificationService: pushService,
      );

      await pushService.initialize(
        householdId: InMemoryHouseholdRepository.defaultHouseholdId,
        memberUid: InMemoryHouseholdRepository.keniUid,
        onDeepLink: vm.handleIncomingUri,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ListenableBuilder(
                listenable: vm,
                builder: (_, __) => PackHqNotificationsCard(viewModel: vm),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(vm.treatAlertsEnabled, isFalse);

      await tester.tap(find.byKey(PackHqNotificationsCard.treatAlertsToggleKey));
      await tester.pumpAndSettle();

      expect(vm.treatAlertsEnabled, isTrue);
      expect(
        repo
            .devicesForHousehold(InMemoryHouseholdRepository.defaultHouseholdId)
            .values
            .single['treatAlertsEnabled'],
        isTrue,
      );

      // Re-pump in Light Theme to verify zero overflow under both palettes.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ListenableBuilder(
                listenable: vm,
                builder: (_, __) => PackHqNotificationsCard(viewModel: vm),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      vm.dispose();
    });
  });
}
