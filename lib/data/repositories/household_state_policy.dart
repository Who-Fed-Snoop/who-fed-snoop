import 'dart:math';

import '../../domain/models/active_meal_window.dart';
import '../../domain/models/feeding_event.dart';
import '../../domain/models/household.dart';
import '../../domain/models/meal_schedule.dart';
import '../../domain/models/pet_avatar.dart';
import '../../domain/models/treat_event.dart';

/// Shared validation, pruning, sanitization, and state-transition rules
/// enforced consistently by both [InMemoryHouseholdRepository] and
/// [FirestoreHouseholdRepository].
abstract final class HouseholdStatePolicy {
  static const String defaultHouseholdId = Household.defaultHouseholdId;
  static const String defaultJoinCode = 'SNOOP4';
  static const String keniUid = 'uid_keni';
  static const String ashleyUid = 'uid_ashley';
  static const String defaultPetName = 'Snoop';
  static const int defaultDailyTreatLimit = 4;
  static const Duration sitterUndoWindow = Duration(minutes: 10);
  static const String crockfordBase32Alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final RegExp joinCodePattern = RegExp(r'^[A-Z0-9]{6}$');
  static final RegExp sitterTokenPattern = RegExp(r'^[A-Za-z0-9_-]{12,32}$');
  static final RegExp nfcTagTokenPattern = RegExp(r'^[A-Za-z0-9_-]{8,32}$');

  static int _idSequence = 0;

  /// Returns a monotonic base-36 suffix for unique bonus meal and treat IDs.
  static String nextUniqueSuffix() => (++_idSequence).toRadixString(36);

  /// Trims [raw], falls back to [fallback] when empty, and truncates to [maxLength].
  static String sanitizeName(String raw, {required String fallback, required int maxLength}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    return trimmed.length <= maxLength ? trimmed : trimmed.substring(0, maxLength);
  }

  /// Strips line breaks before applying [sanitizeName] for single-line rule regexes.
  static String sanitizeSingleLineName(
    String raw, {
    required String fallback,
    required int maxLength,
  }) =>
      sanitizeName(
        raw.replaceAll(RegExp(r'[\r\n]+'), ' '),
        fallback: fallback,
        maxLength: maxLength,
      );

  /// Resolves a Scoop Holder display [name] to its canonical in-memory UID.
  static String resolveInMemoryUidForName(String name, {String? fallback}) {
    final lower = name.trim().toLowerCase();
    if (lower == 'keni') return keniUid;
    if (lower == 'ashley') return ashleyUid;
    if (fallback != null) return fallback;
    final slug = lower.replaceAll(RegExp(r'[^a-z0-9]'), '_');
    return slug.isEmpty ? keniUid : 'uid_$slug';
  }

  /// Resolves an optional cold-start Scoop Holder name; returns `null` when unbound.
  static String? resolveBoundMemberName(String? memberName) {
    final trimmed = memberName?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    return sanitizeName(trimmed, fallback: 'Keni', maxLength: 50);
  }

  /// Returns `true` when cold-start initialization should register [memberUid]
  /// without clobbering any existing `members[memberUid]` entry.
  static bool shouldRegisterMemberOnColdStart({
    required Object? rawMembers,
    required String memberUid,
    required String? boundMemberName,
  }) {
    return boundMemberName != null && rawMembers is Map && !rawMembers.containsKey(memberUid);
  }

  /// Computes a non-clobbering `members[memberUid]` display name update.
  static ({Household household, HouseholdMember member, bool changed, bool isNewMember})
      applyMemberNameUpdate(
    Household household, {
    required String memberUid,
    required String memberName,
    required DateTime now,
  }) {
    final cleanName = sanitizeName(memberName, fallback: 'Member', maxLength: 50);
    final existingMember = household.members[memberUid];
    if (existingMember != null && existingMember.name == cleanName) {
      return (household: household, member: existingMember, changed: false, isNewMember: false);
    }

    final updatedMember = existingMember != null
        ? HouseholdMember(
            uid: memberUid,
            name: cleanName,
            fcmToken: existingMember.fcmToken,
            joinedAt: existingMember.joinedAt,
            joinedWithCode: existingMember.joinedWithCode,
          )
        : HouseholdMember(uid: memberUid, name: cleanName, joinedAt: now);

    final updatedMembers = Map<String, HouseholdMember>.of(household.members)
      ..[memberUid] = updatedMember;

    return (
      household: household.copyWith(members: updatedMembers),
      member: updatedMember,
      changed: true,
      isNewMember: existingMember == null,
    );
  }

