import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/services/theme_mode_store.dart';
import '../../../core/app_theme.dart';
import '../../../core/comic_pressable.dart';

/// Pack HQ appearance card allowing users to switch between Auto, Light, and Warm Charcoal Dark.
class PackHqAppearanceCard extends StatelessWidget {
  const PackHqAppearanceCard({
    super.key,
    this.controllerOverride,
  });

  static const Key cardKey = ValueKey<String>('pack_hq_appearance_card');
  static const Key themeAutoChipKey = ValueKey<String>('theme_mode_auto_chip');
  static const Key themeLightChipKey = ValueKey<String>('theme_mode_light_chip');
  static const Key themeDarkChipKey = ValueKey<String>('theme_mode_dark_chip');

  final ThemeModeController? controllerOverride;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final controller = controllerOverride ?? ThemeModeScope.maybeOf(context);
    final currentMode = controller?.themeMode ?? ThemeMode.system;

    return Container(
      key: cardKey,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: palette.comicCardDecoration(
        color: palette.cardSurface,
        borderRadius: 20,
        borderWidth: 2,
        shadowOffset: 3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                '🎨 Theme Appearance',
                style: AppTheme.displayStyle(
                  fontSize: 15,
                  color: palette.inkPrimary,
                ),
              ),
              Text(
                _labelFor(currentMode),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: palette.inkMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _ThemeOptionPill(
                key: themeAutoChipKey,
                label: '🌓 Auto',
                selected: currentMode == ThemeMode.system,
                onTap: controller == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        controller.setThemeMode(ThemeMode.system);
                      },
              ),
              _ThemeOptionPill(
                key: themeLightChipKey,
                label: '☀️ Light',
                selected: currentMode == ThemeMode.light,
                onTap: controller == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        controller.setThemeMode(ThemeMode.light);
                      },
              ),
              _ThemeOptionPill(
                key: themeDarkChipKey,
                label: '🌙 Dark',
                selected: currentMode == ThemeMode.dark,
                onTap: controller == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        controller.setThemeMode(ThemeMode.dark);
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _labelFor(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return 'Matches OS';
      case ThemeMode.light:
        return 'Warm Cream';
      case ThemeMode.dark:
        return 'Warm Charcoal';
    }
  }
}

class _ThemeOptionPill extends StatelessWidget {
  const _ThemeOptionPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return ComicPressable(
      onTap: onTap,
      enabled: onTap != null,
      hapticKind: ComicHapticKind.none,
      color: selected ? palette.collarGold : palette.subtleSurface,
      borderColor: palette.borderColor,
      borderRadius: 999,
      borderWidth: 1.8,
      shadowOffset: selected ? 2 : 0,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: selected ? AppTheme.displayFontFamily : AppTheme.bodyFontFamily,
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w800,
          color: selected ? palette.onCollarGold : palette.inkPrimary,
        ),
      ),
    );
  }
}
