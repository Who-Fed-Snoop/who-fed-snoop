import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../domain/models/deep_link_route.dart';
import '../../../core/app_theme.dart';
import '../../feeder/view_models/feeder_view_model.dart';
import 'pack_hq_info_cards.dart';

/// Selectable expiry preset for revocable Dog Sitter guest passes.
enum SitterPassExpiryOption {
  hours24('24h', '24h', Duration(hours: 24)),
  days3('3d', '3 days', Duration(days: 3)),
  days7('7d', '7 days', Duration(days: 7)),
  never('none', 'No expiry', null);

  const SitterPassExpiryOption(this.id, this.label, this.duration);

  final String id;
  final String label;
  final Duration? duration;
}

/// Pack HQ card for household members to create, copy, rotate, and revoke a
/// scoped 12-char `/s/{sitterToken}` Dog Sitter pass.
class PackHqSitterPassCard extends StatefulWidget {
  const PackHqSitterPassCard({super.key, required this.viewModel});

  final FeederViewModel viewModel;

  static const Key cardKey = ValueKey<String>('pack_hq_sitter_pass_card');
  static const Key createButtonKey = ValueKey<String>(
    'sitter_pass_create_button',
  );
  static const Key copyPassCardKey = ValueKey<String>('sitter_pass_copy_card');
  static const Key copiedBannerKey = ValueKey<String>(
    'sitter_pass_copied_banner',
  );
  static const Key rotateButtonKey = ValueKey<String>(
    'sitter_pass_rotate_button',
  );
  static const Key revokeButtonKey = ValueKey<String>(
    'sitter_pass_revoke_button',
  );
  static const Key confirmRevokeButtonKey = ValueKey<String>(
    'sitter_pass_confirm_revoke_button',
  );
  static const Key errorBannerKey = ValueKey<String>(
    'sitter_pass_error_banner',
  );
  static Key expiryChipKey(String id) => ValueKey<String>('sitter_pass_expiry_$id');

  @override
  State<PackHqSitterPassCard> createState() => _PackHqSitterPassCardState();
}

class _PackHqSitterPassCardState extends State<PackHqSitterPassCard> {
  SitterPassExpiryOption _selectedExpiry = SitterPassExpiryOption.days3;
  String? _copiedMessage;
  String? _errorMessage;

  Future<void> _createOrRotate() async {
    if (widget.viewModel.isManagingSitterPass) return;
    HapticFeedback.selectionClick();
    setState(() {
      _errorMessage = null;
      _copiedMessage = null;
    });
    try {
      await widget.viewModel.createOrRotateSitterPass(
        expiresIn: _selectedExpiry.duration,
        rethrowOnError: true,
      );
    } on Object catch (e) {
      if (mounted) setState(() => _errorMessage = FeederViewModel.formatErrorMessage(e));
    }
  }

