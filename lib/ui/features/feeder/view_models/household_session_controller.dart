import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/household_repository.dart';
import '../../../../data/repositories/household_state_policy.dart';
import '../../../../data/services/auth_account_service.dart';
import '../../../../data/services/pack_session_store.dart';
import '../../../../data/services/scoop_holder_store.dart';
import '../../../../domain/models/feeding_event.dart';
import '../../../../domain/models/household.dart';
import '../../../../domain/models/pet_avatar.dart';
import '../../../../domain/models/treat_event.dart';
import 'partner_activity_detector.dart';
import 'undo_stack_controller.dart';

/// Manages household/history streams, Welcome & Demo modes, Scoop Holder binding,
/// pack session persistence, deferred anonymous auth, and household transitions.
class HouseholdSessionController {
  HouseholdSessionController({
    required HouseholdRepository repository,
    required ScoopHolderStore? scoopHolderStore,
    PackSessionStore? packSessionStore,
    AuthAccountService? authAccountService,
    required PartnerActivityDetector partnerDetector,
    required UndoStackController undoController,
    required String initialHouseholdId,
    required String initialMemberUid,
    required String initialMemberName,
    bool startOnWelcome = false,
    bool isDemoMode = false,
    DateTime Function()? clock,
    required VoidCallback onChanged,
    required VoidCallback clearError,
    required void Function(String? banner) onPartnerBanner,
    required void Function(Object error) onError,
    required void Function(Household household, {required bool rescheduleTimer}) onHouseholdUpdated,
    void Function(String householdId, String memberUid)? onActiveSessionChanged,
  })  : _repository = repository,
        _primaryRepository = repository,
        _scoopHolderStore = scoopHolderStore,
        _packSessionStore = packSessionStore,
        _authAccountService = authAccountService,
        _partnerDetector = partnerDetector,
        _undoController = undoController,
        _householdId = startOnWelcome ? '' : initialHouseholdId,
        _currentMemberUid = initialMemberUid,
        _primaryMemberUid = initialMemberUid,
        _currentMemberName = initialMemberName,
        _primaryMemberName = initialMemberName,
        _isWelcomeMode = startOnWelcome,
        _isDemoMode = isDemoMode,
        _isLoading = !startOnWelcome,
        _clock = clock ?? DateTime.now,
        _onChanged = onChanged,
        _clearError = clearError,
        _onPartnerBanner = onPartnerBanner,
        _onError = onError,
        _onHouseholdUpdated = onHouseholdUpdated,
        _onActiveSessionChanged = onActiveSessionChanged {
    _initScoopHolderBinding(initialMemberUid);
    _primaryMemberUid = _currentMemberUid;
    _primaryMemberName = _currentMemberName;
    _primaryIsDeviceBound = _isDeviceBound;
    if (!startOnWelcome) {
      subscribeToHousehold(_householdId);
    }
  }

  static const int defaultHistoryLimit = 20;
  static const int historyPageStep = 20;
  static const int maxHistoryLimit = 100;

  final HouseholdRepository _primaryRepository;
  final ScoopHolderStore? _scoopHolderStore;
  final PackSessionStore? _packSessionStore;
  final AuthAccountService? _authAccountService;
  final PartnerActivityDetector _partnerDetector;
  final UndoStackController _undoController;
  final DateTime Function() _clock;
  final VoidCallback _onChanged;
  final VoidCallback _clearError;
  final void Function(String? banner) _onPartnerBanner;
  final void Function(Object error) _onError;
  final void Function(Household household, {required bool rescheduleTimer}) _onHouseholdUpdated;
  final void Function(String householdId, String memberUid)? _onActiveSessionChanged;

  HouseholdRepository _repository;
  String _householdId;
  String _currentMemberUid;
  String _currentMemberName;
  String _primaryMemberUid;
  String _primaryMemberName;
  bool _primaryIsDeviceBound = true;
  bool _isDeviceBound = true;
  bool _isWelcomeMode;
  bool _isDemoMode;
  bool _isTransientDemo = false;
  bool _hasSyncedMissingMemberOnLoad = false;
  bool _isHistoryExpanded = false;
  bool _isLoadingHistory = false;
  bool _isLoadingMoreHistory = false;
  int _historyLimit = defaultHistoryLimit;
  bool _feedingsFirstEventReceived = false;
  bool _treatsFirstEventReceived = false;
  bool _isLoading;
  bool _isSwitchingHousehold = false;
  bool _isSwitchingMember = false;
  bool _isDisposed = false;

