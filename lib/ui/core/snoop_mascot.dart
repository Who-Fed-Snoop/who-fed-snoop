import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'comic_celebration.dart';
import 'comic_speech_bubble.dart';
import 'snoop_art.dart';

export 'comic_speech_bubble.dart';
export 'snoop_mini_avatar.dart';

/// Custom die-cut comic sticker illustration of Snoop — a handsome, goofy,
/// 90 lb black labradoodle — reacting dramatically to his mealtime status.
class SnoopMascotIllustration extends StatelessWidget {
  const SnoopMascotIllustration({
    super.key,
    required this.isFed,
    required this.mealLabel,
    this.petName = 'Snoop',
    this.fedByName,
    this.compact = false,
    this.mood,
    this.quoteText,
    this.celebrationTick = 0,
  });

  final bool isFed;
  final String mealLabel;
  final String petName;
  final String? fedByName;
  final bool compact;
  final SnoopMood? mood;
  final String? quoteText;
  final int celebrationTick;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final resolvedMood = mood ?? (isFed ? SnoopMood.fed : SnoopMood.hungry);
    final resolvedQuote = quoteText ??
        (isFed
            ? '"90 lbs of pure happiness! Thanks${fedByName != null ? ', $fedByName' : ''} for $mealLabel! *burp*"'
            : '"I am wasting away to a mere 89.9 lbs! Need $mealLabel!"');

    final leftStickerBg = isFed
        ? (palette.isDark ? const Color(0xFF4B2133) : const Color(0xFFFCE7F3))
        : (palette.isDark ? palette.darkCardSurface : palette.cardSurface);
    final leftStickerInk = isFed ? palette.inkPrimary : palette.inkPrimary;
    final rightStickerBg = isFed
        ? palette.collarGold
        : (palette.isDark ? const Color(0xFF423110) : const Color(0xFFFEF3C7));
    final rightStickerInk = isFed ? palette.onCollarGold : palette.inkPrimary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Goofy comic speech bubble above Snoop (always outside FittedBox for crisp phone typography)
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: ComicSpeechBubble(
            key: ValueKey<String>(
              'speech_${isFed}_${mealLabel}_${fedByName}_${resolvedMood.name}_${resolvedQuote.hashCode}_$compact',
            ),
            text: resolvedQuote,
            isFed: isFed,
            compact: compact,
          ),
        ),
        SizedBox(height: compact ? 2 : 6),

        // Main die-cut sticker + floating status badges (scaled cleanly without affecting speech typography)
        SizedBox(
          height: compact ? 95 : 190,
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: 280,
              height: 210,
              child: ComicCelebrationBurst(
                celebrationTick: celebrationTick,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // Subtle radial comic backdrop halo
                    Positioned(
                      top: 12,
                      child: Container(
                        width: 178,
                        height: 178,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isFed
                              ? palette.fedBorder.withValues(alpha: palette.isDark ? 0.25 : 0.35)
                              : palette.hungryBorder
                                  .withValues(alpha: palette.isDark ? 0.25 : 0.40),
                          border: Border.all(
                            color: palette.borderColor.withValues(alpha: 0.25),
                            width: 2,
                          ),
                        ),
                      ),
                    ),

                    // Floating comic callout (top-left)
                    Positioned(
                      top: 6,
                      left: 4,
                      child: FloatingComicSticker(
                        label: isFed
                            ? '💖 BELLY FULL!'
                            : (resolvedMood == SnoopMood.lateNightSleepy
                                ? '🌙 SLEEPY...'
                                : '💭 RUMBLE...'),
                        backgroundColor: leftStickerBg,
                        textColor: leftStickerInk,
                        rotation: -0.10,
                      ),
                    ),

                    // Floating comic callout (top-right)
                    Positioned(
                      top: 10,
                      right: 4,
                      child: FloatingComicSticker(
                        label: resolvedMood == SnoopMood.nfcBoop
                            ? '🏷️ BOOP!'
                            : (isFed ? '✨ YUM!' : '🦴 FEED ME?'),
                        backgroundColor: rightStickerBg,
                        textColor: rightStickerInk,
                        rotation: 0.11,
                      ),
                    ),

                    // Die-cut comic sticker artwork for Snoop's current mood
                    Positioned(
                      top: 8,
                      bottom: 24,
                      left: 28,
                      right: 28,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Image.asset(
                          resolvedMood.assetPath,
                          key: ValueKey<SnoopMood>(resolvedMood),
                          fit: BoxFit.contain,
                          semanticLabel: resolvedMood.semanticLabel,
                          errorBuilder: (_, __, ___) => Center(
                            child: Icon(
                              Icons.pets,
                              size: 76,
                              color: palette.inkPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Golden dog tag pill at collar level ("SNOOP • 90 LB")
                    Positioned(
                      bottom: 26,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: palette.collarGold,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: palette.strongBorderColor, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: palette.shadowColor,
                              offset: const Offset(0, 2),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Text(
                          '${petName.toUpperCase()} • 90 LB',
                          style: AppTheme.displayStyle(
                            fontSize: 10,
                            color: palette.onCollarGold,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ),

                    // Bowl front status pill ("LICKED CLEAN" vs "0% KIBBLE")
                    Positioned(
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: isFed ? palette.fedSurface : palette.hungrySurface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: palette.borderColor, width: 1.5),
                        ),
                        child: Text(
                          isFed ? '✨ LICKED CLEAN ✨' : '🥣 0% KIBBLE',
                          style: AppTheme.displayStyle(
                            fontSize: 9.5,
                            color: palette.inkPrimary,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
