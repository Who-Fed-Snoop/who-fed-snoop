import '../../../../data/repositories/household_repository.dart';
import '../../../../domain/models/deep_link_route.dart';
import '../../../../domain/models/household.dart';
import '../../../../domain/models/meal_window.dart';
import '../../../../domain/models/nfc_tag.dart';
import 'feeding_actions_controller.dart';

typedef DeepLinkStrategy = Future<void> Function(WhofedsnoopDeepLink route);

/// Strategy-based router for incoming `/h`, `/t`, `/join`, and `/s` deep links
/// plus explicit Android Home Screen Widget Quick-Feed intents.
class DeepLinkCoordinator {
  DeepLinkCoordinator({
    required HouseholdRepository repository,
    HouseholdRepository Function()? getRepository,
    required bool Function() isDisposed,
    bool Function()? isLoggingMeal,
    Future<void> Function()? ensureSignedIn,
    DateTime Function()? getNow,
    required Future<void> Function() waitForHouseholdLoaded,
    required Future<void> Function() waitForDeviceBound,
    required Household? Function() getHousehold,
    required String Function() getHouseholdId,
    required String Function() getCurrentMemberUid,
    required String Function() getCurrentMemberName,
    required ActiveMealWindow Function() getActiveWindow,
    required String? Function() getErrorMessage,
    required void Function(Household household) switchToLoadedHousehold,
    Future<bool> Function()? logMealForTap,
    Future<MealLogResult> Function()? logMealForTapDetailed,
    required Future<void> Function({
      required String joinCode,
      required String memberName,
    }) joinHousehold,
    Future<Household?> Function({
      required String sitterToken,
      required String sitterName,
    })? joinAsSitter,
    required void Function(String banner) activateSitterPersona,
    required void Function(String banner) showBanner,
    required void Function(Object error) reportError,
    void Function(String tagToken)? onUnclaimedTagScanned,
  })  : assert(
          logMealForTap != null || logMealForTapDetailed != null,
          'Provide either logMealForTap or logMealForTapDetailed.',
        ),
        _getRepository = getRepository ?? (() => repository),
        _isDisposed = isDisposed,
        _isLoggingMeal = isLoggingMeal ?? (() => false),
        _ensureSignedIn = ensureSignedIn,
        _getNow = getNow ?? DateTime.now,
        _waitForHouseholdLoaded = waitForHouseholdLoaded,
        _waitForDeviceBound = waitForDeviceBound,
        _getHousehold = getHousehold,
        _getHouseholdId = getHouseholdId,
        _getCurrentMemberUid = getCurrentMemberUid,
        _getCurrentMemberName = getCurrentMemberName,
        _getActiveWindow = getActiveWindow,
        _getErrorMessage = getErrorMessage,
        _switchToLoadedHousehold = switchToLoadedHousehold,
        _logMealForTapDetailed = logMealForTapDetailed ??
            (() async {
              final ok = await logMealForTap!();
              return (ok: ok, wasNewlyLogged: ok, event: null);
            }),
        _joinHousehold = joinHousehold,
        _joinAsSitter = joinAsSitter,
        _activateSitterPersona = activateSitterPersona,
        _showBanner = showBanner,
        _reportError = reportError,
        _onUnclaimedTagScanned = onUnclaimedTagScanned {
    _strategies = <DeepLinkKind, DeepLinkStrategy>{
      DeepLinkKind.openHousehold: _handleOpenHousehold,
      DeepLinkKind.nfcTag: _handleNfcTag,
      DeepLinkKind.joinHousehold: _handleJoinHousehold,
      DeepLinkKind.sitterGuestPass: _handleSitterGuestPass,
    };
  }