  Household? _household;
  List<FeedingEvent> _history = const <FeedingEvent>[];
  List<TreatEvent> _recentTreats = const <TreatEvent>[];

  StreamSubscription<Household?>? _householdSub;
  StreamSubscription<List<FeedingEvent>>? _historySub;
  StreamSubscription<List<TreatEvent>>? _treatHistorySub;
  Completer<void>? _initialLoadCompleter;
  Completer<void>? _bindingCompleter;

  HouseholdRepository get repository => _repository;
  Household? get household => _household;
  List<FeedingEvent> get history => _history;
  List<TreatEvent> get recentTreats => _recentTreats;
  bool get isHistoryExpanded => _isHistoryExpanded;
  bool get isLoadingHistory => _isLoadingHistory;
  bool get isLoadingMoreHistory => _isLoadingMoreHistory;
  int get historyLimit => _historyLimit;
  bool get canLoadMoreHistory =>
      _isHistoryExpanded &&
      _historyLimit < maxHistoryLimit &&
      (_history.length >= _historyLimit || _recentTreats.length >= _historyLimit);
  bool get isLoading => _isLoading;
  bool get isWelcomeMode => _isWelcomeMode;
  bool get isDemoMode => _isDemoMode;
  bool get isTransientDemo => _isTransientDemo;
  bool get isSwitchingMember => _isSwitchingMember;
  String get householdId => _householdId;
  String get currentMemberUid => _currentMemberUid;
  String get currentMemberName => _currentMemberName;
  bool get isDeviceBound => _isDeviceBound;
  bool get needsScoopHolderPrompt => !_isDeviceBound;
  bool get isSitterMode => isSitterModeAt(_clock());
  bool get canSimulatePartner => _repository is InMemoryHouseholdRepository;

  bool isSitterModeAt(DateTime now) {
    final currentHousehold = _household;
    if (currentHousehold == null) return false;
    if (currentHousehold.isMember(_currentMemberUid)) return false;
    return currentHousehold.isActiveSitter(_currentMemberUid, now) ||
        _currentMemberName == 'Dog Sitter';
  }

  void setMemberUid(String uid) {
    _currentMemberUid = uid;
    if (!_isDemoMode) _primaryMemberUid = uid;
  }

  /// Lazily signs in anonymously only when outside Demo Mode and an auth service is wired.
  Future<AccountStatus?> ensureSignedInIfNeeded() async {
    if (_isDemoMode || _authAccountService == null) return null;
    final status = await _authAccountService.ensureSignedIn();
    if (_isDisposed) return status;
    final uid = status.uid?.trim();
    if (uid != null && uid.isNotEmpty) setMemberUid(uid);
    return status;
  }

  /// Enters isolated offline Demo Mode with zero Auth calls or persisted pack changes.
  Future<void> enterDemoMode(HouseholdRepository demoRepository) async {
    if (_isDisposed) return;
    if (!_isDemoMode) {
      _primaryMemberUid = _currentMemberUid;
      _primaryMemberName = _currentMemberName;
      _primaryIsDeviceBound = _isDeviceBound;
    } else if (_repository is InMemoryHouseholdRepository &&
        !identical(_repository, _primaryRepository) &&
        !identical(_repository, demoRepository)) {
      (_repository as InMemoryHouseholdRepository).dispose();
    }
    _householdSub?.cancel();
    _cancelHistoryStreams();
    _undoController.clear();
    _repository = demoRepository;
    _isDemoMode = true;
    _isTransientDemo = true;
    _isWelcomeMode = false;
    _currentMemberUid = HouseholdStatePolicy.keniUid;
    _currentMemberName = 'Keni';
    _isDeviceBound = true;
    _completeCompleter(_bindingCompleter);
    _householdId = HouseholdStatePolicy.defaultHouseholdId;
    _hasSyncedMissingMemberOnLoad = false;
    subscribeToHousehold(_householdId);
  }

