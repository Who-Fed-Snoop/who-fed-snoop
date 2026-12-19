import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/household_repository.dart';
import '../../../../data/repositories/household_state_policy.dart';
import '../../../../data/services/auth_account_service.dart';
import '../../../../data/services/meal_reminder_service.dart';
import '../../../../data/services/nfc_tag_writer_service.dart';
import '../../../../data/services/notification_prefs_store.dart';
import '../../../../data/services/pack_session_store.dart';
import '../../../../data/services/push_notification_service.dart';
import '../../../../data/services/scoop_holder_store.dart';
import '../../../../data/services/widget_sync_service.dart';
import '../../../../domain/models/feeding_event.dart';
import '../../../../domain/models/household.dart';
import '../../../../domain/models/meal_window.dart';
import '../../../../domain/models/pet_avatar.dart';
import '../../../../domain/models/sitter_pass.dart';
import '../../../../domain/models/treat_event.dart';
import 'account_backup_controller.dart';
import 'deep_link_coordinator.dart';
import 'feeding_actions_controller.dart';
import 'household_session_controller.dart';
import 'partner_activity_detector.dart';
import 'undo_stack_controller.dart';

export 'undo_stack_controller.dart' show PendingUndoEntry, UndoKind;

/// ViewModel facade managing the 1-tap feeding screen, Welcome/Demo modes,
/// custom household feeding windows, orthogonal treat jar tracking, 10-second
/// LIFO Undo stack, partner notifications, account backup, sitter passes, deep
/// links, and Android widget state synchronization.
class FeederViewModel extends ChangeNotifier {
  FeederViewModel({
    required HouseholdRepository repository,
    required WidgetSyncService widgetSyncService,
    ScoopHolderStore? scoopHolderStore,
    PackSessionStore? packSessionStore,
    AuthAccountService? authAccountService,
    PushNotificationService? pushNotificationService,
    NotificationPrefsStore? notificationPrefsStore,
    MealReminderService? mealReminderService,
    NfcTagWriterService? nfcTagWriterService,
    HouseholdRepository Function()? demoRepositoryFactory,
    void Function(String householdId, String memberUid)? onRealSessionActivated,
    String initialHouseholdId = InMemoryHouseholdRepository.defaultHouseholdId,
    String initialMemberUid = InMemoryHouseholdRepository.keniUid,
    String initialMemberName = 'Keni',
    bool startOnWelcome = false,
    bool isDemoMode = false,
    String? bootstrapError,
    DateTime Function()? clock,
  })  : _clock = clock ?? DateTime.now,
        _widgetSyncService = widgetSyncService,
        _pushNotificationService = pushNotificationService,
        _mealReminderService = mealReminderService ?? MealReminderService(),
        _packSessionStore = packSessionStore,
        _demoRepositoryFactory = demoRepositoryFactory ?? (() => InMemoryHouseholdRepository()),
        _onRealSessionActivated = onRealSessionActivated,
        _primaryNfcTagWriter = nfcTagWriterService ?? NfcTagWriterService(repository: repository),
        _nfcTagWriterInjected = nfcTagWriterService != null,
        _bootstrapError = bootstrapError {
    _nfcTagWriterService = _primaryNfcTagWriter;
    _pushNotificationService?.onStatusChanged = _notifyIfActive;
    _undoController = UndoStackController(onChanged: _notifyIfActive);
    _session = HouseholdSessionController(
      repository: repository,
      scoopHolderStore: scoopHolderStore,
      packSessionStore: packSessionStore,
      authAccountService: authAccountService,
      partnerDetector: _partnerDetector,
      undoController: _undoController,
      initialHouseholdId: initialHouseholdId,
      initialMemberUid: initialMemberUid,
      initialMemberName: initialMemberName,
      startOnWelcome: startOnWelcome,
      isDemoMode: isDemoMode,
      clock: _clock,
      onChanged: _notifyIfActive,
      clearError: () => _errorMessage = null,
      onPartnerBanner: (banner) => _partnerNotificationBanner = banner,
      onError: _captureError,
      onHouseholdUpdated: (household, {required bool rescheduleTimer}) {
        _syncWidgetAndReminders(household);
        if (rescheduleTimer) _scheduleWindowTransitionTimer();
      },
      onActiveSessionChanged: (householdId, memberUid) {
        if (_session.isDemoMode || _session.isWelcomeMode || _session.isSitterModeAt(_clock())) {
          return;
        }
        _onRealSessionActivated?.call(householdId, memberUid);
        final pushService = _pushNotificationService;
        if (pushService != null) {
          unawaited(
            pushService.syncActiveHousehold(
              householdId: householdId,
              memberUid: memberUid,
            ),
          );
        }
      },
    );
    _actions = FeedingActionsController(
      repository: repository,
      session: _session,
      partnerDetector: _partnerDetector,
      undoController: _undoController,
      clock: _clock,
      clearError: () => _errorMessage = null,
      onChanged: _notifyIfActive,
      onError: _captureError,
    );
    _accountBackup = AccountBackupController(
      session: _session,
      authAccountService: authAccountService,
      packSessionStore: packSessionStore,
      scoopHolderStore: scoopHolderStore,
      notificationPrefsStore: notificationPrefsStore,
      mealReminderService: _mealReminderService,
      clock: _clock,
      clearError: () => _errorMessage = null,
      onChanged: _notifyIfActive,
      onPartnerBanner: (banner) => _partnerNotificationBanner = banner,
      onError: _captureError,
    );
    _deepLinkCoordinator = _buildDeepLinkCoordinator(repository);
    if (!startOnWelcome) _scheduleWindowTransitionTimer();
  }

