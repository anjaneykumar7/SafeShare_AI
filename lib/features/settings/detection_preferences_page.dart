import 'package:detection_engine/detection_engine.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/storage/settings_store.dart';
import '../../core/widgets/common.dart';
import '../home/app_shell.dart';

/// Screen 32: detection preferences.
class DetectionPreferencesPage extends StatelessWidget {
  const DetectionPreferencesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsCubit>();
    final disabled = settings.state.disabledCategories;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detection preferences'),
        actions: [
          if (disabled.isNotEmpty)
            TextButton(
              onPressed: () => settings.update((s) => s.copyWith(disabledCategories: const {})),
              child: const Text('Enable all'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.page),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InfoBanner(
                  icon: Icons.info_outline_rounded,
                  title: 'Turning a category off means it will not be suggested',
                  message: 'You can still redact anything manually. Residual scans before cloud requests always check every category.',
                  color: AppColors.warning,
                  background: context.palette.warningBg,
                ),
                for (final group in CategoryGroup.values) ...[
                  SectionHeader(group.label),
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Column(
                      children: [
                        for (final c in SensitiveCategory.values.where((c) => c.group == group))
                          SwitchListTile(
                            secondary: Icon(categoryIcon(c), color: severityColor(c.defaultSeverity)),
                            title: Text(c.label),
                            subtitle: Text('Default severity: ${c.defaultSeverity.name}'),
                            value: !disabled.contains(c),
                            onChanged: (v) => settings.toggleCategory(c, v),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
