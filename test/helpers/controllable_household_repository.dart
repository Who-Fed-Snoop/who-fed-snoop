import 'dart:async';

import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/domain/models/feeding_event.dart';
import 'package:who_fed_snoop/domain/models/household.dart';
import 'package:who_fed_snoop/domain/models/meal_window.dart';
import 'package:who_fed_snoop/domain/models/nfc_tag.dart';
import 'package:who_fed_snoop/domain/models/pet_avatar.dart';
import 'package:who_fed_snoop/domain/models/sitter_pass.dart';
import 'package:who_fed_snoop/domain/models/treat_event.dart';

/// Test repository wrapper supporting controllable stream delays, slow writes,
/// invocation counters, and simulated non-InMemory backend behavior.
class ControllableHouseholdRepository implements HouseholdRepository {
  ControllableHouseholdRepository(this._delegate);

  final InMemoryHouseholdRepository _delegate;

  Completer<void>? watchHouseholdGate;
  Completer<void>? logFeedingGate;
  Completer<void>? logTreatGate;
  Completer<void>? deleteTreatGate;
  Completer<void>? updateSettingsGate;
  Completer<void>? updateMemberNameGate;
  Completer<void>? undoFeedingGate;
  Completer<void>? recentHistoryGate;
  Completer<void>? joinGate;
  Completer<void>? createGate;
  bool failLogFeeding = false;
  bool failHistoryStreams = false;
  Object? watchHouseholdError;
  Object? logTreatError;
  Object? deleteTreatError;
  Object? updateSettingsError;
  Object? updateMemberNameError;
  Object? undoFeedingError;
  int logFeedingCalls = 0;
  int logTreatCalls = 0;
  int updateMemberNameCalls = 0;
  int joinCallCount = 0;
  int createCallCount = 0;
  int upsertDeviceCalls = 0;
  int removeDeviceCalls = 0;
  int lookupNfcTagCalls = 0;
  int claimNfcTagCalls = 0;
  int unlinkNfcTagCalls = 0;
  int createSitterPassCalls = 0;
  int revokeSitterPassCalls = 0;
  int joinAsSitterCalls = 0;
  int leaveHouseholdCalls = 0;
  int loadUserHouseholdIdsCalls = 0;
  int deleteUserProfileCalls = 0;

  @override
  Stream<Household?> watchHousehold(String householdId) async* {
    if (watchHouseholdGate != null && !watchHouseholdGate!.isCompleted) {
      await watchHouseholdGate!.future;
    }
    if (watchHouseholdError != null) {
      throw watchHouseholdError!;
    }
    yield* _delegate.watchHousehold(householdId);
  }

  @override
  Stream<List<FeedingEvent>> watchRecentFeedings(
    String householdId, {
    int limit = 20,
  }) async* {
    if (recentHistoryGate != null && !recentHistoryGate!.isCompleted) {
      await recentHistoryGate!.future;
    }
    if (failHistoryStreams) {
      throw StateError('Simulated feedings permission error');
    }
    yield* _delegate.watchRecentFeedings(householdId, limit: limit);
  }

  @override
  Stream<List<TreatEvent>> watchRecentTreats(
    String householdId, {
    int limit = 20,
  }) async* {
    if (recentHistoryGate != null && !recentHistoryGate!.isCompleted) {
      await recentHistoryGate!.future;
    }
    if (failHistoryStreams) {
      throw StateError('Simulated treats permission error');
    }
    yield* _delegate.watchRecentTreats(householdId, limit: limit);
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
    createCallCount += 1;
    final gate = createGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    return _delegate.createHousehold(
      memberUid: memberUid,
      memberName: memberName,
      petName: petName,
      petAvatar: petAvatar,
      petSubtitle: petSubtitle,
      weightLbs: weightLbs,
      careNotes: careNotes,
    );
  }

  @override
  Future<Household> joinHouseholdByCode({
    required String joinCode,
    required String memberUid,
    required String memberName,
  }) async {
    joinCallCount += 1;
    final gate = joinGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    return _delegate.joinHouseholdByCode(
      joinCode: joinCode,
      memberUid: memberUid,
      memberName: memberName,
    );
  }

  @override
  Future<Household> updateMemberName({
    required String householdId,
    required String memberUid,
    required String memberName,
  }) async {
    updateMemberNameCalls += 1;
    final gate = updateMemberNameGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    if (updateMemberNameError != null) {
      throw updateMemberNameError!;
    }
    return _delegate.updateMemberName(
      householdId: householdId,
      memberUid: memberUid,
      memberName: memberName,
    );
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
    final gate = updateSettingsGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    if (updateSettingsError != null) {
      throw updateSettingsError!;
    }
    return _delegate.updateHouseholdSettings(
      householdId: householdId,
      requestingUid: requestingUid,
      schedule: schedule,
      dailyTreatLimit: dailyTreatLimit,
      petName: petName,
      petAvatar: petAvatar,
      petSubtitle: petSubtitle,
      clearPetSubtitle: clearPetSubtitle,
      weightLbs: weightLbs,
      clearWeightLbs: clearWeightLbs,
      careNotes: careNotes,
      clearCareNotes: clearCareNotes,
    );
  }

