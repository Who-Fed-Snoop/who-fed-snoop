import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/comic_pressable.dart';
import '../../../core/snoop_art.dart';
import '../../../core/snoop_mascot.dart';

export 'feeder_app_bar.dart';

/// Dismissible error banner shown when an action or stream sync fails.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({
    super.key,
    required this.message,
    required this.onDismiss,
  });

  static const Key bannerKey = Key('feeder_error_banner');
  static const Key dismissButtonKey = Key('dismiss_error_button');

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return _FeederStatusBanner(
      bannerKey: bannerKey,
      backgroundColor: palette.alertSurface,
      borderColor: palette.alertAccent,
      emoji: '⚠️ ',
      message: message,
      textColor: palette.inkPrimary,
      fontWeight: FontWeight.w800,
      dismissButtonKey: dismissButtonKey,
      dismissTooltip: 'Dismiss error',
      dismissIconColor: palette.inkPrimary,
      onDismiss: onDismiss,
    );
  }
}

/// High-contrast banner announcing a partner's recent feeding or treat action.
class PartnerPushBanner extends StatelessWidget {
  const PartnerPushBanner({
    super.key,
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return _FeederStatusBanner(
      backgroundColor: palette.darkCardSurface,
      borderColor: palette.collarGold,
      emoji: '📣 ',
      message: message,
      textColor: Colors.white,
      fontWeight: FontWeight.w700,
      dismissIconColor: Colors.white70,
      onDismiss: onDismiss,
    );
  }
}

class _FeederStatusBanner extends StatelessWidget {
  const _FeederStatusBanner({
    this.bannerKey,
    required this.backgroundColor,
    required this.borderColor,
    required this.emoji,
    required this.message,
    required this.textColor,
    required this.fontWeight,
    this.dismissButtonKey,
    this.dismissTooltip,
    required this.dismissIconColor,
    required this.onDismiss,
  });

  final Key? bannerKey;
  final Color backgroundColor;
  final Color borderColor;
  final String emoji;
  final String message;
  final Color textColor;
  final FontWeight fontWeight;
  final Key? dismissButtonKey;
  final String? dismissTooltip;
  final Color dismissIconColor;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return Container(
      key: bannerKey,
      decoration: palette.comicCardDecoration(
        color: backgroundColor,
        borderColor: borderColor,
        borderRadius: 16,
        borderWidth: 2,
        shadowOffset: 3,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: <Widget>[
          Text(emoji, style: const TextStyle(fontSize: 16)),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: textColor,
                fontWeight: fontWeight,
                fontSize: 13,
              ),
            ),
          ),
          IconButton(
            key: dismissButtonKey,
            tooltip: dismissTooltip,
            onPressed: onDismiss,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: Icon(Icons.close, color: dismissIconColor, size: 18),
          ),
        ],
      ),
    );
  }
}

/// Countdown bar allowing the user to undo the most recent meal or treat log.
class UndoBar extends StatelessWidget {
  const UndoBar({
    super.key,
    required this.bannerText,
    required this.secondsRemaining,
    required this.isUndoing,
    required this.onUndo,
  });

  static const Key undoButtonKey = Key('undo_feed_button');

  final String bannerText;
  final int secondsRemaining;
  final bool isUndoing;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final displayMessage = bannerText.isNotEmpty
        ? bannerText
        : (isUndoing
            ? '🦴 Reverting last action...'
            : '🦴 Accidental scoop? Undo within ${secondsRemaining}s');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: palette.comicCardDecoration(
        color: palette.cardSurface,
        borderColor: palette.borderColor,
        borderRadius: 16,
        borderWidth: 2,
        shadowOffset: 3,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Flexible(
            child: Text(
              displayMessage,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: palette.inkPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          ComicPressable(
            key: undoButtonKey,
            onTap: isUndoing ? null : onUndo,
            enabled: !isUndoing,
            hapticKind: ComicHapticKind.medium,
            color: palette.collarGold,
            borderColor: palette.strongBorderColor,
            borderRadius: 999,
            borderWidth: 1.6,
            shadowOffset: 2,
            minWidth: 64,
            minHeight: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  isUndoing ? Icons.hourglass_top : Icons.undo,
                  size: 16,
                  color: palette.onCollarGold,
                ),
                const SizedBox(width: 5),
                Text(
                  isUndoing ? 'Undoing...' : 'UNDO',
                  style: AppTheme.displayStyle(
                    fontSize: 12.5,
                    color: palette.onCollarGold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pinned header slot keeping [ErrorBanner] and [PartnerPushBanner] visible
/// regardless of [ListView] scroll offset.
class FeederPinnedBanners extends StatelessWidget {
  const FeederPinnedBanners({
    super.key,
    required this.errorMessage,
    required this.partnerBanner,
    required this.isCompactHeight,
    required this.onDismissError,
    required this.onDismissPartnerBanner,
  });

  final String? errorMessage;
  final String? partnerBanner;
  final bool isCompactHeight;
  final VoidCallback onDismissError;
  final VoidCallback onDismissPartnerBanner;

  @override
  Widget build(BuildContext context) {
    if (errorMessage == null && partnerBanner == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        isCompactHeight ? 4 : 8,
        16,
        isCompactHeight ? 2 : 4,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (errorMessage != null)
            ErrorBanner(
              message: errorMessage!,
              onDismiss: onDismissError,
            ),
          if (errorMessage != null && partnerBanner != null)
            SizedBox(height: isCompactHeight ? 4 : 8),
          if (partnerBanner != null)
            PartnerPushBanner(
              message: partnerBanner!,
              onDismiss: onDismissPartnerBanner,
            ),
        ],
      ),
    );
  }
}

/// Fallback view displayed when no household snapshot is available, exposing
/// any startup stream error and a Retry trigger.
class FeederEmptyStateScaffold extends StatelessWidget {
  const FeederEmptyStateScaffold({
    super.key,
    required this.errorMessage,
    required this.retryButtonKey,
    required this.onDismissError,
    required this.onRetry,
  });

  final String? errorMessage;
  final Key retryButtonKey;
  final VoidCallback onDismissError;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (errorMessage != null) ...<Widget>[
                    ErrorBanner(
                      message: errorMessage!,
                      onDismiss: onDismissError,
                    ),
                    const SizedBox(height: 16),
                  ],
                  const Center(
                    child: SnoopMiniAvatar(
                      size: 64,
                      isHappy: false,
                      mood: SnoopMood.packHq,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    errorMessage != null ? 'Unable to load household.' : 'No household configured.',
                    textAlign: TextAlign.center,
                    style: AppTheme.displayStyle(
                      fontSize: 18,
                      color: palette.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: FilledButton.icon(
                      key: retryButtonKey,
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Retry'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
