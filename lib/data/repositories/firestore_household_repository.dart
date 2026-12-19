import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/active_meal_window.dart';
import '../../domain/models/feeding_event.dart';
import '../../domain/models/household.dart';
import '../../domain/models/meal_schedule.dart';
import '../../domain/models/nfc_tag.dart';
import '../../domain/models/pet_avatar.dart';
import '../../domain/models/sitter_pass.dart';
import '../../domain/models/treat_event.dart';
import 'firestore_household_mapper.dart';
import 'firestore_join_code_helper.dart';
import 'firestore_nfc_tag_helper.dart';
import 'firestore_offline_feeding_helper.dart';
import 'firestore_sitter_pass_helper.dart';
import 'firestore_user_profile_helper.dart';
import 'household_repository.dart';
import 'household_state_policy.dart';

/// Production Cloud Firestore [HouseholdRepository] aligned with `firestore.rules`.
class FirestoreHouseholdRepository implements HouseholdRepository {
  FirestoreHouseholdRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final Map<String, Household> _cachedHouseholds = <String, Household>{};
  late final FirestoreUserProfileHelper _userProfileHelper = FirestoreUserProfileHelper(_firestore);
  late final FirestoreJoinCodeHelper _joinCodeHelper =
      FirestoreJoinCodeHelper(_firestore, _userProfileHelper);
  late final FirestoreSitterPassHelper _sitterPassHelper = FirestoreSitterPassHelper(_firestore);
  late final FirestoreNfcTagHelper _nfcTagHelper = FirestoreNfcTagHelper(_firestore);

  CollectionReference<Map<String, Object?>> get _householdsRef =>
      _firestore.collection('households');

  /// Ensures the default `household_snoop_01` (`joinCode: SNOOP4`) exists in Firestore
  /// and, when [memberName] is bound, registers [memberUid] if not already present.
  ///
  /// Never clobbers an existing `members[memberUid]` entry on cold start.
  Future<void> ensureDefaultHousehold({
    required String memberUid,
    String? memberName,
  }) async {
    final docRef = _householdsRef.doc(HouseholdStatePolicy.defaultHouseholdId);
    final snap = await docRef.get();
    final now = DateTime.now();
    final boundMemberName = HouseholdStatePolicy.resolveBoundMemberName(memberName);

    if (!snap.exists || snap.data() == null) {
      final creator = HouseholdMember(
        uid: memberUid,
        name: boundMemberName ?? 'Keni',
        joinedAt: now,
      );
      await docRef.set(
        FirestoreHouseholdMapper.newHouseholdPayload(
          joinCode: HouseholdStatePolicy.defaultJoinCode,
          petName: HouseholdStatePolicy.defaultPetName,
          createdAt: now,
          schedule: const MealSchedule(),
          creator: creator,
        ),
      );
      return;
    }

    final data = snap.data()!;
    if (HouseholdStatePolicy.shouldRegisterMemberOnColdStart(
      rawMembers: data['members'],
      memberUid: memberUid,
      boundMemberName: boundMemberName,
    )) {
      final member = HouseholdMember(uid: memberUid, name: boundMemberName!, joinedAt: now);
      await docRef.update(<String, Object?>{
        'members.$memberUid': FirestoreHouseholdMapper.memberToFirestoreMap(member),
      });
    }
  }

  @override
  Stream<Household?> watchHousehold(String householdId) {
    return _householdsRef.doc(householdId).snapshots().map((snapshot) {
      if (!snapshot.exists || snapshot.data() == null) return null;
      final household = FirestoreHouseholdMapper.householdFromFirestore(
        snapshot.id,
        snapshot.data()!,
      );
      _cachedHouseholds[household.id] = household;
      return household;
    });
  }

  @override
  Stream<List<FeedingEvent>> watchRecentFeedings(String householdId, {int limit = 20}) {
    return _householdsRef
        .doc(householdId)
        .collection('feedings')
        .orderBy('fedAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (query) => query.docs
              .map((doc) => FirestoreHouseholdMapper.feedingFromFirestore(doc.id, doc.data()))
              .toList()
            ..sort((a, b) => b.fedAt.compareTo(a.fedAt)),
        );
  }

