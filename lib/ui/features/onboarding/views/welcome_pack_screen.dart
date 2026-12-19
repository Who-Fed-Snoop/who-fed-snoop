import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/services/auth_account_service.dart';
import '../../../../domain/models/pet_avatar.dart';
import '../../../core/app_theme.dart';
import '../../feeder/view_models/feeder_view_model.dart';
import '../widgets/welcome_pack_form_card.dart';

export '../widgets/welcome_pack_form_card.dart' show WelcomePackFormCard, WelcomePackMode;

/// Neo-Brutalist first-run "Welcome to Pack HQ" screen shown when no household
/// session is active. Defers Firebase Auth until the user creates/joins a pack
/// or restores with Google, while offering zero-auth local Demo Mode.
class WelcomePackScreen extends StatefulWidget {
  const WelcomePackScreen({
    super.key,
    required this.viewModel,
    this.onRetryBootstrap,
  });

  final FeederViewModel viewModel;
  final VoidCallback? onRetryBootstrap;

  static const Key screenKey = ValueKey<String>('welcome_pack_screen');
  static const Key bootstrapErrorBannerKey = ValueKey<String>(
    'welcome_bootstrap_error_banner',
  );
  static const Key retryBootstrapButtonKey = ValueKey<String>(
    'welcome_retry_bootstrap_button',
  );
  static const Key errorTryDemoButtonKey = ValueKey<String>(
    'welcome_error_try_demo_button',
  );
  static const Key googleRestoreButtonKey = ValueKey<String>(
    'welcome_google_restore_button',
  );
  static const Key tryDemoButtonKey = ValueKey<String>(
    'welcome_try_demo_button',
  );
  static const Key actionFeedbackBannerKey = ValueKey<String>(
    'welcome_action_feedback_banner',
  );

  static const Key modeStartTabKey = WelcomePackFormCard.modeStartTabKey;
  static const Key modeJoinTabKey = WelcomePackFormCard.modeJoinTabKey;
  static const Key memberNameFieldKey = WelcomePackFormCard.memberNameFieldKey;
  static const Key petNameFieldKey = WelcomePackFormCard.petNameFieldKey;
  static const Key joinCodeFieldKey = WelcomePackFormCard.joinCodeFieldKey;
  static const Key submitButtonKey = WelcomePackFormCard.submitButtonKey;
  static const Key formErrorBannerKey = WelcomePackFormCard.errorBannerKey;

  @override
  State<WelcomePackScreen> createState() => _WelcomePackScreenState();
}

class _WelcomePackScreenState extends State<WelcomePackScreen> {
  WelcomePackMode _mode = WelcomePackMode.startPack;
  PetAvatar _selectedAvatar = PetAvatar.doodle;
  bool _isSubmitting = false;
  String? _formError;
  String? _actionFeedback;

  final TextEditingController _memberNameController = TextEditingController();
  final TextEditingController _petNameController = TextEditingController();
  final TextEditingController _joinCodeController = TextEditingController();

