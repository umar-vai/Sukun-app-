import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sukun_life/features/home/presentation/public_welcome_screen.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';

void main() {
  for (final size in const [Size(360, 640), Size(1140, 900)]) {
    testWidgets('welcome page stays usable at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const PublicWelcomeScreen()),
          GoRoute(path: '/login', builder: (_, _) => const Text('Login route')),
          GoRoute(
            path: '/resources',
            builder: (_, _) => const Text('Resources route'),
          ),
          GoRoute(
            path: '/announcements',
            builder: (_, _) => const Text('Notices route'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(
        find.text('যত্ন, চর্চা ও প্রশান্তির পথে সুকুন লাইফ'),
        findsOneWidget,
      );
      expect(
        find.text(
          'ব্রাউজারে ব্যবহার করুন। Android অ্যাপের ইনস্টল ও আপডেট Google Play Store-এর মাধ্যমেই হবে।',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      final loginButton = find.widgetWithText(OutlinedButton, 'লগইন');
      await tester.ensureVisible(loginButton);
      await tester.pumpAndSettle();
      await tester.tap(loginButton);
      await tester.pumpAndSettle();
      expect(find.text('Login route'), findsOneWidget);
    });
  }

  testWidgets('Guest light surfaces remain readable in dark mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const PublicWelcomeScreen()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: ThemeData.dark(), routerConfig: router),
    );
    await tester.pumpAndSettle();

    final sectionTitle = tester.widget<Text>(find.text('সুকুন লাইফে যা পাবেন'));
    expect(sectionTitle.style?.color, SukunColors.nightNavy);

    final whiteCardTitle = tester.widget<Text>(find.text('ইসলামিক পাঠ ও অডিও'));
    expect(whiteCardTitle.style?.color, SukunColors.nightNavy);

    expect(
      find.text(
          'ব্রাউজারে ব্যবহার করুন। Android অ্যাপের ইনস্টল ও আপডেট Google Play Store-এর মাধ্যমেই হবে।',
        ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
