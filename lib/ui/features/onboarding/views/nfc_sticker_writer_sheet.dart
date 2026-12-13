import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/services/nfc_tag_writer_service.dart';
import '../../../core/app_theme.dart';
import '../../../core/comic_pressable.dart';
import '../../feeder/view_models/feeder_view_model.dart';

/// Modal wizard for minting a `/t/{tagToken}` entry and writing it onto a blank
/// NTAG213 sticker in 1 tap (or copying a fresh link on Web / non-NFC devices).
class NfcStickerWriterSheet extends StatefulWidget {
  const NfcStickerWriterSheet({super.key, required this.viewModel});

  final FeederViewModel viewModel;

  static const Key sheetKey = ValueKey<String>('nfc_sticker_writer_sheet');
  static const Key labelFieldKey = ValueKey<String>('nfc_writer_label_field');
  static const Key startWriteButtonKey = ValueKey<String>('nfc_writer_start_button');
  static const Key cancelWriteButtonKey = ValueKey<String>('nfc_writer_cancel_button');
  static const Key mintCopyFallbackButtonKey = ValueKey<String>('nfc_writer_mint_copy_button');
  static const Key programmedUriTextKey = ValueKey<String>('nfc_writer_programmed_uri');
  static const Key statusBannerKey = ValueKey<String>('nfc_writer_status_banner');

  @override
  State<NfcStickerWriterSheet> createState() => _NfcStickerWriterSheetState();
}

class _NfcStickerWriterSheetState extends State<NfcStickerWriterSheet> {
  final TextEditingController _labelController = TextEditingController(text: 'Kibble Bin');
  NfcWritePhase _phase = NfcWritePhase.checkingHardware;
  bool _isBusy = false;
  bool? _nfcAvailable;
  String? _statusMessage;
  Uri? _programmedUri;

  @override
  void initState() {
    super.initState();
    _checkHardware();
  }

  @override
  void dispose() {
    if (_phase == NfcWritePhase.readyToTap) {
      widget.viewModel.nfcTagWriter.cancelActiveWrite();
    }
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _checkHardware() async {
    final available = await widget.viewModel.nfcTagWriter.isNfcAvailable();
    if (!mounted) return;
    setState(() {
      _nfcAvailable = available;
      _phase = NfcWritePhase.readyToTap;
    });
  }

  Future<void> _startProgramming() async {
    final household = widget.viewModel.household;
    if (_isBusy || household == null) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _programmedUri = null;
      _phase = NfcWritePhase.checkingHardware;
    });

