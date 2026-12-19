import 'package:flutter/material.dart';

import '../../domain/models/pet_avatar.dart';
import 'app_theme.dart';
import 'comic_celebration.dart';
import 'comic_speech_bubble.dart';
import 'snoop_art.dart';

export 'comic_speech_bubble.dart';
export 'snoop_mini_avatar.dart';

/// Die-cut comic sticker illustration of the household pet reacting dramatically
/// to mealtime status (preserving all 6 classic mood stickers for Snoop/doodle).
class SnoopMascotIllustration extends StatelessWidget {
  const SnoopMascotIllustration({
    super.key,
    required this.isFed,
    required this.mealLabel,
    this.petName = 'Snoop',
    this.petAvatar = PetAvatar.doodle,
    this.weightLbs,
    this.isClassicSnoop = true,
    this.fedByName,
    this.compact = false,
    this.mood,
    this.quoteText,
    this.celebrationTick = 0,
  });

  final bool isFed;
  final String mealLabel;
  final String petName;
  final PetAvatar petAvatar;
  final int? weightLbs;
  final bool isClassicSnoop;
  final String? fedByName;
  final bool compact;
  final SnoopMood? mood;
  final String? quoteText;
  final int celebrationTick;

  String _buildCollarTag() {
    final upper = petName.toUpperCase();
    if (weightLbs != null) return '$upper • $weightLbs LB';
    if (isClassicSnoop) return '$upper • 90 LB';
    return upper;
  }

  String _buildSemanticLabel(SnoopMood resolvedMood) {
    if (isClassicSnoop && petAvatar == PetAvatar.doodle) {
      return resolvedMood.semanticLabel;
    }
    if (isFed) return '$petName looking happy and full beside a clean bowl';
    if (resolvedMood == SnoopMood.lateNightSleepy) {
      return '$petName looking sleepy waiting for $mealLabel';
    }
    return '$petName looking hungry beside an empty bowl';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final resolvedMood = mood ?? (isFed ? SnoopMood.fed : SnoopMood.hungry);
    final resolvedQuote = quoteText ??
        SnoopQuoteEngine.quoteFor(
          isFed: isFed,
          mood: resolvedMood,
          mealLabel: mealLabel,
          windowDate: '2026-11-08',
          windowId: 'breakfast',
          fedByName: fedByName,
          overrideIndex: 0,
          petAvatar: petAvatar,
          isClassicSnoop: isClassicSnoop,
          petName: petName,
          weightLbs: weightLbs,
        );
    final assetPath = petAvatar.assetPathFor(
      isFed: isFed,
      snoopMoodAssetPath: resolvedMood.assetPath,
    );
    final semanticLabel = _buildSemanticLabel(resolvedMood);
    final isCat = petAvatar.isCat;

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
                              ? palette.fedBorder.withValues(
                                  alpha: palette.isDark ? 0.25 : 0.35,
                                )
                              : palette.hungryBorder.withValues(
                                  alpha: palette.isDark ? 0.25 : 0.40,
                                ),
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
                            : (isFed ? '✨ YUM!' : (isCat ? '🐟 FEED ME?' : '🦴 FEED ME?')),
                        backgroundColor: rightStickerBg,
                        textColor: rightStickerInk,
                        rotation: 0.11,
                      ),
                    ),

                    // Die-cut comic sticker artwork for the pet's archetype and mood
                    Positioned(
                      top: 8,
                      bottom: 24,
                      left: 28,
                      right: 28,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Image.asset(
                          assetPath,
                          key: ValueKey<String>(
                            '${petAvatar.id}_${resolvedMood.name}_$assetPath',
                          ),
                          fit: BoxFit.contain,
                          semanticLabel: semanticLabel,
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

                    // Golden collar tag pill ("SNOOP • 90 LB", "BISCUIT • 45 LB", or "MOCHI")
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
                          border: Border.all(
                            color: palette.strongBorderColor,
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: palette.shadowColor,
                              offset: const Offset(0, 2),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Text(
                          _buildCollarTag(),
                          style: AppTheme.displayStyle(
                            fontSize: 10,
                            color: palette.onCollarGold,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ),

                    // Bowl front status pill ("LICKED CLEAN" vs "0% KIBBLE" / "EMPTY BOWL")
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
                          border: Border.all(
                            color: palette.borderColor,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          isFed ? '✨ LICKED CLEAN ✨' : (isCat ? '🥣 EMPTY BOWL' : '🥣 0% KIBBLE'),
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
