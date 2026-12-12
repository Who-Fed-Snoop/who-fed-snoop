import 'package:flutter/material.dart';

import 'snoop_art.dart';
import 'snoop_palette.dart';

/// Cute circular comic sticker badge of Snoop's face with a themed ring.
class SnoopMiniAvatar extends StatelessWidget {
  const SnoopMiniAvatar({
    super.key,
    this.size = 40,
    this.isHappy = true,
    this.mood,
  });

  final double size;
  final bool isHappy;
  final SnoopMood? mood;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final resolvedMood = mood ?? (isHappy ? SnoopMood.fed : SnoopMood.hungry);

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
          resolvedMood.assetPath,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          semanticLabel: resolvedMood.semanticLabel,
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