  final HouseholdRepository Function() _getRepository;
  final bool Function() _isDisposed;
  final bool Function() _isLoggingMeal;
  final Future<void> Function()? _ensureSignedIn;
  final DateTime Function() _getNow;
  final Future<void> Function() _waitForHouseholdLoaded;
  final Future<void> Function() _waitForDeviceBound;
  final Household? Function() _getHousehold;
  final String Function() _getHouseholdId;
  final String Function() _getCurrentMemberUid;
  final String Function() _getCurrentMemberName;
  final ActiveMealWindow Function() _getActiveWindow;
  final String? Function() _getErrorMessage;
  final void Function(Household household) _switchToLoadedHousehold;
  final Future<MealLogResult> Function() _logMealForTapDetailed;
  final Future<void> Function({
    required String joinCode,
    required String memberName,
  }) _joinHousehold;
  final Future<Household?> Function({
    required String sitterToken,
    required String sitterName,
  })? _joinAsSitter;
  final void Function(String banner) _activateSitterPersona;
  final void Function(String banner) _showBanner;
  final void Function(Object error) _reportError;
  final void Function(String tagToken)? _onUnclaimedTagScanned;

  late final Map<DeepLinkKind, DeepLinkStrategy> _strategies;

  /// Parses [uri] and dispatches it to the matching route strategy.
  Future<void> handleUri(Uri uri) async {
    if (_isDisposed()) return;
    final route = WhofedsnoopDeepLink.tryParse(uri);
    if (route == null) return;

    final strategy = _strategies[route.kind];
    if (strategy == null) return;

    try {
      await strategy(route);
    } on Object catch (e) {
      if (!_isDisposed()) {
        _reportError(e);
      }
    }
  }

  /// Handles explicit local Android Home Screen Widget Feed intents without URL routing.
  Future<void> handleWidgetFeedAction(String targetHouseholdId) async {
    if (_isDisposed()) return;
    try {
      await _waitForHouseholdLoaded();
      if (_isDisposed()) return;
      await _waitForDeviceBound();
      if (_isDisposed()) return;

      final switched = await _ensureHouseholdActive(
        targetHouseholdId,
        nonMemberBanner: null,
        missingError: 'Household "$targetHouseholdId" was not found for this account.',
      );
      if (!switched || _isDisposed()) return;

      await _executeOneTapFeed(
        successBanner: (petName, mealLabel) =>
            '🏷️ Instant Tap-to-Feed: Logged $mealLabel for $petName!',
      );
    } on Object catch (e) {
      if (!_isDisposed()) _reportError(e);
    }
  }

  Future<void> _handleOpenHousehold(WhofedsnoopDeepLink route) async {
    await _ensureSignedIn?.call();
    if (_isDisposed()) return;
    await _waitForHouseholdLoaded();
    if (_isDisposed()) return;

    await _ensureHouseholdActive(
      route.targetId,
      nonMemberBanner: null,
      missingError: 'Household "${route.targetId}" was not found for this account.',
    );
  }

  Future<void> _handleNfcTag(WhofedsnoopDeepLink route) async {
    await _ensureSignedIn?.call();
    if (_isDisposed()) return;
    await _waitForHouseholdLoaded();
    if (_isDisposed()) return;
    await _waitForDeviceBound();
    if (_isDisposed()) return;

    final lookup = await _getRepository().lookupNfcTag(
      tagToken: route.targetId,
      requestingUid: _getCurrentMemberUid(),
    );
    if (_isDisposed()) return;

    switch (lookup) {
      case NfcTagBelongsToAnotherPack():
        _showBanner('🏷️ This Snoop Tap Tag belongs to another pack.');
        return;
      case NfcTagUnclaimed(:final token):
        if (_onUnclaimedTagScanned != null) {
          _onUnclaimedTagScanned(token);
        } else {
          _showBanner('🏷️ Unclaimed Snoop Tap Tag ($token) — open Pack HQ to link it!');
        }
        return;
      case NfcTagFound(:final tag):
        final targetHouseholdId = tag.householdId;
        if (targetHouseholdId == null || targetHouseholdId.isEmpty) {
          _onUnclaimedTagScanned?.call(tag.token);
          return;
        }
        final active = await _ensureHouseholdActive(
          targetHouseholdId,
          nonMemberBanner: '🏷️ This Snoop Tap Tag belongs to another pack.',
          missingError: '🏷️ This Snoop Tap Tag belongs to another pack.',
        );
        if (!active || _isDisposed()) return;
        await _executeOneTapFeed(
          successBanner: (petName, mealLabel) =>
              '🏷️ Snoop Tap Tag: Logged $mealLabel for $petName!',
        );
    }
  }

