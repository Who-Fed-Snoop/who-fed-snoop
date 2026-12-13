import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/repositories/household_state_policy.dart';
import '../../../../domain/models/deep_link_route.dart';
import '../../../core/app_theme.dart';
import '../../../core/snoop_mascot.dart';
import '../../feeder/view_models/feeder_view_model.dart';
import '../../feeder/widgets/home_widget_preview_card.dart';
import '../../settings/views/household_settings_sheet.dart';
import '../widgets/pack_hq_appearance_card.dart';
import '../widgets/pack_hq_header_and_form.dart';
import '../widgets/pack_hq_info_cards.dart';
import '../widgets/pack_hq_nfc_writer_card.dart';
import '../widgets/pack_hq_notifications_card.dart';
import '../widgets/scoop_holder_card.dart';

export '../widgets/pack_hq_appearance_card.dart' show PackHqAppearanceCard;
export '../widgets/pack_hq_header_and_form.dart' show PackHqHeaderCard, PackHqSetupFormCard;
export '../widgets/pack_hq_info_cards.dart'
    show PackHqSmartLinksSection, ScheduleAndTreatGoalCard, SmartPassCard;
export '../widgets/pack_hq_nfc_writer_card.dart' show PackHqNfcWriterCard;
export '../widgets/pack_hq_notifications_card.dart' show PackHqNotificationsCard;
export '../widgets/scoop_holder_card.dart' show CustomScoopHolderDialog, ScoopHolderCard;
export 'nfc_sticker_writer_sheet.dart' show NfcStickerWriterSheet;

/// Modal bottom sheet ("Pack HQ") allowing Keni or Ashley to configure meal schedules &
/// treat goals, switch theme appearance, choose device Scoop Holder, inspect SNOOP-CAM,
/// create/join a household, or copy Smart Links.
class OnboardingSheet extends StatefulWidget {
  const OnboardingSheet({super.key, required this.viewModel});

  final FeederViewModel viewModel;

  static const Key sheetKey = ValueKey<String>('onboarding_sheet');
  static const Key appearanceCardKey = PackHqAppearanceCard.cardKey;
  static const Key notificationsCardKey = PackHqNotificationsCard.cardKey;
  static const Key treatAlertsToggleKey = PackHqNotificationsCard.treatAlertsToggleKey;
  static const Key nfcWriterCardKey = PackHqNfcWriterCard.cardKey;
  static const Key openNfcWriterButtonKey = PackHqNfcWriterCard.programButtonKey;
  static const Key scoopHolderCardKey = ScoopHolderCard.cardKey;
  static const Key keniPersonaChipKey = ScoopHolderCard.keniChipKey;
  static const Key ashleyPersonaChipKey = ScoopHolderCard.ashleyChipKey;
  static const Key customPersonaChipKey = ScoopHolderCard.customChipKey;
  static const Key customPersonaButtonKey = ScoopHolderCard.customButtonKey;
  static const Key customPersonaDialogFieldKey = CustomScoopHolderDialog.fieldKey;
  static const Key customPersonaDialogSaveKey = CustomScoopHolderDialog.saveKey;
  static const Key simulatePartnerButtonKey = ScoopHolderCard.simulatePartnerButtonKey;
  static const Key scheduleSettingsCardKey = ScheduleAndTreatGoalCard.defaultCardKey;
  static const Key openScheduleSettingsButtonKey = ScheduleAndTreatGoalCard.defaultButtonKey;
  static const Key nameFieldKey = PackHqSetupFormCard.nameFieldKey;
  static const Key codeFieldKey = PackHqSetupFormCard.codeFieldKey;
  static const Key petNameFieldKey = PackHqSetupFormCard.petNameFieldKey;
  static const Key submitButtonKey = PackHqSetupFormCard.submitButtonKey;
  static const Key errorBannerKey = PackHqSetupFormCard.errorBannerKey;
  static const Key scoopHolderErrorBannerKey = ScoopHolderCard.errorBannerKey;
  static const Key smartLinkCopiedBannerKey = PackHqSmartLinksSection.copiedBannerKey;

  /// Maximum member display name length matching `firestore.rules` (`1..50`).
  static const int maxMemberNameLength = PackHqSetupFormCard.maxMemberNameLength;

  /// Maximum pet display name length matching `firestore.rules` (`1..40`).
  static const int maxPetNameLength = PackHqSetupFormCard.maxPetNameLength;

  /// Standard household join code length (`6` uppercase alphanumeric chars).
  static const int joinCodeLength = PackHqSetupFormCard.joinCodeLength;