  @override
  Stream<List<TreatEvent>> watchRecentTreats(String householdId, {int limit = 20}) {
    return _householdsRef
        .doc(householdId)
        .collection('treats')
        .orderBy('givenAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (query) =>
              query.docs.map((doc) => TreatEvent.fromJson(doc.data(), fallbackId: doc.id)).toList()
                ..sort((a, b) => b.givenAt.compareTo(a.givenAt)),
        );
  }

  @override
  Future<Household> createHousehold({
    required String memberUid,
    required String memberName,
    required String petName,
    PetAvatar petAvatar = PetAvatar.doodle,
    String? petSubtitle,
    int? weightLbs,
    String? careNotes,
  }) async {
    final created = await _joinCodeHelper.createHouseholdWithUniqueJoinCode(
      memberUid: memberUid,
      memberName: memberName,
      petName: petName,
      petAvatar: petAvatar,
      petSubtitle: petSubtitle,
      weightLbs: weightLbs,
      careNotes: careNotes,
    );
    _cachedHouseholds[created.id] = created;
    return created;
  }

  @override
  Future<Household> joinHouseholdByCode({
    required String joinCode,
    required String memberUid,
    required String memberName,
  }) async {
    final normalizedCode = joinCode.trim().toUpperCase();
    final householdId = await _joinCodeHelper.lookupHouseholdIdByJoinCode(normalizedCode);
    await _userProfileHelper.assertCanAddHousehold(memberUid, householdId: householdId);
    final cleanName =
        HouseholdStatePolicy.sanitizeName(memberName, fallback: 'Ashley', maxLength: 50);
    final newMember = HouseholdMember(
      uid: memberUid,
      name: cleanName,
      joinedAt: DateTime.now(),
      joinedWithCode: normalizedCode,
    );

    final docRef = _householdsRef.doc(householdId);
    // Write `members.<uid>` first: non-members cannot read `households/{id}` before joining.
    await docRef.update(<String, Object?>{
      'members.$memberUid': FirestoreHouseholdMapper.memberToFirestoreMap(newMember),
    });

    final snap = await docRef.get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Household $householdId not found.');
    }
    final updated = FirestoreHouseholdMapper.householdFromFirestore(snap.id, snap.data()!);
    await _userProfileHelper.recordHouseholdMembership(
      uid: memberUid,
      householdId: householdId,
      displayName: cleanName,
    );
    _cachedHouseholds[updated.id] = updated;
    return updated;
  }

  @override
  Future<Household> updateMemberName({
    required String householdId,
    required String memberUid,
    required String memberName,
  }) async {
    final docRef = _householdsRef.doc(householdId);
    final snap = await docRef.get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Household $householdId not found.');
    }

    final existing = FirestoreHouseholdMapper.householdFromFirestore(snap.id, snap.data()!);
    final result = HouseholdStatePolicy.applyMemberNameUpdate(
      existing,
      memberUid: memberUid,
      memberName: memberName,
      now: DateTime.now(),
    );
    if (!result.changed) {
      _cachedHouseholds[existing.id] = existing;
      return existing;
    }

    await docRef.update(
      result.isNewMember
          ? <String, Object?>{
              'members.$memberUid': FirestoreHouseholdMapper.memberToFirestoreMap(result.member),
            }
          : <String, Object?>{'members.$memberUid.name': result.member.name},
    );
    _cachedHouseholds[result.household.id] = result.household;
    return result.household;
  }

  @override
  Future<Household> updateHouseholdSettings({
    required String householdId,
    required String requestingUid,
    MealSchedule? schedule,
    int? dailyTreatLimit,
    String? petName,
    PetAvatar? petAvatar,
    String? petSubtitle,
    bool clearPetSubtitle = false,
    int? weightLbs,
    bool clearWeightLbs = false,
    String? careNotes,
    bool clearCareNotes = false,
  }) async {
    final cleanPetName = HouseholdStatePolicy.validateSettingsInputs(
      schedule: schedule,
      dailyTreatLimit: dailyTreatLimit,
      petName: petName,
      petAvatar: petAvatar,
      petSubtitle: petSubtitle,
      weightLbs: weightLbs,
      careNotes: careNotes,
    );
    final profile = HouseholdStatePolicy.validatePetProfileInputs(
      petSubtitle: petSubtitle,
      weightLbs: weightLbs,
      careNotes: careNotes,
    );

    final householdDocRef = _householdsRef.doc(householdId);
    return _firestore.runTransaction<Household>((transaction) async {
      final snap = await transaction.get(householdDocRef);
      if (!snap.exists || snap.data() == null) {
        throw StateError('Household $householdId not found.');
      }

      final existing = FirestoreHouseholdMapper.householdFromFirestore(snap.id, snap.data()!);
      if (!existing.isMember(requestingUid)) {
        throw StateError('Only household members can update settings.');
      }

      final updates = <String, Object?>{
        if (schedule != null) 'schedule': schedule.toJson(),
        if (dailyTreatLimit != null) 'dailyTreatLimit': dailyTreatLimit,
        if (cleanPetName != null) 'petName': cleanPetName,
        if (petAvatar != null) 'petAvatar': petAvatar.id,
        if (clearPetSubtitle)
          'petSubtitle': null
        else if (petSubtitle != null)
          'petSubtitle': profile.petSubtitle,
        if (clearWeightLbs)
          'weightLbs': null
        else if (weightLbs != null)
          'weightLbs': profile.weightLbs,
        if (clearCareNotes)
          'careNotes': null
        else if (careNotes != null)
          'careNotes': profile.careNotes,
      };
      if (updates.isNotEmpty) transaction.update(householdDocRef, updates);

      final updated = existing.copyWith(
        schedule: schedule,
        dailyTreatLimit: dailyTreatLimit,
        petName: cleanPetName,
        petAvatar: petAvatar,
        petSubtitle: profile.petSubtitle,
        clearPetSubtitle: clearPetSubtitle || (petSubtitle != null && profile.petSubtitle == null),
        weightLbs: profile.weightLbs,
        clearWeightLbs: clearWeightLbs,
        careNotes: profile.careNotes,
        clearCareNotes: clearCareNotes || (careNotes != null && profile.careNotes == null),
      );
      _cachedHouseholds[updated.id] = updated;
      return updated;
    });
  }

  @override
  Future<SitterPass> createOrRotateSitterPass({
    required String householdId,
    required String requestingUid,
    Duration? expiresIn,
  }) async {
    final pass = await _sitterPassHelper.createOrRotateSitterPass(
      householdId: householdId,
      requestingUid: requestingUid,
      expiresIn: expiresIn,
    );
    final cached = _cachedHouseholds[householdId];
    if (cached != null) {
      _cachedHouseholds[householdId] =
          cached.copyWith(sitterPass: pass, sitters: const <String, SitterMember>{});
    }
    return pass;
  }

  @override
  Future<void> revokeSitterPass({
    required String householdId,
    required String requestingUid,
  }) async {
    await _sitterPassHelper.revokeSitterPass(
      householdId: householdId,
      requestingUid: requestingUid,
    );
    final cached = _cachedHouseholds[householdId];
    if (cached != null) {
      _cachedHouseholds[householdId] =
          cached.copyWith(clearSitterPass: true, sitters: const <String, SitterMember>{});
    }
  }

  @override
  Future<Household> joinAsSitterByToken({
    required String sitterToken,
    required String sitterUid,
    required String sitterName,
  }) async {
    final household = await _sitterPassHelper.joinAsSitterByToken(
      sitterToken: sitterToken,
      sitterUid: sitterUid,
      sitterName: sitterName,
    );
    _cachedHouseholds[household.id] = household;
    return household;
  }

  @override
  Future<void> leaveHousehold({required String householdId, required String memberUid}) async {
    final householdDocRef = _householdsRef.doc(householdId);
    final snap = await householdDocRef.get();
    if (snap.exists && snap.data() != null) {
      final existing = FirestoreHouseholdMapper.householdFromFirestore(snap.id, snap.data()!);
      if (!existing.isMember(memberUid)) {
        throw StateError('Only household members can leave or delete a household.');
      }
      if (existing.members.length == 1) {
        // Delete lookup docs before the household so `isHouseholdMember` rules still pass.
        await _joinCodeHelper.deleteJoinCodeIfPresent(existing.joinCode);
        final activePass = existing.sitterPass;
        if (activePass != null) {
          await _sitterPassHelper.deleteSitterPassIfPresent(activePass.token);
        }
        await householdDocRef.delete();
      } else {
        await householdDocRef.update(<String, Object?>{'members.$memberUid': FieldValue.delete()});
      }
    }
    await _userProfileHelper.removeHouseholdMembership(uid: memberUid, householdId: householdId);
    _cachedHouseholds.remove(householdId);
  }

  @override
  Future<List<String>> loadUserHouseholdIds(String uid) =>
      _userProfileHelper.loadUserHouseholdIds(uid);

  @override
  Future<void> deleteUserProfile(String uid) => _userProfileHelper.deleteUserProfile(uid);

  @override
  Future<FeedingEvent> logFeeding({
    required String householdId,
    required String fedByUid,
    required String fedByName,
    required DateTime now,
    bool isExtraMeal = false,
  }) async {
    final householdDocRef = _householdsRef.doc(householdId);
    Future<FeedingEvent> runMealTransaction() =>
        _firestore.runTransaction<FeedingEvent>((transaction) async {
          final householdSnap = await transaction.get(householdDocRef);
          if (!householdSnap.exists || householdSnap.data() == null) {
            throw StateError('Household $householdId not found.');
          }

          final household = FirestoreHouseholdMapper.householdFromFirestore(
            householdSnap.id,
            householdSnap.data()!,
          );
          if (!household.canAccess(fedByUid, now)) {
            throw StateError('Only household members or active sitters can log meals.');
          }
          _cachedHouseholds[householdId] = household;
          final window = ActiveMealWindow.forTime(now, schedule: household.schedule);

          if (!isExtraMeal) {
            final deterministicDocRef =
                householdDocRef.collection('feedings').doc(window.deterministicId);
            final existingFeedingSnap = await transaction.get(deterministicDocRef);
            if (existingFeedingSnap.exists && existingFeedingSnap.data() != null) {
              return FirestoreHouseholdMapper.feedingFromFirestore(
                existingFeedingSnap.id,
                existingFeedingSnap.data()!,
              );
            }
            final cached = household.feedingForWindow(window);
            if (cached != null) return cached;
          }

          final newEvent = HouseholdStatePolicy.buildFeedingEvent(
            window: window,
            fedByUid: fedByUid,
            fedByName: fedByName,
            now: now,
            isExtraMeal: isExtraMeal,
          );
          final updatedTodayMeals = Map<String, FeedingEvent>.of(household.todayMeals);
          if (!isExtraMeal) updatedTodayMeals[newEvent.id] = newEvent;
          final prunedTodayMeals = HouseholdStatePolicy.pruneTodayMeals(updatedTodayMeals, now);
          final eventPayload = FirestoreHouseholdMapper.feedingToFirestoreMap(newEvent);
          transaction.set(householdDocRef.collection('feedings').doc(newEvent.id), eventPayload);
          transaction.update(householdDocRef, <String, Object?>{
            'lastFeeding': eventPayload,
            'todayMeals': FirestoreHouseholdMapper.todayMealsToFirestoreMap(prunedTodayMeals),
          });
          return newEvent;
        });

    if (isExtraMeal) return runMealTransaction();
    try {
      return await runMealTransaction().timeout(const Duration(seconds: 4));
    } on Object catch (e) {
      if (!FirestoreOfflineFeedingHelper.isOfflineTransactionError(e)) rethrow;
      final cached = await _loadCachedHousehold(householdDocRef, householdId);
      if (cached == null || !cached.canAccess(fedByUid, now)) rethrow;
      final offlineEvent = await FirestoreOfflineFeedingHelper.logRegularMealOfflineBatch(
        firestore: _firestore,
        householdId: householdId,
        cachedHousehold: cached,
        fedByUid: fedByUid,
        fedByName: fedByName,
        now: now,
      );
      final updatedMeals = Map<String, FeedingEvent>.of(cached.todayMeals)
        ..[offlineEvent.id] = offlineEvent;
      _cachedHouseholds[householdId] = cached.copyWith(
        lastFeeding: offlineEvent,
        todayMeals: HouseholdStatePolicy.pruneTodayMeals(updatedMeals, now),
      );
      return offlineEvent;
    }
  }

  Future<Household?> _loadCachedHousehold(
    DocumentReference<Map<String, Object?>> ref,
    String householdId,
  ) async {
    final inMemory = _cachedHouseholds[householdId];
    if (inMemory != null) return inMemory;
    try {
      final cacheSnap = await ref.get(const GetOptions(source: Source.cache));
      if (cacheSnap.exists && cacheSnap.data() != null) {
        return FirestoreHouseholdMapper.householdFromFirestore(cacheSnap.id, cacheSnap.data()!);
      }
    } on Object {
      // Cache miss falls back to rethrowing the original offline error.
    }
    return null;
  }

  @override
  Future<void> undoFeeding({
    required String householdId,
    required String feedingId,
    required String requestingUid,
  }) async {
    final householdDocRef = _householdsRef.doc(householdId);
    final feedingDocRef = householdDocRef.collection('feedings').doc(feedingId);
    final householdSnap = await householdDocRef.get();
    if (!householdSnap.exists || householdSnap.data() == null) return;

    final now = DateTime.now();
    final household = FirestoreHouseholdMapper.householdFromFirestore(
      householdSnap.id,
      householdSnap.data()!,
    );
    if (!household.canAccess(requestingUid, now)) {
      throw StateError('Only household members or active sitters can undo a meal log.');
    }
    if (!household.isMember(requestingUid)) {
      final targetSnap = await feedingDocRef.get();
      if (!targetSnap.exists || targetSnap.data() == null) return;
      final target =
          FirestoreHouseholdMapper.feedingFromFirestore(targetSnap.id, targetSnap.data()!);
      if (target.fedByUid != requestingUid ||
          !HouseholdStatePolicy.canSitterUndo(eventTime: target.fedAt, now: now)) {
        throw StateError('Sitters can only undo their own meal log within 10 minutes.');
      }
    }

    final recentSnap = await householdDocRef
        .collection('feedings')
        .orderBy('fedAt', descending: true)
        .limit(6)
        .get();
    final updatedTodayMeals = Map<String, FeedingEvent>.of(household.todayMeals)..remove(feedingId);
    final verifiedSubcollectionMeals = <FeedingEvent>[
      for (final doc in recentSnap.docs)
        if (doc.id != feedingId) FirestoreHouseholdMapper.feedingFromFirestore(doc.id, doc.data()),
    ];
    final sortedCandidates = HouseholdStatePolicy.rankPreviousFeedingCandidates(
      updatedTodayMeals: updatedTodayMeals,
      historyMeals: verifiedSubcollectionMeals,
      preferHistoryWhenPresent: true,
    );
    final previousLatest = sortedCandidates.isNotEmpty ? sortedCandidates.first : null;
    final todayMealsPayload = FirestoreHouseholdMapper.todayMealsToFirestoreMap(updatedTodayMeals);

    Future<void> commitUndo(FeedingEvent? restoredLastFeeding) {
      final batch = _firestore.batch()
        ..delete(feedingDocRef)
        ..update(householdDocRef, <String, Object?>{
          'lastFeeding': restoredLastFeeding != null
              ? FirestoreHouseholdMapper.feedingToFirestoreMap(restoredLastFeeding)
              : null,
          'todayMeals': todayMealsPayload,
        });
      return batch.commit();
    }

    try {
      await commitUndo(previousLatest);
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied' ||
          previousLatest == null ||
          previousLatest.fedByUid == requestingUid) {
        rethrow;
      }
      await commitUndo(sortedCandidates.where((m) => m.fedByUid == requestingUid).firstOrNull);
    }
  }

  @override
  Future<TreatEvent> logTreat({
    required String householdId,
    required String givenByUid,
    required String givenByName,
    required DateTime now,
    required TreatPreset preset,
    String? customLabel,
    int quantity = 1,
    int? caloriesPerUnit,
    String? note,
  }) async {
    HouseholdStatePolicy.validateTreatInputs(
      preset: preset,
      givenByName: givenByName,
      customLabel: customLabel,
      quantity: quantity,
      caloriesPerUnit: caloriesPerUnit,
      note: note,
    );
    final householdDocRef = _householdsRef.doc(householdId);
    return _firestore.runTransaction<TreatEvent>((transaction) async {
      final snap = await transaction.get(householdDocRef);
      if (!snap.exists || snap.data() == null) {
        throw StateError('Household $householdId not found.');
      }

      final household = FirestoreHouseholdMapper.householdFromFirestore(snap.id, snap.data()!);
      if (!household.canAccess(givenByUid, now)) {
        throw StateError('Only household members or active sitters can log treats.');
      }
      final newTreat = HouseholdStatePolicy.buildTreatEvent(
        household: household,
        givenByUid: givenByUid,
        givenByName: givenByName,
        now: now,
        preset: preset,
        customLabel: customLabel,
        quantity: quantity,
        caloriesPerUnit: caloriesPerUnit,
        note: note,
      );
      final prunedTreats = HouseholdStatePolicy.pruneTodayTreats(
        <TreatEvent>[newTreat, ...household.todayTreats],
        newTreat.logicalDate,
      );
      transaction.set(
        householdDocRef.collection('treats').doc(newTreat.id),
        FirestoreHouseholdMapper.treatToFirestoreMap(newTreat),
      );
      transaction.update(householdDocRef, <String, Object?>{
        'todayTreats':
            prunedTreats.map(FirestoreHouseholdMapper.treatToFirestoreMap).toList(growable: false),
      });
      return newTreat;
    });
  }

  @override
  Future<void> deleteTreat({
    required String householdId,
    required String treatId,
    required String requestingUid,
  }) async {
    final householdDocRef = _householdsRef.doc(householdId);
    final treatDocRef = householdDocRef.collection('treats').doc(treatId);
    await _firestore.runTransaction<void>((transaction) async {
      final snap = await transaction.get(householdDocRef);
      if (!snap.exists || snap.data() == null) return;

      final now = DateTime.now();
      final household = FirestoreHouseholdMapper.householdFromFirestore(snap.id, snap.data()!);
      if (!household.canAccess(requestingUid, now)) {
        throw StateError('Only household members or active sitters can delete treats.');
      }
      if (!household.isMember(requestingUid)) {
        TreatEvent? target = household.todayTreats.where((t) => t.id == treatId).firstOrNull;
        if (target == null) {
          final treatSnap = await transaction.get(treatDocRef);
          if (!treatSnap.exists || treatSnap.data() == null) return;
          target = TreatEvent.fromJson(treatSnap.data()!, fallbackId: treatSnap.id);
        }
        if (target.givenByUid != requestingUid ||
            !HouseholdStatePolicy.canSitterUndo(eventTime: target.givenAt, now: now)) {
          throw StateError('Sitters can only undo their own treat log within 10 minutes.');
        }
      }
      transaction.delete(treatDocRef);
      transaction.update(householdDocRef, <String, Object?>{
        'todayTreats': household.todayTreats
            .where((t) => t.id != treatId)
            .map(FirestoreHouseholdMapper.treatToFirestoreMap)
            .toList(growable: false),
      });
    });
  }

  @override
  Future<void> upsertDeviceRegistration({
    required String householdId,
    required String installationId,
    required String memberUid,
    required String fcmToken,
    required String platform,
    required bool treatAlertsEnabled,
  }) async {
    final normalizedPlatform = switch (platform.trim().toLowerCase()) {
      'ios' => 'ios',
      'web' => 'web',
      _ => 'android',
    };
    await _householdsRef.doc(householdId).collection('devices').doc(installationId).set(
      <String, Object?>{
        'uid': memberUid,
        'token': fcmToken,
        'platform': normalizedPlatform,
        'treatAlertsEnabled': treatAlertsEnabled,
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      },
    );
  }

  @override
  Future<void> removeDeviceRegistration({
    required String householdId,
    required String installationId,
  }) async {
    await _householdsRef.doc(householdId).collection('devices').doc(installationId).delete();
  }

  @override
  Future<NfcTagLookupResult> lookupNfcTag({
    required String tagToken,
    required String requestingUid,
  }) =>
      _nfcTagHelper.lookup(tagToken: tagToken);

  @override
  Future<NfcTag> claimNfcTag({
    required String tagToken,
    required String householdId,
    required String claimedByUid,
    String? label,
  }) =>
      _nfcTagHelper.claim(
        tagToken: tagToken,
        householdId: householdId,
        claimedByUid: claimedByUid,
        label: label,
      );

  @override
  Future<void> unlinkNfcTag({
    required String tagToken,
    required String requestingUid,
  }) =>
      _nfcTagHelper.unlink(tagToken: tagToken);
}
