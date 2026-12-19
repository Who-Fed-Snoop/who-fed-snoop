import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Snapshot of the active Firebase Auth (or in-memory demo) account.
@immutable
class AccountStatus {
  const AccountStatus({
    required this.isSignedIn,
    this.uid,
    this.isAnonymous = false,
    this.isGoogleLinked = false,
    this.email,
    this.displayName,
  });

  const AccountStatus.signedOut()
      : isSignedIn = false,
        uid = null,
        isAnonymous = false,
        isGoogleLinked = false,
        email = null,
        displayName = null;

  final bool isSignedIn;
  final String? uid;
  final bool isAnonymous;
  final bool isGoogleLinked;
  final String? email;
  final String? displayName;
}

/// Outcome of linking or restoring an account via Google Sign-In.
sealed class GoogleLinkResult {
  const GoogleLinkResult();
}

/// Anonymous session was upgraded in-place to Google (same UID preserved).
class GoogleLinkLinkedCurrent extends GoogleLinkResult {
  const GoogleLinkLinkedCurrent(this.status);

  final AccountStatus status;
}

/// Google credential already belonged to an existing account; switched session to it.
class GoogleLinkSignedInExisting extends GoogleLinkResult {
  const GoogleLinkSignedInExisting(this.status, {this.previousUid});

  final AccountStatus status;
  final String? previousUid;
}

/// User dismissed the Google Sign-In dialog/popup.
class GoogleLinkCancelled extends GoogleLinkResult {
  const GoogleLinkCancelled();
}

/// Google provider or platform OAuth configuration (e.g. SHA-1) is not enabled yet.
class GoogleLinkRequiresConfig extends GoogleLinkResult {
  const GoogleLinkRequiresConfig(this.message);

  final String message;
}

/// Manages deferred anonymous auth, optional Google account linking/restore,
/// sign-out, and Play-Store-compliant account deletion.
abstract class AuthAccountService {
  AccountStatus get currentStatus;

  /// Ensures a Firebase Auth session exists (signs in anonymously if signed out).
  Future<AccountStatus> ensureSignedIn();

  /// Links the active anonymous account to Google or restores an existing Google account.
  Future<GoogleLinkResult> linkOrSignInWithGoogle();

  /// Deletes the current Firebase Auth user, re-authenticating if recently required.
  Future<void> deleteCurrentAuthAccount();

  /// Signs out of the current session (including cached Google Sign-In state on mobile).
  Future<void> signOut();
}

/// Production [AuthAccountService] backed by Firebase Auth and `google_sign_in`.
class FirebaseAuthAccountService implements AuthAccountService {
  FirebaseAuthAccountService({
    FirebaseAuth? auth,
    GoogleSignIn? googleSignIn,
    bool isWeb = kIsWeb,
  })  : _authOverride = auth,
        _googleSignInOverride = googleSignIn,
        _isWeb = isWeb;

  final FirebaseAuth? _authOverride;
  final GoogleSignIn? _googleSignInOverride;
  final bool _isWeb;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  GoogleSignIn get _googleSignIn => _googleSignInOverride ?? GoogleSignIn();

  @override
  AccountStatus get currentStatus => _statusFromUser(_auth.currentUser);

  @override
  Future<AccountStatus> ensureSignedIn() async {
    final existing = _auth.currentUser;
    if (existing != null) {
      return _statusFromUser(existing);
    }
    final credential = await _auth.signInAnonymously();
    return _statusFromUser(credential.user);
  }

  @override
  Future<GoogleLinkResult> linkOrSignInWithGoogle() async {
    final previousUser = _auth.currentUser;
    final previousUid = previousUser?.uid;
    if (_isWeb) {
      final provider = GoogleAuthProvider();
      return _linkOrRestore(
        previousUser: previousUser,
        previousUid: previousUid,
        link: (user) => user.linkWithPopup(provider),
        signIn: () => _auth.signInWithPopup(provider),
      );
    }

    final AuthCredential? credential;
    try {
      credential = await _acquireMobileGoogleCredential();
    } on PlatformException catch (e) {
      return _mapPlatformException(e);
    }
    if (credential == null) return const GoogleLinkCancelled();
    final resolvedCredential = credential;
    return _linkOrRestore(
      previousUser: previousUser,
      previousUid: previousUid,
      link: (user) => user.linkWithCredential(resolvedCredential),
      signIn: () => _auth.signInWithCredential(resolvedCredential),
    );
  }

