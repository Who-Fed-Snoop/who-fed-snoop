import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/repositories/household_state_policy.dart';
import '../../../../domain/models/pet_avatar.dart';
import '../../../core/app_theme.dart';
import '../../../core/pet_archetype_picker.dart';

/// Active setup tab on [WelcomePackScreen].
enum WelcomePackMode { startPack, joinPack }

/// Uppercases alphanumeric join codes as the user types while preserving cursor position.
class UpperCaseAlphanumericFormatter extends TextInputFormatter {
  const UpperCaseAlphanumericFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cleaned = newValue.text.toUpperCase().replaceAll(
          RegExp(r'[^A-Z0-9]'),
          '',
        );
    return TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(
        offset: newValue.selection.end.clamp(0, cleaned.length),
      ),
    );
  }
}

/// Neo-Brutalist form card for creating a new pet pack or joining a partner's pack.
class WelcomePackFormCard extends StatelessWidget {
  const WelcomePackFormCard({
    super.key,
    required this.mode,
    required this.selectedAvatar,
    required this.isSubmitting,
    required this.errorMessage,
    required this.memberNameController,
    required this.petNameController,
    required this.joinCodeController,
    required this.onModeChanged,
    required this.onAvatarSelected,
    required this.onSubmit,
  });

  final WelcomePackMode mode;
  final PetAvatar selectedAvatar;
  final bool isSubmitting;
  final String? errorMessage;
  final TextEditingController memberNameController;
  final TextEditingController petNameController;
  final TextEditingController joinCodeController;
  final ValueChanged<WelcomePackMode> onModeChanged;
  final ValueChanged<PetAvatar> onAvatarSelected;
  final VoidCallback onSubmit;

  static const Key cardKey = ValueKey<String>('welcome_pack_form_card');
  static const Key modeStartTabKey = ValueKey<String>('welcome_mode_start_tab');
  static const Key modeJoinTabKey = ValueKey<String>('welcome_mode_join_tab');
  static const Key memberNameFieldKey = ValueKey<String>(
    'welcome_member_name_field',
  );
  static const Key petNameFieldKey = ValueKey<String>('welcome_pet_name_field');
  static const Key joinCodeFieldKey = ValueKey<String>(
    'welcome_join_code_field',
  );
  static const Key submitButtonKey = ValueKey<String>('welcome_submit_button');
  static const Key errorBannerKey = ValueKey<String>(
    'welcome_form_error_banner',
  );

  static const int maxMemberNameLength = 50;
  static const int maxPetNameLength = 40;
  static const int joinCodeLength = 6;

