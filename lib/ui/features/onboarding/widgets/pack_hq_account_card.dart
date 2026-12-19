import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/services/auth_account_service.dart';
import '../../../core/app_theme.dart';
import '../../feeder/view_models/feeder_view_model.dart';

/// Pack HQ card for Demo Mode exit or account backup (Google Sign-In),
/// leaving the active pack, and Play-Store-compliant account deletion.
class PackHqAccountCard extends StatefulWidget {
  const PackHqAccountCard({
    super.key,
    required this.viewModel,
    this.onSessionExited,
  });

  final FeederViewModel viewModel;
  final VoidCallback? onSessionExited;

  static const Key cardKey = ValueKey<String>('pack_hq_account_card');
  static const Key demoCardKey = ValueKey<String>('pack_hq_demo_account_card');
  static const Key exitDemoButtonKey = ValueKey<String>(
    'pack_hq_exit_demo_button',
  );
  static const Key googleSignInButtonKey = ValueKey<String>(
    'pack_hq_google_sign_in_button',
  );
  static const Key googleLinkedBadgeKey = ValueKey<String>(
    'pack_hq_google_linked_badge',
  );
  static const Key leavePackButtonKey = ValueKey<String>(
    'pack_hq_leave_pack_button',
  );
  static const Key confirmLeaveButtonKey = ValueKey<String>(
    'pack_hq_confirm_leave_button',
  );
  static const Key deleteAccountButtonKey = ValueKey<String>(
    'pack_hq_delete_account_button',
  );
  static const Key confirmDeleteButtonKey = ValueKey<String>(
    'pack_hq_confirm_delete_button',
  );
  static const Key feedbackBannerKey = ValueKey<String>(
    'pack_hq_account_feedback_banner',
  );

  @override
  State<PackHqAccountCard> createState() => _PackHqAccountCardState();
}

class _PackHqAccountCardState extends State<PackHqAccountCard> {
  String? _feedbackMessage;
  bool _isFeedbackError = false;

  Future<void> _exitDemo() async {
    HapticFeedback.selectionClick();
    await widget.viewModel.exitDemoMode();
    if (mounted) widget.onSessionExited?.call();
  }