  final DateTime Function() _clock;
  final WidgetSyncService _widgetSyncService;
  final PushNotificationService? _pushNotificationService;
  final MealReminderService _mealReminderService;
  final PackSessionStore? _packSessionStore;
  final HouseholdRepository Function() _demoRepositoryFactory;
  final void Function(String householdId, String memberUid)? _onRealSessionActivated;
  final NfcTagWriterService _primaryNfcTagWriter;
  final bool _nfcTagWriterInjected;
  final PartnerActivityDetector _partnerDetector = PartnerActivityDetector();
  final String? _bootstrapError;

  late NfcTagWriterService _nfcTagWriterService;
  late final UndoStackController _undoController;
  late final HouseholdSessionController _session;
  late final FeedingActionsController _actions;
  late final AccountBackupController _accountBackup;
  late final DeepLinkCoordinator _deepLinkCoordinator;

  Timer? _windowTransitionTimer;
  bool _isDisposed = false;
  bool _isWindowTimerPaused = false;
  bool _isClaimingNfcTag = false;
  String? _pendingUnclaimedTagToken;
  String? _errorMessage;
  String? _partnerNotificationBanner;

  AccountStatus get accountStatus => _accountBackup.accountStatus;
  bool get isAccountBusy => _accountBackup.isAccountBusy;
  bool get isManagingSitterPass => _accountBackup.isManagingSitterPass;
  bool get isWelcomeMode => _session.isWelcomeMode;
  bool get isDemoMode => _session.isDemoMode;
  String? get bootstrapError => _bootstrapError;
  List<String> get knownHouseholdIds =>
      _packSessionStore?.getKnownHouseholdIds() ?? const <String>[];
  SitterPass? get activeSitterPass => household?.sitterPass;
  Household? get household => _session.household;
  List<FeedingEvent> get history => _session.history;
  List<TreatEvent> get recentTreats => _session.recentTreats;
  bool get isHistoryExpanded => _session.isHistoryExpanded;
  bool get isLoadingHistory => _session.isLoadingHistory;
  bool get isLoadingMoreHistory => _session.isLoadingMoreHistory;
  int get historyLimit => _session.historyLimit;
  bool get canLoadMoreHistory => _session.canLoadMoreHistory;
  bool get supportsPushNotifications => _pushNotificationService?.isSupportedPlatform ?? false;
  bool get pushPermissionGranted => _pushNotificationService?.isPermissionGranted ?? false;
  bool get treatAlertsEnabled => _pushNotificationService?.treatAlertsEnabled ?? false;
  bool get supportsMissedMealReminders => _mealReminderService.isSupportedPlatform;
  bool get missedMealRemindersEnabled => _mealReminderService.missedMealRemindersEnabled;
  List<MealReminderOccurrence> get plannedReminders => _mealReminderService.latestPlannedReminders;
  NfcTagWriterService get nfcTagWriter => _nfcTagWriterService;
  String? get pendingUnclaimedTagToken => _pendingUnclaimedTagToken;
  bool get isClaimingNfcTag => _isClaimingNfcTag;
  bool get isLoading => _session.isLoading;
  bool get isLoggingMeal => _actions.isLoggingMeal;
  bool get isUndoing => _actions.isUndoing;
  bool get isUpdatingSettings => _actions.isUpdatingSettings;
  bool get isLoggingTreat => _actions.isLoggingTreat;
  TreatPreset? get activeLoggingPreset => _actions.activeLoggingPreset;
  Set<String> get deletingTreatIds => _actions.deletingTreatIds;
  bool get isSwitchingMember => _session.isSwitchingMember;
  String? get errorMessage => _errorMessage;
  String get currentMemberUid => _session.currentMemberUid;
  String get currentMemberName => _session.currentMemberName;
  bool get isDeviceBound => _session.isDeviceBound;
  bool get needsScoopHolderPrompt => _session.needsScoopHolderPrompt;
  bool get isSitterMode => _session.isSitterModeAt(_clock());
  bool get canEditSettings => !isSitterMode;
  bool get canSimulatePartner => _session.canSimulatePartner;

