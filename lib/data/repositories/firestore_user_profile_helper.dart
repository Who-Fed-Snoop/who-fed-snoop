import 'package:cloud_firestore/cloud_firestore.dart';

import 'household_state_policy.dart';

/// Persistence helper for the owner-only `/users/{uid}` pack index document.
class FirestoreUserProfileHelper {
  FirestoreUserProfileHelper(this._firestore);

  static const int maxHouseholdsPerUser = 20;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, Object?>> get _usersRef => _firestore.collection('users');

  /// Loads the user's known household IDs from `/users/{uid}` (`0..20` entries).
  Future<List<String>> loadUserHouseholdIds(String uid) async {
    final snap = await _usersRef.doc(uid).get();
    if (!snap.exists || snap.data() == null) {
      return const <String>[];
    }
    return _extractHouseholdIds(snap.data()!);
  }

  /// Ensures [uid] can add [householdId] without exceeding the 20-pack rule limit.
  Future<void> assertCanAddHousehold(String uid, {String? householdId}) async {
    final existing = await loadUserHouseholdIds(uid);
    if (householdId != null && existing.contains(householdId)) return;
    if (existing.length >= maxHouseholdsPerUser) {
      throw StateError('Maximum of $maxHouseholdsPerUser packs reached for this account.');
    }
  }

  /// Adds [householdId] to `/users/{uid}.householdIds` with `FieldValue.arrayUnion`.
  Future<void> recordHouseholdMembership({
    required String uid,
    required String householdId,
    String? displayName,
    bool setActive = true,
  }) async {
    await assertCanAddHousehold(uid, householdId: householdId);
    final trimmedName = displayName?.trim();
    final cleanName = (trimmedName != null && trimmedName.isNotEmpty)
        ? HouseholdStatePolicy.sanitizeName(trimmedName, fallback: 'Member', maxLength: 50)
        : null;

    await _usersRef.doc(uid).set(
      <String, Object?>{
        'householdIds': FieldValue.arrayUnion(<String>[householdId]),
        if (setActive) 'activeHouseholdId': householdId,
        if (cleanName != null) 'displayName': cleanName,
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );
  }

  /// Removes [householdId] from `/users/{uid}.householdIds` with `FieldValue.arrayRemove`.
  Future<void> removeHouseholdMembership({
    required String uid,
    required String householdId,
    String? nextActiveHouseholdId,
  }) async {
    final userRef = _usersRef.doc(uid);
    final snap = await userRef.get();
    if (!snap.exists || snap.data() == null) return;

    final data = snap.data()!;
    final remaining = _extractHouseholdIds(data).where((id) => id != householdId).toList();
    final currentActive = data['activeHouseholdId'] as String?;
    final updates = <String, Object?>{
      'householdIds': FieldValue.arrayRemove(<String>[householdId]),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    };
    if (nextActiveHouseholdId != null) {
      updates['activeHouseholdId'] = nextActiveHouseholdId;
    } else if (currentActive == householdId) {
      updates['activeHouseholdId'] = remaining.isNotEmpty ? remaining.first : null;
    }
    await userRef.update(updates);
  }

  /// Deletes the owner's `/users/{uid}` index document.
  Future<void> deleteUserProfile(String uid) async {
    final userRef = _usersRef.doc(uid);
    final snap = await userRef.get();
    if (!snap.exists) return;
    await userRef.delete();
  }

  List<String> _extractHouseholdIds(Map<String, Object?> data) {
    final rawIds = data['householdIds'];
    if (rawIds is! List) return const <String>[];
    final seen = <String>{};
    final ids = <String>[];
    for (final item in rawIds) {
      if (item is! String) continue;
      final clean = item.trim();
      if (clean.isEmpty || !seen.add(clean)) continue;
      ids.add(clean);
      if (ids.length >= maxHouseholdsPerUser) break;
    }
    return List<String>.unmodifiable(ids);
  }
}
