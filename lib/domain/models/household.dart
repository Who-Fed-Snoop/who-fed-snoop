import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'feeding_event.dart';
import 'meal_window.dart';
import 'pet_avatar.dart';
import 'sitter_pass.dart';
import 'treat_event.dart';

/// Represents a human member in the household (e.g., Keni or Ashley).
@immutable
class HouseholdMember {
  const HouseholdMember({
    required this.uid,
    required this.name,
    required this.joinedAt,
    this.fcmToken,
    this.joinedWithCode,
  });

  final String uid;
  final String name;
  final DateTime joinedAt;
  final String? fcmToken;
  final String? joinedWithCode;

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        'fcmToken': fcmToken,
        'joinedAt': joinedAt.toUtc().toIso8601String(),
        if (joinedWithCode != null) 'joinedWithCode': joinedWithCode,
      };

  factory HouseholdMember.fromJson(String uid, Map<String, Object?> json) {
    final rawJoinedAt = json['joinedAt'];
    DateTime joinedAt;
    if (rawJoinedAt is Timestamp) {
      joinedAt = rawJoinedAt.toDate().toLocal();
    } else if (rawJoinedAt is DateTime) {
      joinedAt = rawJoinedAt.toLocal();
    } else if (rawJoinedAt is String) {
      joinedAt = DateTime.tryParse(rawJoinedAt)?.toLocal() ?? DateTime.now();
    } else {
      joinedAt = DateTime.now();
    }

    return HouseholdMember(
      uid: uid,
      name: (json['name'] as String?) ?? 'Member',
      fcmToken: json['fcmToken'] as String?,
      joinedAt: joinedAt,
      joinedWithCode: json['joinedWithCode'] as String?,
    );
  }
}

/// Aggregate root for a pet household (e.g. Keni, Ashley & Snoop).
@immutable
class Household {
  const Household({
    required this.id,
    required this.joinCode,
    required this.petName,
    required this.createdAt,
    required this.members,
    this.petAvatar = PetAvatar.doodle,
    this.petSubtitle,
    this.weightLbs,
    this.careNotes,
    this.sitterPass,
    this.sitters = const <String, SitterMember>{},
    this.isPro = false,
    this.schedule = const MealSchedule(),
    this.lastFeeding,
    this.dailyTreatLimit = 4,
    this.todayMeals = const <String, FeedingEvent>{},
    this.todayTreats = const <TreatEvent>[],
  });

  static const String defaultHouseholdId = 'household_snoop_01';

  final String id;

  /// 6-character uppercase code used by a partner to join the household in seconds.
  final String joinCode;

  /// Defaults to "Snoop", customizable for any household pet.
  final String petName;

  /// Pet archetype sticker shown on the hero card and pack switcher.
  final PetAvatar petAvatar;

  /// Optional short breed/nickname subtitle shown under the pet's name.
  final String? petSubtitle;

  /// Optional pet weight in pounds (`1..250`).
  final int? weightLbs;

  /// Optional feeding/care instructions shown to pack members and sitters.
  final String? careNotes;

  /// Optional active temporary pass granting scoped sitter access.
  final SitterPass? sitterPass;

  /// Active guest sitters keyed by Firebase Auth UID.
  final Map<String, SitterMember> sitters;

  final bool isPro;
  final DateTime createdAt;
  final MealSchedule schedule;
  final Map<String, HouseholdMember> members;
  final FeedingEvent? lastFeeding;

  /// Daily household treat allowance before showing a soft warning badge (default `4`).
  final int dailyTreatLimit;

  /// Bounded map of recent regular meals keyed by `deterministicId` (`YYYY-MM-DD_windowId`),
  /// pruned to the last 48 hours so multi-window schedules and window edits stay accurate
  /// within the single-document `households/{id}` stream.
  final Map<String, FeedingEvent> todayMeals;

  /// Bounded list of treats for the active logical day (pruned to <= 50 entries),
  /// orthogonal to `lastFeeding` and `todayMeals`.
  final List<TreatEvent> todayTreats;

  /// True only for the classic pre-seeded Snoop household so other packs never
  /// inherit Keni/Ashley chips or Snoop's hardcoded breed/weight defaults.
  bool get isClassicSnoopHousehold => id == defaultHouseholdId;

  /// True when [uid] belongs to the household's permanent [members] map.
  bool isMember(String uid) => members.containsKey(uid);

  /// True when [uid] holds a sitter entry matching an unexpired [sitterPass].
  bool isActiveSitter(String uid, DateTime now) {
    final pass = sitterPass;
    final sitter = sitters[uid];
    if (pass == null || sitter == null) return false;
    if (pass.token.length < 12) return false;
    return sitter.token == pass.token && !pass.isExpiredAt(now);
  }

  /// True when [uid] can read/log meals and treats for this household at [now].
  bool canAccess(String uid, DateTime now) => isMember(uid) || isActiveSitter(uid, now);

  /// Display subtitle falling back to Snoop's classic breed string or [petAvatar.shortSpecies].
  String get effectiveSubtitle {
    final custom = petSubtitle?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return isClassicSnoopHousehold ? '90 lb Black Labradoodle' : petAvatar.shortSpecies;
  }

  /// Collar tag label formatted with optional weight (or classic Snoop fallback).
  String get effectiveCollarTag {
    final upper = petName.toUpperCase();
    if (weightLbs != null) return '$upper • $weightLbs LB';
    if (isClassicSnoopHousehold) return '$upper • 90 LB';
    return upper;
  }