  /// Exits Demo Mode (disposing transient demo repo) and returns to Welcome mode.
  Future<void> exitDemoMode() async {
    if (_isDisposed) return;
    if (_isDemoMode) {
      _householdSub?.cancel();
      _cancelHistoryStreams();
      _undoController.clear();
      if (_repository is InMemoryHouseholdRepository &&
          !identical(_repository, _primaryRepository)) {
        (_repository as InMemoryHouseholdRepository).dispose();
      }
      _repository = _primaryRepository;
      _currentMemberUid = _primaryMemberUid;
      _currentMemberName = _primaryMemberName;
      _isDeviceBound = _primaryIsDeviceBound;
      _isDemoMode = false;
      _isTransientDemo = false;
    }
    enterWelcomeMode();
  }

  /// Returns to the idle Welcome state with zero active Firestore subscriptions.
  void enterWelcomeMode({bool clearMemberBinding = false}) {
    if (_isDisposed) return;
    _householdSub?.cancel();
    _householdSub = null;
    _cancelHistoryStreams();
    _undoController.clear();
    _partnerDetector.reset();
    _clearError();
    _onPartnerBanner(null);
    _householdId = '';
    _household = null;
    _history = const <FeedingEvent>[];
    _recentTreats = const <TreatEvent>[];
    _isLoading = false;
    _isWelcomeMode = true;
    _hasSyncedMissingMemberOnLoad = false;
    _completeCompleter(_initialLoadCompleter);
    if (clearMemberBinding) {
      _currentMemberUid = '';
      _currentMemberName = '';
      _primaryMemberUid = '';
      _primaryMemberName = '';
      _isDeviceBound = false;
      _primaryIsDeviceBound = false;
      _bindingCompleter = Completer<void>();
    }
    _onChanged();
  }

  void _initScoopHolderBinding(String fallbackUid) {
    final store = _scoopHolderStore;
    if (store == null) return;
    final storedName = store.getMemberName()?.trim();
    if (storedName == null || storedName.isEmpty) {
      _isDeviceBound = false;
      _bindingCompleter = Completer<void>();
      return;
    }
    _isDeviceBound = true;
    _currentMemberName = HouseholdStatePolicy.sanitizeName(
      storedName,
      fallback: 'Member',
      maxLength: 50,
    );
    if (_repository is InMemoryHouseholdRepository) {
      final storedUid = store.getMemberUid()?.trim();
      _currentMemberUid = (storedUid != null && storedUid.isNotEmpty)
          ? storedUid
          : HouseholdStatePolicy.resolveInMemoryUidForName(
              storedName,
              fallback: fallbackUid,
            );
    }
  }

  /// Subscribes to the primary `households/{id}` stream and optionally history streams.
  void subscribeToHousehold(String householdId, {Household? initialHousehold}) {
    _householdSub?.cancel();
    _cancelHistoryStreams();
    _clearError();
    _onPartnerBanner(null);
    _history = const <FeedingEvent>[];
    _recentTreats = const <TreatEvent>[];
    _historyLimit = defaultHistoryLimit;
    _partnerDetector.reset();
    _isWelcomeMode = false;

    if (initialHousehold != null) {
      _partnerDetector.seed(initialHousehold);
      _applyHouseholdSnapshot(initialHousehold);
    } else {
      _household = null;
      _isLoading = true;
      _initialLoadCompleter = Completer<void>();
    }
    if (!_isDisposed) _onChanged();

    _householdSub = _repository.watchHousehold(householdId).listen(
      (updated) => _handleHouseholdSnapshot(householdId, updated),
      onError: (Object error) {
        if (_isDisposed || _householdId != householdId) return;
        _isLoading = false;
        _completeCompleter(_initialLoadCompleter);
        _onError(error);
      },
    );

    if (_isHistoryExpanded) _subscribeToHistoryStreams(householdId);
  }

