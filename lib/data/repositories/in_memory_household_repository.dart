import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/models/active_meal_window.dart';
import '../../domain/models/feeding_event.dart';
import '../../domain/models/household.dart';
import '../../domain/models/meal_period.dart';
import '../../domain/models/meal_schedule.dart';
import '../../domain/models/nfc_tag.dart';
import '../../domain/models/pet_avatar.dart';
import '../../domain/models/sitter_pass.dart';
import '../../domain/models/treat_event.dart';
import 'household_repository.dart';
import 'household_state_policy.dart';

/// Real-time in-memory implementation of [HouseholdRepository] that mirrors
/// Cloud Firestore semantics (joinCodes, sitterPasses, user index, and permissions).
class InMemoryHouseholdRepository implements HouseholdRepository {
  InMemoryHouseholdRepository({DateTime? initialClock}) {
    _seedDefaultHousehold(initialClock ?? DateTime.now());
  }

  final Map<String, Household> _households = <String, Household>{};
  final Map<String, String> _joinCodes = <String, String>{};
  final Map<String, String> _sitterPasses = <String, String>{};
  final Map<String, List<String>> _userHouseholds = <String, List<String>>{};
  final Map<String, List<FeedingEvent>> _feedingsByHousehold = <String, List<FeedingEvent>>{};
  final Map<String, List<TreatEvent>> _treatsByHousehold = <String, List<TreatEvent>>{};
  final Map<String, Map<String, Map<String, Object?>>> _devicesByHousehold =
      <String, Map<String, Map<String, Object?>>>{};
  final Map<String, NfcTag> _nfcTags = <String, NfcTag>{};

  final StreamController<String> _changeController = StreamController<String>.broadcast();

  static const String defaultHouseholdId = HouseholdStatePolicy.defaultHouseholdId;
  static const String defaultJoinCode = HouseholdStatePolicy.defaultJoinCode;
  static const String defaultSitterToken = 'SNOOPSITTER1';
  static const String defaultCareNotes = '2 scoops kibble AM & PM. Fresh water always!';
  static const String defaultNfcTagToken = 'SNOOPBIN0001';
  static const String keniUid = HouseholdStatePolicy.keniUid;
  static const String ashleyUid = HouseholdStatePolicy.ashleyUid;

  static String nextUniqueSuffix() => HouseholdStatePolicy.nextUniqueSuffix();

  void _seedDefaultHousehold(DateTime now) {
    final yesterdayMorning = DateTime(now.year, now.month, now.day - 1, 8, 12);
    final yesterdayEvening = DateTime(now.year, now.month, now.day - 1, 18, 25);
    final breakfastWindow = ActiveMealWindow.forTime(yesterdayMorning);
    final dinnerWindow = ActiveMealWindow.forTime(yesterdayEvening);

    final breakfastEvent = FeedingEvent(
      id: breakfastWindow.deterministicId,
      mealPeriod: MealPeriod.breakfast,
      windowId: breakfastWindow.windowId,
      windowLabel: breakfastWindow.label,
      windowEmoji: breakfastWindow.emoji,
      windowDate: breakfastWindow.windowDate,
      fedByUid: keniUid,
      fedByName: 'Keni',
      fedAt: yesterdayMorning,
    );

    final dinnerEvent = FeedingEvent(
      id: dinnerWindow.deterministicId,
      mealPeriod: MealPeriod.dinner,
      windowId: dinnerWindow.windowId,
      windowLabel: dinnerWindow.label,
      windowEmoji: dinnerWindow.emoji,
      windowDate: dinnerWindow.windowDate,
      fedByUid: ashleyUid,
      fedByName: 'Ashley',
      fedAt: yesterdayEvening,
    );

    final seededTodayMeals = pruneTodayMeals(<String, FeedingEvent>{
      breakfastEvent.id: breakfastEvent,
      dinnerEvent.id: dinnerEvent,
    }, now);

    _households[defaultHouseholdId] = Household(
      id: defaultHouseholdId,
      joinCode: defaultJoinCode,
      petName: HouseholdStatePolicy.defaultPetName,
      petAvatar: PetAvatar.doodle,
      careNotes: defaultCareNotes,
      sitterPass: SitterPass(
        token: defaultSitterToken,
        createdAt: yesterdayMorning,
        createdByUid: keniUid,
      ),
      createdAt: yesterdayMorning,
      isPro: true,
      members: <String, HouseholdMember>{
        keniUid: HouseholdMember(uid: keniUid, name: 'Keni', joinedAt: yesterdayMorning),
        ashleyUid: HouseholdMember(
          uid: ashleyUid,
          name: 'Ashley',
          joinedAt: yesterdayMorning.add(const Duration(minutes: 2)),
        ),
      },
      lastFeeding: dinnerEvent,
      dailyTreatLimit: HouseholdStatePolicy.defaultDailyTreatLimit,
      todayMeals: seededTodayMeals,
      todayTreats: const <TreatEvent>[],
    );
    _joinCodes[defaultJoinCode] = defaultHouseholdId;
    _sitterPasses[defaultSitterToken] = defaultHouseholdId;
    _userHouseholds[keniUid] = <String>[defaultHouseholdId];
    _userHouseholds[ashleyUid] = <String>[defaultHouseholdId];
    _feedingsByHousehold[defaultHouseholdId] = <FeedingEvent>[dinnerEvent, breakfastEvent];
    _treatsByHousehold[defaultHouseholdId] = <TreatEvent>[];
    _nfcTags[defaultNfcTagToken] = NfcTag(
      token: defaultNfcTagToken,
      householdId: defaultHouseholdId,
      claimedByUid: keniUid,
      label: 'Kibble Bin',
      createdAt: yesterdayMorning,
      claimedAt: yesterdayMorning,
    );
  }

