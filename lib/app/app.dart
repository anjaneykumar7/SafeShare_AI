import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage/settings_store.dart';
import 'router.dart';
import 'theme.dart';

class ShareLessApp extends StatefulWidget {
  const ShareLessApp({super.key});

  @override
  State<ShareLessApp> createState() => _ShareLessAppState();
}

class _ShareLessAppState extends State<ShareLessApp> {
  late final GoRouter _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<SettingsCubit, ThemeMode>((c) => c.state.themeMode);
    return MaterialApp.router(
      title: 'ShareLess',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: _router,
      // Layouts are tested up to 130% text; larger system sizes are capped
      // there so buttons and rows keep their shape.
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: media.textScaler.clamp(maxScaleFactor: 1.3)),
          child: child!,
        );
      },
    );
  }
}
