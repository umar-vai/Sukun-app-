import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG contrast ratio between two opaque colours.
double contrastRatio(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// Checks the text's own colour against the nearest opaque surface drawn
/// behind it, whatever the theme is.
void expectReadable(WidgetTester tester, Finder text) {
  final color = tester.widget<Text>(text).style!.color!;
  Color? surface;
  tester.element(text).visitAncestorElements((element) {
    final widget = element.widget;
    final candidate = switch (widget) {
      ColoredBox(:final color) => color,
      Material(:final color, :final type)
          when type != MaterialType.transparency =>
        color ?? Theme.of(element).canvasColor,
      DecoratedBox(decoration: BoxDecoration(:final color)) => color,
      _ => null,
    };
    if (candidate == null || candidate.a < 1) return true;
    surface = candidate;
    return false;
  });
  expect(surface, isNotNull);
  expect(contrastRatio(color, surface!), greaterThanOrEqualTo(4.5));
}
