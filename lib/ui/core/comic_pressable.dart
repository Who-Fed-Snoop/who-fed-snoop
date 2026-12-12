import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'snoop_palette.dart';

/// Haptic feedback intensity for tactile Neo-Brutalist controls.
enum ComicHapticKind { none, light, medium, selection }

/// Tactile 3D comic button/chip wrapper that translates downward and collapses
/// its solid offset shadow on press (`pumpAndSettle()`-safe 80ms transition).
class ComicPressable extends StatefulWidget {
  const ComicPressable({
    super.key,
    required this.child,
    required this.onTap,
    this.color,
    this.borderColor,
    this.shadowColor,
    this.borderRadius = 18,
    this.borderWidth = 2.2,
    this.shadowOffset = 4,
    this.padding = EdgeInsets.zero,
    this.minWidth,
    this.minHeight,
    this.hapticKind = ComicHapticKind.light,
    this.enabled = true,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final Color? shadowColor;
  final double borderRadius;
  final double borderWidth;
  final double shadowOffset;
  final EdgeInsetsGeometry padding;
  final double? minWidth;
  final double? minHeight;
  final ComicHapticKind hapticKind;
  final bool enabled;
  final String? semanticLabel;

  @override
  State<ComicPressable> createState() => _ComicPressableState();
}

class _ComicPressableState extends State<ComicPressable> {
  bool _isPressed = false;

  bool get _isInteractive => widget.enabled && widget.onTap != null;

  void _triggerHaptic() {
    switch (widget.hapticKind) {
      case ComicHapticKind.none:
        return;
      case ComicHapticKind.light:
        HapticFeedback.lightImpact();
        return;
      case ComicHapticKind.medium:
        HapticFeedback.mediumImpact();
        return;
      case ComicHapticKind.selection:
        HapticFeedback.selectionClick();
        return;
    }
  }

  void _setPressed(bool next) {
    if (_isPressed == next || !mounted) return;
    setState(() => _isPressed = next);
  }

  void _handleTap() {
    if (!_isInteractive) return;
    _triggerHaptic();
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.snoopPalette;
    final activeShadow = _isInteractive ? (_isPressed ? 1.0 : widget.shadowOffset) : 0.0;
    final pressTranslateY =
        _isInteractive && _isPressed ? (widget.shadowOffset - 1.0).clamp(0.0, 4.0) : 0.0;

    final decoration = BoxDecoration(
      color: widget.color ?? palette.cardSurface,
      borderRadius: BorderRadius.circular(widget.borderRadius),
      border: Border.all(
        color: widget.borderColor ?? palette.borderColor,
        width: widget.borderWidth,
      ),
      boxShadow: activeShadow <= 0
          ? const <BoxShadow>[]
          : <BoxShadow>[
              BoxShadow(
                color: widget.shadowColor ?? palette.shadowColor,
                offset: Offset(0, activeShadow),
                blurRadius: 0,
              ),
            ],
    );

    final inner = Padding(padding: widget.padding, child: widget.child);
    final constrainedChild = (widget.minWidth != null || widget.minHeight != null)
        ? ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: widget.minWidth ?? 0,
              minHeight: widget.minHeight ?? 0,
            ),
            child: Center(widthFactor: 1.0, heightFactor: 1.0, child: inner),
          )
        : inner;

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 80),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, pressTranslateY, 0),
      decoration: decoration,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          onTap: _isInteractive ? _handleTap : null,
          onTapDown: _isInteractive ? (_) => _setPressed(true) : null,
          onTapUp: _isInteractive ? (_) => _setPressed(false) : null,
          onTapCancel: _isInteractive ? () => _setPressed(false) : null,
          child: constrainedChild,
        ),
      ),
    );

    if (widget.semanticLabel == null) return content;
    return Semantics(
      button: true,
      enabled: _isInteractive,
      label: widget.semanticLabel,
      child: content,
    );
  }
}
