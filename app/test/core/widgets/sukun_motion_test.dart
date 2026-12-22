import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sukun_life/app/theme/sukun_motion.dart';
import 'package:sukun_life/app/theme/sukun_theme.dart';
import 'package:sukun_life/core/widgets/sukun_design.dart';
import 'package:sukun_life/core/widgets/sukun_pressable.dart';

Widget _app(Widget child, {bool reduced = false, ThemeData? theme}) =>
    MaterialApp(
      theme: theme ?? SukunTheme.light(),
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: app!,
      ),
      home: Scaffold(body: Center(child: child)),
    );

double _surfaceScale(WidgetTester tester) => tester
    .widget<AnimatedScale>(
      find
          .descendant(
            of: find.byType(SukunPressable),
            matching: find.byType(AnimatedScale),
          )
          .first,
    )
    .scale;

void main() {
  testWidgets('a tappable surface shrinks while held and then recovers', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(SukunSurface(onTap: () => taps++, child: const Text('card'))),
    );
    expect(_surfaceScale(tester), 1);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('card')),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(_surfaceScale(tester), SukunPressable.cardScale);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_surfaceScale(tester), 1);
    expect(taps, 1);
  });

  testWidgets('a button inside a card does not move the card', (tester) async {
    await tester.pumpWidget(
      _app(
        SukunSurface(
          onTap: () {},
          child: IconButton(onPressed: () {}, icon: const Icon(Icons.menu)),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.menu)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(_surfaceScale(tester), 1);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion keeps taps working without movement', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(
        SukunSurface(onTap: () => taps++, child: const Text('card')),
        reduced: true,
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('card')),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(_surfaceScale(tester), 1);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  for (final (name, theme) in [
    ('light', SukunTheme.light),
    ('dark', SukunTheme.dark),
  ]) {
    testWidgets('$name buttons share one shape and answer a press', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          FilledButton(onPressed: () {}, child: const Text('go')),
          theme: theme(),
        ),
      );
      SukunButtonBorder shape() =>
          tester
                  .widget<Material>(
                    find.descendant(
                      of: find.byType(FilledButton),
                      matching: find.byType(Material),
                    ),
                  )
                  .shape!
              as SukunButtonBorder;
      expect(shape().press, 0);
      final size = tester.getSize(find.byType(FilledButton));
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('go')),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(shape().press, 1);
      expect(tester.getSize(find.byType(FilledButton)), size);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(shape().press, 0);
    });
  }

  test('the pressed outline is exactly the pressed scale, centred', () {
    const rect = Rect.fromLTWH(10, 10, 200, 50);
    final bounds = const SukunButtonBorder(
      radius: 14,
      press: 1,
    ).getOuterPath(rect).getBounds();
    expect(bounds.width, closeTo(200 * SukunButtonBorder.pressedScale, 0.01));
    expect(bounds.height, closeTo(50 * SukunButtonBorder.pressedScale, 0.01));
    expect(bounds.center.dx, closeTo(rect.center.dx, 0.01));
  });

  testWidgets('dialogs return their value and leave faster than they enter', (
    tester,
  ) async {
    bool? answer;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await showSukunDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('yes'),
                  ),
                ],
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final route =
        ModalRoute.of(tester.element(find.text('yes')))! as DialogRoute<bool>;
    expect(route.reverseTransitionDuration, lessThan(route.transitionDuration));
    await tester.tap(find.text('yes'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
    expect(find.text('yes'), findsNothing);
  });

  testWidgets('web pages fade in; bottom-bar destinations switch at once', (
    tester,
  ) async {
    const builder = SukunPageTransitionsBuilder();
    Future<Finder> fades(String name) async {
      final route = MaterialPageRoute<void>(
        settings: RouteSettings(name: name),
        builder: (_) => const SizedBox(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => KeyedSubtree(
              key: const Key('page'),
              child: builder.buildTransitions<void>(
                route,
                context,
                const AlwaysStoppedAnimation(0.5),
                const AlwaysStoppedAnimation(0),
                const Text('page'),
              ),
            ),
          ),
        ),
      );
      return find.descendant(
        of: find.byKey(const Key('page')),
        matching: find.byType(FadeTransition),
      );
    }

    expect(await fades('/prayer-times'), findsOneWidget);
    expect(await fades('/resources'), findsNothing);
    expect(
      builder.reverseTransitionDuration,
      lessThan(builder.transitionDuration),
    );
    expect(builder.transitionDuration.inMilliseconds, lessThan(300));
  });

  test('night hairlines are not the text colour', () {
    final scheme = SukunTheme.dark().colorScheme;
    expect(scheme.outlineVariant, scheme.outline);
    expect(scheme.outlineVariant, isNot(scheme.onSurface));
  });

  testWidgets('choice field follows the night surface', (tester) async {
    final theme = SukunTheme.dark();
    await tester.pumpWidget(
      _app(
        SukunChoiceField<int>(
          label: 'label',
          placeholder: 'pick',
          options: const [SukunChoiceOption(value: 1, title: 'one')],
          onChanged: (_) {},
        ),
        theme: theme,
      ),
    );
    final ink = tester.widget<Ink>(
      find.descendant(
        of: find.byType(SukunChoiceField<int>),
        matching: find.byType(Ink),
      ),
    );
    expect((ink.decoration! as BoxDecoration).color, theme.colorScheme.surface);
  });
}
