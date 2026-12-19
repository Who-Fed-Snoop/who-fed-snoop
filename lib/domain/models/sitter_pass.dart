import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Temporary revocable guest pass attached to a household document so dog sitters
/// can log meals and treats without becoming full household members.
@immutable
class SitterPass {
  const SitterPass({
    required this.token,
    required this.createdAt,
    required this.createdByUid,
    this.expiresAt,
  });

  final String token;
  final DateTime createdAt;
  final String createdByUid;
  final DateTime? expiresAt;

  /// Returns `true` when [expiresAt] is set and [now] is at or after expiry.
  bool isExpiredAt(DateTime now) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    return !now.isBefore(expiry);
  }

  SitterPass copyWith({
    String? token,
    DateTime? createdAt,
    String? createdByUid,
    DateTime? expiresAt,
    bool clearExpiresAt = false,
  }) {
    return SitterPass(
      token: token ?? this.token,
      createdAt: createdAt ?? this.createdAt,
      createdByUid: createdByUid ?? this.createdByUid,
      expiresAt: clearExpiresAt ? null : (expiresAt ?? this.expiresAt),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'token': token,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'createdByUid': createdByUid,
        if (expiresAt != null) 'expiresAt': expiresAt!.toUtc().toIso8601String(),
      };

  factory SitterPass.fromJson(Map<String, Object?> json) {
    final rawExpiry = json['expiresAt'];
    return SitterPass(
      token: (json['token'] as String?)?.trim() ?? '',
      createdAt: _parseDateTime(json['createdAt']) ?? DateTime.now(),
      createdByUid: (json['createdByUid'] as String?)?.trim() ?? '',
      expiresAt: rawExpiry == null ? null : _parseDateTime(rawExpiry),
    );
  }
}

/// Active guest sitter registered under `households/{id}.sitters[uid]`.
@immutable
class SitterMember {
  const SitterMember({
    required this.uid,
    required this.name,
    required this.token,
    required this.joinedAt,
  });

  final String uid;
  final String name;
  final String token;
  final DateTime joinedAt;

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        'token': token,
        'joinedAt': joinedAt.toUtc().toIso8601String(),
      };

  factory SitterMember.fromJson(String uid, Map<String, Object?> json) {
    return SitterMember(
      uid: uid,
      name: (json['name'] as String?) ?? 'Sitter',
      token: (json['token'] as String?)?.trim() ?? '',
      joinedAt: _parseDateTime(json['joinedAt']) ?? DateTime.now(),
    );
  }
}

DateTime? _parseDateTime(Object? raw) {
  if (raw is Timestamp) {
    return raw.toDate().toLocal();
  }
  if (raw is DateTime) {
    return raw.toLocal();
  }
  if (raw is String) {
    return DateTime.tryParse(raw)?.toLocal();
  }
  return null;
}
