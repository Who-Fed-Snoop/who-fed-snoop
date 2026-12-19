import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/repositories/household_repository.dart';
import '../../../../domain/models/household.dart';
import '../../../core/app_theme.dart';
import '../../feeder/view_models/feeder_view_model.dart';

/// Pack HQ card allowing the user to bind this phone's Scoop Holder persona
/// (Keni, Ashley, or a custom/sitter name) and simulate a partner tap in demo mode.
class ScoopHolderCard extends StatelessWidget {
  const ScoopHolderCard({
    super.key,
    required this.viewModel,
    required this.enabled,
    this.errorMessage,
    required this.onSelectMember,
    required this.onCustomName,
    this.onSimulatePartner,
  });

  final FeederViewModel viewModel;
  final bool enabled;
  final String? errorMessage;
  final Future<void> Function({required String uid, required String name}) onSelectMember;
  final VoidCallback onCustomName;
  final VoidCallback? onSimulatePartner;

  static const Key cardKey = ValueKey<String>('pack_hq_scoop_holder_card');
  static const Key keniChipKey = ValueKey<String>('pack_hq_keni_chip');
  static const Key ashleyChipKey = ValueKey<String>('pack_hq_ashley_chip');
  static const Key customChipKey = ValueKey<String>(
    'active_custom_persona_chip',
  );
  static const Key customButtonKey = ValueKey<String>(
    'pack_hq_custom_persona_button',
  );
  static const Key simulatePartnerButtonKey = ValueKey<String>(
    'simulate_partner_button',
  );
  static const Key errorBannerKey = ValueKey<String>(
    'scoop_holder_error_banner',
  );

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final household = viewModel.household;
    final isClassic = household?.isClassicSnoopHousehold ?? false;
    final members = _sortedMembers(household);
    final normalizedName = viewModel.currentMemberName.trim().toLowerCase();
    final isKeni = normalizedName == 'keni';
    final isAshley = normalizedName == 'ashley';
    final isInMemberChips = isClassic
        ? (isKeni || isAshley)
        : members.any(
            (m) =>
                m.uid == viewModel.currentMemberUid ||
                m.name.trim().toLowerCase() == normalizedName,
          );
    final partnerName = _partnerLabel(
      isClassic: isClassic,
      isKeni: isKeni,
      members: members,
    );
    final isInteractive = enabled && !viewModel.isSwitchingMember;

