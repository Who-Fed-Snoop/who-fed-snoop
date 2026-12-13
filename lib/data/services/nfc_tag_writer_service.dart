import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:nfc_manager/ndef_record.dart';
import 'package:nfc_manager/nfc_manager.dart' as nfc;
import 'package:nfc_manager_ndef/nfc_manager_ndef.dart';

import '../../domain/models/deep_link_route.dart';
import '../repositories/household_repository.dart';
import '../repositories/household_state_policy.dart';

enum NfcWritePhase {
  checkingHardware,
  reservingTag,
  readyToTap,
  writing,
  success,
  error,
}

@immutable
class NfcWriteResult {
  const NfcWriteResult({
    required this.ok,
    this.tagToken,
    this.uri,
    this.errorMessage,
    this.wasCancelled = false,
  });

  final bool ok;
  final String? tagToken;
  final Uri? uri;
  final String? errorMessage;
  final bool wasCancelled;
}

class NfcWriteCancelledException implements Exception {
  const NfcWriteCancelledException();

  @override
  String toString() => 'Sticker programming cancelled.';
}

/// Abstract NFC hardware interface for writing NDEF URI records onto blank NTAG213 stickers.
abstract class NfcHardwareAdapter {
  Future<bool> isNfcAvailable();
  Future<void> writeUriRecord({
    required Uri uri,
    required void Function() onReadyToScan,
  });
  Future<void> cancelSession();
}

/// Production `nfc_manager` v4 + `nfc_manager_ndef` v1 implementation for Android & iOS.
class NfcManagerHardwareAdapter implements NfcHardwareAdapter {
  Completer<void>? _activeCompleter;

  bool get _isMobileNfcPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<bool> isNfcAvailable() async {
    if (!_isMobileNfcPlatform) return false;
    try {
      final availability = await nfc.NfcManager.instance.checkAvailability();
      return availability == nfc.NfcAvailability.enabled;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> writeUriRecord({
    required Uri uri,
    required void Function() onReadyToScan,
  }) async {
    if (!_isMobileNfcPlatform) {
      throw UnsupportedError('Physical NFC writing is only supported on Android & iOS.');
    }

    final completer = Completer<void>();
    _activeCompleter = completer;

    await nfc.NfcManager.instance.startSession(
      pollingOptions: const <nfc.NfcPollingOption>{
        nfc.NfcPollingOption.iso14443,
        nfc.NfcPollingOption.iso15693,
        nfc.NfcPollingOption.iso18092,
      },
      alertMessageIos: 'Hold the top of your iPhone against the blank Snoop Tap Tag.',
      onSessionErrorIos: (err) {
        if (!completer.isCompleted) {
          completer.completeError(StateError(err.message));
        }
      },
      onDiscovered: (nfc.NfcTag tag) async {
        try {
          final ndef = Ndef.from(tag);
          if (ndef == null || !ndef.isWritable) {
            throw StateError('This sticker is locked or not NDEF-writable.');
          }
          final message = NfcTagWriterService.buildNdefUriMessage(uri);
          if (ndef.maxSize > 0 && message.byteLength > ndef.maxSize) {
            throw StateError(
              'Sticker capacity (${ndef.maxSize}B) is too small for this Snoop Tap Tag link.',
            );
          }
          await ndef.write(message: message);
          try {
            await nfc.NfcManager.instance.stopSession(
              alertMessageIos: 'Snoop Tap Tag programmed!',
            );
          } on Object {
            // Safe ignore after NDEF write succeeds.
          }
          if (!completer.isCompleted) {
            completer.complete();
          }
        } on Object catch (e) {
          try {
            await nfc.NfcManager.instance.stopSession(
              errorMessageIos: e.toString(),
            );
          } on Object {
            // Safe ignore on secondary stop errors.
          }
          if (!completer.isCompleted) {
            completer.completeError(e);
          }
        }
      },
    );

    onReadyToScan();
    try {
      await completer.future;
    } finally {
      if (identical(_activeCompleter, completer)) {
        _activeCompleter = null;
      }
    }
  }

  @override
  Future<void> cancelSession() async {
    final completer = _activeCompleter;
    _activeCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(const NfcWriteCancelledException());
    }
    if (_isMobileNfcPlatform) {
      try {
        await nfc.NfcManager.instance.stopSession();
      } on Object {
        // Safe ignore if no active OS session.
      }
    }
  }
}

/// Orchestrates minting household-bound `/t/{tagToken}` records in `/nfcTags`
/// and writing NDEF URI records onto blank NTAG213 stickers in 1 tap.
class NfcTagWriterService {
  NfcTagWriterService({
    required HouseholdRepository repository,
    NfcHardwareAdapter? hardwareAdapter,
    String Function()? tokenGenerator,
  })  : _repository = repository,
        _adapter = hardwareAdapter ?? NfcManagerHardwareAdapter(),
        _tokenGenerator = tokenGenerator ?? (() => HouseholdStatePolicy.generateNfcTagToken());

