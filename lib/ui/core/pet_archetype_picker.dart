import 'package:flutter/material.dart';

import '../../domain/models/pet_avatar.dart';
import 'app_theme.dart';
import 'comic_pressable.dart';

/// Reusable Neo-Brutalist grid/wrap picker for selecting a household [PetAvatar].
class PetArchetypePicker extends StatelessWidget {
  const PetArchetypePicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });

  final PetAvatar selected;
  final ValueChanged<PetAvatar> onSelected;
  final bool enabled;

  static const double _spacing = 10;
  static const double _minTapDimension = 48;
  static const double _maxTileWidth = 112;

  double _tileWidthFor(double maxWidth) {
    if (maxWidth >= 300) {
      return ((maxWidth - (_spacing * 2)) / 3).clamp(84.0, _maxTileWidth);
    }
    if (maxWidth >= 190) {
      return ((maxWidth - _spacing) / 2).clamp(84.0, _maxTileWidth);
    }
    return maxWidth;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final hasFiniteWidth = constraints.hasBoundedWidth && constraints.maxWidth.isFinite;
        final tileWidth = hasFiniteWidth ? _tileWidthFor(constraints.maxWidth) : 96.0;

        return SizedBox(
          width: hasFiniteWidth ? double.infinity : null,
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: _spacing,
            runSpacing: _spacing,
            children: PetAvatar.values
                .map(
                  (avatar) => SizedBox(
                    width: tileWidth,
                    child: _PetArchetypeTile(
                      avatar: avatar,
                      isSelected: avatar == selected,
                      enabled: enabled,
                      minDimension: _minTapDimension,
                      onTap: () => onSelected(avatar),
                    ),
                  ),
                )
                .toList(growable: false),
          ),
        );
      },
    );
  }
}

class _PetArchetypeTile extends StatelessWidget {
  const _PetArchetypeTile({
    required this.avatar,
    required this.isSelected,
    required this.enabled,
    required this.minDimension,
    required this.onTap,
  });

  final PetAvatar avatar;
  final bool isSelected;
  final bool enabled;
  final double minDimension;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final tileColor = isSelected ? palette.hungrySurface : palette.cardSurface;
    final borderColor = isSelected ? palette.collarGold : palette.borderColor;
    final avatarBg =
        isSelected ? palette.collarGold.withValues(alpha: 0.24) : palette.subtleSurface;

    return Opacity(
      opacity: enabled ? 1.0 : 0.6,
      child: Semantics(
        button: true,
        selected: isSelected,
        enabled: enabled,
        label: avatar.displayName,
        excludeSemantics: true,
        child: Tooltip(
          message: avatar.displayName,
          child: ComicPressable(
            key: ValueKey<String>('pet_archetype_${avatar.id}'),
            onTap: enabled ? onTap : null,
            enabled: enabled,
            color: tileColor,
            borderColor: borderColor,
            shadowColor: palette.shadowColor,
            borderRadius: 18,
            borderWidth: isSelected ? 3.0 : 2.0,
            shadowOffset: isSelected ? 4.0 : 2.0,
            minWidth: minDimension,
            minHeight: minDimension,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            hapticKind: ComicHapticKind.selection,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Container(
                      width: 50,
                      height: 50,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: avatarBg,
                        border: Border.all(
                          color: isSelected ? palette.collarGold : palette.borderColor,
                          width: isSelected ? 2.2 : 1.8,
                        ),
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          avatar.fedAssetPath,
                          fit: BoxFit.contain,
                          semanticLabel: avatar.displayName,
                          errorBuilder: (_, __, ___) => Center(
                            child: Icon(
                              Icons.pets,
                              size: 24,
                              color: palette.inkPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (isSelected)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.collarGold,
                            border: Border.all(
                              color: palette.onCollarGold,
                              width: 1.5,
                            ),
                          ),
                          child: Icon(
                            Icons.check,
                            size: 11,
                            color: palette.onCollarGold,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  avatar.shortSpecies,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTheme.displayStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.inkPrimary,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