  @override
  Stream<Household?> watchHousehold(String householdId) =>
      _watchKeyed(householdId, () => _households[householdId]);

  @override
  Stream<List<FeedingEvent>> watchRecentFeedings(String householdId, {int limit = 20}) =>
      _watchKeyed(householdId, () => _getSortedFeedings(householdId, limit: limit));

  @override
  Stream<List<TreatEvent>> watchRecentTreats(String householdId, {int limit = 20}) =>
      _watchKeyed(householdId, () => _getSortedTreats(householdId, limit: limit));

  Stream<T> _watchKeyed<T>(String householdId, T Function() read) async* {
    yield read();
    await for (final changedId in _changeController.stream) {
      if (changedId == householdId) yield read();
    }
  }

  List<FeedingEvent> _getSortedFeedings(String householdId, {required int limit}) {
    final list = List<FeedingEvent>.of(_feedingsByHousehold[householdId] ?? const <FeedingEvent>[]);
    list.sort((a, b) => b.fedAt.compareTo(a.fedAt));
    return list.take(limit).toList(growable: false);
  }

  List<TreatEvent> _getSortedTreats(String householdId, {required int limit}) {
    final list = List<TreatEvent>.of(_treatsByHousehold[householdId] ?? const <TreatEvent>[]);
    list.sort((a, b) => b.givenAt.compareTo(a.givenAt));
    return list.take(limit).toList(growable: false);
  }

  Household _requireHousehold(String householdId) {
    final household = _households[householdId];
    if (household == null) throw StateError('Household $householdId not found.');
    return household;
  }

  void _assertCanAddHousehold(String uid, {String? householdId}) {
    final ids = _userHouseholds[uid] ?? const <String>[];
    if (householdId != null && ids.contains(householdId)) return;
    if (ids.length >= 20) {
      throw StateError('Maximum of 20 packs reached for this account.');
    }
  }

  void _recordUserHousehold(String uid, String householdId) {
    _assertCanAddHousehold(uid, householdId: householdId);
    final ids = _userHouseholds.putIfAbsent(uid, () => <String>[]);
    if (!ids.contains(householdId)) {
      ids.add(householdId);
    }
  }