  Future<void> _copyPassUri(Uri uri) async {
    HapticFeedback.selectionClick();
    try {
      await Clipboard.setData(ClipboardData(text: uri.toString()));
      if (mounted) {
        setState(() {
          _errorMessage = null;
          _copiedMessage = '✓ Copied Dog Sitter Pass link!';
        });
      }
    } on Object catch (e) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Could not copy link: ${FeederViewModel.formatErrorMessage(e)}',
        );
      }
    }
  }

  Future<void> _confirmAndRevoke() async {
    if (widget.viewModel.isManagingSitterPass) return;
    final palette = context.snoopPalette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'Revoke Sitter Pass?',
          style: AppTheme.displayStyle(fontSize: 19, color: palette.inkPrimary),
        ),
        content: Text(
          'The current link will stop working immediately and any active dog '
          'sitters will lose access to this pack.',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: palette.inkPrimary,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: PackHqSitterPassCard.confirmRevokeButtonKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: palette.alertAccent,
              foregroundColor: const Color(0xFF1C1917),
            ),
            child: const Text('Revoke Pass'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    HapticFeedback.selectionClick();
    setState(() {
      _errorMessage = null;
      _copiedMessage = null;
    });
    try {
      await widget.viewModel.revokeSitterPass(rethrowOnError: true);
    } on Object catch (e) {
      if (mounted) setState(() => _errorMessage = FeederViewModel.formatErrorMessage(e));
    }
  }

  static String _formatExpiry(DateTime? expiresAt, DateTime now) {
    if (expiresAt == null) return 'No expiry — revoke anytime';
    if (!now.isBefore(expiresAt)) return 'Expired — rotate to issue a new link';
    final local = expiresAt.toLocal();
    return 'Expires ${local.month}/${local.day} at ${FeederViewModel.formatTimeOfDay(local)}';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final pass = widget.viewModel.activeSitterPass;
    final isBusy = widget.viewModel.isManagingSitterPass;
    final now = widget.viewModel.currentNow;
    final isExpired = pass != null && pass.isExpiredAt(now);
    final passUri = pass != null ? WhofedsnoopDeepLink.buildSitterPassUri(pass.token) : null;

    return Container(
      key: PackHqSitterPassCard.cardKey,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: palette.comicCardDecoration(
        color: palette.cardSurface,
        borderRadius: 20,
        borderWidth: 2,
        shadowOffset: 3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                '🐕 Dog Sitter Pass',
                style: AppTheme.displayStyle(
                  fontSize: 15,
                  color: palette.inkPrimary,
                ),
              ),
              if (pass != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: palette.comicPillDecoration(
                    color: isExpired ? palette.alertSurface : palette.fedSurface,
                    borderColor: isExpired ? palette.alertAccent : palette.fedPrimary,
                    borderWidth: 1.4,
                  ),
                  child: Text(
                    isExpired ? 'EXPIRED' : 'ACTIVE',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: isExpired ? palette.inkPrimary : palette.fedPrimary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            pass == null
                ? 'Generate a revocable link so a sitter can log meals & treats '
                    'without editing your schedule or seeing your invite code.'
                : _formatExpiry(pass.expiresAt, now),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isExpired ? palette.hungryPrimary : palette.inkMuted,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: SitterPassExpiryOption.values
                .map(
                  (option) => ChoiceChip(
                    key: PackHqSitterPassCard.expiryChipKey(option.id),
                    label: Text(option.label),
                    selected: _selectedExpiry == option,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: isBusy ? null : (_) => setState(() => _selectedExpiry = option),
                  ),
                )
                .toList(growable: false),
          ),
          const SizedBox(height: 10),
          if (passUri == null)
            FilledButton.icon(
              key: PackHqSitterPassCard.createButtonKey,
              onPressed: isBusy ? null : _createOrRotate,
              icon: const Icon(Icons.link, size: 18),
              style: FilledButton.styleFrom(
                backgroundColor: palette.collarGold,
                foregroundColor: palette.onCollarGold,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: palette.strongBorderColor, width: 2),
                ),
              ),
              label: Text(
                isBusy ? 'Creating Pass...' : 'Create Sitter Pass',
                style: AppTheme.displayStyle(
                  fontSize: 14,
                  color: palette.onCollarGold,
                ),
              ),
            )
          else ...<Widget>[
            SmartPassCard(
              key: PackHqSitterPassCard.copyPassCardKey,
              icon: Icons.badge_outlined,
              badgeLabel: 'VIP SITTER',
              badgeColor: palette.skyAccent.withValues(
                alpha: palette.isDark ? 0.25 : 0.2,
              ),
              accentColor: palette.inkPrimary,
              title: 'Copy Sitter Pass Link',
              subtitle: passUri.toString(),
              onTap: () => _copyPassUri(passUri),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton.icon(
                  key: PackHqSitterPassCard.rotateButtonKey,
                  onPressed: isBusy ? null : _createOrRotate,
                  icon: const Icon(Icons.autorenew, size: 16),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(110, 44),
                    backgroundColor: palette.collarGold.withValues(
                      alpha: palette.isDark ? 0.22 : 0.28,
                    ),
                  ),
                  label: Text(isBusy ? 'Working...' : 'Rotate Pass'),
                ),
                OutlinedButton.icon(
                  key: PackHqSitterPassCard.revokeButtonKey,
                  onPressed: isBusy ? null : _confirmAndRevoke,
                  icon: Icon(Icons.block, size: 16, color: palette.alertAccent),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(110, 44),
                    foregroundColor: palette.inkPrimary,
                    side: BorderSide(color: palette.alertAccent, width: 1.8),
                  ),
                  label: const Text('Revoke Pass'),
                ),
              ],
            ),
          ],
          if (_copiedMessage != null)
            _StatusChip(
              key: PackHqSitterPassCard.copiedBannerKey,
              text: _copiedMessage!,
              fill: palette.fedSurface,
              border: palette.fedPrimary,
              weight: FontWeight.w800,
            ),
          if (_errorMessage != null)
            _StatusChip(
              key: PackHqSitterPassCard.errorBannerKey,
              text: _errorMessage!,
              fill: palette.alertSurface,
              border: palette.alertAccent,
              weight: FontWeight.w700,
            ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    super.key,
    required this.text,
    required this.fill,
    required this.border,
    required this.weight,
  });

  final String text;
  final Color fill;
  final Color border;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: palette.comicCardDecoration(
          color: fill,
          borderColor: border,
          borderRadius: 12,
          borderWidth: 1.5,
          shadowOffset: 2,
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: weight,
            color: palette.inkPrimary,
          ),
        ),
      ),
    );
  }
}

/// Banner shown inside Pack HQ while the active user is connected via a temporary Sitter Pass.
class PackHqSitterModeBanner extends StatelessWidget {
  const PackHqSitterModeBanner({
    super.key,
    required this.careNotes,
    required this.isBusy,
    required this.onLeaveSession,
  });

  final String? careNotes;
  final bool isBusy;
  final VoidCallback onLeaveSession;

  static const Key bannerKey = ValueKey<String>('pack_hq_sitter_mode_banner');
  static const Key leaveButtonKey = ValueKey<String>(
    'pack_hq_leave_sitter_button',
  );

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final trimmedNotes = careNotes?.trim() ?? '';
    return Container(
      key: bannerKey,
      padding: const EdgeInsets.all(14),
      decoration: palette.comicCardDecoration(
        color: palette.skyAccent.withValues(alpha: palette.isDark ? 0.2 : 0.16),
        borderColor: palette.borderColor,
        borderRadius: 20,
        borderWidth: 2,
        shadowOffset: 3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.badge_outlined, color: palette.inkPrimary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Dog Sitter Pass Active',
                  style: AppTheme.displayStyle(
                    fontSize: 15.5,
                    color: palette.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'You can log meals & treats and undo your own entries for 10 minutes. '
            'Schedule, invite codes, and NFC settings stay locked for pack members.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.inkPrimary,
            ),
          ),
          if (trimmedNotes.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: palette.comicCardDecoration(
                color: palette.cardSurface,
                borderRadius: 12,
                borderWidth: 1.5,
                shadowOffset: 2,
              ),
              child: Text(
                'Care Notes: $trimmedNotes',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.inkPrimary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: leaveButtonKey,
            onPressed: isBusy ? null : onLeaveSession,
            icon: const Icon(Icons.logout, size: 16),
            style: OutlinedButton.styleFrom(
              backgroundColor: palette.cardSurface,
              minimumSize: const Size.fromHeight(44),
            ),
            label: Text(isBusy ? 'Leaving...' : 'Leave Sitter Session'),
          ),
        ],
      ),
    );
  }
}
