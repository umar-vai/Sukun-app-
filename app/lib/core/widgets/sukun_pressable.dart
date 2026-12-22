import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sukun_life/app/theme/sukun_motion.dart';

/// Makes a tappable surface answer the finger by shrinking very slightly.
///
/// Pass the callback given to [builder] to `InkWell.onHighlightChanged`. The
/// ink well already decides who owns a touch, so a button inside a tappable
/// card never moves the card, and scrolling never triggers the effect.
/// Keyboard activation does not animate.
class SukunPressable extends StatefulWidget {
  const SukunPressable({
    super.key,
    required this.builder,
    this.pressedScale = 0.97,
  });

  /// For wide cards, where 3% would be a big jump in pixels.
  static const double cardScale = 0.985;

  final double pressedScale;
  final Widget Function(
    BuildContext context,
    ValueChanged<bool> onHighlightChanged,
  )
  builder;

  @override
  State<SukunPressable> createState() => _SukunPressableState();
}

class _SukunPressableState extends State<SukunPressable> {
  /// A quick tap is over within a frame or two; hold the pressed look long
  /// enough to be seen.
  static const Duration _minimumHold = Duration(milliseconds: 80);

  bool _pressed = false;
  Timer? _release;

  void _onHighlightChanged(bool highlighted) {
    _release?.cancel();
    if (highlighted) {
      if (!_pressed) setState(() => _pressed = true);
      return;
    }
    if (!_pressed) return;
    _release = Timer(_minimumHold, () {
      if (mounted) setState(() => _pressed = false);
    });
  }

  @override
  void dispose() {
    _release?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _pressed && !SukunMotion.reduced(context) ? widget.pressedScale : 1,
    duration: SukunMotion.press,
    curve: SukunMotion.easeOut,
    child: widget.builder(context, _onHighlightChanged),
  );
}
