import 'package:flutter/foundation.dart';

import '../../../../data/services/auth_account_service.dart';
import '../../../../data/services/meal_reminder_service.dart';
import '../../../../data/services/notification_prefs_store.dart';
import '../../../../data/services/pack_session_store.dart';
import '../../../../data/services/scoop_holder_store.dart';
import '../../../../domain/models/household.dart';
import '../../../../domain/models/sitter_pass.dart';
import 'household_session_controller.dart';

/// Manages optional Google account backup/restore, leaving or deleting households,
/// Play-Store-compliant account deletion, and revocable Dog Sitter passes.
class AccountBackupController {
  AccountBackupController({
    required HouseholdSessionController session,
    required AuthAccountService? authAccountService,
    required PackSessionStore? packSessionStore,
    required ScoopHolderStore? scoopHolderStore,
    required NotificationPrefsStore? notificationPrefsStore,
    required MealReminderService mealReminderService,
    required DateTime Function() clock,
    required VoidCallback clearError,
    required VoidCallback onChanged,
    required void Function(String? banner) onPartnerBanner,
    required void Function(Object error) onError,
    Future<void> Function()? onClearReminders,
    Future<void> Function()? onClearWidgetState,
  })  : _session = session,
        _authAccountService = authAccountService,
        _packSessionStore = packSessionStore,
        _scoopHolderStore = scoopHolderStore,
        _notificationPrefsStore = notificationPrefsStore,
        _mealReminderService = mealReminderService,
        _clock = clock,
        _clearError = clearError,
        _onChanged = onChanged,
        _onPartnerBanner = onPartnerBanner,
        _onError = onError,
        _onClearReminders = onClearReminders,
        _onClearWidgetState = onClearWidgetState;

  final HouseholdSessionController _session;
  final AuthAccountService? _authAccountService;
  final PackSessionStore? _packSessionStore;
  final ScoopHolderStore? _scoopHolderStore;
  final NotificationPrefsStore? _notificationPrefsStore;
  final MealReminderService _mealReminderService;
  final DateTime Function() _clock;
  final VoidCallback _clearError;
  final VoidCallback _onChanged;
  final void Function(String? banner) _onPartnerBanner;
  final void Function(Object error) _onError;
  final Future<void> Function()? _onClearReminders;
  final Future<void> Function()? _onClearWidgetState;

  bool _isAccountBusy = false;
  bool _isManagingSitterPass = false;
  bool _isDisposed = false;

  AccountStatus get accountStatus =>
      _authAccountService?.currentStatus ?? const AccountStatus.signedOut();

  bool get isAccountBusy => _isAccountBusy;
  bool get isManagingSitterPass => _isManagingSitterPass;

  /// Links the active anonymous account to Google or restores an existing Google account.
  Future<GoogleLinkResult> linkOrSignInWithGoogle({
    bool rethrowOnError = false,
  }) async {
    if (_isDisposed || _isAccountBusy) return const GoogleLinkCancelled();
    if (_session.isDemoMode) {
      const msg = 'Exit Demo Mode to link or restore a cloud account.';
      if (rethrowOnError) throw StateError(msg);
      _onError(msg);
      return const GoogleLinkRequiresConfig(msg);
    }
    final authService = _authAccountService;
    if (authService == null) {
      const msg = 'Account backup is unavailable in this environment.';
      if (rethrowOnError) throw StateError(msg);
      _onError(msg);
      return const GoogleLinkRequiresConfig(msg);
    }

    _isAccountBusy = true;
    if (!rethrowOnError) _clearError();
    _notifyIfActive();

    try {
      final result = await authService.linkOrSignInWithGoogle();
      if (_isDisposed) return result;

      switch (result) {
        case GoogleLinkLinkedCurrent(:final status):
          await _handleLinkedCurrent(status);
        case GoogleLinkSignedInExisting(:final status):
          await _handleSignedInExisting(status);
        case GoogleLinkCancelled():
          break;
        case GoogleLinkRequiresConfig(:final message):
          if (rethrowOnError) throw StateError(message);
          _onError(message);
      }
      return result;
    } on Object catch (e) {
      if (rethrowOnError) rethrow;
      _onError(e);
      return GoogleLinkRequiresConfig(e.toString());
    } finally {
      _isAccountBusy = false;
      _notifyIfActive();
    }
  }

