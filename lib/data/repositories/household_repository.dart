import '../../domain/models/feeding_event.dart';
import '../../domain/models/household.dart';
import '../../domain/models/meal_schedule.dart';
import '../../domain/models/nfc_tag.dart';
import '../../domain/models/pet_avatar.dart';
import '../../domain/models/sitter_pass.dart';
import '../../domain/models/treat_event.dart';

export 'in_memory_household_repository.dart';

/// Single source of truth for household state, meal schedules, feeding logs, and treats.
abstract class HouseholdRepository {
  /// Streams real-time changes to the active household document.
  Stream<Household?> watchHousehold(String householdId);

  /// Streams the rolling feeding history for [householdId], newest first.
  Stream<List<FeedingEvent>> watchRecentFeedings(
    String householdId, {
    int limit = 20,
  });

  /// Streams the rolling treat history for [householdId], newest first.
  Stream<List<TreatEvent>> watchRecentTreats(
    String householdId, {
    int limit = 20,
  });

  /// Creates a new household and registers the creator as the first member.
  Future<Household> createHousehold({
    required String memberUid,
    required String memberName,
    required String petName,
    PetAvatar petAvatar = PetAvatar.doodle,
    String? petSubtitle,
    int? weightLbs,
    String? careNotes,
  });

  /// Joins an existing household using its 6-character [joinCode].
  Future<Household> joinHouseholdByCode({
    required String joinCode,
    required String memberUid,
    required String memberName,
  });

  /// Registers or updates [memberUid]'s display name in `households/{id}.members`.
  Future<Household> updateMemberName({
    required String householdId,
    required String memberUid,
    required String memberName,
  });

  /// Updates household configuration (`schedule`, `dailyTreatLimit`, `petName`, and pet profile).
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
  });

  /// Creates or rotates a temporary revocable sitter pass (clears existing sitters).
  Future<SitterPass> createOrRotateSitterPass({
    required String householdId,
    required String requestingUid,
    Duration? expiresIn,
  });

  /// Revokes the active sitter pass and clears registered sitters.
  Future<void> revokeSitterPass({
    required String householdId,
    required String requestingUid,
  });

  /// Redeems [sitterToken] and registers [sitterUid] as an active sitter.
  Future<Household> joinAsSitterByToken({
    required String sitterToken,
    required String sitterUid,
    required String sitterName,
  });

  /// Leaves a multi-member household or deletes the household if [memberUid] is the sole member.
  Future<void> leaveHousehold({
    required String householdId,
    required String memberUid,
  });

  /// Loads the user's indexed household IDs from `/users/{uid}`.
  Future<List<String>> loadUserHouseholdIds(String uid);

  /// Deletes the user's `/users/{uid}` index document.
  Future<void> deleteUserProfile(String uid);

  /// Logs a meal for the active window using a deterministic ID (`YYYY-MM-DD_windowId`)
  /// so simultaneous taps from Keni & Ashley are idempotent and never double-log.
  Future<FeedingEvent> logFeeding({
    required String householdId,
    required String fedByUid,
    required String fedByName,
    required DateTime now,
    bool isExtraMeal = false,
  });

  /// Reverts a logged meal and restores `lastFeeding` / `todayMeals` cleanly.
  Future<void> undoFeeding({
    required String householdId,
    required String feedingId,
    required String requestingUid,
  });

  /// Logs a treat event without modifying `lastFeeding` or `todayMeals`.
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
  });

  /// Deletes a logged treat event without modifying `lastFeeding` or `todayMeals`.
  Future<void> deleteTreat({
    required String householdId,
    required String treatId,
    required String requestingUid,
  });

  /// Registers or updates this installation's private push device document under
  /// `households/{householdId}/devices/{installationId}`.
  Future<void> upsertDeviceRegistration({
    required String householdId,
    required String installationId,
    required String memberUid,
    required String fcmToken,
    required String platform,
    required bool treatAlertsEnabled,
  });

  /// Deletes this installation's push device document from `households/{householdId}/devices/{installationId}`.
  Future<void> removeDeviceRegistration({
    required String householdId,
    required String installationId,
  });

  /// Resolves a scanned `/t/{tagToken}` against the `/nfcTags/{tagToken}` registry.
  Future<NfcTagLookupResult> lookupNfcTag({
    required String tagToken,
    required String requestingUid,
  });

  /// Reserves/claims [tagToken] for [householdId] in `/nfcTags/{tagToken}`.
  Future<NfcTag> claimNfcTag({
    required String tagToken,
    required String householdId,
    required String claimedByUid,
    String? label,
  });

  /// Removes a household's claim on [tagToken] (used when rolling back a failed blank tag write).
  Future<void> unlinkNfcTag({
    required String tagToken,
    required String requestingUid,
  });
}