  Future<void> _linkGoogle() async {
    if (widget.viewModel.isAccountBusy) return;
    HapticFeedback.selectionClick();
    setState(() {
      _feedbackMessage = null;
      _isFeedbackError = false;
    });
    try {
      final result = await widget.viewModel.linkOrSignInWithGoogle();
      if (!mounted) return;
      switch (result) {
        case GoogleLinkLinkedCurrent(:final status):
          final label = (status.email?.isNotEmpty ?? false) ? status.email! : 'your Google account';
          setState(() {
            _feedbackMessage = '✓ Pack backed up to $label!';
            _isFeedbackError = false;
          });
        case GoogleLinkSignedInExisting(:final status):
          final label = (status.email?.isNotEmpty ?? false) ? status.email! : 'your Google account';
          setState(() {
            _feedbackMessage = '✓ Signed in to $label!';
            _isFeedbackError = false;
          });
        case GoogleLinkRequiresConfig(:final message):
          setState(() {
            _feedbackMessage = message;
            _isFeedbackError = true;
          });
        case GoogleLinkCancelled():
          break;
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _feedbackMessage = FeederViewModel.formatErrorMessage(e);
          _isFeedbackError = true;
        });
      }
    }
  }

  Future<bool> _showConfirmDialog({
    required String title,
    required String body,
    required String confirmLabel,
    required Key confirmKey,
    required bool destructive,
  }) async {
    final palette = context.snoopPalette;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          title,
          style: AppTheme.displayStyle(fontSize: 19, color: palette.inkPrimary),
        ),
        content: SingleChildScrollView(
          child: Text(
            body,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.inkPrimary,
              height: 1.35,
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: confirmKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: destructive ? palette.alertAccent : palette.hungryPrimary,
              foregroundColor: destructive ? const Color(0xFF1C1917) : palette.onHungryPrimary,
            ),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _leavePack() async {
    if (widget.viewModel.isAccountBusy) return;
    final petName = widget.viewModel.household?.petName ?? 'this pet';
    final isSitter = widget.viewModel.isSitterMode;
    final confirmed = await _showConfirmDialog(
      title: isSitter ? 'Leave Sitter Session?' : "Leave $petName's Pack?",
      body: isSitter
          ? 'This clears the temporary sitter pass from this device. '
              'You can rejoin anytime with a valid sitter link.'
          : 'If other members remain in this pack, they keep all meal & treat '
              'history. If you are the last member, the pack and its data will '
              'be permanently deleted.',
      confirmLabel: isSitter ? 'Leave Session' : 'Leave Pack',
      confirmKey: PackHqAccountCard.confirmLeaveButtonKey,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _feedbackMessage = null;
      _isFeedbackError = false;
    });
    try {
      await widget.viewModel.leaveActiveHousehold(rethrowOnError: true);
      if (mounted) widget.onSessionExited?.call();
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _feedbackMessage = FeederViewModel.formatErrorMessage(e);
          _isFeedbackError = true;
        });
      }
    }
  }

  Future<void> _deleteAccount() async {
    if (widget.viewModel.isAccountBusy) return;
    final confirmed = await _showConfirmDialog(
      title: 'Delete My Account & Data?',
      body: 'This permanently deletes your sign-in account, removes your device '
          'from push alerts, removes you from shared packs, deletes any packs '
          'where you are the sole member, and clears local reminders on this device.',
      confirmLabel: 'Delete Everything',
      confirmKey: PackHqAccountCard.confirmDeleteButtonKey,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _feedbackMessage = null;
      _isFeedbackError = false;
    });
    try {
      await widget.viewModel.deleteAccountAndData(rethrowOnError: true);
      if (mounted) widget.onSessionExited?.call();
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _feedbackMessage = FeederViewModel.formatErrorMessage(e);
          _isFeedbackError = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final vm = widget.viewModel;

    if (vm.isDemoMode) {
      return Container(
        key: PackHqAccountCard.demoCardKey,
        padding: const EdgeInsets.all(14),
        decoration: palette.comicCardDecoration(
          color: palette.hungrySurface,
          borderColor: palette.collarGold,
          borderRadius: 20,
          borderWidth: 2,
          shadowOffset: 3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '🧪 Local Demo Mode',
              style: AppTheme.displayStyle(
                fontSize: 15,
                color: palette.inkPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Demo logs stay on this device and never sync to a real household.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.inkMuted,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: PackHqAccountCard.exitDemoButtonKey,
              onPressed: _exitDemo,
              icon: const Icon(Icons.rocket_launch_outlined, size: 17),
              style: FilledButton.styleFrom(
                backgroundColor: palette.fedPrimary,
                foregroundColor: palette.onFedPrimary,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: palette.strongBorderColor, width: 2),
                ),
              ),
              label: Text(
                'Exit Demo & Start My Pack',
                style: AppTheme.displayStyle(
                  fontSize: 14,
                  color: palette.onFedPrimary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final status = vm.accountStatus;
    final isBusy = vm.isAccountBusy;
    final linkedLabel = (status.email?.isNotEmpty ?? false)
        ? status.email!
        : (status.displayName?.isNotEmpty ?? false)
            ? status.displayName!
            : 'Google Account Linked';

    return Container(
      key: PackHqAccountCard.cardKey,
      padding: const EdgeInsets.all(14),
      decoration: palette.comicCardDecoration(
        color: palette.cardSurface,
        borderRadius: 20,
        borderWidth: 2,
        shadowOffset: 3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '☁️ Back Up My Pack',
            style: AppTheme.displayStyle(
              fontSize: 15,
              color: palette.inkPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            status.isGoogleLinked
                ? 'Your pack is backed up so you can restore it on any device.'
                : 'Link Google so you never lose your pack history if you switch phones.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.inkMuted,
            ),
          ),
          const SizedBox(height: 10),
          if (status.isGoogleLinked)
            Container(
              key: PackHqAccountCard.googleLinkedBadgeKey,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: palette.comicCardDecoration(
                color: palette.fedSurface,
                borderColor: palette.fedPrimary,
                borderRadius: 12,
                borderWidth: 1.8,
                shadowOffset: 2,
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: palette.fedPrimary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      linkedLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: palette.inkPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            OutlinedButton.icon(
              key: PackHqAccountCard.googleSignInButtonKey,
              onPressed: isBusy ? null : _linkGoogle,
              icon: const Icon(Icons.login, size: 18),
              style: OutlinedButton.styleFrom(
                backgroundColor: palette.subtleSurface,
                minimumSize: const Size.fromHeight(46),
              ),
              label: Text(
                isBusy ? 'Connecting...' : 'Sign in with Google',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          const SizedBox(height: 6),
          Text(
            'Sign in with Apple coming in iOS v1.0',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: palette.inkMuted,
            ),
          ),
          if (_feedbackMessage != null) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              key: PackHqAccountCard.feedbackBannerKey,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: palette.comicCardDecoration(
                color: _isFeedbackError ? palette.alertSurface : palette.fedSurface,
                borderColor: _isFeedbackError ? palette.alertAccent : palette.fedPrimary,
                borderRadius: 12,
                borderWidth: 1.5,
                shadowOffset: 2,
              ),
              child: Text(
                _feedbackMessage!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.inkPrimary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Divider(
            height: 1,
            color: palette.borderColor.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              if (!vm.isSitterMode)
                OutlinedButton.icon(
                  key: PackHqAccountCard.leavePackButtonKey,
                  onPressed: isBusy ? null : _leavePack,
                  icon: const Icon(Icons.logout, size: 16),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(110, 44),
                  ),
                  label: const Text('Leave Pack'),
                ),
              OutlinedButton.icon(
                key: PackHqAccountCard.deleteAccountButtonKey,
                onPressed: isBusy ? null : _deleteAccount,
                icon: Icon(
                  Icons.delete_forever_outlined,
                  size: 16,
                  color: palette.alertAccent,
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(110, 44),
                  foregroundColor: palette.inkPrimary,
                  side: BorderSide(color: palette.alertAccent, width: 1.8),
                ),
                label: const Text('Delete My Account & Data'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
