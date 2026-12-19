import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/household.dart';
import '../../domain/models/sitter_pass.dart';
import 'firestore_household_mapper.dart';
import 'household_state_policy.dart';

/// Persistence helpers for `/sitterPasses/{token}` lifecycle and sitter self-join.
class FirestoreSitterPassHelper {
  FirestoreSitterPassHelper(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, Object?>> get _householdsRef =>
      _firestore.collection('households');
  CollectionReference<Map<String, Object?>> get _sitterPassesRef =>
      _firestore.collection('sitterPasses');

  /// Creates or rotates a household's revocable sitter pass, deleting the prior
  /// lookup token and clearing all previously registered sitters atomically.
  Future<SitterPass> createOrRotateSitterPass({
    required String householdId,
    required String requestingUid,
    Duration? expiresIn,
  }) async {
    final householdRef = _householdsRef.doc(householdId);
    final householdSnap = await householdRef.get();
    if (!householdSnap.exists || householdSnap.data() == null) {
      throw StateError('Household $householdId not found.');
    }

    final household = FirestoreHouseholdMapper.householdFromFirestore(
      householdSnap.id,
      householdSnap.data()!,
    );
    if (!household.isMember(requestingUid)) {
      throw StateError('Only household members can manage sitter passes.');
    }

    final oldToken = household.sitterPass?.token.trim();
    final newToken = HouseholdStatePolicy.generateSitterToken();
    final now = DateTime.now();
    final expiresAt = expiresIn == null ? null : now.add(expiresIn);
    final pass = SitterPass(
      token: newToken,
      createdAt: now,
      createdByUid: requestingUid,
      expiresAt: expiresAt,
    );

    final shouldDeleteOld = oldToken != null &&
        oldToken.isNotEmpty &&
        oldToken != newToken &&
        HouseholdStatePolicy.isValidSitterToken(oldToken);
    final oldPassSnap = shouldDeleteOld ? await _sitterPassesRef.doc(oldToken).get() : null;

    final batch = _firestore.batch()
      ..set(
        _sitterPassesRef.doc(newToken),
        <String, Object?>{
          'householdId': householdId,
          'createdAt': Timestamp.fromDate(now),
          'createdByUid': requestingUid,
          if (expiresAt != null) 'expiresAt': Timestamp.fromDate(expiresAt),
        },
      );
    if (oldPassSnap != null && oldPassSnap.exists) {
      batch.delete(_sitterPassesRef.doc(oldToken!));
    }
    batch.update(householdRef, <String, Object?>{
      'sitterPass': FirestoreHouseholdMapper.sitterPassToFirestoreMap(pass),
      'sitters': <String, Object?>{},
    });
    await batch.commit();
    return pass;
  }

  /// Revokes the active sitter pass, deletes its `/sitterPasses/{token}` doc,
  /// and removes all active sitters from the household document.
  Future<void> revokeSitterPass({
    required String householdId,
    required String requestingUid,
  }) async {
    final householdRef = _householdsRef.doc(householdId);
    final householdSnap = await householdRef.get();
    if (!householdSnap.exists || householdSnap.data() == null) {
      throw StateError('Household $householdId not found.');
    }

    final household = FirestoreHouseholdMapper.householdFromFirestore(
      householdSnap.id,
      householdSnap.data()!,
    );
    if (!household.isMember(requestingUid)) {
      throw StateError('Only household members can revoke sitter passes.');
    }

    final oldToken = household.sitterPass?.token.trim();
    final shouldDeleteOld = oldToken != null &&
        oldToken.isNotEmpty &&
        HouseholdStatePolicy.isValidSitterToken(oldToken);
    final oldPassSnap = shouldDeleteOld ? await _sitterPassesRef.doc(oldToken).get() : null;

    final batch = _firestore.batch();
    if (oldPassSnap != null && oldPassSnap.exists) {
      batch.delete(_sitterPassesRef.doc(oldToken!));
    }
    batch.update(householdRef, <String, Object?>{
      'sitterPass': null,
      'sitters': <String, Object?>{},
    });
    await batch.commit();
  }

  /// Redeems [sitterToken] by registering `sitters.<sitterUid>` BEFORE reading
  /// `households/{id}` (since `firestore.rules` blocks non-member reads until joined).
  Future<Household> joinAsSitterByToken({
    required String sitterToken,
    required String sitterUid,
    required String sitterName,
  }) async {
    final token = sitterToken.trim();
    if (!HouseholdStatePolicy.isValidSitterToken(token)) {
      throw StateError('Sitter pass token is invalid.');
    }

    final passSnap = await _sitterPassesRef.doc(token).get();
    final passData = passSnap.data();
    final householdId = (passData?['householdId'] as String?)?.trim();
    if (!passSnap.exists || passData == null || householdId == null || householdId.isEmpty) {
      throw StateError('This sitter pass was not found or has been revoked.');
    }

    final rawExpiry = passData['expiresAt'];
    final expiresAt = rawExpiry == null ? null : FirestoreHouseholdMapper.parseTimestamp(rawExpiry);
    final now = DateTime.now();
    if (expiresAt != null && !now.isBefore(expiresAt)) {
      throw StateError('This sitter pass has expired.');
    }

    final cleanName = HouseholdStatePolicy.sanitizeSingleLineName(
      sitterName,
      fallback: 'Sitter',
      maxLength: 50,
    );
    final sitter = SitterMember(
      uid: sitterUid,
      name: cleanName,
      token: token,
      joinedAt: now,
    );

    final householdRef = _householdsRef.doc(householdId);
    // Write `sitters.<uid>` first so rules validate token/expiry before reading the household.
    await householdRef.update(<String, Object?>{
      'sitters.$sitterUid': FirestoreHouseholdMapper.sitterMemberToFirestoreMap(sitter),
    });

    final householdSnap = await householdRef.get();
    if (!householdSnap.exists || householdSnap.data() == null) {
      throw StateError('Household $householdId not found.');
    }
    return FirestoreHouseholdMapper.householdFromFirestore(
      householdSnap.id,
      householdSnap.data()!,
    );
  }

  /// Deletes `/sitterPasses/{token}` if present (must be called before deleting the household).
  Future<void> deleteSitterPassIfPresent(String token) async {
    final trimmed = token.trim();
    if (!HouseholdStatePolicy.isValidSitterToken(trimmed)) return;
    final ref = _sitterPassesRef.doc(trimmed);
    final snap = await ref.get();
    if (!snap.exists) return;
    await ref.delete();
  }
}