  /// Leaves the active pack (deleting it if sole member) or clears a local sitter pass.
  Future<void> leaveActiveHousehold({bool rethrowOnError = false}) async {
    if (_isDisposed || _isAccountBusy) return;
    final currentHousehold = _session.household;
    if (currentHousehold == null) return;

    _isAccountBusy = true;
    if (!rethrowOnError) _clearError();
    _notifyIfActive();

    final householdId = currentHousehold.id;
    final memberUid = _session.currentMemberUid;
    final isSitter = !currentHousehold.isMember(memberUid);

    try {
      await _removeDeviceRegistrationBestEffort(householdId);
      if (_isDisposed) return;

      if (isSitter) {
        if (!_session.isDemoMode) {
          await _packSessionStore?.setActiveSitterToken(null);
          await _packSessionStore?.removeKnownHouseholdId(householdId);
        }
      } else {
        await _session.repository.leaveHousehold(
          householdId: householdId,
          memberUid: memberUid,
        );
        if (_isDisposed) return;
        if (!_session.isDemoMode) {
          await _packSessionStore?.removeKnownHouseholdId(householdId);
        }
      }

      if (_isDisposed) return;
      await _switchToRemainingPackOrWelcome(
        excludedHouseholdId: householdId,
        banner: "Left ${currentHousehold.petName}'s pack.",
      );
    } on Object catch (e) {
      if (rethrowOnError) rethrow;
      _onError(e);
    } finally {
      _isAccountBusy = false;
      _notifyIfActive();
    }
  }

  /// Deletes device registrations, leaves/deletes owned packs, removes `/users/{uid}`,
  /// clears local stores/reminders/widget state, deletes the Auth account, and returns
  /// cleanly to Welcome mode with zero new auth UIDs minted.
  Future<void> deleteAccountAndData({bool rethrowOnError = false}) async {
    if (_isDisposed || _isAccountBusy) return;

    _isAccountBusy = true;
    if (!rethrowOnError) _clearError();
    _notifyIfActive();

    final activeHousehold = _session.household;
    final uid = _authAccountService?.currentStatus.uid ?? _session.currentMemberUid;

    try {
      final packIds = await _collectAllKnownHouseholdIds(
        uid: uid,
        activeHouseholdId: activeHousehold?.id,
      );
      if (_isDisposed) return;

      for (final householdId in packIds) {
        await _removeDeviceRegistrationBestEffort(householdId);
        if (_isDisposed) return;
        final isActiveSitter =
            activeHousehold?.id == householdId && !activeHousehold!.isMember(uid);
        if (isActiveSitter) continue;
        try {
          await _session.repository.leaveHousehold(
            householdId: householdId,
            memberUid: uid,
          );
        } on Object {
          // Best-effort skip if already deleted or sitter-only membership.
        }
      }

      if (_isDisposed) return;
      if (uid.trim().isNotEmpty) {
        await _session.repository.deleteUserProfile(uid);
      }

      if (_isDisposed) return;
      await _packSessionStore?.clear();
      await _scoopHolderStore?.clear();
      await _clearRemindersBestEffort(activeHousehold);
      await _clearWidgetStateBestEffort();

      if (_isDisposed) return;
      if (!_session.isDemoMode) {
        await _authAccountService?.deleteCurrentAuthAccount();
      }
      if (_isDisposed) return;

      _session.enterWelcomeMode(clearMemberBinding: true);
      _onPartnerBanner('Account and pack data deleted.');
    } on Object catch (e) {
      if (rethrowOnError) rethrow;
      _onError(e);
    } finally {
      _isAccountBusy = false;
      _notifyIfActive();
    }
  }

