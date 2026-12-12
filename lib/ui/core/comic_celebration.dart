import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'snoop_palette.dart';

/// Finite, `pumpAndSettle()`-safe comic sparkle/paw celebration triggered
/// whenever [celebrationTick] increments.
class ComicCelebrationBurst extends StatefulWidget {
  const ComicCelebrationBurst({
    super.key,
    required this.celebrationTick,
    required this.child,
  });

  final int celebrationTick;
  final Widget child;

  @override
  State<ComicCelebrationBurst> createState() => _ComicCelebrationBurstState();
}

class _ComicCelebrationBurstState extends State<ComicCelebrationBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void didUpdateWidget(covariant ComicCelebrationBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.celebrationTick > oldWidget.celebrationTick) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        final bounce = t <= 0 || t >= 1 ? 1.0 : 1.0 + math.sin(t * math.pi) * 0.055;

        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: <Widget>[
            if (t > 0 && t < 1)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _ComicBurstPainter(
                      progress: t,
                      gold: palette.collarGold,
                      emerald: palette.fedPrimary,
                      pink: palette.alertAccent,
                      ink: palette.shadowColor,
                    ),
                  ),
                ),
              ),
            Transform.scale(scale: bounce, child: child),
          ],
        );
      },
    );
  }
}

class _ComicBurstPainter extends CustomPainter {
  const _ComicBurstPainter({
    required this.progress,
    required this.gold,
    required this.emerald,
    required this.pink,
    required this.ink,
  });

  final double progress;
  final Color gold;
  final Color emerald;
  final Color pink;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final eased = Curves.easeOutCubic.transform(progress);
    final opacity = (1.0 - Curves.easeIn.transform(progress)).clamp(0.0, 1.0);
    if (opacity <= 0.01) return;

    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = math.min(size.width, size.height) * 0.56;
    final colors = <Color>[gold, emerald, pink, gold, emerald, pink, gold, emerald];

    for (var i = 0; i < 8; i++) {
      final angle = (i * math.pi / 4) - 0.35;
      final dist = maxRadius * (0.45 + eased * 0.62);
      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist,
      );
      final dotRadius = (i.isEven ? 6.5 : 4.5) * (1.0 - eased * 0.35);
      final fillPaint = Paint()..color = colors[i].withValues(alpha: opacity);
      final strokePaint = Paint()
        ..color = ink.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;

      if (i.isEven) {
        _drawSparkle(canvas, pos, dotRadius * 1.4, fillPaint, strokePaint);
      } else {
        canvas.drawCircle(pos, dotRadius, fillPaint);
        canvas.drawCircle(pos, dotRadius, strokePaint);
      }
    }
  }

  void _drawSparkle(
    Canvas canvas,
    Offset center,
    double radius,
    Paint fill,
    Paint stroke,
  ) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final r = i.isEven ? radius : radius * 0.42;
      final a = i * math.pi / 4;
      final pt = Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, fill);
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _ComicBurstPainter oldDelegate) => oldDelegate.progress != progress;
}
