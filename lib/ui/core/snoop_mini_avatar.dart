import 'package:flutter/material.dart';

import '../../domain/models/pet_avatar.dart';
import 'snoop_art.dart';
import 'snoop_palette.dart';

/// Cute circular comic sticker badge of the household pet's face with a themed ring.
class SnoopMiniAvatar extends StatelessWidget {
  const SnoopMiniAvatar({
    super.key,
    this.size = 40,
    this.isHappy = true,
    this.mood,
    this.petAvatar = PetAvatar.doodle,
    this.weightLbs,
    this.isClassicSnoop = true,
    this.petName,
  });

  final double size;
  final bool isHappy;
  final SnoopMood? mood;
  final PetAvatar petAvatar;
  final int? weightLbs;
  final bool isClassicSnoop;
  final String? petName;

  String _semanticLabel(SnoopMood resolvedMood) {
    if (isClassicSnoop && petAvatar == PetAvatar.doodle && petName == null) {
      return resolvedMood.semanticLabel;
    }
    final displayName = (petName != null && petName!.trim().isNotEmpty)
        ? petName!.trim()
        : (isClassicSnoop && petAvatar == PetAvatar.doodle ? 'Snoop' : petAvatar.shortSpecies);
    return isHappy ? '$displayName looking happy' : '$displayName looking hungry';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final resolvedMood = mood ?? (isHappy ? SnoopMood.fed : SnoopMood.hungry);
    final assetPath = petAvatar.assetPathFor(
      isFed: isHappy,
      snoopMoodAssetPath: resolvedMood.assetPath,
    );

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.08),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isHappy ? palette.fedSurface : palette.hungrySurface,
        border: Border.all(color: palette.borderColor, width: 2.2),
        boxShadow: [
          BoxShadow(
            color: palette.shadowColor,
            offset: const Offset(0, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          assetPath,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          semanticLabel: _semanticLabel(resolvedMood),
          errorBuilder: (_, __, ___) => Center(
            child: Icon(
              Icons.pets,
              size: size * 0.54,
              color: palette.inkPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
