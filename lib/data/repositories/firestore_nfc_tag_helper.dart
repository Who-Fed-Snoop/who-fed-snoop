import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/nfc_tag.dart';
import 'firestore_offline_feeding_helper.dart';
import 'household_state_policy.dart';

/// Cloud Firestore persistence helpers for the unified `/nfcTags/{tagToken}` registry.
class FirestoreNfcTagHelper {
  FirestoreNfcTagHelper(this._firestore);

  final FirebaseFirestore _firestore;
  final Map<String, NfcTag> _cachedTags = <String, NfcTag>{};

  CollectionReference<Map<String, Object?>> get _nfcTagsRef => _firestore.collection('nfcTags');

  Future<NfcTagLookupResult> lookup({
    required String tagToken,
  }) async {
    final normalized = tagToken.trim().toUpperCase();
    if (!HouseholdStatePolicy.isValidNfcTagToken(normalized)) {
      return NfcTagUnclaimed(normalized);
    }

    final docRef = _nfcTagsRef.doc(normalized);
    try {
      final snap = await docRef.get().timeout(const Duration(seconds: 4));
      if (!snap.exists || snap.data() == null) {
        _cachedTags.remove(normalized);
        return NfcTagUnclaimed(normalized);
      }
      final tag = NfcTag.fromJson(normalized, snap.data()!);
      if (!tag.isClaimed) {
        return NfcTagUnclaimed(normalized);
      }
      _cachedTags[normalized] = tag;
      return NfcTagFound(tag);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        return NfcTagBelongsToAnotherPack(normalized);
      }
      if (!FirestoreOfflineFeedingHelper.isOfflineTransactionError(e)) {
        rethrow;
      }
      return _lookupOfflineCache(docRef, normalized, e);
    } on Object catch (e) {
      if (!FirestoreOfflineFeedingHelper.isOfflineTransactionError(e)) {
        rethrow;
      }
      return _lookupOfflineCache(docRef, normalized, e);
    }
  }

  Future<NfcTagLookupResult> _lookupOfflineCache(
    DocumentReference<Map<String, Object?>> docRef,
    String normalized,
    Object originalError,
  ) async {
    final inMemory = _cachedTags[normalized];
    if (inMemory != null && inMemory.isClaimed) {
      return NfcTagFound(inMemory);
    }
    try {
      final cacheSnap = await docRef.get(const GetOptions(source: Source.cache));
      if (cacheSnap.exists && cacheSnap.data() != null) {
        final tag = NfcTag.fromJson(normalized, cacheSnap.data()!);
        if (tag.isClaimed) {
          _cachedTags[normalized] = tag;
          return NfcTagFound(tag);
        }
        return NfcTagUnclaimed(normalized);
      }
    } on Object {
      // Fall through and rethrow offline error if tag wasn't cached locally yet.
    }
    throw originalError;
  }

  Future<NfcTag> claim({
    required String tagToken,
    required String householdId,
    required String claimedByUid,
    String? label,
  }) async {
    final normalized = tagToken.trim().toUpperCase();
    if (!HouseholdStatePolicy.isValidNfcTagToken(normalized)) {
      throw ArgumentError('Invalid NFC tag token "$normalized".');
    }

    final trimmedLabel = label?.trim();
    final cleanLabel = (trimmedLabel != null && trimmedLabel.isNotEmpty)
        ? HouseholdStatePolicy.sanitizeName(trimmedLabel, fallback: 'Kibble Bin', maxLength: 40)
        : null;

    final docRef = _nfcTagsRef.doc(normalized);
    final now = DateTime.now();

    try {
      final snap = await docRef.get();
      if (!snap.exists || snap.data() == null) {
        final ts = Timestamp.fromDate(now);
        await docRef.set(<String, Object?>{
          'householdId': householdId,
          'claimedByUid': claimedByUid,
          'label': cleanLabel,
          'createdAt': ts,
          'claimedAt': ts,
        });
        final created = NfcTag(
          token: normalized,
          householdId: householdId,
          claimedByUid: claimedByUid,
          label: cleanLabel,
          createdAt: now,
          claimedAt: now,
        );
        _cachedTags[normalized] = created;
        return created;
      }

      final existing = NfcTag.fromJson(normalized, snap.data()!);
      if (existing.isClaimed && existing.householdId != householdId) {
        throw StateError('This sticker belongs to another pack.');
      }

      if (existing.isClaimed) {
        if (cleanLabel != null && cleanLabel != existing.label) {
          await docRef.update(<String, Object?>{'label': cleanLabel});
        }
        final updated = existing.copyWith(label: cleanLabel ?? existing.label);
        _cachedTags[normalized] = updated;
        return updated;
      }

      await docRef.update(<String, Object?>{
        'householdId': householdId,
        'claimedByUid': claimedByUid,
        'claimedAt': Timestamp.fromDate(now),
        if (cleanLabel != null) 'label': cleanLabel,
      });
      final updated = existing.copyWith(
        householdId: householdId,
        claimedByUid: claimedByUid,
        label: cleanLabel ?? existing.label,
        claimedAt: now,
      );
      _cachedTags[normalized] = updated;
      return updated;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw StateError('This sticker belongs to another pack.');
      }
      rethrow;
    }
  }

  Future<void> unlink({required String tagToken}) async {
    final normalized = tagToken.trim().toUpperCase();
    _cachedTags.remove(normalized);
    await _nfcTagsRef.doc(normalized).delete();
  }
}