    return Container(
      key: cardKey,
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
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                '🥣 Scoop Holder (This Phone)',
                style: AppTheme.displayStyle(
                  fontSize: 15,
                  color: palette.inkPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: palette.comicPillDecoration(
                  color: palette.fedSurface,
                  borderWidth: 1.5,
                ),
                child: Text(
                  viewModel.isSwitchingMember
                      ? 'Saving...'
                      : 'Bound: ${viewModel.currentMemberName}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: palette.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Remembered across restarts, Home Widget taps & NFC scans.',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: palette.inkMuted,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (isClassic) ...<Widget>[
                ChoiceChip(
                  key: keniChipKey,
                  label: const Text('Keni'),
                  selected: isKeni,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: isInteractive
                      ? (_) {
                          HapticFeedback.selectionClick();
                          onSelectMember(
                            uid: InMemoryHouseholdRepository.keniUid,
                            name: 'Keni',
                          );
                        }
                      : null,
                ),
                ChoiceChip(
                  key: ashleyChipKey,
                  label: const Text('Ashley'),
                  selected: isAshley,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: isInteractive
                      ? (_) {
                          HapticFeedback.selectionClick();
                          onSelectMember(
                            uid: InMemoryHouseholdRepository.ashleyUid,
                            name: 'Ashley',
                          );
                        }
                      : null,
                ),
              ] else
                for (final member in members)
                  ChoiceChip(
                    key: ValueKey<String>('pack_hq_member_chip_${member.uid}'),
                    label: Text(member.name),
                    selected: member.uid == viewModel.currentMemberUid ||
                        member.name.trim().toLowerCase() == normalizedName,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: isInteractive
                        ? (_) {
                            HapticFeedback.selectionClick();
                            onSelectMember(uid: member.uid, name: member.name);
                          }
                        : null,
                  ),
              if (!isInMemberChips)
                ChoiceChip(
                  key: customChipKey,
                  label: Text(
                    viewModel.isSitterMode ? '🐾 Dog Sitter' : viewModel.currentMemberName,
                  ),
                  selected: true,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (_) {},
                ),
              ActionChip(
                key: customButtonKey,
                avatar: Icon(
                  Icons.edit_outlined,
                  size: 14,
                  color: palette.inkPrimary,
                ),
                label: const Text('Custom'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onPressed: isInteractive ? onCustomName : null,
              ),
            ],
          ),
          if (errorMessage != null) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              key: errorBannerKey,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: palette.comicCardDecoration(
                color: palette.alertSurface,
                borderColor: palette.alertAccent,
                borderRadius: 12,
                borderWidth: 1.5,
                shadowOffset: 2,
              ),
              child: Text(
                errorMessage!,
                style: TextStyle(
                  color: palette.inkPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
          if (viewModel.canSimulatePartner) ...<Widget>[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: simulatePartnerButtonKey,
                onPressed: viewModel.isLoggingMeal
                    ? null
                    : (onSimulatePartner ?? viewModel.simulatePartnerFeed),
                style: OutlinedButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.padded,
                  minimumSize: const Size(64, 44),
                  side: BorderSide(color: palette.borderColor, width: 1.8),
                  foregroundColor: palette.inkPrimary,
                  backgroundColor: palette.collarGold.withValues(
                    alpha: palette.isDark ? 0.22 : 0.25,
                  ),
                ),
                icon: const Icon(Icons.notifications_active_outlined, size: 16),
                label: Text(
                  'Simulate $partnerName Tap',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static List<HouseholdMember> _sortedMembers(Household? household) {
    if (household == null) return const <HouseholdMember>[];
    final list = household.members.values.toList(growable: false);
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  String _partnerLabel({
    required bool isClassic,
    required bool isKeni,
    required List<HouseholdMember> members,
  }) {
    if (isClassic) return isKeni ? 'Ashley' : 'Keni';
    for (final member in members) {
      if (member.uid != viewModel.currentMemberUid) return member.name;
    }
    return 'Partner';
  }
}

/// Dialog prompting for a custom Scoop Holder display name (1–50 characters).
class CustomScoopHolderDialog extends StatefulWidget {
  const CustomScoopHolderDialog({
    super.key,
    required this.initialName,
    this.maxMemberNameLength = 50,
  });

  final String initialName;
  final int maxMemberNameLength;

  static const Key fieldKey = ValueKey<String>('pack_hq_custom_persona_field');
  static const Key saveKey = ValueKey<String>('pack_hq_custom_persona_save');

  @override
  State<CustomScoopHolderDialog> createState() => _CustomScoopHolderDialogState();
}

class _CustomScoopHolderDialogState extends State<CustomScoopHolderDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = 'Enter 1–50 characters.');
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final screenSize = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 380,
          maxHeight: screenSize.height * 0.85,
        ),
        child: Container(
          decoration: palette.comicCardDecoration(
            color: palette.pageBackground,
            borderRadius: 22,
            borderWidth: 2.5,
            shadowOffset: 4,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Custom Scoop Holder',
                  style: AppTheme.displayStyle(
                    fontSize: 19,
                    color: palette.inkPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: CustomScoopHolderDialog.fieldKey,
                  controller: _controller,
                  maxLength: widget.maxMemberNameLength,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: palette.inkPrimary,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Your Name',
                    hintText: 'e.g. Mom, Sam',
                    counterText: '',
                    prefixIcon: Icon(
                      Icons.person_outline,
                      color: palette.inkPrimary,
                    ),
                  ),
                ),
                if (_errorText != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _errorText!,
                    style: TextStyle(
                      color: palette.hungryPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: CustomScoopHolderDialog.saveKey,
                      onPressed: _submit,
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
