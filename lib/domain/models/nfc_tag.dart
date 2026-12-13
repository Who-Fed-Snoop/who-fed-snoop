import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Top-level `/nfcTags/{tagToken}` registry document associating a physical
/// NTAG213 sticker (`https://whofedsnoop.com/t/{tagToken}`) with a household.
@immutable
class NfcTag {
  const NfcTag({
    required this.token,
    required this.createdAt,
    this.householdId,
    this.claimedByUid,
    this.label,
    this.claimedAt,
  });

  final String token;
  final String? householdId;
  final String? claimedByUid;
  final String? label;
  final DateTime createdAt;
  final DateTime? claimedAt;

  bool get isClaimed => householdId != null && householdId!.trim().isNotEmpty;

  NfcTag copyWith({
    String? token,
    String? householdId,
    String? claimedByUid,
    String? label,
    DateTime? createdAt,
    DateTime? claimedAt,
  }) {
    return NfcTag(
      token: token ?? this.token,
      householdId: householdId ?? this.householdId,
      claimedByUid: claimedByUid ?? this.claimedByUid,
      label: label ?? this.label,
      createdAt: createdAt ?? this.createdAt,
      claimedAt: claimedAt ?? this.claimedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'householdId': householdId,
        'claimedByUid': claimedByUid,
        if (label != null && label!.trim().isNotEmpty) 'label': label!.trim(),
        'createdAt': createdAt.toUtc().toIso8601String(),
        'claimedAt': claimedAt?.toUtc().toIso8601String(),
      };

  factory NfcTag.fromJson(String token, Map<String, Object?> json) {
    final rawHousehold = (json['householdId'] as String?)?.trim();
    final rawClaimedBy = (json['claimedByUid'] as String?)?.trim();
    final rawLabel = (json['label'] as String?)?.trim();
    return NfcTag(
      token: token,
      householdId: (rawHousehold != null && rawHousehold.isNotEmpty) ? rawHousehold : null,
      claimedByUid: (rawClaimedBy != null && rawClaimedBy.isNotEmpty) ? rawClaimedBy : null,
      label: (rawLabel != null && rawLabel.isNotEmpty) ? rawLabel : null,
      createdAt: _parseDateTime(json['createdAt']) ?? DateTime.now(),
      claimedAt: _parseDateTime(json['claimedAt']),
    );
  }

  static DateTime? _parseDateTime(Object? raw) {
    if (raw is Timestamp) return raw.toDate().toLocal();
    if (raw is DateTime) return raw.toLocal();
    if (raw is String) return DateTime.tryParse(raw)?.toLocal();
    return null;
  }
}

/// Outcome of resolving a scanned `/t/{tagToken}` URI against `/nfcTags/{tagToken}`.
@immutable
sealed class NfcTagLookupResult {
  const NfcTagLookupResult();
}

final class NfcTagFound extends NfcTagLookupResult {
  const NfcTagFound(this.tag);
  final NfcTag tag;
}

final class NfcTagUnclaimed extends NfcTagLookupResult {
  const NfcTagUnclaimed(this.token);
  final String token;
}

final class NfcTagBelongsToAnotherPack extends NfcTagLookupResult {
  const NfcTagBelongsToAnotherPack(this.token);
  final String token;
}