  void _handleHouseholdSnapshot(String householdId, Household? updated) {
    if (_isDisposed || _householdId != householdId) return;
    if (updated != null) {
      if (!_partnerDetector.hasSeeded) {
        _partnerDetector.seed(updated);
      } else {
        final banner = _partnerDetector.detectUpdates(
          updated,
          currentMemberUid: _currentMemberUid,
        );
        if (banner != null) _onPartnerBanner(banner);
      }
      if (_isDeviceBound &&
          !_hasSyncedMissingMemberOnLoad &&
          updated.isMember(_currentMemberUid) == false &&
          !updated.isActiveSitter(_currentMemberUid, _clock()) &&
          !isSitterModeAt(_clock())) {
        _hasSyncedMissingMemberOnLoad = true;
        unawaited(_syncBoundMemberName(updated.id));
      }
      _applyHouseholdSnapshot(updated);
    } else {
      _household = null;
      _isLoading = false;
      _completeCompleter(_initialLoadCompleter);
    }
    _onChanged();
  }

  void _applyHouseholdSnapshot(Household household) {
    _household = household;
    _isLoading = false;
    _completeCompleter(_initialLoadCompleter);
    _onHouseholdUpdated(household, rescheduleTimer: true);
  }

  void toggleHistoryExpanded() {
    if (_isDisposed || _isWelcomeMode || _householdId.isEmpty) return;
    _isHistoryExpanded = !_isHistoryExpanded;
    if (_isHistoryExpanded) {
      _subscribeToHistoryStreams(_householdId);
    } else {
      _historyLimit = defaultHistoryLimit;
      _cancelHistoryStreams();
    }
    _onChanged();
  }

  void loadMoreHistory() {
    if (_isDisposed || !_isHistoryExpanded || _isLoadingMoreHistory || !canLoadMoreHistory) {
      return;
    }
    _historyLimit = (_historyLimit + historyPageStep).clamp(
      defaultHistoryLimit,
      maxHistoryLimit,
    );
    _subscribeToHistoryStreams(_householdId, preserveExistingEntries: true);
    _onChanged();
  }

  void applyOptimisticHousehold(
    Household updated, {
    bool syncWidgetNow = true,
    bool rescheduleTimer = false,
  }) {
    _household = updated;
    if (syncWidgetNow) _onHouseholdUpdated(updated, rescheduleTimer: rescheduleTimer);
  }

  /// Switches the active household to an already loaded [target] snapshot.
  void switchToLoadedHousehold(Household target) {
    _householdId = target.id;
    _isWelcomeMode = false;
    _undoController.clear();
    subscribeToHousehold(target.id, initialHousehold: target);
    if (!_isDemoMode) {
      unawaited(
        _persistSession(
          target.id,
          clearSitterToken: target.isMember(_currentMemberUid),
        ),
      );
      _onActiveSessionChanged?.call(target.id, _currentMemberUid);
    }
  }

  /// Fetches and switches the active household by ID, persisting session metadata.
  Future<void> switchHouseholdById(String householdId) async {
    final targetId = householdId.trim();
    if (_isDisposed || targetId.isEmpty || _isSwitchingHousehold) return;
    _isSwitchingHousehold = true;
    try {
      final target = await _repository.watchHousehold(targetId).first;
      if (_isDisposed) return;
      if (target == null) {
        throw StateError(
          'Household "$targetId" was not found for this account.',
        );
      }
      _householdId = target.id;
      _isWelcomeMode = false;
      _undoController.clear();
      subscribeToHousehold(target.id, initialHousehold: target);
      if (!_isDemoMode) {
        await _persistSession(
          target.id,
          clearSitterToken: target.isMember(_currentMemberUid),
        );
        _onActiveSessionChanged?.call(target.id, _currentMemberUid);
      }
    } finally {
      _isSwitchingHousehold = false;
    }
  }

  void retryHouseholdSubscription() {
    if (_isDisposed || _isWelcomeMode || _householdId.isEmpty) return;
    subscribeToHousehold(_householdId);
  }