    final result = await widget.viewModel.nfcTagWriter.programBlankSticker(
      householdId: household.id,
      memberUid: widget.viewModel.currentMemberUid,
      label: _labelController.text.trim(),
      onPhase: (phase) {
        if (mounted) setState(() => _phase = phase);
      },
    );
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      if (result.ok && result.uri != null) {
        _phase = NfcWritePhase.success;
        _programmedUri = result.uri;
        _statusMessage = 'Sticker programmed! Tap it anytime to feed ${household.petName}.';
      } else {
        _phase = NfcWritePhase.error;
        _statusMessage = result.errorMessage ?? 'Could not write NFC sticker.';
      }
    });
  }

  Future<void> _mintAndCopyUrl() async {
    final household = widget.viewModel.household;
    if (_isBusy || household == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });
    try {
      final minted = await widget.viewModel.nfcTagWriter.mintAndClaimTag(
        householdId: household.id,
        memberUid: widget.viewModel.currentMemberUid,
        label: _labelController.text.trim(),
      );
      await Clipboard.setData(ClipboardData(text: minted.uri.toString()));
      if (!mounted) return;
      setState(() {
        _phase = NfcWritePhase.success;
        _programmedUri = minted.uri;
        _statusMessage = 'Tag registered & URL copied to clipboard!';
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = NfcWritePhase.error;
        _statusMessage = FeederViewModel.formatErrorMessage(e);
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final petName = widget.viewModel.household?.petName ?? 'Snoop';

    return Center(
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Container(
          key: NfcStickerWriterSheet.sheetKey,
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
                Text(
                  '🪄 Program Blank Snoop Tap Tag',
                  style: AppTheme.displayStyle(fontSize: 19, color: palette.inkPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  "Creates a unique /t/{token} sticker linked to $petName's pack so other households can never hijack or log to yours.",
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: palette.inkMuted,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: NfcStickerWriterSheet.labelFieldKey,
                  controller: _labelController,
                  enabled: !_isBusy,
                  maxLength: 40,
                  decoration: InputDecoration(
                    labelText: 'Sticker location label',
                    hintText: 'Kibble Bin',
                    filled: true,
                    fillColor: palette.inputFill,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: _buildPhaseCard(palette),
                ),
                const SizedBox(height: 14),
                if (_nfcAvailable == true) ...<Widget>[
                  if (_isBusy)
                    OutlinedButton(
                      key: NfcStickerWriterSheet.cancelWriteButtonKey,
                      onPressed: widget.viewModel.nfcTagWriter.cancelActiveWrite,
                      child: const Text('Cancel Scan'),
                    )
                  else
                    ComicPressable(
                      key: NfcStickerWriterSheet.startWriteButtonKey,
                      onTap: _startProgramming,
                      color: palette.fedPrimary,
                      borderColor: palette.strongBorderColor,
                      borderRadius: 16,
                      borderWidth: 2,
                      shadowOffset: 3,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      child: Text(
                        _programmedUri == null
                            ? '📡 Start Scan & Write Sticker'
                            : '🪄 Program Another Sticker',
                        textAlign: TextAlign.center,
                        style: AppTheme.displayStyle(
                          fontSize: 14.5,
                          color: palette.onFedPrimary,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                ],
                OutlinedButton.icon(
                  key: NfcStickerWriterSheet.mintCopyFallbackButtonKey,
                  onPressed: _isBusy ? null : _mintAndCopyUrl,
                  icon: const Icon(Icons.copy, size: 18),
                  label: Text(
                    _nfcAvailable == false
                        ? 'Mint & Copy Tag URL (No NFC Hardware)'
                        : 'Mint & Copy Tag URL Instead',
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhaseCard(SnoopPalette palette) {
    final isSuccess = _phase == NfcWritePhase.success && _programmedUri != null;
    final isError = _phase == NfcWritePhase.error;
    final bgColor = isSuccess
        ? palette.fedSurface
        : isError
            ? palette.alertSurface
            : palette.subtleSurface;
    final headline = switch ((_isBusy, _phase)) {
      (true, NfcWritePhase.checkingHardware) => 'Checking NFC radio...',
      (true, NfcWritePhase.reservingTag) => 'Reserving unique tag ID...',
      (true, NfcWritePhase.readyToTap) => 'Hold blank NTAG213 sticker to the back of your phone',
      (true, NfcWritePhase.writing) => 'Writing Snoop Tap Tag...',
      (_, NfcWritePhase.success) => _statusMessage ?? 'Snoop Tap Tag ready!',
      (_, NfcWritePhase.error) => _statusMessage ?? 'Unable to program sticker.',
      _ => _nfcAvailable == false
          ? 'NFC hardware unavailable or disabled — you can still mint & copy a /t/{token} URL below.'
          : 'Ready! Tap "Start Scan & Write Sticker", then hold a blank NTAG213 sticker flat against your phone.',
    };

    return Container(
      key: ValueKey<String>('${_phase.name}_${_isBusy}_$_programmedUri'),
      padding: const EdgeInsets.all(14),
      decoration: palette.comicCardDecoration(
        color: bgColor,
        borderRadius: 16,
        borderWidth: 1.8,
        shadowOffset: 2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            headline,
            key: NfcStickerWriterSheet.statusBannerKey,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: palette.inkPrimary,
            ),
          ),
          if (_programmedUri != null) ...<Widget>[
            const SizedBox(height: 8),
            SelectableText(
              _programmedUri.toString(),
              key: NfcStickerWriterSheet.programmedUriTextKey,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: palette.fedPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
