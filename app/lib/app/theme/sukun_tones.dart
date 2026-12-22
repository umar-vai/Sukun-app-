import 'package:flutter/material.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';

/// Text, icon and surface colours that stay readable in both day and night
/// mode. Light values are the `SukunColors` tokens unchanged.
///
/// Use these for anything drawn on a page, card or tint. Keep `SukunColors`
/// for fills that look the same in both modes (hero headers, brand buttons).
@immutable
class SukunTones {
  const SukunTones._({
    required this.ink,
    required this.muted,
    required this.strong,
    required this.neutral,
    required this.card,
    required this.raised,
    required this.tint,
    required this.tintSoft,
    required this.tintPale,
    required this.neutralSoft,
    required this.hairline,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.error,
    required this.errorSoft,
  });

  factory SukunTones.of(BuildContext context) =>
      SukunTones.forBrightness(Theme.of(context).brightness);

  factory SukunTones.forBrightness(Brightness brightness) {
    final palette = SukunColors.active;
    if (brightness == Brightness.light) {
      return SukunTones._(
        ink: SukunColors.nightNavy,
        muted: SukunColors.muted,
        strong: SukunColors.deepTide,
        neutral: SukunColors.navySoft,
        card: SukunColors.surface,
        raised: SukunColors.surface,
        tint: SukunColors.mist,
        tintSoft: SukunColors.softBlue,
        tintPale: SukunColors.paleBlue,
        neutralSoft: const Color(0xFFF0F4F6),
        hairline: SukunColors.border,
        success: SukunColors.success,
        successSoft: SukunColors.successSoft,
        warning: const Color(0xFF7A5A10),
        warningSoft: SukunColors.warningSoft,
        error: SukunColors.error,
        errorSoft: SukunColors.errorSoft,
      );
    }
    return SukunTones._(
      ink: const Color(0xFFF2F7FA),
      muted: const Color(0xFFB4C7D4),
      strong: palette.darkAccent,
      neutral: const Color(0xFFD3E0E8),
      card: palette.darkSurface,
      raised: Color.lerp(palette.darkContainer, palette.darkOutline, 0.5)!,
      tint: palette.darkContainer,
      tintSoft: palette.darkContainer,
      tintPale: palette.darkContainer,
      neutralSoft: palette.darkContainer,
      hairline: palette.darkOutline,
      success: const Color(0xFF7FE0B5),
      successSoft: const Color(0xFF1C3F39),
      warning: SukunColors.saffron,
      warningSoft: const Color(0xFF3F3722),
      error: const Color(0xFFFFB4AB),
      errorSoft: const Color(0xFF4A2A2C),
    );
  }

  /// Titles and body text.
  final Color ink;

  /// Secondary text and quiet icons.
  final Color muted;

  /// Accent text and icons.
  final Color strong;

  /// Icons with no status meaning.
  final Color neutral;

  /// Cards, sheets and rows.
  final Color card;

  /// The selected thumb of a segmented control, on top of [tint].
  final Color raised;

  final Color tint;
  final Color tintSoft;
  final Color tintPale;
  final Color neutralSoft;
  final Color hairline;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color error;
  final Color errorSoft;
}

extension SukunTonesContext on BuildContext {
  SukunTones get tones => SukunTones.of(this);

  /// The primary colour for text and icons. At night the button colour is too
  /// deep to read on a card, so the lighter accent takes its place.
  Color get accentText {
    final theme = Theme.of(this);
    return theme.brightness == Brightness.dark
        ? SukunColors.active.darkAccent
        : theme.colorScheme.primary;
  }
}
