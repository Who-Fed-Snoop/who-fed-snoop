import 'package:flutter/material.dart';

/// Semantic Light and Warm Charcoal Dark palette tokens for "Who Fed Snoop?".
@immutable
class SnoopPalette extends ThemeExtension<SnoopPalette> {
  const SnoopPalette({
    required this.brightness,
    required this.pageBackground,
    required this.cardSurface,
    required this.subtleSurface,
    required this.inputFill,
    required this.inkPrimary,
    required this.inkMuted,
    required this.borderColor,
    required this.strongBorderColor,
    required this.shadowColor,
    required this.hungryPrimary,
    required this.onHungryPrimary,
    required this.hungrySurface,
    required this.hungryBorder,
    required this.fedPrimary,
    required this.onFedPrimary,
    required this.fedSurface,
    required this.fedBorder,
    required this.alertSurface,
    required this.alertAccent,
    required this.collarGold,
    required this.onCollarGold,
    required this.skyAccent,
    required this.darkCardSurface,
    required this.darkCardSecondary,
    required this.dragHandleColor,
  });

  final Brightness brightness;
  final Color pageBackground;
  final Color cardSurface;
  final Color subtleSurface;
  final Color inputFill;
  final Color inkPrimary;
  final Color inkMuted;
  final Color borderColor;
  final Color strongBorderColor;
  final Color shadowColor;
  final Color hungryPrimary;
  final Color onHungryPrimary;
  final Color hungrySurface;
  final Color hungryBorder;
  final Color fedPrimary;
  final Color onFedPrimary;
  final Color fedSurface;
  final Color fedBorder;
  final Color alertSurface;
  final Color alertAccent;
  final Color collarGold;
  final Color onCollarGold;
  final Color skyAccent;
  final Color darkCardSurface;
  final Color darkCardSecondary;
  final Color dragHandleColor;

  bool get isDark => brightness == Brightness.dark;

  static const SnoopPalette light = SnoopPalette(
    brightness: Brightness.light,
    pageBackground: Color(0xFFFAF8F5),
    cardSurface: Color(0xFFFFFDF8),
    subtleSurface: Color(0xFFF5F0E6),
    inputFill: Color(0xFFFFFFFF),
    inkPrimary: Color(0xFF1C1917),
    inkMuted: Color(0xFF57534E),
    borderColor: Color(0xFF1C1917),
    strongBorderColor: Color(0xFF1C1917),
    shadowColor: Color(0xFF1C1917),
    hungryPrimary: Color(0xFFD97706),
    onHungryPrimary: Color(0xFFFFFFFF),
    hungrySurface: Color(0xFFFFFBEB),
    hungryBorder: Color(0xFFFCD34D),
    fedPrimary: Color(0xFF059669),
    onFedPrimary: Color(0xFFFFFFFF),
    fedSurface: Color(0xFFECFDF5),
    fedBorder: Color(0xFF6EE7B7),
    alertSurface: Color(0xFFFFF1F2),
    alertAccent: Color(0xFFFF6B8B),
    collarGold: Color(0xFFFBBF24),
    onCollarGold: Color(0xFF1C1917),
    skyAccent: Color(0xFF38BDF8),
    darkCardSurface: Color(0xFF1E1B18),
    darkCardSecondary: Color(0xFF3D3732),
    dragHandleColor: Color(0xFF3D3732),
  );

  static const SnoopPalette dark = SnoopPalette(
    brightness: Brightness.dark,
    pageBackground: Color(0xFF161412),
    cardSurface: Color(0xFF26221F),
    subtleSurface: Color(0xFF1C1917),
    inputFill: Color(0xFF1C1917),
    inkPrimary: Color(0xFFFAF8F5),
    inkMuted: Color(0xFFD6D3D1),
    borderColor: Color(0xFF57534E),
    strongBorderColor: Color(0xFF78716C),
    shadowColor: Color(0xFF0C0A09),
    hungryPrimary: Color(0xFFF59E0B),
    onHungryPrimary: Color(0xFF1C1917),
    hungrySurface: Color(0xFF2A2115),
    hungryBorder: Color(0xFFF59E0B),
    fedPrimary: Color(0xFF10B981),
    onFedPrimary: Color(0xFF1C1917),
    fedSurface: Color(0xFF13261F),
    fedBorder: Color(0xFF10B981),
    alertSurface: Color(0xFF351921),
    alertAccent: Color(0xFFFB7185),
    collarGold: Color(0xFFFBBF24),
    onCollarGold: Color(0xFF1C1917),
    skyAccent: Color(0xFF38BDF8),
    darkCardSurface: Color(0xFF1C1917),
    darkCardSecondary: Color(0xFF292524),
    dragHandleColor: Color(0xFF78716C),
  );

  /// Safely resolves the active [SnoopPalette] from [context], falling back to [light].
  static SnoopPalette of(BuildContext context) {
    final ext = Theme.of(context).extension<SnoopPalette>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  /// Neo-brutalist comic card decoration with crisp border and solid offset shadow.
  BoxDecoration comicCardDecoration({
    Color? color,
    Color? borderColor,
    double borderRadius = 24,
    double borderWidth = 2.5,
    double shadowOffset = 4,
    Color? shadowColor,
  }) {
    return BoxDecoration(
      color: color ?? cardSurface,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: borderColor ?? this.borderColor, width: borderWidth),
      boxShadow: shadowOffset <= 0
          ? const <BoxShadow>[]
          : <BoxShadow>[
              BoxShadow(
                color: shadowColor ?? this.shadowColor,
                offset: Offset(0, shadowOffset),
                blurRadius: 0,
              ),
            ],
    );
  }