  Future<void> switchActiveMember({
    required String uid,
    required String name,
    bool rethrowOnError = false,
  }) async {
    if (_isDisposed || _isSwitchingMember) return;
    final cleanName = HouseholdStatePolicy.sanitizeName(
      name,
      fallback: 'Member',
      maxLength: 50,
    );
    final previousUid = _currentMemberUid;
    final previousName = _currentMemberName;
    final wasBound = _isDeviceBound;

    _isSwitchingMember = true;
    if (_repository is InMemoryHouseholdRepository) _currentMemberUid = uid;
    _currentMemberName = cleanName;
    if (!rethrowOnError) _clearError();
    _onChanged();

    try {
      final currentHousehold = _household;
      if (!_isDisposed && currentHousehold != null) {
        try {
          await _repository.updateMemberName(
            householdId: currentHousehold.id,
            memberUid: _currentMemberUid,
            memberName: cleanName,
          );
        } on Object catch (e) {
          if (rethrowOnError) {
            if (!_isDisposed) {
              _currentMemberUid = previousUid;
              _currentMemberName = previousName;
              _isDeviceBound = wasBound;
            }
            rethrow;
          }
          _onError(e);
        }
      }
      if (_isDisposed) return;
      _bindLocalMember(cleanName);
      if (!_isTransientDemo) {
        await _scoopHolderStore?.saveScoopHolder(
          name: cleanName,
          uid: _currentMemberUid,
        );
      }
    } finally {
      _isSwitchingMember = false;
      if (!_isDisposed) _onChanged();
    }
  }

  Future<void> createNewHousehold({
    required String memberName,
    required String petName,
    PetAvatar petAvatar = PetAvatar.doodle,
    String? petSubtitle,
    int? weightLbs,
    String? careNotes,
  }) =>
      _switchHousehold(
        () => _repository.createHousehold(
          memberUid: _currentMemberUid,
          memberName: memberName,
          petName: petName,
          petAvatar: petAvatar,
          petSubtitle: petSubtitle,
          weightLbs: weightLbs,
          careNotes: careNotes,
        ),
        memberName: memberName,
        fallbackName: 'Owner',
      );

  Future<void> joinHousehold({
    required String joinCode,
    required String memberName,
  }) =>
      _switchHousehold(
        () => _repository.joinHouseholdByCode(
          joinCode: joinCode,
          memberUid: _currentMemberUid,
          memberName: memberName,
        ),
        memberName: memberName,
        fallbackName: 'Member',
      );

  /// Lazily signs in and redeems a revocable [sitterToken], persisting active sitter state.
  Future<Household?> joinAsSitter({
    required String sitterToken,
    String sitterName = 'Dog Sitter',
  }) async {
    if (_isDisposed || _isSwitchingHousehold) return null;
    _isSwitchingHousehold = true;
    try {
      await ensureSignedInIfNeeded();
      if (_isDisposed) return null;
      final cleanToken = sitterToken.trim();
      final target = await _repository.joinAsSitterByToken(
        sitterToken: cleanToken,
        sitterUid: _currentMemberUid,
        sitterName: sitterName,
      );
      if (_isDisposed) return null;
      _bindLocalMember(
        HouseholdStatePolicy.sanitizeName(
          sitterName,
          fallback: 'Dog Sitter',
          maxLength: 50,
        ),
      );
      _householdId = target.id;
      _isWelcomeMode = false;
      subscribeToHousehold(target.id, initialHousehold: target);
      if (!_isDemoMode) {
        await _persistSession(target.id, sitterToken: cleanToken);
        _onActiveSessionChanged?.call(target.id, _currentMemberUid);
      }
      return target;
    } finally {
      _isSwitchingHousehold = false;
    }
  }

  void activateSitterPersona() {
    _currentMemberName = 'Dog Sitter';
    _isDeviceBound = true;
    _completeCompleter(_bindingCompleter);
  }

  Future<void> waitForHouseholdLoaded() => _awaitIf(!_isLoading, _initialLoadCompleter);

  Future<void> waitForDeviceBound() => _awaitIf(_isDeviceBound, _bindingCompleter);

  void dispose() {
    _isDisposed = true;
    _completeCompleter(_initialLoadCompleter);
    _completeCompleter(_bindingCompleter);
    _householdSub?.cancel();
    _cancelHistoryStreams();
    if (_isTransientDemo &&
        _repository is InMemoryHouseholdRepository &&
        !identical(_repository, _primaryRepository)) {
      (_repository as InMemoryHouseholdRepository).dispose();
    }
  }