  final HouseholdRepository _repository;
  final NfcHardwareAdapter _adapter;
  final String Function() _tokenGenerator;

  /// Encodes an NFC Forum RTD Well-Known URI [NdefMessage] (prefix `0x04` for `https://`).
  @visibleForTesting
  static NdefMessage buildNdefUriMessage(Uri uri) {
    final raw = uri.toString();
    final int prefixCode;
    final String stripped;
    if (raw.startsWith('https://www.')) {
      prefixCode = 0x02;
      stripped = raw.substring('https://www.'.length);
    } else if (raw.startsWith('https://')) {
      prefixCode = 0x04;
      stripped = raw.substring('https://'.length);
    } else if (raw.startsWith('http://www.')) {
      prefixCode = 0x01;
      stripped = raw.substring('http://www.'.length);
    } else if (raw.startsWith('http://')) {
      prefixCode = 0x03;
      stripped = raw.substring('http://'.length);
    } else {
      prefixCode = 0x00;
      stripped = raw;
    }
    final uriBytes = utf8.encode(stripped);
    final payload = Uint8List(uriBytes.length + 1)
      ..[0] = prefixCode
      ..setRange(1, uriBytes.length + 1, uriBytes);

    return NdefMessage(
      records: <NdefRecord>[
        NdefRecord(
          typeNameFormat: TypeNameFormat.wellKnown,
          type: Uint8List.fromList(const <int>[0x55]), // 'U' (RTD URI)
          identifier: Uint8List(0),
          payload: payload,
        ),
      ],
    );
  }

  Future<bool> isNfcAvailable() => _adapter.isNfcAvailable();

  /// Reserves & claims a new `/t/{tagToken}` in Firestore without requiring NFC hardware
  /// (used as copyable fallback on Web / desktops or third-party writers).
  Future<({String tagToken, Uri uri})> mintAndClaimTag({
    required String householdId,
    required String memberUid,
    String? label,
  }) async {
    final token = _tokenGenerator().trim().toUpperCase();
    await _repository.claimNfcTag(
      tagToken: token,
      householdId: householdId,
      claimedByUid: memberUid,
      label: label,
    );
    return (tagToken: token, uri: WhofedsnoopDeepLink.buildNfcTagUri(token));
  }

  /// Mints a tag token in `/nfcTags/{tagToken}` and writes `https://whofedsnoop.com/t/{token}`
  /// to a physical NDEF tag, rolling back the Firestore claim if writing fails or is cancelled.
  Future<NfcWriteResult> programBlankSticker({
    required String householdId,
    required String memberUid,
    String? label,
    required void Function(NfcWritePhase phase) onPhase,
  }) async {
    onPhase(NfcWritePhase.checkingHardware);
    final available = await _adapter.isNfcAvailable();
    if (!available) {
      onPhase(NfcWritePhase.error);
      return const NfcWriteResult(
        ok: false,
        errorMessage: 'NFC is turned off or unavailable on this device.',
      );
    }

    onPhase(NfcWritePhase.reservingTag);
    final String token;
    final Uri uri;
    try {
      final minted = await mintAndClaimTag(
        householdId: householdId,
        memberUid: memberUid,
        label: label,
      );
      token = minted.tagToken;
      uri = minted.uri;
    } on Object catch (e) {
      onPhase(NfcWritePhase.error);
      return NfcWriteResult(ok: false, errorMessage: e.toString());
    }

    try {
      await _adapter.writeUriRecord(
        uri: uri,
        onReadyToScan: () => onPhase(NfcWritePhase.readyToTap),
      );
      onPhase(NfcWritePhase.success);
      return NfcWriteResult(ok: true, tagToken: token, uri: uri);
    } on NfcWriteCancelledException {
      await _bestEffortUnlink(token, memberUid);
      onPhase(NfcWritePhase.error);
      return const NfcWriteResult(
        ok: false,
        wasCancelled: true,
        errorMessage: 'Sticker programming cancelled.',
      );
    } on Object catch (e) {
      await _bestEffortUnlink(token, memberUid);
      onPhase(NfcWritePhase.error);
      return NfcWriteResult(ok: false, errorMessage: e.toString());
    }
  }

  Future<void> cancelActiveWrite() => _adapter.cancelSession();

  Future<void> _bestEffortUnlink(String token, String requestingUid) async {
    try {
      await _repository.unlinkNfcTag(tagToken: token, requestingUid: requestingUid);
    } on Object {
      // Best-effort cleanup so failed sticker writes don't leave orphaned tags.
    }
  }
}
