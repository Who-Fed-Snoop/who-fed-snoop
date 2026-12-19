import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Persists per-installation push registration state, calm treat-alert preferences,
/// and per-device missed-meal reminder toggles.
abstract class NotificationPrefsStore {
  String getOrCreateInstallationId();
  bool getTreatAlertsEnabled();
  Future<void> setTreatAlertsEnabled(bool enabled);
  bool getMissedMealRemindersEnabled();
  Future<void> setMissedMealRemindersEnabled(bool enabled);
}

/// `shared_preferences`-backed implementation of [NotificationPrefsStore].
class SharedPreferencesNotificationPrefsStore implements NotificationPrefsStore {
  SharedPreferencesNotificationPrefsStore(this._prefs, {Random? random}) : _random = random;

  static const String installationIdKey = 'who_fed_snoop.installation_id';
  static const String treatAlertsEnabledKey = 'who_fed_snoop.treat_alerts_enabled';
  static const String missedMealRemindersEnabledKey = 'who_fed_snoop.missed_meal_reminders_enabled';
  static const String _idAlphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';

  final SharedPreferences _prefs;
  final Random? _random;

  @override
  String getOrCreateInstallationId() {
    final existing = _prefs.getString(installationIdKey)?.trim();
    if (existing != null && existing.length >= 8) {
      return existing;
    }
    final generated = generateInstallationId(random: _random);
    _prefs.setString(installationIdKey, generated);
    return generated;
  }

  @override
  bool getTreatAlertsEnabled() => _prefs.getBool(treatAlertsEnabledKey) ?? false;

  @override
  Future<void> setTreatAlertsEnabled(bool enabled) async {
    await _prefs.setBool(treatAlertsEnabledKey, enabled);
  }

  @override
  bool getMissedMealRemindersEnabled() => _prefs.getBool(missedMealRemindersEnabledKey) ?? true;

  @override
  Future<void> setMissedMealRemindersEnabled(bool enabled) async {
    await _prefs.setBool(missedMealRemindersEnabledKey, enabled);
  }

  static String generateInstallationId({Random? random}) {
    final rng = random ?? _safeSecureRandom();
    final buffer = StringBuffer('dev_');
    for (var i = 0; i < 16; i += 1) {
      buffer.write(_idAlphabet[rng.nextInt(_idAlphabet.length)]);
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

/// In-memory [NotificationPrefsStore] for widget/unit tests and unsupported fallbacks.
class InMemoryNotificationPrefsStore implements NotificationPrefsStore {
  InMemoryNotificationPrefsStore({
    String? installationId,
    bool treatAlertsEnabled = false,
    bool missedMealRemindersEnabled = true,
  })  : _installationId =
            installationId ?? SharedPreferencesNotificationPrefsStore.generateInstallationId(),
        _treatAlertsEnabled = treatAlertsEnabled,
        _missedMealRemindersEnabled = missedMealRemindersEnabled;

  final String _installationId;
  bool _treatAlertsEnabled;
  bool _missedMealRemindersEnabled;

  @override
  String getOrCreateInstallationId() => _installationId;

  @override
  bool getTreatAlertsEnabled() => _treatAlertsEnabled;

  @override
  Future<void> setTreatAlertsEnabled(bool enabled) async {
    _treatAlertsEnabled = enabled;
  }

  @override
  bool getMissedMealRemindersEnabled() => _missedMealRemindersEnabled;

  @override
  Future<void> setMissedMealRemindersEnabled(bool enabled) async {
    _missedMealRemindersEnabled = enabled;
  }
}
