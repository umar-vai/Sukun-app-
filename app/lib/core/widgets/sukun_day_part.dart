import 'package:flutter/material.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';

/// Mood of the home header through the day. Decoration only: it never states
/// a prayer time, so a clock-based guess is safe when no location is set.
enum SukunDayPart {
  dawn,
  day,
  evening,
  night;

  /// From the reader's own prayer times: Fajr to a little after sunrise,
  /// then day, then from shortly before Maghrib until Isha.
  static SukunDayPart fromPrayers({
    required DateTime now,
    required DateTime fajr,
    required DateTime sunrise,
    required DateTime maghrib,
    required DateTime isha,
  }) {
    if (now.isBefore(fajr) || !now.isBefore(isha)) return night;
    if (now.isBefore(sunrise.add(const Duration(minutes: 30)))) return dawn;
    if (now.isBefore(maghrib.subtract(const Duration(minutes: 30)))) return day;
    return evening;
  }

  static SukunDayPart fromClock(DateTime now) => switch (now.hour) {
    >= 4 && < 7 => dawn,
    >= 7 && < 17 => day,
    >= 17 && < 19 => evening,
    _ => night,
  };

  /// Header colour, always between the palette's strong tone and Night Navy,
  /// so white text keeps at least the contrast it has in the daytime.
  Color get headerColor =>
      Color.lerp(SukunColors.deepTide, SukunColors.nightNavy, switch (this) {
        dawn => 0.22,
        day => 0,
        evening => 0.42,
        night => 0.7,
      })!;

  /// The low sun is warm at dawn and dusk; otherwise the disc stays white.
  Color get discColor => switch (this) {
    dawn => SukunColors.saffron.withValues(alpha: 0.16),
    evening => SukunColors.saffron.withValues(alpha: 0.22),
    day || night => Colors.white.withValues(alpha: 0.07),
  };
}
