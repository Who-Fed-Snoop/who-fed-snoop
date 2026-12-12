import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../repositories/household_repository.dart';
import 'notification_prefs_store.dart';

/// Top-level FCM background handler required by `firebase_messaging`.
///
/// Instant Home Screen Widget refresh happens natively in Kotlin via
/// `FcmWidgetSyncReceiver` without booting a Dart isolate.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Handled natively via FcmWidgetSyncReceiver (`widgetSync == "true"`).
}

/// Thin abstraction over `FirebaseMessaging` for unit testing.
abstract class PushMessagingClient {
  Future<bool> requestPermission();
  Future<String?> getToken();
  Stream<String> get onTokenRefresh;
  Future<Map<String, Object?>> getInitialMessageData();
  Stream<Map<String, Object?>> get onMessageOpenedAppData;
}

/// Production `FirebaseMessaging` adapter.
class FirebasePushMessagingClient implements PushMessagingClient {
  FirebasePushMessagingClient({FirebaseMessaging? messaging}) : _messaging = messaging;

  FirebaseMessaging? _messaging;

  FirebaseMessaging get _instance => _messaging ??= FirebaseMessaging.instance;

  @override
  Future<bool> requestPermission() async {
    final settings = await _instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> getToken() => _instance.getToken();

  @override
  Stream<String> get onTokenRefresh => _instance.onTokenRefresh;

  @override
  Future<Map<String, Object?>> getInitialMessageData() async {
    final initial = await _instance.getInitialMessage();
    if (initial == null) return const <String, Object?>{};
    return Map<String, Object?>.from(initial.data);
  }

  @override
  Stream<Map<String, Object?>> get onMessageOpenedAppData =>
      FirebaseMessaging.onMessageOpenedApp.map(
        (msg) => Map<String, Object?>.from(msg.data),
      );
}

/// Manages per-installation FCM token registration in `households/{id}/devices/{installationId}`,
/// quiet-by-default treat alert opt-in, and notification deep-link routing (`/h/{householdId}`).
class PushNotificationService {
  PushNotificationService({
    required HouseholdRepository repository,
    required NotificationPrefsStore prefsStore,
    PushMessagingClient? messagingClient,
    bool? isSupportedPlatformOverride,
    String platformName = 'android',
  })  : _repository = repository,
        _prefsStore = prefsStore,
        _messagingClient = messagingClient ?? FirebasePushMessagingClient(),
        _isSupportedPlatformOverride = isSupportedPlatformOverride,
        _platformName = platformName;

  final HouseholdRepository _repository;
  final NotificationPrefsStore _prefsStore;
  final PushMessagingClient _messagingClient;
  final bool? _isSupportedPlatformOverride;
  final String _platformName;

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<Map<String, Object?>>? _openedAppSub;
  Future<void> Function(Uri uri)? _onDeepLink;
  VoidCallback? onStatusChanged;

  String? _activeHouseholdId;
  String? _activeMemberUid;
  String? _registeredHouseholdId;
  String? _currentToken;
  bool _isPermissionGranted = false;
  bool _initialized = false;
  bool _isDisposed = false;

  bool get isSupportedPlatform =>
      _isSupportedPlatformOverride ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  bool get isPermissionGranted => _isPermissionGranted;
  bool get treatAlertsEnabled => _prefsStore.getTreatAlertsEnabled();
  String? get currentToken => _currentToken;

  /// Requests permission, registers the current device token under `households/{id}/devices`,
  /// and wires notification-tap routing (`/h/{id}`).
  Future<void> initialize({
    required String householdId,
    required String memberUid,
    required Future<void> Function(Uri uri) onDeepLink,
  }) async {
    if (_isDisposed) return;
    _activeHouseholdId = householdId;
    _activeMemberUid = memberUid;
    _onDeepLink = onDeepLink;

    if (!isSupportedPlatform) {
      return;
    }

    if (!_initialized) {
      _initialized = true;
      _tokenRefreshSub = _messagingClient.onTokenRefresh.listen((newToken) {
        if (_isDisposed || newToken.trim().isEmpty) return;
        _currentToken = newToken.trim();
        unawaited(_persistRegistration());
      });
      _openedAppSub = _messagingClient.onMessageOpenedAppData.listen(_handleNotificationData);
    }

    await requestNotificationPermission();

    try {
      final initialData = await _messagingClient.getInitialMessageData();
      if (!_isDisposed && initialData.isNotEmpty) {
        await _handleNotificationData(initialData);
      }
    } on Object {
      // Never block app launch on notification metadata lookup failures.
    }
  }

  /// Re-requests OS notification permission and registers/refreshes this device doc.
  Future<bool> requestNotificationPermission() async {
    if (_isDisposed || !isSupportedPlatform) return false;
    try {
      _isPermissionGranted = await _messagingClient.requestPermission();
      if (_isPermissionGranted) {
        final token = (await _messagingClient.getToken())?.trim();
        if (token != null && token.isNotEmpty) {
          _currentToken = token;
          await _persistRegistration();
        }
      }
    } on Object {
      _isPermissionGranted = false;
    }
    onStatusChanged?.call();
    return _isPermissionGranted;
  }

  /// Moves this installation's registration when the user switches/joins a household.
  Future<void> syncActiveHousehold({
    required String householdId,
    required String memberUid,
  }) async {
    if (_isDisposed) return;
    final previousHousehold = _registeredHouseholdId;
    _activeHouseholdId = householdId;
    _activeMemberUid = memberUid;

    if (!isSupportedPlatform) return;

    final installationId = _prefsStore.getOrCreateInstallationId();
    if (previousHousehold != null && previousHousehold != householdId) {
      try {
        await _repository.removeDeviceRegistration(
          householdId: previousHousehold,
          installationId: installationId,
        );
      } on Object {
        // Best-effort cleanup; Cloud Functions also prunes stale/non-member tokens.
      }
    }

    await _persistRegistration();
  }

  /// Persists calm treat-alert opt-in locally and updates this device's Firestore doc.
  Future<void> setTreatAlertsEnabled(bool enabled) async {
    await _prefsStore.setTreatAlertsEnabled(enabled);
    if (!_isDisposed && isSupportedPlatform) {
      await _persistRegistration();
    }
    onStatusChanged?.call();
  }

  Future<void> _persistRegistration() async {
    final householdId = _activeHouseholdId;
    final memberUid = _activeMemberUid;
    final token = _currentToken;
    if (_isDisposed || householdId == null || memberUid == null || token == null || token.isEmpty) {
      return;
    }

    final installationId = _prefsStore.getOrCreateInstallationId();
    try {
      await _repository.upsertDeviceRegistration(
        householdId: householdId,
        installationId: installationId,
        memberUid: memberUid,
        fcmToken: token,
        platform: _platformName,
        treatAlertsEnabled: _prefsStore.getTreatAlertsEnabled(),
      );
      _registeredHouseholdId = householdId;
    } on Object {
      // Safe best-effort registration; retries on next launch or household switch.
    }
  }

  Future<void> _handleNotificationData(Map<String, Object?> data) async {
    final callback = _onDeepLink;
    if (_isDisposed || callback == null) return;
    final rawLink = data['deepLink'];
    if (rawLink is! String || rawLink.trim().isEmpty) return;
    final uri = Uri.tryParse(rawLink.trim());
    if (uri != null) {
      await callback(uri);
    }
  }

  void dispose() {
    _isDisposed = true;
    _tokenRefreshSub?.cancel();
    _openedAppSub?.cancel();
    _tokenRefreshSub = null;
    _openedAppSub = null;
  }
}
