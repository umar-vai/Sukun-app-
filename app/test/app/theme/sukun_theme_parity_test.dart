import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sukun_life/app/theme/sukun_accent_palette.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';
import 'package:sukun_life/app/theme/sukun_theme.dart';
import 'package:sukun_life/core/widgets/sukun_design.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  final (hi, lo) = x > y ? (x, y) : (y, x);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  tearDown(() => SukunColors.setPalette(SukunAccentPalette.sukunBlue));

  for (final palette in SukunAccentPalette.values) {
    testWidgets('day and night share one component shape: ${palette.name}', (
      tester,
    ) async {
      SukunColors.setPalette(palette);
      final light = SukunTheme.light(accentPalette: palette);
      final dark = SukunTheme.dark(accentPalette: palette);

      expect(dark.cardTheme.shape, light.cardTheme.shape);
      expect(dark.appBarTheme.toolbarHeight, light.appBarTheme.toolbarHeight);
      expect(
        dark.appBarTheme.titleTextStyle?.fontSize,
        light.appBarTheme.titleTextStyle?.fontSize,
      );
      expect(dark.chipTheme.shape, light.chipTheme.shape);
      expect(
        dark.inputDecorationTheme.contentPadding,
        light.inputDecorationTheme.contentPadding,
      );
      expect(
        dark.floatingActionButtonTheme.backgroundColor,
        light.floatingActionButtonTheme.backgroundColor,
      );

      for (final theme in [light, dark]) {
        final button = theme.filledButtonTheme.style!;
        expect(
          _contrast(
            button.backgroundColor!.resolve({})!,
            button.foregroundColor!.resolve({})!,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(theme.iconTheme.color, theme.colorScheme.onSurface);
        expect(
          _contrast(
            theme.chipTheme.selectedColor!,
            theme.chipTheme.checkmarkColor!,
          ),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  }

  testWidgets('plan stepper counts in Bangla digits', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SukunStepper(current: 0))),
    );
    expect(find.text('১. ${sukunPlanFlowSteps.first}'), findsOneWidget);
  });
}
