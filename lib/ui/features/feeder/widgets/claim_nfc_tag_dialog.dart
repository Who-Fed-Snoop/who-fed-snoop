import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_theme.dart';
import '../../../core/comic_pressable.dart';
import '../view_models/feeder_view_model.dart';

/// Prompt shown when an authenticated household member scans an unclaimed
/// `/t/{tagToken}` Snoop Tap Tag sticker, letting them link it in 1 tap.
class ClaimNfcTagDialog extends StatefulWidget {
  const ClaimNfcTagDialog({
    super.key,
    required this.viewModel,
    required this.tagToken,
  });

  final FeederViewModel viewModel;
  final String tagToken;

  static const Key dialogKey = ValueKey<String>('claim_nfc_tag_dialog');
  static const Key claimAndFeedButtonKey = ValueKey<String>('claim_nfc_tag_and_feed_button');
  static const Key cancelButtonKey = ValueKey<String>('claim_nfc_tag_cancel_button');
  static const Key errorTextKey = ValueKey<String>('claim_nfc_tag_error');

  @override
  State<ClaimNfcTagDialog> createState() => _ClaimNfcTagDialogState();
}

class _ClaimNfcTagDialogState extends State<ClaimNfcTagDialog> {
  bool _isSaving = false;
  bool _didFinish = false;
  String? _localError;

  Future<void> _claim({required bool logMeal}) async {
    if (_isSaving || _didFinish) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isSaving = true;
      _localError = null;
    });
    try {
      await widget.viewModel.claimPendingNfcTag(
        logMealAfterClaim: logMeal,
        rethrowOnError: true,
      );
      if (mounted && !_didFinish) {
        _didFinish = true;
        Navigator.of(context).pop();
      }
    } on Object catch (e) {
      if (mounted && !_didFinish) {
        setState(() => _localError = FeederViewModel.formatErrorMessage(e));
      }
    } finally {
      if (mounted && !_didFinish) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _dismiss() {
    if (_isSaving || _didFinish) return;
    _didFinish = true;
    widget.viewModel.dismissPendingUnclaimedTag();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final petName = widget.viewModel.household?.petName ?? 'Snoop';

    return Dialog(
      key: ClaimNfcTagDialog.dialogKey,
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: palette.comicCardDecoration(
            color: palette.pageBackground,
            borderRadius: 24,
            borderWidth: 2.5,
            shadowOffset: 5,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 88,
                    height: 88,
                    padding: const EdgeInsets.all(6),
                    decoration: palette.comicCardDecoration(
                      color: palette.fedSurface,
                      borderColor: palette.fedBorder,
                      borderRadius: 22,
                      borderWidth: 2,
                      shadowOffset: 3,
                    ),
                    child: Image.asset(
                      'assets/art/snoop/snoop_tap_tag.webp',
                      fit: BoxFit.contain,
                      semanticLabel: 'Snoop holding a tap-to-feed NFC sticker',
                      errorBuilder: (_, __, ___) =>
                          Icon(Icons.nfc, size: 44, color: palette.fedPrimary),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  "Link this Snoop Tap Tag to $petName's Kibble Bin?",
                  textAlign: TextAlign.center,
                  style: AppTheme.displayStyle(
                    fontSize: 19,
                    color: palette.inkPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "Once linked, tapping your phone on this sticker logs $petName's active meal in 1 tap.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: palette.inkMuted,
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: palette.comicPillDecoration(
                      color: palette.subtleSurface,
                      borderWidth: 1.5,
                    ),
                    child: Text(
                      'Tag ID: ${widget.tagToken}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: palette.inkPrimary,
                      ),
                    ),
                  ),
                ),
                if (_localError != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _localError!,
                    key: ClaimNfcTagDialog.errorTextKey,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: palette.alertAccent,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                ComicPressable(
                  key: ClaimNfcTagDialog.claimAndFeedButtonKey,
                  enabled: !_isSaving,
                  onTap: () => _claim(logMeal: true),
                  color: palette.fedPrimary,
                  borderColor: palette.strongBorderColor,
                  borderRadius: 16,
                  borderWidth: 2,
                  shadowOffset: 3,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Text(
                    _isSaving ? 'Linking sticker...' : '🏷️ Link & Log Meal Now',
                    textAlign: TextAlign.center,
                    style: AppTheme.displayStyle(
                      fontSize: 15,
                      color: palette.onFedPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  key: ClaimNfcTagDialog.cancelButtonKey,
                  onPressed: _isSaving ? null : _dismiss,
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: palette.inkMuted,
                    ),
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
