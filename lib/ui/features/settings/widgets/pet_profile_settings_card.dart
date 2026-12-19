import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/repositories/household_state_policy.dart';
import '../../../../domain/models/pet_avatar.dart';
import '../../../core/app_theme.dart';
import '../../../core/pet_archetype_picker.dart';

/// Validated draft payload returned by [PetProfileSettingsCard.validateDraft].
typedef ValidatedPetProfileDraft = ({
  String petName,
  PetAvatar petAvatar,
  String? petSubtitle,
  int? weightLbs,
  String? careNotes,
});

/// Reusable Neo-Brutalist card for editing a household pet's name, archetype,
/// breed/nickname subtitle, optional weight, and Dog Sitter care notes.
class PetProfileSettingsCard extends StatelessWidget {
  const PetProfileSettingsCard({
    super.key,
    required this.petNameController,
    required this.selectedAvatar,
    required this.onAvatarChanged,
    required this.petSubtitleController,
    required this.weightLbsController,
    required this.careNotesController,
    this.enabled = true,
    this.onChanged,
  });

  static const Key cardKey = ValueKey<String>('pet_profile_settings_card');
  static const Key petNameFieldKey = ValueKey<String>(
    'settings_pet_name_field',
  );
  static const Key petSubtitleFieldKey = ValueKey<String>(
    'settings_pet_subtitle_field',
  );
  static const Key weightLbsFieldKey = ValueKey<String>(
    'settings_pet_weight_field',
  );
  static const Key careNotesFieldKey = ValueKey<String>(
    'settings_care_notes_field',
  );

  final TextEditingController petNameController;
  final PetAvatar selectedAvatar;
  final ValueChanged<PetAvatar> onAvatarChanged;
  final TextEditingController petSubtitleController;
  final TextEditingController weightLbsController;
  final TextEditingController careNotesController;
  final bool enabled;
  final VoidCallback? onChanged;

  /// Validates raw text-field inputs using [HouseholdStatePolicy.validatePetProfileInputs].
  static ({ValidatedPetProfileDraft? value, String? error}) validateDraft({
    required String rawPetName,
    required PetAvatar petAvatar,
    required String rawPetSubtitle,
    required String rawWeightLbs,
    required String rawCareNotes,
  }) {
    final trimmedName = rawPetName.trim();
    if (trimmedName.isEmpty || trimmedName.length > 40) {
      return (
        value: null,
        error: 'Pet name must be between 1 and 40 characters.',
      );
    }

    int? parsedWeight;
    final trimmedWeight = rawWeightLbs.trim();
    if (trimmedWeight.isNotEmpty) {
      parsedWeight = int.tryParse(trimmedWeight);
      if (parsedWeight == null) {
        return (
          value: null,
          error: 'Pet weight must be between 1 and 250 lbs.',
        );
      }
    }

    try {
      final validated = HouseholdStatePolicy.validatePetProfileInputs(
        petSubtitle: rawPetSubtitle,
        weightLbs: parsedWeight,
        careNotes: rawCareNotes,
      );
      return (
        value: (
          petName: trimmedName,
          petAvatar: petAvatar,
          petSubtitle: validated.petSubtitle,
          weightLbs: validated.weightLbs,
          careNotes: validated.careNotes,
        ),
        error: null,
      );
    } on ArgumentError catch (e) {
      return (
        value: null,
        error: e.message?.toString() ?? 'Please check pet profile details.',
      );
    }
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    String? helperText,
  }) {
    final palette = context.snoopPalette;
    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: palette.borderColor, width: 1.8),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helperText,
      helperMaxLines: 2,
      filled: true,
      fillColor: palette.inputFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      labelStyle: TextStyle(
        color: palette.inkMuted,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
      hintStyle: TextStyle(
        color: palette.inkMuted.withValues(alpha: 0.72),
        fontSize: 13,
      ),
      helperStyle: TextStyle(
        color: palette.inkMuted,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
      border: baseBorder,
      enabledBorder: baseBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.strongBorderColor, width: 2.2),
      ),
      disabledBorder: baseBorder.copyWith(
        borderSide: BorderSide(
          color: palette.borderColor.withValues(alpha: 0.5),
          width: 1.6,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;

    return Container(
      key: cardKey,
      padding: const EdgeInsets.all(14),
      decoration: palette.comicCardDecoration(
        color: palette.cardSurface,
        borderRadius: 18,
        borderWidth: 2,
        shadowOffset: 3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(selectedAvatar.emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Pet Profile & Sitter Notes',
                  style: AppTheme.displayStyle(
                    fontSize: 15,
                    color: palette.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: petNameFieldKey,
            controller: petNameController,
            enabled: enabled,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => onChanged?.call(),
            style: TextStyle(
              color: palette.inkPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
            decoration: _inputDecoration(
              context,
              label: 'Pet Name',
              hint: 'e.g., Snoop, Biscuit, Mochi',
              helperText: 'Required • 1–40 characters',
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Comic Pet Archetype',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: palette.inkMuted,
            ),
          ),
          const SizedBox(height: 8),
          PetArchetypePicker(
            selected: selectedAvatar,
            enabled: enabled,
            onSelected: onAvatarChanged,
          ),
          const SizedBox(height: 12),
          TextField(
            key: petSubtitleFieldKey,
            controller: petSubtitleController,
            enabled: enabled,
            onChanged: (_) => onChanged?.call(),
            style: TextStyle(
              color: palette.inkPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
            ),
            decoration: _inputDecoration(
              context,
              label: 'Breed or Nickname Subtitle',
              hint: 'Optional (e.g., Golden Retriever)',
              helperText: 'Optional • up to 60 characters',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: weightLbsFieldKey,
            controller: weightLbsController,
            enabled: enabled,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
            ],
            onChanged: (_) => onChanged?.call(),
            style: TextStyle(
              color: palette.inkPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
            ),
            decoration: _inputDecoration(
              context,
              label: 'Weight (lbs)',
              hint: 'Optional (e.g., 45)',
              helperText: 'Optional • 1–250 lbs shown on collar tag',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: careNotesFieldKey,
            controller: careNotesController,
            enabled: enabled,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => onChanged?.call(),
            style: TextStyle(
              color: palette.inkPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
              height: 1.3,
            ),
            decoration: _inputDecoration(
              context,
              label: 'Dog Sitter Care Notes',
              hint: 'Optional portion sizes, allergies, or meds',
              helperText: 'Shown to VIP sitters • up to 500 characters',
            ),
          ),
        ],
      ),
    );
  }
}