  Future<void> _switchHousehold(
    Future<Household> Function() loadHousehold, {
    required String memberName,
    required String fallbackName,
  }) async {
    if (_isDisposed || _isSwitchingHousehold) return;
    _isSwitchingHousehold = true;
    try {
      await ensureSignedInIfNeeded();
      if (_isDisposed) return;
      final target = await loadHousehold();
      if (_isDisposed) return;
      _bindLocalMember(
        HouseholdStatePolicy.sanitizeName(
          memberName,
          fallback: fallbackName,
          maxLength: 50,
        ),
      );
      _householdId = target.id;
      _isWelcomeMode = false;
      subscribeToHousehold(target.id, initialHousehold: target);
      if (!_isTransientDemo) {
        await _scoopHolderStore?.saveScoopHolder(
          name: _currentMemberName,
          uid: _currentMemberUid,
        );
      }
      if (!_isDemoMode) {
        await _persistSession(target.id, clearSitterToken: true);
        _onActiveSessionChanged?.call(target.id, _currentMemberUid);
      }
    } finally {
      _isSwitchingHousehold = false;
    }
  }

  Future<void> _persistSession(
    String householdId, {
    String? sitterToken,
    bool clearSitterToken = false,
  }) async {
    final store = _packSessionStore;
    if (store == null) return;
    await store.addKnownHouseholdId(householdId);
    await store.setActiveHouseholdId(householdId);
    if (sitterToken != null) {
      await store.setActiveSitterToken(sitterToken);
    } else if (clearSitterToken) {
      await store.setActiveSitterToken(null);
    }
  }

  void _bindLocalMember(String name) {
    _currentMemberName = name;
    _isDeviceBound = true;
    _completeCompleter(_bindingCompleter);
    _undoController.clear();
  }

  Future<void> _awaitIf(bool alreadyReady, Completer<void>? completer) async {
    if (alreadyReady || completer == null || completer.isCompleted) return;
    await completer.future;
  }

  void _subscribeToHistoryStreams(
    String householdId, {
    bool preserveExistingEntries = false,
  }) {
    _cancelHistoryStreams();
    _feedingsFirstEventReceived = false;
    _treatsFirstEventReceived = false;
    _isLoadingHistory = !preserveExistingEntries;
    _isLoadingMoreHistory = preserveExistingEntries;
    _historySub = _watchScoped(
      householdId,
      _repository.watchRecentFeedings(householdId, limit: _historyLimit),
      (events) => _history = events,
      () => _feedingsFirstEventReceived = true,
    );
    _treatHistorySub = _watchScoped(
      householdId,
      _repository.watchRecentTreats(householdId, limit: _historyLimit),
      (treats) => _recentTreats = treats,
      () => _treatsFirstEventReceived = true,
    );
  }

  StreamSubscription<T> _watchScoped<T>(
    String householdId,
    Stream<T> stream,
    void Function(T value) assign,
    VoidCallback markLoaded,
  ) =>
      stream.listen(
        (value) {
          if (_isDisposed || _householdId != householdId) return;
          assign(value);
          _markHistoryLoaded(markLoaded);
          _onChanged();
        },
        onError: (Object e) {
          if (_isDisposed || _householdId != householdId) return;
          _markHistoryLoaded(markLoaded);
          _onError(e);
        },
      );

  void _markHistoryLoaded(VoidCallback markLoaded) {
    markLoaded();
    if (_feedingsFirstEventReceived && _treatsFirstEventReceived) {
      _isLoadingHistory = false;
      _isLoadingMoreHistory = false;
    }
  }

  void _cancelHistoryStreams() {
    _historySub?.cancel();
    _treatHistorySub?.cancel();
    _historySub = null;
    _treatHistorySub = null;
    _isLoadingHistory = false;
    _isLoadingMoreHistory = false;
  }

  Future<void> _syncBoundMemberName(String householdId) async {
    if (_isDisposed) return;
    try {
      await _repository.updateMemberName(
        householdId: householdId,
        memberUid: _currentMemberUid,
        memberName: _currentMemberName,
      );
    } on Object {
      // Best-effort registration when missing on cold start; never clobbers or blocks UI.
    }
  }

  void _completeCompleter(Completer<void>? completer) {
    if (completer != null && !completer.isCompleted) completer.complete();
  }
}