  void _removeUserHousehold(String uid, String householdId) {
    _userHouseholds[uid]?.remove(householdId);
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
    final now = DateTime.now();
    final cleanPet = HouseholdStatePolicy.sanitizeName(
      petName,
      fallback: HouseholdStatePolicy.defaultPetName,
      maxLength: 40,
    );
    final cleanMember =
        HouseholdStatePolicy.sanitizeName(memberName, fallback: 'Keni', maxLength: 50);
    final profile = HouseholdStatePolicy.validatePetProfileInputs(
      petSubtitle: petSubtitle,
      weightLbs: weightLbs,
      careNotes: careNotes,
    );
    _assertCanAddHousehold(memberUid);

    var joinCode = HouseholdStatePolicy.generateJoinCode(cleanPet);
    while (_joinCodes.containsKey(joinCode)) {
      joinCode = HouseholdStatePolicy.generateJoinCode(cleanPet);
    }
    final id = 'household_${now.millisecondsSinceEpoch}_${nextUniqueSuffix()}';

    final household = Household(
      id: id,
      joinCode: joinCode,
      petName: cleanPet,
      petAvatar: petAvatar,
      petSubtitle: profile.petSubtitle,
      weightLbs: profile.weightLbs,
      careNotes: profile.careNotes,
      createdAt: now,
      members: <String, HouseholdMember>{
        memberUid: HouseholdMember(uid: memberUid, name: cleanMember, joinedAt: now),
      },
    );

    _households[id] = household;
    _joinCodes[joinCode] = id;
    _recordUserHousehold(memberUid, id);
    _feedingsByHousehold[id] = <FeedingEvent>[];
    _treatsByHousehold[id] = <TreatEvent>[];
    _changeController.add(id);
    return household;
  }

  @override
  Future<Household> joinHouseholdByCode({
    required String joinCode,
    required String memberUid,
    required String memberName,
  }) async {
    final normalizedCode = joinCode.trim().toUpperCase();
    final householdId =
        HouseholdStatePolicy.isValidJoinCode(normalizedCode) ? _joinCodes[normalizedCode] : null;
    if (householdId == null || !_households.containsKey(householdId)) {
      throw StateError('No household found with code "$normalizedCode". Try $defaultJoinCode!');
    }

    final existing = _households[householdId]!;
    _assertCanAddHousehold(memberUid, householdId: existing.id);
    final cleanName =
        HouseholdStatePolicy.sanitizeName(memberName, fallback: 'Ashley', maxLength: 50);
    final updatedMembers = Map<String, HouseholdMember>.of(existing.members)
      ..[memberUid] = HouseholdMember(
        uid: memberUid,
        name: cleanName,
        fcmToken: existing.members[memberUid]?.fcmToken,
        joinedAt: DateTime.now(),
        joinedWithCode: normalizedCode,
      );

    final updated = existing.copyWith(members: updatedMembers);
    _households[existing.id] = updated;
    _recordUserHousehold(memberUid, existing.id);
    _changeController.add(existing.id);
    return updated;
  }

