import 'package:flutter/material.dart';

import '../../../../domain/models/pet_avatar.dart';
import '../../../core/app_theme.dart';
import '../../../core/snoop_mascot.dart';

/// Builds the main Neo-Brutalist AppBar for `FeederView` with a 48dp Pack HQ / VIP Sitter pill.
AppBar buildFeederAppBar({
  required BuildContext context,
  required String petName,
  required String joinCode,
  required bool isFed,
  required Key packHqButtonKey,
  required VoidCallback onOpenPackHq,
  PetAvatar petAvatar = PetAvatar.doodle,
  String? subtitle,
  bool isSitterMode = false,
  bool isDemoMode = false,
}) {
  final palette = context.snoopPalette;
  final trimmedSubtitle = subtitle?.trim();
  final baseSubtitle = subtitle == null
      ? '90 lb Black Labradoodle • Belly Tracker'
      : (trimmedSubtitle != null && trimmedSubtitle.isNotEmpty
          ? '$trimmedSubtitle • Belly Tracker'
          : '${petAvatar.shortSpecies} • Belly Tracker');
  final resolvedSubtitle = isDemoMode ? '$baseSubtitle • Demo' : baseSubtitle;
  final isClassicDoodle = petAvatar == PetAvatar.doodle &&
      (subtitle == null || trimmedSubtitle == '90 lb Black Labradoodle');

  final pillColor = isSitterMode ? palette.skyAccent : palette.collarGold;
  final pillInk = palette.onCollarGold;
  final pillIcon = isSitterMode ? Icons.verified_user_outlined : Icons.pets;
  final pillLabel = isSitterMode ? 'VIP SITTER' : 'Pack: $joinCode';

  return AppBar(
    titleSpacing: 16,
    title: Row(
      children: <Widget>[
        SnoopMiniAvatar(
          size: 36,
          isHappy: isFed,
          petAvatar: petAvatar,
          petName: petName,
          isClassicSnoop: isClassicDoodle,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Who Fed $petName?',
                overflow: TextOverflow.ellipsis,
                style: AppTheme.displayStyle(
                  fontSize: 20,
                  color: palette.inkPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                resolvedSubtitle,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                  color: palette.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
    actions: <Widget>[
      Padding(
        padding: const EdgeInsets.only(right: 14),
        child: InkWell(
          key: packHqButtonKey,
          borderRadius: BorderRadius.circular(999),
          onTap: onOpenPackHq,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1.0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: palette.comicPillDecoration(
                  color: pillColor,
                  borderColor: palette.strongBorderColor,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(pillIcon, size: 14, color: pillInk),
                    const SizedBox(width: 5),
                    Text(
                      pillLabel,
                      style: AppTheme.displayStyle(
                        fontSize: 12.5,
                        color: pillInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
