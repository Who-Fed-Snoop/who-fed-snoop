import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_theme.dart';
import '../../../core/comic_pressable.dart';
import '../../feeder/view_models/feeder_view_model.dart';
import '../views/nfc_sticker_writer_sheet.dart';

/// Pack HQ card launching the built-in blank NTAG213 Snoop Tap Tag writer wizard.
class PackHqNfcWriterCard extends StatelessWidget {
  const PackHqNfcWriterCard({
    super.key,
    required this.viewModel,
  });

  static const Key cardKey = ValueKey<String>('pack_hq_nfc_writer_card');
  static const Key programButtonKey = ValueKey<String>('open_nfc_writer_button');

  final FeederViewModel viewModel;

  Future<void> _openWriterSheet(BuildContext context) async {
    HapticFeedback.selectionClick();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NfcStickerWriterSheet(viewModel: viewModel),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final petName = viewModel.household?.petName ?? 'Snoop';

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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 60,
                height: 60,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: palette.fedSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.borderColor, width: 1.8),
                ),
                child: Image.asset(
                  'assets/art/snoop/snoop_tap_tag.webp',
                  fit: BoxFit.contain,
                  semanticLabel: 'Snoop holding an NFC Tap-to-Feed sticker',
                  errorBuilder: (_, __, ___) =>
                      Icon(Icons.nfc, size: 30, color: palette.fedPrimary),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          '🏷️ Snoop Tap Tag',
                          style: AppTheme.displayStyle(
                            fontSize: 15,
                            color: palette.inkPrimary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: palette.comicPillDecoration(
                            color: palette.fedSurface,
                            borderWidth: 1.4,
                          ),
                          child: Text(
                            'NTAG213',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: palette.fedPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Program a blank NFC sticker right from your phone and stick it on $petName's kibble bin — no third-party NFC app needed.",
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: palette.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ComicPressable(
            key: programButtonKey,
            onTap: () => _openWriterSheet(context),
            color: palette.collarGold,
            borderColor: palette.strongBorderColor,
            borderRadius: 14,
            borderWidth: 2,
            shadowOffset: 3,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Text(
              '🪄 Program Blank NFC Sticker',
              textAlign: TextAlign.center,
              style: AppTheme.displayStyle(
                fontSize: 13.5,
                color: palette.onCollarGold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
