import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:safeshare_ai/app/app.dart';
import 'package:safeshare_ai/app/dependencies.dart';

import 'helpers.dart';

void main() {
  testWidgets('first launch shows onboarding', (tester) async {
    final services = await testServices();
    await tester.pumpWidget(AppScope(services: services, child: const SafeShareApp()));
    expect(find.text('SafeShare AI'), findsWidgets);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to SafeShare AI'), findsOneWidget);
  });

  testWidgets('returning user lands on the home dashboard', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final services = await testServices(prefs: {'settings.v1': '{"onboardingDone":true}'});
    await tester.pumpWidget(AppScope(services: services, child: const SafeShareApp()));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Scan or Upload Document'), findsOneWidget);
    expect(find.text('Privacy Status'), findsOneWidget);
    expect(find.text('Paste Text'), findsOneWidget);
    // Bottom navigation (PRD §6).
    for (final label in ['Home', 'History', 'Library', 'Privacy']) {
      expect(find.text(label), findsWidgets);
    }
  });
}