  @override
  Future<Household> updateMemberName({
    required String householdId,
    required String memberUid,
    required String memberName,
  }) async {
    final household = _requireHousehold(householdId);
    final result = HouseholdStatePolicy.applyMemberNameUpdate(
      household,
      memberUid: memberUid,
      memberName: memberName,
      now: DateTime.now(),
    );
    if (!result.changed) return household;

    _households[householdId] = result.household;
    _changeController.add(householdId);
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
    final household = _requireHousehold(householdId);
    if (!household.isMember(requestingUid)) {
      throw StateError('Only household members can update settings.');
    }

    final updatedPetName = HouseholdStatePolicy.validateSettingsInputs(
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

    final updated = household.copyWith(
      schedule: schedule,
      dailyTreatLimit: dailyTreatLimit,
      petName: updatedPetName,
      petAvatar: petAvatar,
      petSubtitle: profile.petSubtitle,
      clearPetSubtitle: clearPetSubtitle || (petSubtitle != null && profile.petSubtitle == null),
      weightLbs: profile.weightLbs,
      clearWeightLbs: clearWeightLbs,
      careNotes: profile.careNotes,
      clearCareNotes: clearCareNotes || (careNotes != null && profile.careNotes == null),
    );
    _households[householdId] = updated;
    _changeController.add(householdId);
    return updated;
  }

  @override
  Future<SitterPass> createOrRotateSitterPass({
    required String householdId,
    required String requestingUid,
    Duration? expiresIn,
  }) async {
    final household = _requireHousehold(householdId);
    if (!household.isMember(requestingUid)) {
      throw StateError('Only household members can manage sitter passes.');
    }
    final oldToken = household.sitterPass?.token;
    if (oldToken != null) _sitterPasses.remove(oldToken);

    var newToken = HouseholdStatePolicy.generateSitterToken();
    while (_sitterPasses.containsKey(newToken)) {
      newToken = HouseholdStatePolicy.generateSitterToken();
    }
    final now = DateTime.now();
    final pass = SitterPass(
      token: newToken,
      createdAt: now,
      createdByUid: requestingUid,
      expiresAt: expiresIn == null ? null : now.add(expiresIn),
    );
    _sitterPasses[newToken] = householdId;
    _households[householdId] = household.copyWith(
      sitterPass: pass,
      sitters: const <String, SitterMember>{},
    );
    _changeController.add(householdId);
    return pass;
  }

  @override
  Future<void> revokeSitterPass({
    required String householdId,
    required String requestingUid,
  }) async {
    final household = _requireHousehold(householdId);
    if (!household.isMember(requestingUid)) {
      throw StateError('Only household members can revoke sitter passes.');
    }
    final oldToken = household.sitterPass?.token;
    if (oldToken != null) _sitterPasses.remove(oldToken);

    _households[householdId] = household.copyWith(
      clearSitterPass: true,
      sitters: const <String, SitterMember>{},
    );
    _changeController.add(householdId);
  }

  @override
  Future<Household> joinAsSitterByToken({
    required String sitterToken,
    required String sitterUid,
    required String sitterName,
  }) async {
    final token = sitterToken.trim();
    if (!HouseholdStatePolicy.isValidSitterToken(token)) {
      throw StateError('Sitter pass token is invalid.');
    }
    final householdId = _sitterPasses[token];
    final household = householdId == null ? null : _households[householdId];
    final pass = household?.sitterPass;
    final now = DateTime.now();
    if (household == null || pass == null || pass.token != token) {
      throw StateError('This sitter pass was not found or has been revoked.');
    }
    if (pass.isExpiredAt(now)) {
      throw StateError('This sitter pass has expired.');
    }

    final cleanName = HouseholdStatePolicy.sanitizeSingleLineName(
      sitterName,
      fallback: 'Sitter',
      maxLength: 50,
    );
    final updatedSitters = Map<String, SitterMember>.of(household.sitters)
      ..[sitterUid] = SitterMember(
        uid: sitterUid,
        name: cleanName,
        token: token,
        joinedAt: now,
      );
    final updated =
        household.copyWith(sitters: Map<String, SitterMember>.unmodifiable(updatedSitters));
    _households[household.id] = updated;
    _changeController.add(household.id);
    return updated;
  }

  @override
  Future<void> leaveHousehold({required String householdId, required String memberUid}) async {
    final household = _households[householdId];
    if (household == null) {
      _removeUserHousehold(memberUid, householdId);
      return;
    }
    if (!household.isMember(memberUid)) {
      throw StateError('Only household members can leave or delete a household.');
    }
    if (household.members.length == 1) {
      _joinCodes.remove(household.joinCode.toUpperCase());
      final passToken = household.sitterPass?.token;
      if (passToken != null) _sitterPasses.remove(passToken);
      _households.remove(householdId);
      _feedingsByHousehold.remove(householdId);
      _treatsByHousehold.remove(householdId);
      _devicesByHousehold.remove(householdId);
    } else {
      final updatedMembers = Map<String, HouseholdMember>.of(household.members)..remove(memberUid);
      _households[householdId] = household.copyWith(members: updatedMembers);
    }
    _removeUserHousehold(memberUid, householdId);
    _changeController.add(householdId);
  }

  @override
  Future<List<String>> loadUserHouseholdIds(String uid) async =>
      List<String>.unmodifiable(_userHouseholds[uid] ?? const <String>[]);

  @override
  Future<void> deleteUserProfile(String uid) async {
    _userHouseholds.remove(uid);
  }

  @override
  Future<FeedingEvent> logFeeding({
    required String householdId,
    required String fedByUid,
    required String fedByName,
    required DateTime now,
    bool isExtraMeal = false,
  }) async {
    final household = _requireHousehold(householdId);
    if (!household.canAccess(fedByUid, now)) {
      throw StateError('Only household members or active sitters can log meals.');
    }
    final window = ActiveMealWindow.forTime(now, schedule: household.schedule);
    final list = _feedingsByHousehold.putIfAbsent(householdId, () => <FeedingEvent>[]);

    // Deterministic ID prevents race-condition double-feeds for the same window.
    if (!isExtraMeal) {
      final existingIndex = list.indexWhere((event) => event.id == window.deterministicId);
      if (existingIndex != -1) return list[existingIndex];
      final fromMap = household.feedingForWindow(window);
      if (fromMap != null) return fromMap;
    }

    final newEvent = HouseholdStatePolicy.buildFeedingEvent(
      window: window,
      fedByUid: fedByUid,
      fedByName: fedByName,
      now: now,
      isExtraMeal: isExtraMeal,
    );
    list.insert(0, newEvent);

    final updatedTodayMeals = Map<String, FeedingEvent>.of(household.todayMeals);
    if (!isExtraMeal) updatedTodayMeals[newEvent.id] = newEvent;

    _households[householdId] = household.copyWith(
      lastFeeding: newEvent,
      todayMeals: pruneTodayMeals(updatedTodayMeals, now),
    );
    _changeController.add(householdId);
    return newEvent;
  }

  @override
  Future<void> undoFeeding({
    required String householdId,
    required String feedingId,
    required String requestingUid,
  }) async {
    final household = _households[householdId];
    if (household == null) return;
    final now = DateTime.now();
    if (!household.canAccess(requestingUid, now)) {
      throw StateError('Only household members or active sitters can undo a meal log.');
    }

    final list = _feedingsByHousehold[householdId];
    if (!household.isMember(requestingUid)) {
      final target = list?.where((e) => e.id == feedingId).firstOrNull;
      if (target == null) return;
      if (target.fedByUid != requestingUid ||
          !HouseholdStatePolicy.canSitterUndo(eventTime: target.fedAt, now: now)) {
        throw StateError('Sitters can only undo their own meal log within 10 minutes.');
      }
    }

    if (list != null) {
      list.removeWhere((e) => e.id == feedingId);
      list.sort((a, b) => b.fedAt.compareTo(a.fedAt));
    }

    final updatedTodayMeals = Map<String, FeedingEvent>.of(household.todayMeals)..remove(feedingId);
    final previousLatest = HouseholdStatePolicy.computePreviousLatestFeeding(
      updatedTodayMeals: updatedTodayMeals,
      historyMeals: list ?? const <FeedingEvent>[],
    );

    _households[householdId] = household.copyWith(
      lastFeeding: previousLatest,
      clearLastFeeding: previousLatest == null,
      todayMeals: Map<String, FeedingEvent>.unmodifiable(updatedTodayMeals),
    );
    _changeController.add(householdId);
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
    final household = _requireHousehold(householdId);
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

    _treatsByHousehold.putIfAbsent(householdId, () => <TreatEvent>[]).insert(0, newTreat);
    final updatedTodayTreats = pruneTodayTreats(
      <TreatEvent>[newTreat, ...household.todayTreats],
      newTreat.logicalDate,
    );

    // Strictly orthogonal: never modifies lastFeeding or todayMeals.
    _households[householdId] = household.copyWith(todayTreats: updatedTodayTreats);
    _changeController.add(householdId);
    return newTreat;
  }

  @override
  Future<void> deleteTreat({
    required String householdId,
    required String treatId,
    required String requestingUid,
  }) async {
    final household = _households[householdId];
    if (household == null) return;
    final now = DateTime.now();
    if (!household.canAccess(requestingUid, now)) {
      throw StateError('Only household members or active sitters can delete treats.');
    }

    if (!household.isMember(requestingUid)) {
      final target = _treatsByHousehold[householdId]?.where((t) => t.id == treatId).firstOrNull ??
          household.todayTreats.where((t) => t.id == treatId).firstOrNull;
      if (target == null) return;
      if (target.givenByUid != requestingUid ||
          !HouseholdStatePolicy.canSitterUndo(eventTime: target.givenAt, now: now)) {
        throw StateError('Sitters can only undo their own treat log within 10 minutes.');
      }
    }

    _treatsByHousehold[householdId]?.removeWhere((t) => t.id == treatId);
    _households[householdId] = household.copyWith(
      todayTreats: List<TreatEvent>.unmodifiable(
        household.todayTreats.where((t) => t.id != treatId),
      ),
    );
    _changeController.add(householdId);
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
    final householdDevices = _devicesByHousehold.putIfAbsent(
      householdId,
      () => <String, Map<String, Object?>>{},
    );
    householdDevices[installationId] = <String, Object?>{
      'uid': memberUid,
      'token': fcmToken,
      'platform': platform,
      'treatAlertsEnabled': treatAlertsEnabled,
      'updatedAt': DateTime.now(),
    };
  }

  @override
  Future<void> removeDeviceRegistration({
    required String householdId,
    required String installationId,
  }) async {
    _devicesByHousehold[householdId]?.remove(installationId);
  }

  @visibleForTesting
  Map<String, Map<String, Object?>> devicesForHousehold(String householdId) =>
      Map<String, Map<String, Object?>>.unmodifiable(
        _devicesByHousehold[householdId] ?? const <String, Map<String, Object?>>{},
      );

  @visibleForTesting
  void seedNfcTag(NfcTag tag) {
    _nfcTags[tag.token.trim().toUpperCase()] = tag;
  }

  @override
  Future<NfcTagLookupResult> lookupNfcTag({
    required String tagToken,
    required String requestingUid,
  }) async {
    final normalized = tagToken.trim().toUpperCase();
    final tag = _nfcTags[normalized];
    if (tag == null || !tag.isClaimed) {
      return NfcTagUnclaimed(normalized);
    }
    final household = _households[tag.householdId];
    if (household == null || !household.canAccess(requestingUid, DateTime.now())) {
      return NfcTagBelongsToAnotherPack(normalized);
    }
    return NfcTagFound(tag);
  }

  @override
  Future<NfcTag> claimNfcTag({
    required String tagToken,
    required String householdId,
    required String claimedByUid,
    String? label,
  }) async {
    final normalized = tagToken.trim().toUpperCase();
    if (!HouseholdStatePolicy.isValidNfcTagToken(normalized)) {
      throw ArgumentError('Invalid NFC tag token "$normalized".');
    }
    final household = _requireHousehold(householdId);
    if (!household.members.containsKey(claimedByUid)) {
      throw StateError('Only household members can claim a Snoop Tap Tag.');
    }
    final existing = _nfcTags[normalized];
    if (existing != null && existing.isClaimed && existing.householdId != householdId) {
      throw StateError('This sticker belongs to another pack.');
    }
    final now = DateTime.now();
    final trimmedLabel = label?.trim();
    final cleanLabel = (trimmedLabel != null && trimmedLabel.isNotEmpty)
        ? HouseholdStatePolicy.sanitizeName(trimmedLabel, fallback: 'Kibble Bin', maxLength: 40)
        : existing?.label;
    final claimed = NfcTag(
      token: normalized,
      householdId: householdId,
      claimedByUid: claimedByUid,
      label: cleanLabel,
      createdAt: existing?.createdAt ?? now,
      claimedAt: existing?.claimedAt ?? now,
    );
    _nfcTags[normalized] = claimed;
    return claimed;
  }

  @override
  Future<void> unlinkNfcTag({
    required String tagToken,
    required String requestingUid,
  }) async {
    final normalized = tagToken.trim().toUpperCase();
    final existing = _nfcTags[normalized];
    if (existing == null || !existing.isClaimed) return;
    final household = _households[existing.householdId];
    if (household == null || !household.members.containsKey(requestingUid)) {
      throw StateError('Only household members can unlink a Snoop Tap Tag.');
    }
    _nfcTags.remove(normalized);
  }

  /// Retains regular meals from the last 48 hours, capped at 25 entries (`<= 30` rule limit).
  static Map<String, FeedingEvent> pruneTodayMeals(
    Map<String, FeedingEvent> meals,
    DateTime referenceNow,
  ) =>
      HouseholdStatePolicy.pruneTodayMeals(meals, referenceNow);

  /// Retains treats for [activeLogicalDate] (and the preceding logical date for midnight safety),
  /// sorted newest-first and capped at 50 entries (`<= 50` Firestore rules limit).
  static List<TreatEvent> pruneTodayTreats(List<TreatEvent> treats, String activeLogicalDate) =>
      HouseholdStatePolicy.pruneTodayTreats(treats, activeLogicalDate);

  static ({
    String label,
    String givenByName,
    int quantity,
    int caloriesPerUnit,
    String? note,
  }) validateTreatInputs({
    required TreatPreset preset,
    required String givenByName,
    String? customLabel,
    required int quantity,
    int? caloriesPerUnit,
    String? note,
  }) =>
      HouseholdStatePolicy.validateTreatInputs(
        preset: preset,
        givenByName: givenByName,
        customLabel: customLabel,
        quantity: quantity,
        caloriesPerUnit: caloriesPerUnit,
        note: note,
      );

  void dispose() => _changeController.close();
}