  /// Rounded pill decoration with a crisp comic border.
  BoxDecoration comicPillDecoration({
    required Color color,
    Color? borderColor,
    double borderWidth = 2,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: borderColor ?? this.borderColor, width: borderWidth),
    );
  }

  @override
  SnoopPalette copyWith({
    Brightness? brightness,
    Color? pageBackground,
    Color? cardSurface,
    Color? subtleSurface,
    Color? inputFill,
    Color? inkPrimary,
    Color? inkMuted,
    Color? borderColor,
    Color? strongBorderColor,
    Color? shadowColor,
    Color? hungryPrimary,
    Color? onHungryPrimary,
    Color? hungrySurface,
    Color? hungryBorder,
    Color? fedPrimary,
    Color? onFedPrimary,
    Color? fedSurface,
    Color? fedBorder,
    Color? alertSurface,
    Color? alertAccent,
    Color? collarGold,
    Color? onCollarGold,
    Color? skyAccent,
    Color? darkCardSurface,
    Color? darkCardSecondary,
    Color? dragHandleColor,
  }) {
    return SnoopPalette(
      brightness: brightness ?? this.brightness,
      pageBackground: pageBackground ?? this.pageBackground,
      cardSurface: cardSurface ?? this.cardSurface,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      inputFill: inputFill ?? this.inputFill,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkMuted: inkMuted ?? this.inkMuted,
      borderColor: borderColor ?? this.borderColor,
      strongBorderColor: strongBorderColor ?? this.strongBorderColor,
      shadowColor: shadowColor ?? this.shadowColor,
      hungryPrimary: hungryPrimary ?? this.hungryPrimary,
      onHungryPrimary: onHungryPrimary ?? this.onHungryPrimary,
      hungrySurface: hungrySurface ?? this.hungrySurface,
      hungryBorder: hungryBorder ?? this.hungryBorder,
      fedPrimary: fedPrimary ?? this.fedPrimary,
      onFedPrimary: onFedPrimary ?? this.onFedPrimary,
      fedSurface: fedSurface ?? this.fedSurface,
      fedBorder: fedBorder ?? this.fedBorder,
      alertSurface: alertSurface ?? this.alertSurface,
      alertAccent: alertAccent ?? this.alertAccent,
      collarGold: collarGold ?? this.collarGold,
      onCollarGold: onCollarGold ?? this.onCollarGold,
      skyAccent: skyAccent ?? this.skyAccent,
      darkCardSurface: darkCardSurface ?? this.darkCardSurface,
      darkCardSecondary: darkCardSecondary ?? this.darkCardSecondary,
      dragHandleColor: dragHandleColor ?? this.dragHandleColor,
    );
  }

  @override
  SnoopPalette lerp(covariant ThemeExtension<SnoopPalette>? other, double t) {
    if (other is! SnoopPalette) return this;
    return SnoopPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      pageBackground: Color.lerp(pageBackground, other.pageBackground, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      borderColor: Color.lerp(borderColor, other.borderColor, t)!,
      strongBorderColor: Color.lerp(strongBorderColor, other.strongBorderColor, t)!,
      shadowColor: Color.lerp(shadowColor, other.shadowColor, t)!,
      hungryPrimary: Color.lerp(hungryPrimary, other.hungryPrimary, t)!,
      onHungryPrimary: Color.lerp(onHungryPrimary, other.onHungryPrimary, t)!,
      hungrySurface: Color.lerp(hungrySurface, other.hungrySurface, t)!,
      hungryBorder: Color.lerp(hungryBorder, other.hungryBorder, t)!,
      fedPrimary: Color.lerp(fedPrimary, other.fedPrimary, t)!,
      onFedPrimary: Color.lerp(onFedPrimary, other.onFedPrimary, t)!,
      fedSurface: Color.lerp(fedSurface, other.fedSurface, t)!,
      fedBorder: Color.lerp(fedBorder, other.fedBorder, t)!,
      alertSurface: Color.lerp(alertSurface, other.alertSurface, t)!,
      alertAccent: Color.lerp(alertAccent, other.alertAccent, t)!,
      collarGold: Color.lerp(collarGold, other.collarGold, t)!,
      onCollarGold: Color.lerp(onCollarGold, other.onCollarGold, t)!,
      skyAccent: Color.lerp(skyAccent, other.skyAccent, t)!,
      darkCardSurface: Color.lerp(darkCardSurface, other.darkCardSurface, t)!,
      darkCardSecondary: Color.lerp(darkCardSecondary, other.darkCardSecondary, t)!,
      dragHandleColor: Color.lerp(dragHandleColor, other.dragHandleColor, t)!,
    );
  }
}

/// Convenience getter for reading [SnoopPalette] cleanly inside widgets.
extension SnoopPaletteContext on BuildContext {
  SnoopPalette get snoopPalette => SnoopPalette.of(this);
}