  /// Validates optional pet profile fields against Firestore rules bounds.
  static ({String? petSubtitle, int? weightLbs, String? careNotes}) validatePetProfileInputs({
    String? petSubtitle,
    int? weightLbs,
    String? careNotes,
  }) {
    final trimmedSubtitle = petSubtitle?.trim();
    if (trimmedSubtitle != null && trimmedSubtitle.length > 60) {
      throw ArgumentError('Pet subtitle must be at most 60 characters.');
    }
    if (weightLbs != null && (weightLbs < 1 || weightLbs > 250)) {
      throw ArgumentError('Pet weight must be between 1 and 250 lbs.');
    }
    final trimmedNotes = careNotes?.trim();
    if (trimmedNotes != null && trimmedNotes.length > 500) {
      throw ArgumentError('Care notes must be at most 500 characters.');
    }
    return (
      petSubtitle: (trimmedSubtitle != null && trimmedSubtitle.isNotEmpty) ? trimmedSubtitle : null,
      weightLbs: weightLbs,
      careNotes: (trimmedNotes != null && trimmedNotes.isNotEmpty) ? trimmedNotes : null,
    );
  }

  /// Validates settings updates and returns the sanitized pet name (if provided).
  static String? validateSettingsInputs({
    MealSchedule? schedule,
    int? dailyTreatLimit,
    String? petName,
    PetAvatar? petAvatar,
    String? petSubtitle,
    int? weightLbs,
    String? careNotes,
  }) {
    if (schedule != null) {
      final validationError = schedule.validate();
      if (validationError != null) throw ArgumentError(validationError);
    }
    if (dailyTreatLimit != null && (dailyTreatLimit < 1 || dailyTreatLimit > 50)) {
      throw ArgumentError('Daily treat limit must be between 1 and 50.');
    }
    validatePetProfileInputs(petSubtitle: petSubtitle, weightLbs: weightLbs, careNotes: careNotes);
    if (petName == null) return null;
    final trimmed = petName.trim();
    if (trimmed.isEmpty || trimmed.length > 40) {
      throw ArgumentError('Pet name must be between 1 and 40 characters.');
    }
    return trimmed;
  }

  /// Returns `true` when an active sitter is still within the 10-minute own-log undo window.
  static bool canSitterUndo({required DateTime eventTime, required DateTime now}) =>
      now.difference(eventTime) < sitterUndoWindow;