  /// Creates or rotates the active household's revocable Dog Sitter guest pass.
  Future<SitterPass?> createOrRotateSitterPass({
    Duration? expiresIn,
    bool rethrowOnError = false,
  }) async {
    if (_isDisposed || _isManagingSitterPass) return null;
    final currentHousehold = _session.household;
    if (currentHousehold == null) {
      if (rethrowOnError) throw StateError('No active household loaded.');
      _onError('No active household loaded.');
      return null;
    }
    if (_session.isSitterModeAt(_clock())) {
      const msg = 'Dog sitters cannot manage sitter passes.';
      if (rethrowOnError) throw StateError(msg);
      _onError(msg);
      return null;
    }

    _isManagingSitterPass = true;
    if (!rethrowOnError) _clearError();
    _notifyIfActive();

    final targetHouseholdId = currentHousehold.id;
    try {
      final pass = await _session.repository.createOrRotateSitterPass(
        householdId: targetHouseholdId,
        requestingUid: _session.currentMemberUid,
        expiresIn: expiresIn,
      );
      if (_isDisposed || _session.householdId != targetHouseholdId) return null;
      final latest = _session.household;
      if (latest != null && latest.id == targetHouseholdId) {
        _session.applyOptimisticHousehold(
          latest.copyWith(
            sitterPass: pass,
            sitters: const <String, SitterMember>{},
          ),
          syncWidgetNow: false,
        );
      }
      return pass;
    } on Object catch (e) {
      if (rethrowOnError) rethrow;
      _onError(e);
      return null;
    } finally {
      _isManagingSitterPass = false;
      _notifyIfActive();
    }
  }

  /// Revokes the active household's Dog Sitter pass and clears active sitters.
  Future<void> revokeSitterPass({bool rethrowOnError = false}) async {
    if (_isDisposed || _isManagingSitterPass) return;
    final currentHousehold = _session.household;
    if (currentHousehold == null) return;
    if (_session.isSitterModeAt(_clock())) {
      const msg = 'Dog sitters cannot revoke sitter passes.';
      if (rethrowOnError) throw StateError(msg);
      _onError(msg);
      return;
    }

    _isManagingSitterPass = true;
    if (!rethrowOnError) _clearError();
    _notifyIfActive();

    final targetHouseholdId = currentHousehold.id;
    try {
      await _session.repository.revokeSitterPass(
        householdId: targetHouseholdId,
        requestingUid: _session.currentMemberUid,
      );
      if (_isDisposed || _session.householdId != targetHouseholdId) return;
      final latest = _session.household;
      if (latest != null && latest.id == targetHouseholdId) {
        _session.applyOptimisticHousehold(
          latest.copyWith(
            clearSitterPass: true,
            sitters: const <String, SitterMember>{},
          ),
          syncWidgetNow: false,
        );
      }
    } on Object catch (e) {
      if (rethrowOnError) rethrow;
      _onError(e);
    } finally {
      _isManagingSitterPass = false;
      _notifyIfActive();
    }
  }

  void dispose() {
    _isDisposed = true;
  }

  Future<void> _handleLinkedCurrent(AccountStatus status) async {
    final uid = status.uid?.trim();
    if (uid != null && uid.isNotEmpty) {
      _session.setMemberUid(uid);
      final merged = await _collectAllKnownHouseholdIds(
        uid: uid,
        activeHouseholdId: _session.household?.id,
      );
      if (_isDisposed) return;
      if (merged.isNotEmpty) {
        await _packSessionStore?.saveKnownHouseholdIds(merged);
      }
    }
    _onPartnerBanner(
      status.email != null && status.email!.isNotEmpty
          ? '☁️ Linked Google backup (${status.email})!'
          : '☁️ Linked Google backup to this account!',
    );
  }

