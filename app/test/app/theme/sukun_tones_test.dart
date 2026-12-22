import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sukun_life/app/theme/sukun_accent_palette.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';
import 'package:sukun_life/app/theme/sukun_theme.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';

import '../../support/contrast.dart';

void main() {
  tearDown(() => SukunColors.setPalette(SukunAccentPalette.sukunBlue));

  for (final palette in SukunAccentPalette.values) {
    testWidgets('night text and icons are readable with ${palette.name}', (
      _,
    ) async {
      SukunColors.setPalette(palette);
      final tones = SukunTones.forBrightness(Brightness.dark);
      final surfaces = {
        'page': palette.colors.darkBackground,
        'card': tones.card,
        'tint': tones.tint,
        'raised': tones.raised,
      };
      final text = {
        'ink': tones.ink,
        'muted': tones.muted,
        'strong': tones.strong,
        'neutral': tones.neutral,
      };
      for (final s in surfaces.entries) {
        for (final t in text.entries) {
          // The selected thumb only ever carries ink or accent text.
          if (s.key == 'raised' && t.key == 'muted') continue;
          expect(
            contrastRatio(t.value, s.value),
            greaterThanOrEqualTo(4.5),
            reason: '${t.key} on ${s.key}',
          );
        }
      }
      for (final (fg, bg) in [
        (tones.success, tones.successSoft),
        (tones.warning, tones.warningSoft),
        (tones.error, tones.errorSoft),
        (tones.success, tones.card),
        (tones.warning, tones.card),
        (tones.error, tones.card),
      ]) {
        expect(contrastRatio(fg, bg), greaterThanOrEqualTo(4.5));
      }

      final theme = SukunTheme.dark(accentPalette: palette);
      final button = theme.textButtonTheme.style!.foregroundColor!.resolve({})!;
      expect(contrastRatio(button, tones.card), greaterThanOrEqualTo(4.5));
    });
  }

  test('day tones are the unchanged brand tokens', () {
    final tones = SukunTones.forBrightness(Brightness.light);
    expect(tones.ink, SukunColors.nightNavy);
    expect(tones.muted, SukunColors.muted);
    expect(tones.strong, SukunColors.deepTide);
    expect(tones.tint, SukunColors.mist);
    expect(tones.card, Colors.white);
  });
}
