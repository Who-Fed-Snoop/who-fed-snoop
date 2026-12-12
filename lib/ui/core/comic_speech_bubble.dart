import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Neo-brutalist comic speech bubble with a pointed tail used above Snoop's
/// illustration.
class ComicSpeechBubble extends StatelessWidget {
  const ComicSpeechBubble({
    super.key,
    required this.text,
    required this.isFed,
    required this.compact,
  });

  final String text;
  final bool isFed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          constraints: const BoxConstraints(maxWidth: 360),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 14,
            vertical: compact ? 6 : 10,
          ),
          decoration: BoxDecoration(
            color: palette.cardSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.borderColor, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: palette.shadowColor,
                offset: const Offset(0, 3),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isFed ? '😋' : '🥺',
                style: TextStyle(fontSize: compact ? 16 : 18),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: compact ? 12.0 : 13.5,
                    fontWeight: FontWeight.w800,
                    fontStyle: FontStyle.italic,
                    color: palette.inkPrimary,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        CustomPaint(
          size: const Size(18, 8),
          painter: _SpeechTailPainter(
            fillColor: palette.cardSurface,
            borderColor: palette.borderColor,
          ),
        ),
      ],
    );
  }
}

class _SpeechTailPainter extends CustomPainter {
  const _SpeechTailPainter({
    required this.fillColor,
    required this.borderColor,
  });

  final Color fillColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = borderColor
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();

    canvas.drawPath(path, fillPaint);

    final borderPath = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0);
    canvas.drawPath(borderPath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _SpeechTailPainter oldDelegate) =>
      oldDelegate.fillColor != fillColor || oldDelegate.borderColor != borderColor;
}

/// Tilted comic callout sticker floating around the Snoop mascot canvas.
class FloatingComicSticker extends StatelessWidget {
  const FloatingComicSticker({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.rotation,
    this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final double rotation;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return Transform.rotate(
      angle: rotation,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: palette.borderColor, width: 1.8),
          boxShadow: [
            BoxShadow(
              color: palette.shadowColor,
              offset: const Offset(0, 2),
              blurRadius: 0,
            ),
          ],
        ),
        child: Text(
          label,
          style: AppTheme.displayStyle(
            fontSize: 10.5,
            color: textColor ?? palette.onCollarGold,
          ),
        ),
      ),
    );
  }
}

/// Compact, whimsical wrap of cartoon mini-pills celebrating Snoop's personality.
class SnoopTraitBadges extends StatelessWidget {
  const SnoopTraitBadges({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final dark = palette.isDark;

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        _TraitPill(
          label: '🐕‍🦺 90 lb Black Labradoodle',
          backgroundColor: dark ? const Color(0xFF3A2D13) : const Color(0xFFFEF3C7),
          textColor: palette.inkPrimary,
        ),
        _TraitPill(
          label: '✨ 100% Handsome',
          backgroundColor: dark ? const Color(0xFF153142) : const Color(0xFFE0F2FE),
          textColor: palette.inkPrimary,
        ),
        _TraitPill(
          label: '🤪 Professional Goofball',
          backgroundColor: dark ? const Color(0xFF3A1D29) : const Color(0xFFFCE7F3),
          textColor: palette.inkPrimary,
        ),
      ],
    );
  }
}

class _TraitPill extends StatelessWidget {
  const _TraitPill({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: palette.comicPillDecoration(
        color: backgroundColor,
        borderColor: palette.borderColor,
        borderWidth: 1.8,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.0,
          fontWeight: FontWeight.w800,
          color: textColor,
        ),
      ),
    );
  }
}