  @override
  void dispose() {
    _memberNameController.dispose();
    _petNameController.dispose();
    _joinCodeController.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (_isSubmitting) return;
    final memberName = _memberNameController.text.trim();
    final petName = _petNameController.text.trim();
    final joinCode = _joinCodeController.text.trim().toUpperCase();
    final validationError = WelcomePackFormCard.validate(
      mode: _mode,
      memberName: memberName,
      petName: petName,
      joinCode: joinCode,
    );
    if (validationError != null) {
      setState(() => _formError = validationError);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _isSubmitting = true;
      _formError = null;
      _actionFeedback = null;
    });
    try {
      if (_mode == WelcomePackMode.startPack) {
        await widget.viewModel.createNewHousehold(
          memberName: memberName,
          petName: petName,
          petAvatar: _selectedAvatar,
        );
      } else {
        await widget.viewModel.joinHousehold(
          joinCode: joinCode,
          memberName: memberName,
        );
      }
    } on Object catch (e) {
      if (mounted) setState(() => _formError = FeederViewModel.formatErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _restoreWithGoogle() async {
    if (_isSubmitting || widget.viewModel.isAccountBusy) return;
    HapticFeedback.selectionClick();
    setState(() {
      _formError = null;
      _actionFeedback = null;
    });
    final result = await widget.viewModel.linkOrSignInWithGoogle();
    if (!mounted) return;
    switch (result) {
      case GoogleLinkRequiresConfig(:final message):
        setState(() => _actionFeedback = message);
      case GoogleLinkCancelled():
        break;
      case GoogleLinkLinkedCurrent():
      case GoogleLinkSignedInExisting():
        setState(() => _actionFeedback = widget.viewModel.errorMessage);
    }
  }

  Future<void> _enterDemoMode() async {
    if (_isSubmitting) return;
    HapticFeedback.selectionClick();
    await widget.viewModel.enterDemoMode();
  }

  void _retryBootstrap() {
    HapticFeedback.selectionClick();
    final override = widget.onRetryBootstrap;
    if (override != null) {
      override();
      return;
    }
    widget.viewModel.retryHouseholdSubscription();
    if (mounted && widget.viewModel.household == null && widget.viewModel.isWelcomeMode) {
      setState(
        () => _actionFeedback = 'Check your connection and retry, or try Snoop Demo Mode offline.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final isCompactHeight = MediaQuery.sizeOf(context).height < 680;
    final stickerSize = isCompactHeight ? 84.0 : 108.0;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final bootstrapError = widget.viewModel.bootstrapError;
        final isBusy = _isSubmitting || widget.viewModel.isAccountBusy;
        final feedback = _actionFeedback ?? widget.viewModel.errorMessage;
        return Scaffold(
          key: WelcomePackScreen.screenKey,
          backgroundColor: palette.pageBackground,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: isCompactHeight ? 12 : 22,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Center(
                        child: Container(
                          width: stickerSize,
                          height: stickerSize,
                          padding: const EdgeInsets.all(6),
                          decoration: palette.comicCardDecoration(
                            color: palette.cardSurface,
                            borderRadius: 28,
                            borderWidth: 2.5,
                            shadowOffset: 4,
                          ),
                          child: Image.asset(
                            'assets/art/snoop/snoop_pack_hq.webp',
                            fit: BoxFit.contain,
                            semanticLabel: 'Cheerful Snoop waving hello at Pack HQ',
                            errorBuilder: (_, __, ___) => Icon(
                              Icons.pets,
                              size: stickerSize * 0.5,
                              color: palette.hungryPrimary,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: isCompactHeight ? 10 : 14),
                      Text(
                        'Who Fed Snoop?',
                        textAlign: TextAlign.center,
                        style: AppTheme.displayStyle(
                          fontSize: isCompactHeight ? 28 : 34,
                          color: palette.inkPrimary,
                          letterSpacing: -0.4,
                          height: 1.05,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '1-tap meal & treat tracking for your pack — so nobody gets double-fed.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: isCompactHeight ? 13 : 14,
                          fontWeight: FontWeight.w600,
                          color: palette.inkMuted,
                          height: 1.3,
                        ),
                      ),
                      if (bootstrapError != null) ...<Widget>[
                        const SizedBox(height: 14),
                        _BootstrapErrorBanner(
                          message: bootstrapError,
                          enabled: !isBusy,
                          onRetry: _retryBootstrap,
                          onTryDemo: _enterDemoMode,
                        ),
                      ],
                      SizedBox(height: isCompactHeight ? 12 : 16),
                      WelcomePackFormCard(
                        mode: _mode,
                        selectedAvatar: _selectedAvatar,
                        isSubmitting: _isSubmitting,
                        errorMessage: _formError,
                        memberNameController: _memberNameController,
                        petNameController: _petNameController,
                        joinCodeController: _joinCodeController,
                        onModeChanged: (nextMode) => setState(() {
                          _mode = nextMode;
                          _formError = null;
                        }),
                        onAvatarSelected: (avatar) => setState(() => _selectedAvatar = avatar),
                        onSubmit: _submitForm,
                      ),
                      if (feedback != null && feedback.trim().isNotEmpty) ...<Widget>[
                        const SizedBox(height: 12),
                        Container(
                          key: WelcomePackScreen.actionFeedbackBannerKey,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: palette.comicCardDecoration(
                            color: palette.alertSurface,
                            borderColor: palette.alertAccent,
                            borderRadius: 12,
                            borderWidth: 1.8,
                            shadowOffset: 2,
                          ),
                          child: Text(
                            feedback,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: palette.inkPrimary,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: WelcomePackScreen.googleRestoreButtonKey,
                        onPressed: isBusy ? null : _restoreWithGoogle,
                        icon: const Icon(
                          Icons.cloud_download_outlined,
                          size: 18,
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: palette.cardSurface,
                          foregroundColor: palette.inkPrimary,
                          minimumSize: const Size.fromHeight(48),
                          side: BorderSide(
                            color: palette.borderColor,
                            width: 2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        label: Text(
                          widget.viewModel.isAccountBusy
                              ? 'Connecting Google...'
                              : 'Restore via Google Sign-In',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: WelcomePackScreen.tryDemoButtonKey,
                        onPressed: isBusy ? null : _enterDemoMode,
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: palette.collarGold.withValues(
                            alpha: palette.isDark ? 0.22 : 0.35,
                          ),
                          foregroundColor: palette.inkPrimary,
                          minimumSize: const Size.fromHeight(48),
                          side: BorderSide(
                            color: palette.strongBorderColor,
                            width: 2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        label: Text(
                          'Try Snoop Demo Mode',
                          style: AppTheme.displayStyle(
                            fontSize: 14.5,
                            color: palette.inkPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BootstrapErrorBanner extends StatelessWidget {
  const _BootstrapErrorBanner({
    required this.message,
    required this.enabled,
    required this.onRetry,
    required this.onTryDemo,
  });

  final String message;
  final bool enabled;
  final VoidCallback onRetry;
  final VoidCallback onTryDemo;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return Container(
      key: WelcomePackScreen.bootstrapErrorBannerKey,
      padding: const EdgeInsets.all(12),
      decoration: palette.comicCardDecoration(
        color: palette.alertSurface,
        borderColor: palette.alertAccent,
        borderRadius: 16,
        borderWidth: 2,
        shadowOffset: 3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                Icons.cloud_off_outlined,
                size: 20,
                color: palette.inkPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Cloud sync unavailable',
                      style: AppTheme.displayStyle(
                        fontSize: 14,
                        color: palette.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: palette.inkPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                key: WelcomePackScreen.retryBootstrapButtonKey,
                onPressed: enabled ? onRetry : null,
                icon: const Icon(Icons.refresh, size: 16),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.hungryPrimary,
                  foregroundColor: palette.onHungryPrimary,
                  minimumSize: const Size(88, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                label: const Text('Retry'),
              ),
              OutlinedButton.icon(
                key: WelcomePackScreen.errorTryDemoButtonKey,
                onPressed: enabled ? onTryDemo : null,
                icon: const Icon(Icons.pets, size: 16),
                style: OutlinedButton.styleFrom(
                  backgroundColor: palette.cardSurface,
                  foregroundColor: palette.inkPrimary,
                  minimumSize: const Size(88, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                label: const Text('Try Demo Mode'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