  Future<GoogleLinkResult> _linkOrRestore({
    required User? previousUser,
    required String? previousUid,
    required Future<UserCredential> Function(User user) link,
    required Future<UserCredential> Function() signIn,
  }) async {
    try {
      if (previousUser != null && previousUser.isAnonymous) {
        final linked = await link(previousUser);
        return GoogleLinkLinkedCurrent(_statusFromUser(linked.user));
      }
      final signedIn = await signIn();
      final status = _statusFromUser(signedIn.user);
      if (previousUid != null && status.uid == previousUid) {
        return GoogleLinkLinkedCurrent(status);
      }
      return GoogleLinkSignedInExisting(status, previousUid: previousUid);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'provider-already-linked' && previousUser != null) {
        return GoogleLinkLinkedCurrent(_statusFromUser(previousUser));
      }
      if (_isCredentialConflict(e.code)) {
        try {
          final restored = await signIn();
          return GoogleLinkSignedInExisting(
            _statusFromUser(restored.user),
            previousUid: previousUid,
          );
        } on FirebaseAuthException catch (retryError) {
          return _mapAuthException(retryError);
        }
      }
      return _mapAuthException(e);
    }
  }

  Future<AuthCredential?> _acquireMobileGoogleCredential() async {
    final account = await _googleSignIn.signIn();
    if (account == null) return null;
    final tokens = await account.authentication;
    return GoogleAuthProvider.credential(
      accessToken: tokens.accessToken,
      idToken: tokens.idToken,
    );
  }

  @override
  Future<void> deleteCurrentAuthAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      if (e.code != 'requires-recent-login') rethrow;
      await _reauthenticateForDeletion(user);
      await user.delete();
    }
  }

  Future<void> _reauthenticateForDeletion(User user) async {
    final isGoogleUser = _isGoogleLinked(user);
    if (!isGoogleUser) {
      throw StateError('Please sign in again before deleting your account.');
    }
    if (_isWeb) {
      await user.reauthenticateWithPopup(GoogleAuthProvider());
      return;
    }
    final credential = await _acquireMobileGoogleCredential();
    if (credential == null) {
      throw StateError('Account deletion cancelled before Google re-authentication completed.');
    }
    await user.reauthenticateWithCredential(credential);
  }

  @override
  Future<void> signOut() async {
    if (!_isWeb && currentStatus.isGoogleLinked) {
      try {
        await _googleSignIn.signOut();
      } on Object {
        // Best-effort Google cache sign-out before Firebase sign-out.
      }
    }
    await _auth.signOut();
  }

  static bool _isCredentialConflict(String code) =>
      code == 'credential-already-in-use' ||
      code == 'email-already-in-use' ||
      code == 'account-exists-with-different-credential';

  static GoogleLinkResult _mapAuthException(FirebaseAuthException e) {
    switch (e.code) {
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
      case 'user-cancelled':
        return const GoogleLinkCancelled();
      case 'operation-not-allowed':
      case 'unauthorized-domain':
      case 'app-not-authorized':
      case 'invalid-api-key':
        return const GoogleLinkRequiresConfig(
          'Google Sign-In is not enabled in Firebase Authentication yet.',
        );
      default:
        return GoogleLinkRequiresConfig(
          e.message ?? 'Google Sign-In could not be completed (${e.code}).',
        );
    }
  }

  static GoogleLinkResult _mapPlatformException(PlatformException e) {
    final code = e.code.toLowerCase();
    final msg = (e.message ?? '').toLowerCase();
    if (code == 'sign_in_canceled' || code == 'canceled') {
      return const GoogleLinkCancelled();
    }
    if (code == 'sign_in_failed' ||
        msg.contains('apiexception: 10') ||
        msg.contains('12500') ||
        msg.contains('developer_error')) {
      return const GoogleLinkRequiresConfig(
        'Google Sign-In needs Android OAuth SHA-1 configuration in Firebase.',
      );
    }
    return GoogleLinkRequiresConfig(
      e.message ?? 'Google Sign-In could not be completed (${e.code}).',
    );
  }

  static bool _isGoogleLinked(User user) =>
      user.providerData.any((info) => info.providerId == GoogleAuthProvider.PROVIDER_ID);

  static AccountStatus _statusFromUser(User? user) {
    if (user == null) return const AccountStatus.signedOut();
    return AccountStatus(
      isSignedIn: true,
      uid: user.uid,
      isAnonymous: user.isAnonymous,
      isGoogleLinked: _isGoogleLinked(user),
      email: user.email,
      displayName: user.displayName,
    );
  }
}

