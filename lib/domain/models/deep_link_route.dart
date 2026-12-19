import 'package:flutter/foundation.dart';

/// Represents deep-link actions routed through `https://whofedsnoop.com`
/// or `https://who-fed-snoop.web.app`.
enum DeepLinkKind {
  /// `https://whofedsnoop.com/join/{joinCode}` — 1-tap partner invite link.
  joinHousehold,

  /// `https://whofedsnoop.com/h/{householdId}` — View-only household status deep link
  /// (used by FCM push notifications so tapping never logs a meal accidentally).
  openHousehold,

  /// `https://whofedsnoop.com/t/{tagToken}` — Unified Snoop Tap Tag NFC sticker route
  /// backed by the `/nfcTags/{tagToken}` Firestore registry.
  nfcTag,

  /// `https://whofedsnoop.com/s/{sitterToken}` — Temporary web pass for a dog sitter.
  sitterGuestPass,
}

@immutable
class WhofedsnoopDeepLink {
  const WhofedsnoopDeepLink({required this.kind, required this.targetId});

  static const String canonicalHost = 'whofedsnoop.com';
  static const Set<String> supportedHosts = <String>{
    'whofedsnoop.com',
    'www.whofedsnoop.com',
    'who-fed-snoop.web.app',
    'who-fed-snoop.firebaseapp.com',
    'localhost',
  };

  static final RegExp _nfcTagTokenPattern = RegExp(r'^[A-Za-z0-9_-]{8,32}$');
  static final RegExp _sitterTokenPattern = RegExp(r'^[A-Za-z0-9_-]{6,32}$');

  final DeepLinkKind kind;

  /// Either the 6-char `joinCode`, `householdId`, `tagToken`, or `sitterToken`.
  final String targetId;

  /// Generates a shareable invite URL on `whofedsnoop.com`.
  static Uri buildJoinUri(String joinCode) =>
      Uri.https(canonicalHost, '/join/${joinCode.trim().toUpperCase()}');

  /// Generates a safe view-only household link for notifications and bookmarks.
  static Uri buildHouseholdUri(String householdId) =>
      Uri.https(canonicalHost, '/h/${householdId.trim()}');

  /// Generates the unified NFC tag payload URL written onto an NTAG213 sticker.
  static Uri buildNfcTagUri(String tagToken) =>
      Uri.https(canonicalHost, '/t/${tagToken.trim().toUpperCase()}');

  /// Generates a temporary web URL for a dog sitter.
  static Uri buildSitterPassUri(String sitterToken) =>
      Uri.https(canonicalHost, '/s/${sitterToken.trim()}');

  /// Parses an incoming Android App Link / Universal Link / NFC / Web URI.
  static WhofedsnoopDeepLink? tryParse(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host.isNotEmpty && !supportedHosts.contains(host)) {
      return null;
    }

    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) {
      return null;
    }

    final prefix = segments[0].toLowerCase();
    final value = segments[1].trim();
    if (value.isEmpty) {
      return null;
    }

    switch (prefix) {
      case 'join':
        return WhofedsnoopDeepLink(
          kind: DeepLinkKind.joinHousehold,
          targetId: value.toUpperCase(),
        );
      case 'h':
        return WhofedsnoopDeepLink(
          kind: DeepLinkKind.openHousehold,
          targetId: value,
        );
      case 't':
        if (!_nfcTagTokenPattern.hasMatch(value)) {
          return null;
        }
        return WhofedsnoopDeepLink(
          kind: DeepLinkKind.nfcTag,
          targetId: value.toUpperCase(),
        );
      case 's':
        if (!_sitterTokenPattern.hasMatch(value)) {
          return null;
        }
        return WhofedsnoopDeepLink(
          kind: DeepLinkKind.sitterGuestPass,
          targetId: value,
        );
      default:
        return null;
    }
  }
}