  Future<void> _handleSignedInExisting(AccountStatus status) async {
    final restoredUid = status.uid?.trim();
    if (restoredUid == null || restoredUid.isEmpty) {
      _onError('Google sign-in returned an empty account ID.');
      return;
    }

    _session.setMemberUid(restoredUid);
    final restoredIds = await _session.repository.loadUserHouseholdIds(
      restoredUid,
    );
    if (_isDisposed) return;

    await _packSessionStore?.saveKnownHouseholdIds(restoredIds);
    await _packSessionStore?.setActiveSitterToken(null);
    if (restoredIds.isEmpty) {
      await _packSessionStore?.setActiveHouseholdId(null);
      _session.enterWelcomeMode();
      _onPartnerBanner(
        '☁️ Signed in with Google — create or join a pack to get started!',
      );
      return;
    }

    final targetId = restoredIds.first;
    await _packSessionStore?.setActiveHouseholdId(targetId);
    await _session.switchHouseholdById(targetId);
    if (_isDisposed) return;
    final packWord = restoredIds.length == 1 ? 'pack' : '${restoredIds.length} packs';
    _onPartnerBanner('☁️ Restored your Google account and $packWord!');
  }

  Future<void> _switchToRemainingPackOrWelcome({
    required String excludedHouseholdId,
    required String banner,
  }) async {
    final remaining = _session.isDemoMode
        ? const <String>[]
        : (_packSessionStore?.getKnownHouseholdIds() ?? const <String>[])
            .where((id) => id != excludedHouseholdId)
            .toList(growable: false);

    if (remaining.isNotEmpty) {
      final nextId = remaining.first;
      await _packSessionStore?.setActiveHouseholdId(nextId);
      await _session.switchHouseholdById(nextId);
    } else {
      if (!_session.isDemoMode) {
        await _packSessionStore?.setActiveHouseholdId(null);
      }
      _session.enterWelcomeMode();
    }
    if (!_isDisposed) _onPartnerBanner(banner);
  }

  Future<List<String>> _collectAllKnownHouseholdIds({
    required String uid,
    required String? activeHouseholdId,
  }) async {
    final combined = <String>{
      if (!_session.isDemoMode) ...(_packSessionStore?.getKnownHouseholdIds() ?? const <String>[]),
      if (activeHouseholdId != null && activeHouseholdId.trim().isNotEmpty)
        activeHouseholdId.trim(),
    };
    if (uid.trim().isNotEmpty) {
      try {
        combined.addAll(await _session.repository.loadUserHouseholdIds(uid));
      } on Object {
        // Best-effort remote index lookup.
      }
    }
    return combined.toList(growable: false);
  }

  Future<void> _removeDeviceRegistrationBestEffort(String householdId) async {
    if (_session.isDemoMode) return;
    final prefsStore = _notificationPrefsStore;
    if (prefsStore == null) return;
    try {
      await _session.repository.removeDeviceRegistration(
        householdId: householdId,
        installationId: prefsStore.getOrCreateInstallationId(),
      );
    } on Object {
      // Best-effort push token cleanup.
    }
  }

  Future<void> _clearRemindersBestEffort(Household? activeHousehold) async {
    try {
      final customClear = _onClearReminders;
      if (customClear != null) {
        await customClear();
        return;
      }
      await _mealReminderService.setMissedMealRemindersEnabled(false);
      if (activeHousehold != null) {
        await _mealReminderService.syncHouseholdReminders(
          household: activeHousehold,
          now: _clock(),
          memberName: _session.currentMemberName,
        );
      }
    } on Object {
      // Best-effort reminder cleanup.
    }
  }

  Future<void> _clearWidgetStateBestEffort() async {
    try {
      await _onClearWidgetState?.call();
    } on Object {
      // Best-effort widget cleanup.
    }
  }

  void _notifyIfActive() {
    if (!_isDisposed) _onChanged();
  }
}
