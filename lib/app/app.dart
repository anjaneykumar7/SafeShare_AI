import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage/settings_store.dart';
import 'router.dart';
import 'theme.dart';

class SafeShareApp extends StatefulWidget {
  const SafeShareApp({super.key});

  @override
  State<SafeShareApp> createState() => _SafeShareAppState();
}

class _SafeShareAppState extends State<SafeShareApp> {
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
      title: 'SafeShare AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: _router,
    );
  }
}