  /// Returns the [FeedingEvent] if the pet has already been fed during [window].
  ///
  /// Checks `todayMeals[window.deterministicId]` first so multi-window schedules
  /// and schedule edits never lose an earlier window's fed status, then falls back
  /// to [lastFeeding] for backward compatibility.
  FeedingEvent? feedingForWindow(ActiveMealWindow window) {
    final fromMap = todayMeals[window.deterministicId];
    if (fromMap != null && fromMap.matchesWindow(window)) {
      return fromMap;
    }
    final latest = lastFeeding;
    if (latest != null && latest.matchesWindow(window)) {
      return latest;
    }
    return null;
  }

  /// True when a regular meal has already been logged for [window].
  bool isFedForWindow(ActiveMealWindow window) => feedingForWindow(window) != null;

  /// Set of `windowId`s that already have a regular meal logged on [windowDate].
  Set<String> fedWindowIdsForDate(String windowDate) {
    final result = <String>{};
    for (final meal in todayMeals.values) {
      if (!meal.isExtraMeal && meal.windowDate == windowDate) {
        result.add(meal.effectiveWindowId);
      }
    }
    final latest = lastFeeding;
    if (latest != null && !latest.isExtraMeal && latest.windowDate == windowDate) {
      result.add(latest.effectiveWindowId);
    }
    return result;
  }

  /// Returns treats logged on [logicalDate], sorted newest-first.
  List<TreatEvent> treatsForDate(String logicalDate) {
    final filtered = todayTreats.where((t) => t.logicalDate == logicalDate).toList();
    filtered.sort((a, b) => b.givenAt.compareTo(a.givenAt));
    return List<TreatEvent>.unmodifiable(filtered);
  }

  /// Total treat unit count (`sum(quantity)`) for [logicalDate].
  int treatCountForDate(String logicalDate) {
    return treatsForDate(logicalDate).fold<int>(
      0,
      (total, treat) => total + treat.quantity,
    );
  }

  /// Total estimated treat calories (`sum(totalCalories)`) for [logicalDate].
  int treatCaloriesForDate(String logicalDate) {
    return treatsForDate(logicalDate).fold<int>(
      0,
      (total, treat) => total + treat.totalCalories,
    );
  }

  /// True when total treat units on [logicalDate] strictly exceed [dailyTreatLimit].
  bool isOverTreatLimit(String logicalDate) {
    return treatCountForDate(logicalDate) > dailyTreatLimit;
  }

  Household copyWith({
    String? id,
    String? joinCode,
    String? petName,
    PetAvatar? petAvatar,
    String? petSubtitle,
    bool clearPetSubtitle = false,
    int? weightLbs,
    bool clearWeightLbs = false,
    String? careNotes,
    bool clearCareNotes = false,
    SitterPass? sitterPass,
    bool clearSitterPass = false,
    Map<String, SitterMember>? sitters,
    bool? isPro,
    DateTime? createdAt,
    MealSchedule? schedule,
    Map<String, HouseholdMember>? members,
    FeedingEvent? lastFeeding,
    bool clearLastFeeding = false,
    int? dailyTreatLimit,
    Map<String, FeedingEvent>? todayMeals,
    List<TreatEvent>? todayTreats,
  }) {
    return Household(
      id: id ?? this.id,
      joinCode: joinCode ?? this.joinCode,
      petName: petName ?? this.petName,
      petAvatar: petAvatar ?? this.petAvatar,
      petSubtitle: clearPetSubtitle ? null : (petSubtitle ?? this.petSubtitle),
      weightLbs: clearWeightLbs ? null : (weightLbs ?? this.weightLbs),
      careNotes: clearCareNotes ? null : (careNotes ?? this.careNotes),
      sitterPass: clearSitterPass ? null : (sitterPass ?? this.sitterPass),
      sitters: sitters ?? this.sitters,
      isPro: isPro ?? this.isPro,
      createdAt: createdAt ?? this.createdAt,
      schedule: schedule ?? this.schedule,
      members: members ?? this.members,
      lastFeeding: clearLastFeeding ? null : (lastFeeding ?? this.lastFeeding),
      dailyTreatLimit: dailyTreatLimit ?? this.dailyTreatLimit,
      todayMeals: todayMeals ?? this.todayMeals,
      todayTreats: todayTreats ?? this.todayTreats,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'joinCode': joinCode,
        'petName': petName,
        'petAvatar': petAvatar.id,
        if (petSubtitle != null) 'petSubtitle': petSubtitle,
        if (weightLbs != null) 'weightLbs': weightLbs,
        if (careNotes != null) 'careNotes': careNotes,
        'sitterPass': sitterPass?.toJson(),
        'sitters': sitters.map(
          (uid, sitter) => MapEntry<String, Object?>(uid, sitter.toJson()),
        ),
        'isPro': isPro,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'schedule': schedule.toJson(),
        'members': members.map(
          (uid, member) => MapEntry<String, Object?>(uid, member.toJson()),
        ),
        'lastFeeding': lastFeeding?.toJson(),
        'dailyTreatLimit': dailyTreatLimit,
        'todayMeals': todayMeals.map(
          (key, event) => MapEntry<String, Object?>(key, event.toJson()),
        ),
        'todayTreats': todayTreats.map((t) => t.toJson()).toList(growable: false),
      };
}
