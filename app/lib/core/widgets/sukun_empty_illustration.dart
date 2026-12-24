import 'package:flutter/material.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';

/// A small calm scene for empty screens: hills under a crescent, with the
/// screen's own icon on a card so the picture still says what is missing.
/// Decorative only, so screen readers skip it.
class SukunEmptyIllustration extends StatelessWidget {
  const SukunEmptyIllustration({super.key, required this.icon});

  final IconData icon;

  static const Size size = Size(168, 112);

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final night = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: SizedBox.fromSize(
        size: size,
        child: CustomPaint(
          painter: _ScenePainter(
            sky: tones.card.withValues(alpha: night ? 0.55 : 0.75),
            farHill: tones.strong.withValues(alpha: night ? 0.16 : 0.12),
            nearHill: tones.strong.withValues(alpha: night ? 0.26 : 0.2),
          ),
          child: Align(
            alignment: const Alignment(0, 0.42),
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: tones.card,
                borderRadius: BorderRadius.circular(18),
                boxShadow: night
                    ? null
                    : [
                        BoxShadow(
                          color: SukunColors.deepTide.withValues(alpha: 0.14),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
              ),
              child: Icon(icon, size: 27, color: tones.strong),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter({
    required this.sky,
    required this.farHill,
    required this.nearHill,
  });

  final Color sky;
  final Color farHill;
  final Color nearHill;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final frame = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(h / 2),
    );
    canvas
      ..save()
      ..clipRRect(frame)
      ..drawRRect(frame, Paint()..color = sky)
      ..drawPath(
        Path()
          ..moveTo(0, h * 0.72)
          ..quadraticBezierTo(w * 0.28, h * 0.42, w * 0.58, h * 0.74)
          ..quadraticBezierTo(w * 0.8, h * 0.94, w, h * 0.62)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        Paint()..color = farHill,
      )
      ..drawPath(
        Path()
          ..moveTo(0, h * 0.9)
          ..quadraticBezierTo(w * 0.45, h * 0.66, w, h * 0.88)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        Paint()..color = nearHill,
      )
      ..restore();
    paintSukunCrescent(
      canvas,
      Offset(w * 0.76, h * 0.27),
      h * 0.1,
      Paint()..color = SukunColors.saffron,
    );
    final star = Paint()..color = SukunColors.saffron.withValues(alpha: 0.7);
    canvas
      ..drawCircle(Offset(w * 0.27, h * 0.26), 2, star)
      ..drawCircle(Offset(w * 0.38, h * 0.16), 1.5, star)
      ..drawCircle(Offset(w * 0.6, h * 0.17), 1.5, star);
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) =>
      oldDelegate.sky != sky ||
      oldDelegate.farHill != farHill ||
      oldDelegate.nearHill != nearHill;
}

/// Crescent shared by the empty scenes and the night home header.
void paintSukunCrescent(
  Canvas canvas,
  Offset center,
  double radius,
  Paint paint,
) {
  final disc = Path()..addOval(Rect.fromCircle(center: center, radius: radius));
  final cut = Path()
    ..addOval(
      Rect.fromCircle(
        center: center + Offset(radius * 0.5, -radius * 0.28),
        radius: radius * 0.86,
      ),
    );
  canvas.drawPath(Path.combine(PathOperation.difference, disc, cut), paint);
}
