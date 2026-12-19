import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/household.dart';
import '../../domain/models/meal_schedule.dart';
import '../../domain/models/pet_avatar.dart';
import 'firestore_household_mapper.dart';
import 'firestore_user_profile_helper.dart';
import 'household_state_policy.dart';

/// Persistence helpers for `/joinCodes/{code}` lookup and atomic household creation.
class FirestoreJoinCodeHelper {
  FirestoreJoinCodeHelper(this._firestore, this._userProfileHelper);

  static const int _maxCreateAttempts = 5;

  final FirebaseFirestore _firestore;
  final FirestoreUserProfileHelper _userProfileHelper;

  CollectionReference<Map<String, Object?>> get _householdsRef =>
      _firestore.collection('households');
  CollectionReference<Map<String, Object?>> get _joinCodesRef => _firestore.collection('joinCodes');
  CollectionReference<Map<String, Object?>> get _usersRef => _firestore.collection('users');

  /// Resolves a 6-character [joinCode] via a single `/joinCodes/{code}` read (no collection list).
  Future<String> lookupHouseholdIdByJoinCode(String joinCode) async {
    final normalizedCode = joinCode.trim().toUpperCase();
    if (!HouseholdStatePolicy.isValidJoinCode(normalizedCode)) {
      throw StateError('No household found with code "$normalizedCode".');
    }

    final snap = await _joinCodesRef.doc(normalizedCode).get();
    final data = snap.data();
    final householdId = (data?['householdId'] as String?)?.trim();
    if (!snap.exists || householdId == null || householdId.isEmpty) {
      throw StateError('No household found with code "$normalizedCode".');
    }
    return householdId;
  }

  /// Atomically creates `households/{id}`, `joinCodes/{code}`, and updates `users/{uid}`
  /// with collision retries on the 6-char Crockford Base32 join code.
  Future<Household> createHouseholdWithUniqueJoinCode({
    required String memberUid,
    required String memberName,
    required String petName,
    PetAvatar petAvatar = PetAvatar.doodle,
    String? petSubtitle,
    int? weightLbs,
    String? careNotes,
    MealSchedule schedule = const MealSchedule(),
  }) async {
    final cleanPet = HouseholdStatePolicy.sanitizeName(
      petName,
      fallback: HouseholdStatePolicy.defaultPetName,
      maxLength: 40,
    );
    final cleanMember =
        HouseholdStatePolicy.sanitizeName(memberName, fallback: 'Keni', maxLength: 50);
    final validatedProfile = HouseholdStatePolicy.validatePetProfileInputs(
      petSubtitle: petSubtitle,
      weightLbs: weightLbs,
      careNotes: careNotes,
    );

    await _userProfileHelper.assertCanAddHousehold(memberUid);

    for (var attempt = 0; attempt < _maxCreateAttempts; attempt += 1) {
      final joinCode = HouseholdStatePolicy.generateJoinCode(cleanPet);
      final codeRef = _joinCodesRef.doc(joinCode);
      final existingCode = await codeRef.get();
      if (existingCode.exists) continue;

      final now = DateTime.now();
      final ts = Timestamp.fromDate(now);
      final docRef = _householdsRef.doc();
      final member = HouseholdMember(uid: memberUid, name: cleanMember, joinedAt: now);

      final batch = _firestore.batch()
        ..set(
          docRef,
          FirestoreHouseholdMapper.newHouseholdPayload(
            joinCode: joinCode,
            petName: cleanPet,
            petAvatar: petAvatar,
            petSubtitle: validatedProfile.petSubtitle,
            weightLbs: validatedProfile.weightLbs,
            careNotes: validatedProfile.careNotes,
            createdAt: now,
            schedule: schedule,
            creator: member,
          ),
        )
        ..set(
          codeRef,
          <String, Object?>{
            'householdId': docRef.id,
            'createdAt': ts,
            'createdByUid': memberUid,
          },
        )
        ..set(
          _usersRef.doc(memberUid),
          <String, Object?>{
            'householdIds': FieldValue.arrayUnion(<String>[docRef.id]),
            'activeHouseholdId': docRef.id,
            'displayName': cleanMember,
            'updatedAt': ts,
          },
          SetOptions(merge: true),
        );

      try {
        await batch.commit();
        return Household(
          id: docRef.id,
          joinCode: joinCode,
          petName: cleanPet,
          petAvatar: petAvatar,
          petSubtitle: validatedProfile.petSubtitle,
          weightLbs: validatedProfile.weightLbs,
          careNotes: validatedProfile.careNotes,
          createdAt: now,
          schedule: schedule,
          members: <String, HouseholdMember>{memberUid: member},
        );
      } on FirebaseException catch (e) {
        if (e.code == 'already-exists' && attempt + 1 < _maxCreateAttempts) {
          continue;
        }
        if (e.code == 'permission-denied' && attempt + 1 < _maxCreateAttempts) {
          final raceSnap = await codeRef.get();
          if (raceSnap.exists) continue;
        }
        rethrow;
      }
    }

    throw StateError('Unable to allocate a unique join code after $_maxCreateAttempts attempts.');
  }

  /// Deletes `/joinCodes/{joinCode}` if present (must be called before deleting the household).
  Future<void> deleteJoinCodeIfPresent(String joinCode) async {
    final normalized = joinCode.trim().toUpperCase();
    if (!HouseholdStatePolicy.isValidJoinCode(normalized)) return;
    final ref = _joinCodesRef.doc(normalized);
    final snap = await ref.get();
    if (!snap.exists) return;
    await ref.delete();
  }
}