  @override
  Future<SitterPass> createOrRotateSitterPass({
    required String householdId,
    required String requestingUid,
    Duration? expiresIn,
  }) {
    createSitterPassCalls += 1;
    return _delegate.createOrRotateSitterPass(
      householdId: householdId,
      requestingUid: requestingUid,
      expiresIn: expiresIn,
    );
  }

  @override
  Future<void> revokeSitterPass({
    required String householdId,
    required String requestingUid,
  }) {
    revokeSitterPassCalls += 1;
    return _delegate.revokeSitterPass(
      householdId: householdId,
      requestingUid: requestingUid,
    );
  }

  @override
  Future<Household> joinAsSitterByToken({
    required String sitterToken,
    required String sitterUid,
    required String sitterName,
  }) {
    joinAsSitterCalls += 1;
    return _delegate.joinAsSitterByToken(
      sitterToken: sitterToken,
      sitterUid: sitterUid,
      sitterName: sitterName,
    );
  }

  @override
  Future<void> leaveHousehold({
    required String householdId,
    required String memberUid,
  }) {
    leaveHouseholdCalls += 1;
    return _delegate.leaveHousehold(
      householdId: householdId,
      memberUid: memberUid,
    );
  }

  @override
  Future<List<String>> loadUserHouseholdIds(String uid) {
    loadUserHouseholdIdsCalls += 1;
    return _delegate.loadUserHouseholdIds(uid);
  }

  @override
  Future<void> deleteUserProfile(String uid) {
    deleteUserProfileCalls += 1;
    return _delegate.deleteUserProfile(uid);
  }

  @override
  Future<FeedingEvent> logFeeding({
    required String householdId,
    required String fedByUid,
    required String fedByName,
    required DateTime now,
    bool isExtraMeal = false,
  }) async {
    logFeedingCalls += 1;
    if (logFeedingGate != null && !logFeedingGate!.isCompleted) {
      await logFeedingGate!.future;
    }
    if (failLogFeeding) {
      throw StateError('Simulated Firestore write failure');
    }
    return _delegate.logFeeding(
      householdId: householdId,
      fedByUid: fedByUid,
      fedByName: fedByName,
      now: now,
      isExtraMeal: isExtraMeal,
    );
  }

  @override
  Future<void> undoFeeding({
    required String householdId,
    required String feedingId,
    required String requestingUid,
  }) async {
    final gate = undoFeedingGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    if (undoFeedingError != null) {
      throw undoFeedingError!;
    }
    return _delegate.undoFeeding(
      householdId: householdId,
      feedingId: feedingId,
      requestingUid: requestingUid,
    );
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
    logTreatCalls += 1;
    final gate = logTreatGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    if (logTreatError != null) {
      throw logTreatError!;
    }
    return _delegate.logTreat(
      householdId: householdId,
      givenByUid: givenByUid,
      givenByName: givenByName,
      now: now,
      preset: preset,
      customLabel: customLabel,
      quantity: quantity,
      caloriesPerUnit: caloriesPerUnit,
      note: note,
    );
  }

  @override
  Future<void> deleteTreat({
    required String householdId,
    required String treatId,
    required String requestingUid,
  }) async {
    final gate = deleteTreatGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    if (deleteTreatError != null) {
      throw deleteTreatError!;
    }
    return _delegate.deleteTreat(
      householdId: householdId,
      treatId: treatId,
      requestingUid: requestingUid,
    );
  }

  @override
  Future<void> upsertDeviceRegistration({
    required String householdId,
    required String installationId,
    required String memberUid,
    required String fcmToken,
    required String platform,
    required bool treatAlertsEnabled,
  }) {
    upsertDeviceCalls += 1;
    return _delegate.upsertDeviceRegistration(
      householdId: householdId,
      installationId: installationId,
      memberUid: memberUid,
      fcmToken: fcmToken,
      platform: platform,
      treatAlertsEnabled: treatAlertsEnabled,
    );
  }

  @override
  Future<void> removeDeviceRegistration({
    required String householdId,
    required String installationId,
  }) {
    removeDeviceCalls += 1;
    return _delegate.removeDeviceRegistration(
      householdId: householdId,
      installationId: installationId,
    );
  }

  @override
  Future<NfcTagLookupResult> lookupNfcTag({
    required String tagToken,
    required String requestingUid,
  }) {
    lookupNfcTagCalls += 1;
    return _delegate.lookupNfcTag(
      tagToken: tagToken,
      requestingUid: requestingUid,
    );
  }

  @override
  Future<NfcTag> claimNfcTag({
    required String tagToken,
    required String householdId,
    required String claimedByUid,
    String? label,
  }) {
    claimNfcTagCalls += 1;
    return _delegate.claimNfcTag(
      tagToken: tagToken,
      householdId: householdId,
      claimedByUid: claimedByUid,
      label: label,
    );
  }

  @override
  Future<void> unlinkNfcTag({
    required String tagToken,
    required String requestingUid,
  }) {
    unlinkNfcTagCalls += 1;
    return _delegate.unlinkNfcTag(
      tagToken: tagToken,
      requestingUid: requestingUid,
    );
  }
}

/// Flushes two event-loop turns so async stream/Completer updates settle in unit tests.
Future<void> flushMicrotasks() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}