  @override
  State<OnboardingSheet> createState() => _OnboardingSheetState();
}

class _OnboardingSheetState extends State<OnboardingSheet> {
  bool _isJoinMode = true;
  bool _isSubmitting = false;
  bool _didPop = false;
  bool _isOpeningSettings = false;
  String? _localError;
  String? _scoopHolderError;
  String? _copiedLinkMessage;

  late final TextEditingController _nameController;
  late final TextEditingController _petNameController;
  late final TextEditingController _codeController;

  @override
  void initState() {
    super.initState();
    final vm = widget.viewModel;
    _nameController = TextEditingController(
      text: HouseholdStatePolicy.sanitizeName(
        vm.currentMemberName,
        fallback: 'Keni',
        maxLength: OnboardingSheet.maxMemberNameLength,
      ),
    );
    _petNameController = TextEditingController(
      text: HouseholdStatePolicy.sanitizeName(
        vm.household?.petName ?? '',
        fallback: 'Snoop',
        maxLength: OnboardingSheet.maxPetNameLength,
      ),
    );
    _codeController = TextEditingController(
      text: HouseholdStatePolicy.sanitizeName(
        vm.household?.joinCode ?? '',
        fallback: 'SNOOP4',
        maxLength: OnboardingSheet.joinCodeLength,
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _petNameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _selectScoopHolder({
    required String uid,
    required String name,
  }) async {
    if (_isSubmitting || _didPop) return;
    setState(() => _scoopHolderError = null);
    try {
      await widget.viewModel.switchActiveMember(
        uid: uid,
        name: name,
        rethrowOnError: true,
      );
      if (!mounted) return;
      _nameController.text = HouseholdStatePolicy.sanitizeName(
        widget.viewModel.currentMemberName,
        fallback: 'Member',
        maxLength: OnboardingSheet.maxMemberNameLength,
      );
    } on Object catch (e) {
      if (mounted && !_didPop) {
        setState(() => _scoopHolderError = FeederViewModel.formatErrorMessage(e));
      }
    }
  }

  Future<void> _simulatePartner() async {
    if (_isSubmitting || _didPop) return;
    setState(() => _scoopHolderError = null);
    try {
      await widget.viewModel.simulatePartnerFeed(rethrowOnError: true);
    } on Object catch (e) {
      if (mounted && !_didPop) {
        setState(() => _scoopHolderError = FeederViewModel.formatErrorMessage(e));
      }
    }
  }

  Future<void> _openCustomScoopHolderDialog() async {
    if (_isSubmitting || _didPop) return;
    final current = widget.viewModel.currentMemberName.trim();
    final initialText = (current == 'Keni' || current == 'Ashley') ? '' : current;

    final chosenName = await showDialog<String>(
      context: context,
      builder: (_) => CustomScoopHolderDialog(
        initialName: initialText,
        maxMemberNameLength: OnboardingSheet.maxMemberNameLength,
      ),
    );

    if (chosenName == null || !mounted) return;
    final uid = HouseholdStatePolicy.resolveInMemoryUidForName(chosenName);
    await _selectScoopHolder(uid: uid, name: chosenName);
  }

  Future<void> _openScheduleSettings(
    BuildContext context,
    String petName,
  ) async {
    if (_isOpeningSettings || _isSubmitting || _didPop) return;
    _isOpeningSettings = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => HouseholdSettingsSheet(
          petName: petName,
          initialSchedule: widget.viewModel.schedule,
          initialDailyTreatLimit: widget.viewModel.dailyTreatLimit,
          todayLoggedWindowIds: widget.viewModel.todayLoggedWindowIds,
          onSave: (schedule, dailyTreatLimit) => widget.viewModel.updateHouseholdSettings(
            schedule: schedule,
            dailyTreatLimit: dailyTreatLimit,
            rethrowOnError: true,
          ),
        ),
      );
    } finally {
      _isOpeningSettings = false;
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting || _didPop) return;

    final trimmedName = _nameController.text.trim();
    final trimmedCode = _codeController.text.trim().toUpperCase();
    final trimmedPet = _petNameController.text.trim();
    final validationError = PackHqSetupFormCard.validate(
      isJoinMode: _isJoinMode,
      trimmedName: trimmedName,
      trimmedCode: trimmedCode,
      trimmedPet: trimmedPet,
    );
    if (validationError != null) {
      setState(() => _localError = validationError);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _localError = null;
    });

    try {
      if (_isJoinMode) {
        await widget.viewModel.joinHousehold(
          joinCode: trimmedCode,
          memberName: trimmedName,
        );
      } else {
        await widget.viewModel.createNewHousehold(
          memberName: trimmedName,
          petName: trimmedPet,
        );
      }
      if (mounted && !_didPop) {
        _didPop = true;
        Navigator.of(context).pop();
      }
    } on Object catch (e) {
      if (mounted && !_didPop) {
        setState(() => _localError = FeederViewModel.formatErrorMessage(e));
      }
    } finally {
      if (mounted && !_didPop) {
        setState(() => _isSubmitting = false);
      } else {
        _isSubmitting = false;
      }
    }
  }

