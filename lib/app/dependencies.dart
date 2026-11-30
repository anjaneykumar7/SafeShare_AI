import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privacy_guard/privacy_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/ai/ai_gateway.dart';
import '../core/ai/cloud_ai_service.dart';
import '../core/platform/platform_services.dart';
import '../core/platform/share_intake.dart';
import '../core/storage/activity_log.dart';
import '../core/storage/library_store.dart';
import '../core/storage/settings_store.dart';
import '../features/scanning/scan_session_cubit.dart';

/// Long-lived services, created once in [bootstrap].
class AppServices {
  AppServices._({
    required this.prefs,
    required this.platform,
    required this.cloud,
    required this.settings,
    required this.activity,
    required this.library,
    required this.ai,
    required this.session,
    required this.shareIntake,
  });

  factory AppServices.create({
    required SharedPreferences prefs,
    required PlatformServices platform,
    required CloudAiService cloud,
  }) =>
      _build(prefs: prefs, platform: platform, cloud: cloud);

  @visibleForTesting
  factory AppServices.createForTest({
    required SharedPreferences prefs,
    required PlatformServices platform,
    required CloudAiService cloud,
    required Connectivity connectivity,
  }) =>
      _build(prefs: prefs, platform: platform, cloud: cloud, connectivity: connectivity);

  static AppServices _build({
    required SharedPreferences prefs,
    required PlatformServices platform,
    required CloudAiService cloud,
    Connectivity? connectivity,
  }) {
    final settings = SettingsCubit(prefs);
    final activity = ActivityLog(prefs, enabled: () => settings.state.keepHistory);
    final library = LibraryStore(prefs, platform.library);
    final ai = AiGateway(
      platform: platform,
      cloud: cloud,
      prefs: prefs,
      localOnlyMode: () => settings.state.localOnlyMode,
      connectivity: connectivity,
    );
    final session = ScanSessionCubit(
      platform: platform,
      ai: ai,
      activity: activity,
      settings: settings,
    );
    return AppServices._(
      prefs: prefs,
      platform: platform,
      cloud: cloud,
      settings: settings,
      activity: activity,
      library: library,
      ai: ai,
      session: session,
      shareIntake: ShareIntake(),
    );
  }

  final SharedPreferences prefs;
  final PlatformServices platform;
  final CloudAiService cloud;
  final SettingsCubit settings;
  final ActivityLog activity;
  final LibraryStore library;
  final AiGateway ai;
  final ScanSessionCubit session;

  /// Files and text shared from other apps (Android share sheet).
  final ShareIntake shareIntake;

  /// A fresh guard using the user's current detection options.
  PrivacyGuard guard() => PrivacyGuard(options: settings.state.detectionOptions);
}

/// Provides [AppServices] and the long-lived cubits to the widget tree.
class AppScope extends StatelessWidget {
  const AppScope({super.key, required this.services, required this.child});

  final AppServices services;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: services.settings),
          BlocProvider.value(value: services.activity),
          BlocProvider.value(value: services.library),
          BlocProvider.value(value: services.ai),
          BlocProvider.value(value: services.session),
        ],
        child: child,
      ),
    );
  }
}

extension ServicesX on BuildContext {
  AppServices get services => RepositoryProvider.of<AppServices>(this);
}
