import 'package:flutter/material.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';
import 'package:sukun_life/app/theme/sukun_motion.dart';

/// A round tick that draws itself once. Quiet on purpose: finishing an amal
/// deserves a kind answer, not confetti.
class SukunCompletionMark extends StatelessWidget {
  const SukunCompletionMark({super.key, this.size = 48, this.animate = true});

  final double size;

  /// False shows the finished tick at once, for work finished earlier.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final still = !animate || SukunMotion.reduced(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: SukunMotion.celebrate,
      curve: SukunMotion.easeOut,
      builder: (context, value, _) => CustomPaint(
        size: Size.square(size),
        painter: _CompletionPainter(value),
      ),
    );
  }
}

class _CompletionPainter extends CustomPainter {
  const _CompletionPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    canvas.drawCircle(
      center,
      radius * (0.86 + 0.14 * progress),
      Paint()..color = SukunColors.success,
    );
    final tick = Path()
      ..moveTo(size.width * 0.30, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.66)
      ..lineTo(size.width * 0.71, size.height * 0.37);
    final metric = tick.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.085
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CompletionPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Shows [builder] while [visible]. Its `celebrate` flag is true only when the
/// day became complete in front of the reader, not when a finished day is
/// opened again (docs/ui/MOTION_GUIDELINES.md, rule 4).
class SukunCelebration extends StatefulWidget {
  const SukunCelebration({
    super.key,
    required this.visible,
    required this.builder,
  });

  final bool visible;
  final Widget Function(BuildContext context, bool celebrate) builder;

  @override
  State<SukunCelebration> createState() => _SukunCelebrationState();
}

class _SukunCelebrationState extends State<SukunCelebration> {
  bool _celebrate = false;

  @override
  void didUpdateWidget(SukunCelebration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) _celebrate = widget.visible;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final child = widget.builder(context, _celebrate);
    return _celebrate ? SukunEntrance(rise: 8, child: child) : child;
  }
}

/// Progress bar that glides to a new value and never replays on opening.
class SukunProgressBar extends StatelessWidget {
  const SukunProgressBar({
    super.key,
    required this.value,
    this.color,
    this.backgroundColor,
    this.minHeight = 6,
  });

  final double value;
  final Color? color;
  final Color? backgroundColor;
  final double minHeight;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.clamp(0.0, 1.0)),
    duration: SukunMotion.movement(context, SukunMotion.celebrate),
    curve: SukunMotion.easeOut,
    builder: (context, shown, _) => LinearProgressIndicator(
      value: shown,
      color: color,
      backgroundColor: backgroundColor,
      minHeight: minHeight,
      borderRadius: BorderRadius.circular(99),
    ),
  );
}

/// The shared short thank-you after one task is finished.
void showSukunDoneMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Row(
          children: [
            const SukunCompletionMark(size: 26),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}
