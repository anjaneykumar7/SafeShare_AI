import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/ai_summary/summary_page.dart';
import '../features/cloud_consent/consent_page.dart';
import '../features/document_import/text_input_page.dart';
import '../features/document_preview/preview_page.dart';
import '../features/export/export_page.dart';
import '../features/export/export_success_page.dart';
import '../features/history/history_page.dart';
import '../features/home/app_shell.dart';
import '../features/home/home_page.dart';
import '../features/library/library_page.dart';
import '../features/onboarding/compatibility_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/onboarding/splash_page.dart';
import '../features/redaction/compare_page.dart';
import '../features/redaction/redaction_editor_page.dart';
import '../features/risk_report/results_page.dart';
import '../features/risk_report/risk_report_page.dart';
import '../features/scanning/analysis_page.dart';
import '../features/settings/about_page.dart';
import '../features/settings/ai_dashboard_page.dart';
import '../features/settings/detection_preferences_page.dart';
import '../features/settings/privacy_page.dart';

abstract final class Routes {
  static const splash = '/';
  static const onboarding = '/onboarding';
  static const compatibility = '/compatibility';
  static const home = '/home';
  static const history = '/history';
  static const library = '/library';
  static const privacy = '/privacy';
  static const text = '/text';
  static const preview = '/preview';
  static const analyze = '/analyze';
  static const results = '/results';
  static const risk = '/risk';
  static const redact = '/redact';
  static const compare = '/compare';
  static const consent = '/consent';
  static const summary = '/summary';
  static const export = '/export';
  static const exportDone = '/export/done';
  static const aiDashboard = '/ai-dashboard';
  static const detectionPrefs = '/detection-preferences';
  static const about = '/about';
}

final rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter buildRouter() {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Routes.splash,
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashPage()),
      GoRoute(path: Routes.onboarding, builder: (_, _) => const OnboardingPage()),
      GoRoute(
        path: Routes.compatibility,
        builder: (_, s) => CompatibilityPage(fromOnboarding: s.uri.queryParameters['onboarding'] == '1'),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: Routes.home, builder: (_, _) => const HomePage())]),
          StatefulShellBranch(routes: [GoRoute(path: Routes.history, builder: (_, _) => const HistoryPage())]),
          StatefulShellBranch(routes: [GoRoute(path: Routes.library, builder: (_, _) => const LibraryPage())]),
          StatefulShellBranch(routes: [GoRoute(path: Routes.privacy, builder: (_, _) => const PrivacyPage())]),
        ],
      ),
      GoRoute(path: Routes.text, builder: (_, _) => const TextInputPage()),
      GoRoute(path: Routes.preview, builder: (_, _) => const PreviewPage()),
      GoRoute(path: Routes.analyze, builder: (_, _) => const AnalysisPage()),
      GoRoute(path: Routes.results, builder: (_, _) => const ResultsPage()),
      GoRoute(path: Routes.risk, builder: (_, _) => const RiskReportPage()),
      GoRoute(path: Routes.redact, builder: (_, _) => const RedactionEditorPage()),
      GoRoute(path: Routes.compare, builder: (_, _) => const ComparePage()),
      GoRoute(
        path: Routes.consent,
        builder: (_, s) => ConsentPage(args: s.extra is ConsentArgs ? s.extra! as ConsentArgs : const ConsentArgs.summary()),
      ),
      GoRoute(path: Routes.summary, builder: (_, _) => const SummaryPage()),
      GoRoute(path: Routes.export, builder: (_, _) => const ExportPage()),
      GoRoute(
        path: Routes.exportDone,
        builder: (_, s) => ExportSuccessPage(result: s.extra is ExportResult ? s.extra! as ExportResult : null),
      ),
      GoRoute(path: Routes.aiDashboard, builder: (_, _) => const AiDashboardPage()),
      GoRoute(path: Routes.detectionPrefs, builder: (_, _) => const DetectionPreferencesPage()),
      GoRoute(path: Routes.about, builder: (_, _) => const AboutPage()),
    ],
  );
}