  Future<bool> _ensureHouseholdActive(
    String targetHouseholdId, {
    required String? nonMemberBanner,
    required String missingError,
  }) async {
    if (targetHouseholdId != _getHouseholdId()) {
      final targetHousehold = await _getRepository().watchHousehold(targetHouseholdId).first;
      if (_isDisposed()) return false;
      if (targetHousehold == null ||
          !targetHousehold.canAccess(_getCurrentMemberUid(), _getNow())) {
        if (nonMemberBanner != null) {
          _showBanner(nonMemberBanner);
        } else {
          _reportError(missingError);
        }
        return false;
      }
      _switchToLoadedHousehold(targetHousehold);
    }

    if (_getHousehold() == null) {
      if (_getErrorMessage() == null) {
        if (nonMemberBanner != null) {
          _showBanner(nonMemberBanner);
        } else {
          _reportError('Unable to load household for Tap-to-Feed.');
        }
      }
      return false;
    }
    return true;
  }

  Future<void> _executeOneTapFeed({
    required String Function(String petName, String mealLabel) successBanner,
  }) async {
    if (_isLoggingMeal()) {
      _showBanner('⏳ Feeding is already in progress...');
      return;
    }

    final result = await _logMealForTapDetailed();
    if (_isDisposed()) return;
    final currentHousehold = _getHousehold();
    if (result.ok && _getErrorMessage() == null && currentHousehold != null) {
      final mealLabel = _getActiveWindow().label;
      if (result.wasNewlyLogged) {
        _showBanner(successBanner(currentHousehold.petName, mealLabel));
      } else {
        final fedBy = result.event?.fedByName ??
            currentHousehold.feedingForWindow(_getActiveWindow())?.fedByName ??
            'someone';
        _showBanner(
          "ℹ️ ${currentHousehold.petName}'s $mealLabel was already logged by $fedBy!",
        );
      }
    }
  }

  Future<void> _handleJoinHousehold(WhofedsnoopDeepLink route) async {
    await _ensureSignedIn?.call();
    if (_isDisposed()) return;
    await _joinHousehold(
      joinCode: route.targetId,
      memberName: _getCurrentMemberName(),
    );
    if (_isDisposed()) return;
    final petName = _getHousehold()?.petName ?? 'the pack';
    _showBanner("🎉 Joined $petName's pack as ${_getCurrentMemberName()}!");
  }

  Future<void> _handleSitterGuestPass(WhofedsnoopDeepLink route) async {
    await _ensureSignedIn?.call();
    if (_isDisposed()) return;
    await _waitForHouseholdLoaded();
    if (_isDisposed()) return;

    final sitterToken = route.targetId.trim();
    Household? target;
    final joinAsSitter = _joinAsSitter;
    if (joinAsSitter != null) {
      target = await joinAsSitter(
        sitterToken: sitterToken,
        sitterName: 'Dog Sitter',
      );
    } else {
      target = await _getRepository().joinAsSitterByToken(
        sitterToken: sitterToken,
        sitterUid: _getCurrentMemberUid(),
        sitterName: 'Dog Sitter',
      );
      if (!_isDisposed()) _switchToLoadedHousehold(target);
    }
    if (_isDisposed() || target == null) return;

    _activateSitterPersona(
      '🦴 Dog Sitter Guest Pass active — tap below when you feed ${target.petName}!',
    );
  }
}