  /// Returns `true` when the active user can delete/undo a meal or treat entry.
  bool canDeleteEntry(String actorUid, DateTime eventTime) =>
      !isSitterMode ||
      (actorUid == currentMemberUid &&
          HouseholdStatePolicy.canSitterUndo(
            eventTime: eventTime,
            now: _clock(),
          ));

  MealSchedule get schedule => household?.schedule ?? const MealSchedule();
  int get dailyTreatLimit => household?.dailyTreatLimit ?? 4;
  DateTime get currentNow => _clock();
  String get currentLogicalDate => schedule.logicalDateFor(_clock());
  ActiveMealWindow get activeWindow => ActiveMealWindow.forTime(_clock(), schedule: schedule);
  Set<String> get todayLoggedWindowIds =>
      household?.fedWindowIdsForDate(activeWindow.windowDate) ?? const <String>{};
  FeedingEvent? get currentWindowFeeding => household?.feedingForWindow(activeWindow);
  bool get isCurrentWindowFed => currentWindowFeeding != null;
  List<TreatEvent> get todayTreats =>
      household?.treatsForDate(currentLogicalDate) ?? const <TreatEvent>[];
  int get todayTreatCount => household?.treatCountForDate(currentLogicalDate) ?? 0;
  int get todayTreatCalories => household?.treatCaloriesForDate(currentLogicalDate) ?? 0;
  bool get isOverTreatLimit => household?.isOverTreatLimit(currentLogicalDate) ?? false;
  List<PendingUndoEntry> get undoStack => _undoController.entries;
  PendingUndoEntry? get activeUndoEntry => _undoController.activeEntry;
  int get pendingUndoCount => _undoController.length;
  int get undoSecondsRemaining => _undoController.secondsRemaining;
  bool get canUndo => _undoController.canUndo;
  String get undoBannerText => _undoController.bannerText;
  String? get partnerNotificationBanner => _partnerNotificationBanner;
  HomeWidgetSnapshot? get widgetSnapshot => _widgetSyncService.latestSnapshot;

  void toggleHistoryExpanded() => _session.toggleHistoryExpanded();
  void loadMoreHistory() => _session.loadMoreHistory();

  Future<void> enterDemoMode() async {
    if (_isDisposed) return;
    final demoRepo = _demoRepositoryFactory();
    _pendingUnclaimedTagToken = null;
    if (!_nfcTagWriterInjected) {
      _nfcTagWriterService = NfcTagWriterService(repository: demoRepo);
    }
    await _session.enterDemoMode(demoRepo);
    _scheduleWindowTransitionTimer();
  }

  Future<void> exitDemoMode() async {
    if (_isDisposed) return;
    _pendingUnclaimedTagToken = null;
    if (!_nfcTagWriterInjected) _nfcTagWriterService = _primaryNfcTagWriter;
    await _session.exitDemoMode();
    _windowTransitionTimer?.cancel();
    _windowTransitionTimer = null;
  }

  Future<GoogleLinkResult> linkOrSignInWithGoogle({
    bool rethrowOnError = false,
  }) =>
      _accountBackup.linkOrSignInWithGoogle(rethrowOnError: rethrowOnError);

  Future<void> leaveActiveHousehold({bool rethrowOnError = false}) =>
      _accountBackup.leaveActiveHousehold(rethrowOnError: rethrowOnError);

