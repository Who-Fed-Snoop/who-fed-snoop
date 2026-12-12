import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the user's preferred app appearance (`System / Light / Dark`).
abstract class ThemeModeStore {
  ThemeMode getThemeMode();
  Future<void> saveThemeMode(ThemeMode mode);
}

/// `shared_preferences`-backed implementation of [ThemeModeStore].
class SharedPreferencesThemeModeStore implements ThemeModeStore {
  SharedPreferencesThemeModeStore(this._prefs);

  static const String themeModeKey = 'who_fed_snoop.theme_mode';

  final SharedPreferences _prefs;

  @override
  ThemeMode getThemeMode() => parseThemeMode(_prefs.getString(themeModeKey));

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    await _prefs.setString(themeModeKey, encodeThemeMode(mode));
  }

  static ThemeMode parseThemeMode(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  static String encodeThemeMode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }
}

/// Lightweight in-memory [ThemeModeStore] for tests and fallback environments.
class InMemoryThemeModeStore implements ThemeModeStore {
  InMemoryThemeModeStore({ThemeMode initialMode = ThemeMode.system}) : _mode = initialMode;

  ThemeMode _mode;

  @override
  ThemeMode getThemeMode() => _mode;

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    _mode = mode;
  }
}

/// Reactive controller holding and persisting the app's active [ThemeMode].
class ThemeModeController extends ChangeNotifier {
  ThemeModeController(this._store) : _themeMode = _store.getThemeMode();

  final ThemeModeStore _store;
  ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await _store.saveThemeMode(mode);
  }
}

/// Exposes [ThemeModeController] to modal sheets and settings without prop drilling.
class ThemeModeScope extends InheritedNotifier<ThemeModeController> {
  const ThemeModeScope({
    super.key,
    required ThemeModeController super.notifier,
    required super.child,
  });

  static ThemeModeController? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ThemeModeScope>()?.notifier;
  }
}
