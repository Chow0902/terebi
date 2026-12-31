import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class TerebiMotion {
  TerebiMotion._();

  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration medium = Duration(milliseconds: 300);

  /// Material 3 Emphasized deceleration curve (system feel on Android).
  static const Curve emphasized = Cubic(0.2, 0.0, 0.0, 1.0);

  /// Smooth critically-damped deceleration curve for overlays and sheets.
  static const Curve smoothOut = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Subtle exit curve for hiding controls cleanly.
  static const Curve smoothIn = Curves.easeInCubic;
}

class TerebiPageTransitions {
  TerebiPageTransitions._();

  /// Uses Android's native predictive-back system transition (falling back to
  /// FadeForwardsPageTransitionsBuilder on non-gesture pops and other targets).
  static const PageTransitionsTheme theme = PageTransitionsTheme(
    builders: <TargetPlatform, PageTransitionsBuilder>{
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
    },
  );
}

class TerebiPressable extends StatefulWidget {
  const TerebiPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.96,
    this.enableHaptic = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool enableHaptic;

  @override
  State<TerebiPressable> createState() => _TerebiPressableState();
}

class _TerebiPressableState extends State<TerebiPressable> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next || !mounted) return;
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.onTap != null || widget.onLongPress != null;
    if (!active) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: () {
        if (widget.enableHaptic) {
          HapticFeedback.lightImpact();
        }
        widget.onTap?.call();
      },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              _setPressed(false);
              widget.onLongPress?.call();
            },
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1.0,
        duration: _pressed
            ? const Duration(milliseconds: 95)
            : const Duration(milliseconds: 220),
        curve: _pressed ? Curves.easeOut : TerebiMotion.smoothOut,
        child: widget.child,
      ),
    );
  }
}
