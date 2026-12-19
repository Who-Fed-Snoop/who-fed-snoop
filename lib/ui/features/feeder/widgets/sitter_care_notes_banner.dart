import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';

/// Neo-Brutalist banner displaying optional household feeding and care instructions.
class SitterCareNotesBanner extends StatelessWidget {
  const SitterCareNotesBanner({
    super.key,
    required this.petName,
    required this.careNotes,
    this.compact = false,
    this.isSitterMode = true,
  });

  static const Key bannerKey = ValueKey<String>('sitter_care_notes_banner');

  final String petName;
  final String careNotes;
  final bool compact;
  final bool isSitterMode;

  @override
  Widget build(BuildContext context) {
    final trimmedNotes = careNotes.trim();
    if (trimmedNotes.isEmpty) {
      return const SizedBox.shrink();
    }

    final palette = context.snoopPalette;
    final bannerFill = palette.isDark
        ? Color.alphaBlend(
            palette.skyAccent.withValues(alpha: 0.14),
            palette.cardSurface,
          )
        : Color.alphaBlend(
            palette.skyAccent.withValues(alpha: 0.12),
            palette.cardSurface,
          );
    final badgeLabel = isSitterMode ? 'FOR ${petName.toUpperCase()}' : petName.toUpperCase();

    return Container(
      key: bannerKey,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 10 : 12,
      ),
      decoration: palette.comicCardDecoration(
        color: bannerFill,
        borderColor: palette.borderColor,
        borderRadius: 20,
        borderWidth: 2.2,
        shadowOffset: 3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Container(
                width: compact ? 26 : 28,
                height: compact ? 26 : 28,
                decoration: BoxDecoration(
                  color: palette.skyAccent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: palette.strongBorderColor,
                    width: 1.8,
                  ),
                ),
                child: Icon(
                  Icons.assignment_outlined,
                  size: compact ? 14 : 16,
                  color: palette.onCollarGold,
                ),
              ),
              Text(
                'Care & Portion Notes',
                style: AppTheme.displayStyle(
                  fontSize: compact ? 14 : 15.5,
                  color: palette.inkPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: palette.comicPillDecoration(
                  color: palette.collarGold,
                  borderColor: palette.strongBorderColor,
                  borderWidth: 1.5,
                ),
                child: Text(
                  badgeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displayStyle(
                    fontSize: 10.5,
                    color: palette.onCollarGold,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          Text(
            trimmedNotes,
            style: TextStyle(
              fontSize: compact ? 12.5 : 13.5,
              fontWeight: FontWeight.w600,
              height: 1.35,
              color: palette.inkPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