  Future<void> deleteAccountAndData({bool rethrowOnError = false}) =>
      _accountBackup.deleteAccountAndData(rethrowOnError: rethrowOnError);

  Future<SitterPass?> createOrRotateSitterPass({
    Duration? expiresIn,
    bool rethrowOnError = false,
  }) =>
      _accountBackup.createOrRotateSitterPass(
        expiresIn: expiresIn,
        rethrowOnError: rethrowOnError,
      );

  Future<void> revokeSitterPass({bool rethrowOnError = false}) =>
      _accountBackup.revokeSitterPass(rethrowOnError: rethrowOnError);

  Future<void> switchHouseholdById(String householdId) => _session.switchHouseholdById(householdId);

  Future<void> joinAsSitter({
    required String sitterToken,
    String sitterName = 'Dog Sitter',
  }) async {
    await _session.joinAsSitter(
      sitterToken: sitterToken,
      sitterName: sitterName,
    );
  }

  Future<void> setTreatAlertsEnabled(bool enabled) async {
    await _pushNotificationService?.setTreatAlertsEnabled(enabled);
    _notifyIfActive();
  }

  Future<void> setMissedMealRemindersEnabled(bool enabled) async {
    await _mealReminderService.setMissedMealRemindersEnabled(enabled);
    _notifyIfActive();
    final currentHousehold = household;
    if (currentHousehold != null) {
      await _mealReminderService.syncHouseholdReminders(
        household: currentHousehold,
        now: _clock(),
        memberName: _session.currentMemberName,
      );
      _notifyIfActive();
    }
  }

  Future<bool> requestPushPermission() async {
    final granted = await _pushNotificationService?.requestNotificationPermission() ?? false;
    _notifyIfActive();
    return granted;
  }

  void retryHouseholdSubscription() => _session.retryHouseholdSubscription();

  Future<void> markPetFed({bool isExtraMeal = false}) async {
    await _actions.markPetFed(isExtraMeal: isExtraMeal);
  }

  Future<TreatEvent?> logQuickTreat(
    TreatPreset preset, {
    bool rethrowOnError = false,
  }) =>
      _actions.logTreat(
        preset: preset,
        quantity: 1,
        caloriesPerUnit: preset.defaultCalories,
        rethrowOnError: rethrowOnError,
      );

  Future<TreatEvent?> logCustomTreat({
    required String label,
    int quantity = 1,
    int caloriesPerUnit = 30,
    String? note,
    bool rethrowOnError = false,
  }) =>
      _actions.logTreat(
        preset: TreatPreset.custom,
        customLabel: label,
        quantity: quantity,
        caloriesPerUnit: caloriesPerUnit,
        note: note,
        rethrowOnError: rethrowOnError,
      );

  Future<void> deleteTreat(String treatId, {bool rethrowOnError = false}) =>
      _actions.deleteTreat(treatId, rethrowOnError: rethrowOnError);

  Future<bool> updateHouseholdSettings({
    MealSchedule? schedule,
    int? dailyTreatLimit,
    String? petName,
    PetAvatar? petAvatar,
    String? petSubtitle,
    int? weightLbs,
    String? careNotes,
    bool clearPetSubtitle = false,
    bool clearWeightLbs = false,
    bool clearCareNotes = false,
    bool rethrowOnError = false,
  }) async {
    final saved = await _actions.updateHouseholdSettings(
      schedule: schedule,
      dailyTreatLimit: dailyTreatLimit,
      petName: petName,
      petAvatar: petAvatar,
      petSubtitle: petSubtitle,
      weightLbs: weightLbs,
      careNotes: careNotes,
      clearPetSubtitle: clearPetSubtitle,
      clearWeightLbs: clearWeightLbs,
      clearCareNotes: clearCareNotes,
      rethrowOnError: rethrowOnError,
    );
    if (saved &&
        !_isDisposed &&
        schedule != null &&
        schedule.allWindows.any((w) => w.hasActiveReminder) &&
        supportsPushNotifications &&
        !pushPermissionGranted) {
      unawaited(requestPushPermission());
    }
    return saved;
  }

  Future<void> simulatePartnerFeed({bool rethrowOnError = false}) =>
      _actions.simulatePartnerFeed(rethrowOnError: rethrowOnError);

  void dismissPartnerBanner() {
    if (_isDisposed || _partnerNotificationBanner == null) return;
    _partnerNotificationBanner = null;
    notifyListeners();
  }

