import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sukun_life/core/widgets/async_states.dart';
import 'package:sukun_life/core/widgets/sukun_celebration.dart';
import 'package:sukun_life/core/widgets/sukun_empty_illustration.dart';

void main() {
  Widget host(bool visible) => MaterialApp(
    home: Scaffold(
      body: SukunCelebration(
        visible: visible,
        builder: (context, celebrate) => Column(
          children: [
            Text('celebrate $celebrate'),
            SukunCompletionMark(animate: celebrate),
          ],
        ),
      ),
    ),
  );

  testWidgets('a day finished earlier opens without a celebration', (
    tester,
  ) async {
    await tester.pumpWidget(host(true));
    expect(find.text('celebrate false'), findsOneWidget);
  });

  testWidgets('finishing the day celebrates, undoing it hides the note', (
    tester,
  ) async {
    await tester.pumpWidget(host(false));
    expect(find.byType(SukunCompletionMark), findsNothing);
    await tester.pumpWidget(host(true));
    expect(find.text('celebrate true'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pumpWidget(host(false));
    expect(find.byType(SukunCompletionMark), findsNothing);
  });

  testWidgets('progress shows at once, then glides only on a change', (
    tester,
  ) async {
    Widget bar(double value) =>
        MaterialApp(home: SukunProgressBar(value: value));
    double shown() => tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value!;
    await tester.pumpWidget(bar(0.2));
    expect(shown(), 0.2);
    await tester.pumpWidget(bar(0.8));
    await tester.pump(const Duration(milliseconds: 60));
    expect(shown(), inExclusiveRange(0.2, 0.8));
    await tester.pumpAndSettle();
    expect(shown(), 0.8);
  });

  testWidgets('empty state fits a small phone with large text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: 1.4,
          child: child!,
        ),
        home: const Scaffold(
          body: AppEmptyState(
            title: 'এখনো কোনো পাঠ নেই',
            message: 'পরে আবার দেখুন।',
          ),
        ),
      ),
    );
    expect(find.byType(SukunEmptyIllustration), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
