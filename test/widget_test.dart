import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shareless/app/app.dart';
import 'package:shareless/app/dependencies.dart';

import 'helpers.dart';

void main() {
  testWidgets('first launch shows onboarding', (tester) async {
    final services = await testServices();
    await tester.pumpWidget(AppScope(services: services, child: const ShareLessApp()));
    expect(find.text('ShareLess'), findsWidgets);
    await tester.pump(const Duration(seconds: 2));
    // The onboarding drawings loop, so wait a fixed time instead of settling.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Hide what you don\u2019t want to share.'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('It stays on your phone.'), findsOneWidget);
  });

  testWidgets('onboarding comes to rest when the system turns animations off', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final services = await testServices();
    await tester.pumpWidget(AppScope(services: services, child: const ShareLessApp()));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Hide what you don\u2019t want to share.'), findsOneWidget);
  });

  testWidgets('returning user lands on the home dashboard', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final services = await testServices(prefs: {'settings.v1': '{"onboardingDone":true}'});
    await tester.pumpWidget(AppScope(services: services, child: const ShareLessApp()));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Black it out\nbefore you share.'), findsOneWidget);
    expect(find.text('Choose a photo or screenshot'), findsOneWidget);
    expect(find.text('Paste text'), findsOneWidget);
    expect(find.text('Try a sample'), findsOneWidget);
    // Bottom navigation (PRD §6).
    for (final label in ['Home', 'History', 'Library', 'Privacy']) {
      expect(find.text(label), findsWidgets);
    }
  });
}