  void dismissError() {
    if (_isDisposed || _errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> undoLastAction() => _actions.undoLastAction();
  Future<void> undoLastFeed() => undoLastAction();

  Future<void> switchActiveMember({
    required String uid,
    required String name,
    bool rethrowOnError = false,
  }) async {
    await _session.switchActiveMember(
      uid: uid,
      name: name,
      rethrowOnError: rethrowOnError,
    );
    final currentHousehold = household;
    if (!_isDisposed && currentHousehold != null) {
      unawaited(
        _mealReminderService.syncHouseholdReminders(
          household: currentHousehold,
          now: _clock(),
          memberName: _session.currentMemberName,
        ),
      );
    }
  }

  Future<void> bindScoopHolder({
    required String uid,
    required String name,
    bool rethrowOnError = false,
  }) =>
      switchActiveMember(uid: uid, name: name, rethrowOnError: rethrowOnError);

  Future<void> createNewHousehold({
    required String memberName,
    required String petName,
    PetAvatar petAvatar = PetAvatar.doodle,
    String? petSubtitle,
    int? weightLbs,
    String? careNotes,
  }) =>
      _session.createNewHousehold(
        memberName: memberName,
        petName: petName,
        petAvatar: petAvatar,
        petSubtitle: petSubtitle,
        weightLbs: weightLbs,
        careNotes: careNotes,
      );

  Future<void> joinHousehold({
    required String joinCode,
    required String memberName,
  }) =>
      _session.joinHousehold(joinCode: joinCode, memberName: memberName);

  Future<void> handleIncomingUri(Uri uri) => _deepLinkCoordinator.handleUri(uri);
  Future<void> handleWidgetFeedAction(String householdId) =>
      _deepLinkCoordinator.handleWidgetFeedAction(householdId);

  void dismissPendingUnclaimedTag() {
    if (_isDisposed || _pendingUnclaimedTagToken == null) return;
    _pendingUnclaimedTagToken = null;
    notifyListeners();
  }

  Future<bool> claimPendingNfcTag({
    bool logMealAfterClaim = true,
    String? label,
    bool rethrowOnError = false,
  }) async {
    final token = _pendingUnclaimedTagToken;
    final currentHousehold = household;
    if (_isDisposed || _isClaimingNfcTag || token == null || currentHousehold == null) {
      return false;
    }
    if (_session.isSitterModeAt(_clock())) {
      const msg = 'Dog sitters cannot link NFC tags.';
      if (rethrowOnError) throw StateError(msg);
      _captureError(msg);
      return false;
    }

    _isClaimingNfcTag = true;
    if (!rethrowOnError) _errorMessage = null;
    notifyListeners();

    try {
      await _session.repository.claimNfcTag(
        tagToken: token,
        householdId: currentHousehold.id,
        claimedByUid: _session.currentMemberUid,
        label: label ?? 'Kibble Bin',
      );
      if (_isDisposed) return false;
      _pendingUnclaimedTagToken = null;

      if (logMealAfterClaim) {
        final result = await _actions.markPetFedDetailed(isExtraMeal: false);
        if (_isDisposed) return false;
        if (result.ok && _errorMessage == null) {
          final petName = household?.petName ?? currentHousehold.petName;
          _partnerNotificationBanner = result.wasNewlyLogged
              ? '🏷️ Linked Snoop Tap Tag & logged ${activeWindow.label} for $petName!'
              : "🏷️ Linked Snoop Tap Tag — ${activeWindow.label} was already logged!";
        }
      } else {
        _partnerNotificationBanner =
            "🏷️ Linked Snoop Tap Tag to ${currentHousehold.petName}'s Kibble Bin!";
      }
      notifyListeners();
      return true;
    } on Object catch (e) {
      if (rethrowOnError) rethrow;
      _captureError(e);
      return false;
    } finally {
      _isClaimingNfcTag = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  void refreshForClockChange() {
    if (_isDisposed || _session.isWelcomeMode) return;
    final now = _clock();
    final currentHousehold = household;
    if (currentHousehold != null) _syncWidgetAndReminders(currentHousehold, now: now);
    _scheduleWindowTransitionTimer();
    notifyListeners();
  }

  void cancelWindowTransitionTimer() {
    _isWindowTimerPaused = true;
    _windowTransitionTimer?.cancel();
    _windowTransitionTimer = null;
  }

  void ensureWindowTransitionTimer() {
    if (_isDisposed || _session.isWelcomeMode) return;
    _isWindowTimerPaused = false;
    _scheduleWindowTransitionTimer();
  }

  DeepLinkCoordinator _buildDeepLinkCoordinator(
    HouseholdRepository repository,
  ) =>
      DeepLinkCoordinator(
        repository: repository,
        getRepository: () => _session.repository,
        isDisposed: () => _isDisposed,
        isLoggingMeal: () => _actions.isLoggingMeal,
        ensureSignedIn: () async {
          await _session.ensureSignedInIfNeeded();
        },
        getNow: _clock,
        waitForHouseholdLoaded: _session.waitForHouseholdLoaded,
        waitForDeviceBound: _session.waitForDeviceBound,
        getHousehold: () => _session.household,
        getHouseholdId: () => _session.householdId,
        getCurrentMemberUid: () => _session.currentMemberUid,
        getCurrentMemberName: () => _session.currentMemberName,
        getActiveWindow: () => activeWindow,
        getErrorMessage: () => _errorMessage,
        switchToLoadedHousehold: _session.switchToLoadedHousehold,
        logMealForTapDetailed: () => _actions.markPetFedDetailed(isExtraMeal: false),
        joinHousehold: _session.joinHousehold,
        joinAsSitter: _session.joinAsSitter,
        activateSitterPersona: (banner) {
          _session.activateSitterPersona();
          _errorMessage = null;
          _partnerNotificationBanner = banner;
          notifyListeners();
        },
        showBanner: (banner) {
          _partnerNotificationBanner = banner;
          notifyListeners();
        },
        reportError: _captureError,
        onUnclaimedTagScanned: (tagToken) {
          if (_isDisposed) return;
          _pendingUnclaimedTagToken = tagToken;
          notifyListeners();
        },
      );

  void _syncWidgetAndReminders(Household household, {DateTime? now}) {
    if (_session.isTransientDemo) return;
    final effectiveNow = now ?? _clock();
    _widgetSyncService.syncHouseholdState(
      household: household,
      activeWindow: ActiveMealWindow.forTime(
        effectiveNow,
        schedule: household.schedule,
      ),
      now: effectiveNow,
    );
    unawaited(
      _mealReminderService.syncHouseholdReminders(
        household: household,
        now: effectiveNow,
        memberName: _session.currentMemberName,
      ),
    );
  }

  void _scheduleWindowTransitionTimer() {
    _windowTransitionTimer?.cancel();
    _windowTransitionTimer = null;
    if (_isDisposed || _isWindowTimerPaused || _session.isWelcomeMode) return;
    final now = _clock();
    final window = ActiveMealWindow.forTime(now, schedule: schedule);
    final rawDelay = window.nextTransitionTime.difference(now);
    final delay = rawDelay < const Duration(seconds: 1) ? const Duration(seconds: 1) : rawDelay;
    _windowTransitionTimer = Timer(delay, () {
      if (!_isDisposed) refreshForClockChange();
    });
  }

  void _notifyIfActive() {
    if (!_isDisposed) notifyListeners();
  }

  /// Formats thrown errors into concise user-facing text while preserving key details.
  static String formatErrorMessage(Object error) {
    var text = error.toString().trim();
    for (final prefix in const <String>[
      'Bad state: ',
      'Invalid argument(s): ',
      'Exception: ',
    ]) {
      if (text.startsWith(prefix)) text = text.substring(prefix.length).trim();
    }
    if (text.contains('permission-denied')) {
      return 'Permission denied — unable to save to pack cloud ($text).';
    }
    if (text.contains('[cloud_firestore/unavailable]') || text.contains('unavailable')) {
      return 'Network unavailable — could not reach pack cloud ($text).';
    }
    return text;
  }

  void _captureError(Object error) {
    if (_isDisposed) return;
    _errorMessage = formatErrorMessage(error);
    notifyListeners();
  }

  static String formatTimeOfDay(DateTime dateTime) =>
      PartnerActivityDetector.formatTimeOfDay(dateTime);

  @override
  void dispose() {
    _isDisposed = true;
    _pushNotificationService?.onStatusChanged = null;
    _accountBackup.dispose();
    _undoController.dispose();
    _actions.dispose();
    _session.dispose();
    _windowTransitionTimer?.cancel();
    _windowTransitionTimer = null;
    super.dispose();
  }
}