/// Deterministic in-memory [AuthAccountService] for tests and offline Demo Mode.
class InMemoryAuthAccountService implements AuthAccountService {
  InMemoryAuthAccountService({
    AccountStatus initialStatus = const AccountStatus.signedOut(),
    String anonymousUid = 'uid_anon_demo',
    this.existingGoogleStatus,
    this.cancelNextGoogleSignIn = false,
    this.requiresConfigMessage,
    this.simulateRequiresRecentLogin = false,
    this.defaultGoogleEmail = 'pack@whofedsnoop.com',
    this.defaultGoogleDisplayName = 'Pack Owner',
  })  : _status = initialStatus,
        _anonymousUid = anonymousUid;

  AccountStatus _status;
  final String _anonymousUid;
  AccountStatus? existingGoogleStatus;
  bool cancelNextGoogleSignIn;
  String? requiresConfigMessage;
  bool simulateRequiresRecentLogin;
  final String defaultGoogleEmail;
  final String defaultGoogleDisplayName;

  int ensureSignedInCalls = 0;
  int linkCalls = 0;
  int deleteCalls = 0;
  int signOutCalls = 0;
  int reauthCalls = 0;

  @override
  AccountStatus get currentStatus => _status;

  @override
  Future<AccountStatus> ensureSignedIn() async {
    ensureSignedInCalls += 1;
    if (_status.isSignedIn) return _status;
    _status = AccountStatus(isSignedIn: true, uid: _anonymousUid, isAnonymous: true);
    return _status;
  }

  @override
  Future<GoogleLinkResult> linkOrSignInWithGoogle() async {
    linkCalls += 1;
    if (requiresConfigMessage != null) {
      return GoogleLinkRequiresConfig(requiresConfigMessage!);
    }
    if (cancelNextGoogleSignIn) {
      cancelNextGoogleSignIn = false;
      return const GoogleLinkCancelled();
    }

    final previousUid = _status.uid;
    final existing = existingGoogleStatus;
    if (existing != null) {
      _status = existing;
      return GoogleLinkSignedInExisting(existing, previousUid: previousUid);
    }

    final targetUid = _status.isSignedIn ? (_status.uid ?? _anonymousUid) : _anonymousUid;
    final linked = AccountStatus(
      isSignedIn: true,
      uid: targetUid,
      isAnonymous: false,
      isGoogleLinked: true,
      email: defaultGoogleEmail,
      displayName: defaultGoogleDisplayName,
    );
    final wasAnonymousOrSignedOut = !_status.isSignedIn || _status.isAnonymous;
    _status = linked;
    return wasAnonymousOrSignedOut
        ? GoogleLinkLinkedCurrent(linked)
        : GoogleLinkSignedInExisting(linked, previousUid: previousUid);
  }

  @override
  Future<void> deleteCurrentAuthAccount() async {
    deleteCalls += 1;
    if (!_status.isSignedIn) return;
    if (simulateRequiresRecentLogin) {
      simulateRequiresRecentLogin = false;
      if (!_status.isGoogleLinked) {
        throw StateError('Please sign in again before deleting your account.');
      }
      reauthCalls += 1;
    }
    _status = const AccountStatus.signedOut();
  }

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
    _status = const AccountStatus.signedOut();
  }
}