  Future<void> _copyLink(String label, Uri uri) async {
    HapticFeedback.selectionClick();
    try {
      await Clipboard.setData(ClipboardData(text: uri.toString()));
      if (mounted) {
        setState(() => _copiedLinkMessage = '✓ Copied $label!');
      }
    } on Object catch (e) {
      if (mounted) {
        setState(
          () => _copiedLinkMessage =
              'Could not copy $label: ${FeederViewModel.formatErrorMessage(e)}',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final household = widget.viewModel.household;
        final rawPetName = household?.petName.trim() ?? '';
        final petName = rawPetName.isEmpty ? 'Snoop' : rawPetName;
        final joinCode = household?.joinCode ?? 'SNOOP4';

        return Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: MediaQuery.sizeOf(context).height * 0.92,
            ),
            child: Container(
              key: OnboardingSheet.sheetKey,
              decoration: BoxDecoration(
                color: palette.pageBackground,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border(
                  top: BorderSide(color: palette.borderColor, width: 3),
                  left: BorderSide(color: palette.borderColor, width: 3),
                  right: BorderSide(color: palette.borderColor, width: 3),
                ),
              ),
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 12,
                bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Center(
                      child: Container(
                        width: 52,
                        height: 6,
                        decoration: BoxDecoration(
                          color: palette.dragHandleColor,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    PackHqHeaderCard(petName: petName, joinCode: joinCode),
                    const SizedBox(height: 14),
                    ScoopHolderCard(
                      viewModel: widget.viewModel,
                      enabled: !_isSubmitting,
                      errorMessage: _scoopHolderError,
                      onSelectMember: _selectScoopHolder,
                      onCustomName: _openCustomScoopHolderDialog,
                      onSimulatePartner: _simulatePartner,
                    ),
                    const SizedBox(height: 14),
                    ScheduleAndTreatGoalCard(
                      cardKey: OnboardingSheet.scheduleSettingsCardKey,
                      buttonKey: OnboardingSheet.openScheduleSettingsButtonKey,
                      schedule: widget.viewModel.schedule,
                      dailyTreatLimit: widget.viewModel.dailyTreatLimit,
                      enabled: !_isSubmitting,
                      onConfigure: () => _openScheduleSettings(context, petName),
                    ),
                    const SizedBox(height: 16),
                    PackHqSetupFormCard(
                      isJoinMode: _isJoinMode,
                      isSubmitting: _isSubmitting,
                      localError: _localError,
                      nameController: _nameController,
                      codeController: _codeController,
                      petNameController: _petNameController,
                      onModeChanged: (isJoin) => setState(() {
                        _isJoinMode = isJoin;
                        _localError = null;
                      }),
                      onSubmit: _submit,
                    ),
                    const SizedBox(height: 16),
                    const PackHqAppearanceCard(),
                    const SizedBox(height: 14),
                    PackHqNotificationsCard(viewModel: widget.viewModel),
                    const SizedBox(height: 14),
                    PackHqNfcWriterCard(viewModel: widget.viewModel),
                    if (widget.viewModel.widgetSnapshot != null) ...<Widget>[
                      const SizedBox(height: 14),
                      HomeWidgetPreviewCard(
                        snapshot: widget.viewModel.widgetSnapshot,
                        isLoggingMeal: widget.viewModel.isLoggingMeal,
                        onTapFeed: () => widget.viewModel.markPetFed(),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const SnoopTraitBadges(),
                    const SizedBox(height: 18),
                    PackHqSmartLinksSection(
                      joinUri: WhofedsnoopDeepLink.buildJoinUri(joinCode),
                      sitterUri: WhofedsnoopDeepLink.buildSitterPassUri(joinCode),
                      copiedBannerMessage: _copiedLinkMessage,
                      onCopyLink: _copyLink,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