  /// Validates the active welcome form mode and returns a user-facing error or null.
  static String? validate({
    required WelcomePackMode mode,
    required String memberName,
    required String petName,
    required String joinCode,
  }) {
    final cleanMember = memberName.trim();
    if (cleanMember.isEmpty || cleanMember.length > maxMemberNameLength) {
      return 'Enter your name (1–$maxMemberNameLength characters).';
    }
    if (mode == WelcomePackMode.startPack) {
      final cleanPet = petName.trim();
      if (cleanPet.isEmpty || cleanPet.length > maxPetNameLength) {
        return "Enter your pet's name (1–$maxPetNameLength characters).";
      }
      return null;
    }
    final cleanCode = joinCode.trim().toUpperCase();
    if (!HouseholdStatePolicy.isValidJoinCode(cleanCode)) {
      return 'Enter a valid 6-character pack join code.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final isStart = mode == WelcomePackMode.startPack;

    return Container(
      key: cardKey,
      padding: const EdgeInsets.all(16),
      decoration: palette.comicCardDecoration(
        color: palette.cardSurface,
        borderRadius: 24,
        borderWidth: 2.5,
        shadowOffset: 4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _ModeTabButton(
                  key: modeStartTabKey,
                  label: "Start My Pet's Pack",
                  icon: Icons.pets,
                  selected: isStart,
                  enabled: !isSubmitting,
                  onTap: () => onModeChanged(WelcomePackMode.startPack),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ModeTabButton(
                  key: modeJoinTabKey,
                  label: "Join Partner's Pack",
                  icon: Icons.vpn_key_outlined,
                  selected: !isStart,
                  enabled: !isSubmitting,
                  onTap: () => onModeChanged(WelcomePackMode.joinPack),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            key: memberNameFieldKey,
            controller: memberNameController,
            enabled: !isSubmitting,
            maxLength: maxMemberNameLength,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: palette.inkPrimary,
            ),
            decoration: const InputDecoration(
              labelText: 'Your Name',
              hintText: 'e.g. Jordan, Maya, Keni',
              counterText: '',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: isStart
                ? Column(
                    key: const ValueKey<String>('welcome_start_fields'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      TextField(
                        key: petNameFieldKey,
                        controller: petNameController,
                        enabled: !isSubmitting,
                        maxLength: maxPetNameLength,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => onSubmit(),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: palette.inkPrimary,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Pet Name',
                          hintText: 'e.g. Mochi, Biscuit, Snoop',
                          counterText: '',
                          prefixIcon: Icon(Icons.pets_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Pick Your Companion',
                        style: AppTheme.displayStyle(
                          fontSize: 13.5,
                          color: palette.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      PetArchetypePicker(
                        selected: selectedAvatar,
                        enabled: !isSubmitting,
                        onSelected: onAvatarSelected,
                      ),
                    ],
                  )
                : Column(
                    key: const ValueKey<String>('welcome_join_fields'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      TextField(
                        key: joinCodeFieldKey,
                        controller: joinCodeController,
                        enabled: !isSubmitting,
                        maxLength: joinCodeLength,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.done,
                        inputFormatters: const <TextInputFormatter>[
                          UpperCaseAlphanumericFormatter(),
                        ],
                        onSubmitted: (_) => onSubmit(),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.6,
                          color: palette.inkPrimary,
                        ),
                        decoration: const InputDecoration(
                          labelText: '6-Character Join Code',
                          hintText: 'ABC234',
                          counterText: '',
                          prefixIcon: Icon(Icons.tag),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Ask your partner for their 6-character code in Pack HQ.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: palette.inkMuted,
                        ),
                      ),
                    ],
                  ),
          ),
          if (errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              key: errorBannerKey,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: palette.comicCardDecoration(
                color: palette.alertSurface,
                borderColor: palette.alertAccent,
                borderRadius: 12,
                borderWidth: 1.8,
                shadowOffset: 2,
              ),
              child: Text(
                errorMessage!,
                style: TextStyle(
                  color: palette.inkPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            key: submitButtonKey,
            onPressed: isSubmitting ? null : onSubmit,
            icon: Icon(
              isStart ? Icons.add_home_outlined : Icons.group_add_outlined,
            ),
            style: FilledButton.styleFrom(
              backgroundColor: isStart ? palette.fedPrimary : palette.hungryPrimary,
              foregroundColor: isStart ? palette.onFedPrimary : palette.onHungryPrimary,
              minimumSize: const Size.fromHeight(50),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: palette.strongBorderColor, width: 2.2),
              ),
            ),
            label: Text(
              isSubmitting
                  ? (isStart ? 'Creating Pack...' : 'Joining Pack...')
                  : (isStart ? 'Create Pack' : 'Join Pack'),
              style: AppTheme.displayStyle(
                fontSize: 16,
                color: isStart ? palette.onFedPrimary : palette.onHungryPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final bg = selected ? palette.collarGold : palette.subtleSurface;
    final fg = selected ? palette.onCollarGold : palette.inkPrimary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? palette.strongBorderColor : palette.borderColor,
                width: selected ? 2.2 : 1.6,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: selected ? AppTheme.displayFontFamily : AppTheme.bodyFontFamily,
                      fontSize: 11.5,
                      height: 1.1,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w800,
                      color: fg,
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
