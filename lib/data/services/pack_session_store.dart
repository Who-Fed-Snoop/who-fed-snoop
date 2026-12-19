import 'package:shared_preferences/shared_preferences.dart';

/// Persists the device's active pack selection, known pack IDs for fast cold-start
/// pack switching, and optional active dog sitter bearer token.
abstract class PackSessionStore {
  String? getActiveHouseholdId();
  Future<void> setActiveHouseholdId(String? householdId);

  List<String> getKnownHouseholdIds();
  Future<void> saveKnownHouseholdIds(List<String> ids);
  Future<void> addKnownHouseholdId(String householdId);
  Future<void> removeKnownHouseholdId(String householdId);

  String? getActiveSitterToken();
  Future<void> setActiveSitterToken(String? token);

  Future<void> clear();
}

/// `shared_preferences`-backed implementation of [PackSessionStore].
class SharedPreferencesPackSessionStore implements PackSessionStore {
  SharedPreferencesPackSessionStore(this._prefs);

  static const String activeHouseholdIdKey = 'who_fed_snoop.active_household_id';
  static const String knownHouseholdIdsKey = 'who_fed_snoop.known_household_ids';
  static const String activeSitterTokenKey = 'who_fed_snoop.active_sitter_token';
  static const int maxKnownHouseholds = 20;

  final SharedPreferences _prefs;

  @override
  String? getActiveHouseholdId() => _trimOrNull(_prefs.getString(activeHouseholdIdKey));

  @override
  Future<void> setActiveHouseholdId(String? householdId) async {
    final clean = _trimOrNull(householdId);
    if (clean == null) {
      await _prefs.remove(activeHouseholdIdKey);
      return;
    }
    await _prefs.setString(activeHouseholdIdKey, clean);
  }

  @override
  List<String> getKnownHouseholdIds() {
    final raw = _prefs.getStringList(knownHouseholdIdsKey) ?? const <String>[];
    return _normalizeHouseholdIds(raw);
  }

  @override
  Future<void> saveKnownHouseholdIds(List<String> ids) async {
    await _prefs.setStringList(knownHouseholdIdsKey, _normalizeHouseholdIds(ids));
  }

  @override
  Future<void> addKnownHouseholdId(String householdId) async {
    final clean = _trimOrNull(householdId);
    if (clean == null) return;
    final next = _normalizeHouseholdIds(<String>[clean, ...getKnownHouseholdIds()]);
    await _prefs.setStringList(knownHouseholdIdsKey, next);
  }

  @override
  Future<void> removeKnownHouseholdId(String householdId) async {
    final clean = _trimOrNull(householdId);
    if (clean == null) return;
    final next = getKnownHouseholdIds().where((id) => id != clean).toList(growable: false);
    await _prefs.setStringList(knownHouseholdIdsKey, next);
  }

  @override
  String? getActiveSitterToken() => _trimOrNull(_prefs.getString(activeSitterTokenKey));

  @override
  Future<void> setActiveSitterToken(String? token) async {
    final clean = _trimOrNull(token);
    if (clean == null) {
      await _prefs.remove(activeSitterTokenKey);
      return;
    }
    await _prefs.setString(activeSitterTokenKey, clean);
  }

  @override
  Future<void> clear() async {
    await _prefs.remove(activeHouseholdIdKey);
    await _prefs.remove(knownHouseholdIdsKey);
    await _prefs.remove(activeSitterTokenKey);
  }
}

/// Lightweight in-memory [PackSessionStore] for tests and offline/demo fallback.
class InMemoryPackSessionStore implements PackSessionStore {
  InMemoryPackSessionStore({
    String? initialActiveHouseholdId,
    List<String> initialKnownHouseholdIds = const <String>[],
    String? initialActiveSitterToken,
  })  : _activeHouseholdId = _trimOrNull(initialActiveHouseholdId),
        _knownHouseholdIds = _normalizeHouseholdIds(initialKnownHouseholdIds),
        _activeSitterToken = _trimOrNull(initialActiveSitterToken);

  String? _activeHouseholdId;
  List<String> _knownHouseholdIds;
  String? _activeSitterToken;

  @override
  String? getActiveHouseholdId() => _activeHouseholdId;

  @override
  Future<void> setActiveHouseholdId(String? householdId) async {
    _activeHouseholdId = _trimOrNull(householdId);
  }

  @override
  List<String> getKnownHouseholdIds() => List<String>.unmodifiable(_knownHouseholdIds);

  @override
  Future<void> saveKnownHouseholdIds(List<String> ids) async {
    _knownHouseholdIds = _normalizeHouseholdIds(ids);
  }

  @override
  Future<void> addKnownHouseholdId(String householdId) async {
    final clean = _trimOrNull(householdId);
    if (clean == null) return;
    _knownHouseholdIds = _normalizeHouseholdIds(<String>[clean, ..._knownHouseholdIds]);
  }

  @override
  Future<void> removeKnownHouseholdId(String householdId) async {
    final clean = _trimOrNull(householdId);
    if (clean == null) return;
    _knownHouseholdIds = _knownHouseholdIds.where((id) => id != clean).toList(growable: false);
  }

  @override
  String? getActiveSitterToken() => _activeSitterToken;

  @override
  Future<void> setActiveSitterToken(String? token) async {
    _activeSitterToken = _trimOrNull(token);
  }

  @override
  Future<void> clear() async {
    _activeHouseholdId = null;
    _knownHouseholdIds = const <String>[];
    _activeSitterToken = null;
  }
}

String? _trimOrNull(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

List<String> _normalizeHouseholdIds(Iterable<String> raw) {
  final seen = <String>{};
  final result = <String>[];
  for (final id in raw) {
    final clean = _trimOrNull(id);
    if (clean == null || !seen.add(clean)) continue;
    result.add(clean);
    if (result.length >= SharedPreferencesPackSessionStore.maxKnownHouseholds) break;
  }
  return List<String>.unmodifiable(result);
}
