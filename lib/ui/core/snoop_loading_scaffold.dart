import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'snoop_art.dart';

/// Branded Neo-Brutalist loading scaffold shown while Firestore household state initializes.
/// Uses zero infinite animations so widget tests stay deterministic.
class SnoopLoadingScaffold extends StatelessWidget {
  const SnoopLoadingScaffold({
    super.key,
    this.title = 'Waking up Snoop...',
    this.subtitle = 'Sniffing out the kibble bowl & latest logs',
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
                decoration: palette.comicCardDecoration(
                  color: palette.cardSurface,
                  borderRadius: 24,
                  borderWidth: 2.5,
                  shadowOffset: 4,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 112,
                      height: 112,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: palette.collarGold.withValues(alpha: palette.isDark ? 0.22 : 0.35),
                        border: Border.all(color: palette.borderColor, width: 2.2),
                      ),
                      child: Image.asset(
                        SnoopMood.packHq.assetPath,
                        fit: BoxFit.contain,
                        semanticLabel: SnoopMood.packHq.semanticLabel,
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.pets,
                          size: 48,
                          color: palette.inkPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: AppTheme.displayStyle(
                        fontSize: 22,
                        color: palette.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: palette.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _LoadingPawDot(color: palette.hungryPrimary),
                        const SizedBox(width: 8),
                        _LoadingPawDot(color: palette.collarGold),
                        const SizedBox(width: 8),
                        _LoadingPawDot(color: palette.fedPrimary),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingPawDot extends StatelessWidget {
  const _LoadingPawDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(color: palette.borderColor, width: 1.8),
      ),
    );
  }
}