  /// Validates and normalizes treat logging inputs against Firestore rules bounds.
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
  }) {
    if (quantity < 1 || quantity > 20) {
      throw ArgumentError('Treat quantity must be between 1 and 20.');
    }

    final resolvedCalories = caloriesPerUnit ?? preset.defaultCalories;
    if (resolvedCalories < 0 || resolvedCalories > 2000) {
      throw ArgumentError('Treat calories per unit must be between 0 and 2000.');
    }

    final trimmedCustom = customLabel?.trim();
    final resolvedLabel =
        (trimmedCustom != null && trimmedCustom.isNotEmpty) ? trimmedCustom : preset.label;
    if (resolvedLabel.length > 40) {
      throw ArgumentError('Treat label must be at most 40 characters.');
    }

    final trimmedNote = note?.trim();
    if (trimmedNote != null && trimmedNote.length > 140) {
      throw ArgumentError('Treat note must be at most 140 characters.');
    }

    final cleanGivenByName = sanitizeName(givenByName, fallback: 'Someone', maxLength: 40);

    return (
      label: resolvedLabel,
      givenByName: cleanGivenByName,
      quantity: quantity,
      caloriesPerUnit: resolvedCalories,
      note: (trimmedNote != null && trimmedNote.isNotEmpty) ? trimmedNote : null,
    );
  }

  /// Builds a normalized [FeedingEvent] for [window] using a deterministic or unique bonus ID.
  static FeedingEvent buildFeedingEvent({
    required ActiveMealWindow window,
    required String fedByUid,
    required String fedByName,
    required DateTime now,
    required bool isExtraMeal,
  }) {
    final cleanFedByName = sanitizeName(fedByName, fallback: 'Someone', maxLength: 50);
    final eventId = isExtraMeal
        ? '${window.deterministicId}_extra_${now.millisecondsSinceEpoch}_${nextUniqueSuffix()}'
        : window.deterministicId;

    return FeedingEvent(
      id: eventId,
      mealPeriod: window.period,
      windowId: window.windowId,
      windowLabel: window.label,
      windowEmoji: window.emoji,
      windowDate: window.windowDate,
      fedByUid: fedByUid,
      fedByName: cleanFedByName,
      fedAt: now,
      isExtraMeal: isExtraMeal,
    );
  }

  /// Validates inputs and constructs a normalized [TreatEvent] for [household].
  static TreatEvent buildTreatEvent({
    required Household household,
    required String givenByUid,
    required String givenByName,
    required DateTime now,
    required TreatPreset preset,
    String? customLabel,
    int quantity = 1,
    int? caloriesPerUnit,
    String? note,
  }) {
    final validated = validateTreatInputs(
      preset: preset,
      givenByName: givenByName,
      customLabel: customLabel,
      quantity: quantity,
      caloriesPerUnit: caloriesPerUnit,
      note: note,
    );
    final logicalDate = household.schedule.logicalDateFor(now);
    final treatId = 'treat_${logicalDate}_${now.millisecondsSinceEpoch}_${nextUniqueSuffix()}';

    return TreatEvent(
      id: treatId,
      preset: preset,
      label: validated.label,
      emoji: preset.emoji,
      quantity: validated.quantity,
      caloriesPerUnit: validated.caloriesPerUnit,
      logicalDate: logicalDate,
      givenByUid: givenByUid,
      givenByName: validated.givenByName,
      givenAt: now,
      note: validated.note,
    );
  }

  /// Retains regular meals from the last 48 hours, capped at 25 entries (`<= 30` rule limit).
  static Map<String, FeedingEvent> pruneTodayMeals(
    Map<String, FeedingEvent> meals,
    DateTime referenceNow,
  ) {
    final recent = meals.values
        .where(
          (e) => !e.isExtraMeal && referenceNow.difference(e.fedAt) <= const Duration(hours: 48),
        )
        .toList()
      ..sort((a, b) => b.fedAt.compareTo(a.fedAt));

    final bounded = <String, FeedingEvent>{};
    for (final meal in recent.take(25)) {
      bounded[meal.id] = meal;
    }
    return Map<String, FeedingEvent>.unmodifiable(bounded);
  }

  static final RegExp _logicalDatePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// Retains valid treats for [activeLogicalDate] (and the preceding logical date for midnight safety),
  /// sorted newest-first and capped at 50 entries (`<= 50` Firestore rules limit).
  static List<TreatEvent> pruneTodayTreats(List<TreatEvent> treats, String activeLogicalDate) {
    final prevDate = _previousLogicalDateString(activeLogicalDate);
    final seenIds = <String>{};
    final filtered = <TreatEvent>[];
    for (final treat in treats) {
      final trimmedId = treat.id.trim();
      final hasUniqueId = trimmedId.isEmpty || seenIds.add(trimmedId);
      final hasValidUid = treat.givenByUid.trim().isNotEmpty;
      final hasValidDate = _logicalDatePattern.hasMatch(treat.logicalDate) &&
          (treat.logicalDate == activeLogicalDate || treat.logicalDate == prevDate);
      if (hasValidUid && hasValidDate && hasUniqueId) {
        filtered.add(treat);
      }
    }
    filtered.sort((a, b) => b.givenAt.compareTo(a.givenAt));
    return List<TreatEvent>.unmodifiable(filtered.take(50));
  }

  static String _previousLogicalDateString(String logicalDate) {
    final parts = logicalDate.split('-');
    if (parts.length != 3) return logicalDate;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return logicalDate;
    return ActiveMealWindow.formatDate(DateTime(y, m, d - 1));
  }

  /// Orders remaining feeding candidates newest-first when reverting `lastFeeding`.
  static List<FeedingEvent> rankPreviousFeedingCandidates({
    required Map<String, FeedingEvent> updatedTodayMeals,
    Iterable<FeedingEvent> historyMeals = const <FeedingEvent>[],
    bool preferHistoryWhenPresent = false,
  }) {
    if (preferHistoryWhenPresent) {
      final historyList = historyMeals.toList()..sort((a, b) => b.fedAt.compareTo(a.fedAt));
      if (historyList.isNotEmpty) return historyList;
    }
    return <String, FeedingEvent>{
      for (final m in updatedTodayMeals.values) m.id: m,
      for (final m in historyMeals) m.id: m,
    }.values.toList()
      ..sort((a, b) => b.fedAt.compareTo(a.fedAt));
  }

  /// Returns the newest remaining feeding event to restore as `lastFeeding` on undo.
  static FeedingEvent? computePreviousLatestFeeding({
    required Map<String, FeedingEvent> updatedTodayMeals,
    Iterable<FeedingEvent> historyMeals = const <FeedingEvent>[],
    bool preferHistoryWhenPresent = false,
  }) {
    final candidates = rankPreviousFeedingCandidates(
      updatedTodayMeals: updatedTodayMeals,
      historyMeals: historyMeals,
      preferHistoryWhenPresent: preferHistoryWhenPresent,
    );
    return candidates.isNotEmpty ? candidates.first : null;
  }

  /// Returns `true` when [code] satisfies the `/joinCodes/{code}` format (`^[A-Z0-9]{6}$`).
  static bool isValidJoinCode(String code) => joinCodePattern.hasMatch(code.trim().toUpperCase());

  /// Returns `true` when [token] satisfies `/sitterPasses/{token}` (`^[A-Za-z0-9_-]{12,32}$`).
  static bool isValidSitterToken(String token) => sitterTokenPattern.hasMatch(token.trim());

  /// Generates a 6-character unambiguous Crockford Base32 household join code.
  ///
  /// [petName] is accepted optionally for backwards call-site compatibility and ignored.
  static String generateJoinCode([String? petName, Random? random]) =>
      _randomCrockfordCode(6, random);

  /// Generates a 12-character unambiguous Crockford Base32 sitter pass token.
  static String generateSitterToken({int length = 12, Random? random}) =>
      _randomCrockfordCode(length, random);

  /// Returns `true` when [token] satisfies the `/nfcTags/{tagToken}` rules constraint (`8..32` URL-safe chars).
  static bool isValidNfcTagToken(String token) => nfcTagTokenPattern.hasMatch(token.trim());

  /// Mints an unambiguous Crockford Base32 NFC tag token (`12` chars by default) for `/t/{tagToken}`.
  static String generateNfcTagToken({int length = 12, Random? random}) =>
      _randomCrockfordCode(length, random);

  static String _randomCrockfordCode(int length, Random? random) {
    final rng = random ?? _safeSecureRandom();
    final buffer = StringBuffer();
    for (var i = 0; i < length; i += 1) {
      buffer.write(crockfordBase32Alphabet[rng.nextInt(crockfordBase32Alphabet.length)]);
    }
    return buffer.toString();
  }

  static Random _safeSecureRandom() {
    try {
      return Random.secure();
    } on UnsupportedError {
      return Random();
    }
  }
}
