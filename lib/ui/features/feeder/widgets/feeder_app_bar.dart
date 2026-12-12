import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/snoop_mascot.dart';

/// Builds the main Neo-Brutalist AppBar for `FeederView` with a 48dp Pack HQ pill.
AppBar buildFeederAppBar({
  required BuildContext context,
  required String petName,
  required String joinCode,
  required bool isFed,
  required Key packHqButtonKey,
  required VoidCallback onOpenPackHq,
}) {
  final palette = context.snoopPalette;

  return AppBar(
    titleSpacing: 16,
    title: Row(
      children: <Widget>[
        SnoopMiniAvatar(size: 36, isHappy: isFed),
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
                '90 lb Black Labradoodle • Belly Tracker',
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
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: palette.comicPillDecoration(
                  color: palette.collarGold,
                  borderColor: palette.strongBorderColor,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.pets, size: 14, color: palette.onCollarGold),
                    const SizedBox(width: 5),
                    Text(
                      'Pack: $joinCode',
                      style: AppTheme.displayStyle(
                        fontSize: 12.5,
                        color: palette.onCollarGold,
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
