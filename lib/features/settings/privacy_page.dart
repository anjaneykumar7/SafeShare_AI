import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/ai/ai_gateway.dart';
import '../../core/storage/library_store.dart';
import '../../core/storage/settings_store.dart';
import '../../core/widgets/common.dart';
import '../home/app_shell.dart';
import '../onboarding/compatibility_page.dart';

/// Screens 31 & 34: privacy settings and storage management.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  Future<void> _clearAll(BuildContext context) async {
    final services = context.services;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete all local data?'),
        content: const Text(
            'Clears history, library items, AI request log and the open document. Files already shared outside the app are not affected.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    services.session.clear();
    await services.activity.clear();
    await services.library.clear();
    await services.ai.clearLog();
    if (context.mounted) showSnack(context, 'All local data deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsCubit>();
    final s = settings.state;
    final ai = context.watch<AiGateway>().state;
    final library = context.watch<LibraryStore>().state;
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 32),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Group('AI'),
                _Row(
                  title: 'On this phone',
                  value: ai.onDevice.available ? (ai.onDevice.provider?.label ?? 'Ready') : 'Not available',
                  onTap: () => context.push(Routes.aiDashboard),
                ),
                if (ai.onDevice.status == 'downloadable' || ai.onDevice.status == 'downloading') ...[
                  const SizedBox(height: 8),
                  ModelDownloadCard(status: ai.onDevice.status!),
                  const SizedBox(height: 8),
                ],
                const Divider(),
                _Row(
                  title: 'Cloud',
                  value: s.localOnlyMode ? 'Off' : (ai.cloudReady ? 'Asks each time' : 'Not set up'),
                  onTap: () => context.push(Routes.aiDashboard),
                ),
                const Divider(),
                _Switch('Never use the cloud', s.localOnlyMode, settings.setLocalOnly),
                const Divider(),
                _Switch('Use phone AI to find more', s.useOnDeviceAiForDetection, settings.setUseOnDeviceAi),
                const _Group('Finding'),
                _Switch('Code secrets (.env, tokens)', s.developerMode, settings.setDeveloperMode),
                const Divider(),
                _Row(
                  title: 'What to look for',
                  value: s.disabledCategories.isEmpty ? 'Everything' : '${s.disabledCategories.length} off',
                  onTap: () => context.push(Routes.detectionPrefs),
                ),
                const _Group('Storage'),
                _Switch('Keep history', s.keepHistory, settings.setKeepHistory),
                const Divider(),
                _Row(
                  title: 'Library',
                  value: library.items.isEmpty ? 'Empty' : '${library.items.length} · ${formatBytes(library.totalBytes)}',
                  trailing: TextButton(
                    onPressed: library.items.isEmpty ? null : () => context.read<LibraryStore>().clear(),
                    child: const Text('Clear'),
                  ),
                ),
                const Divider(),
                InkWell(
                  onTap: () => _clearAll(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text('Delete everything', style: context.text.bodyMedium?.copyWith(color: AppColors.risk)),
                  ),
                ),
                const _Group('Look'),
                TextTabs<ThemeMode>(
                  items: const [(ThemeMode.system, 'System'), (ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark')],
                  selected: s.themeMode,
                  onSelected: settings.setThemeMode,
                ),
                const _Group('More'),
                _Row(title: 'AI activity', onTap: () => context.push(Routes.aiDashboard)),
                const Divider(),
                _Row(title: 'What this phone can do', onTap: () => context.push(Routes.compatibility)),
                const Divider(),
                _Row(title: 'Help and about', onTap: () => context.push(Routes.about)),
                const SizedBox(height: 24),
                Text('Cloud AI always asks first and only gets blacked-out text.', style: context.text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 4),
      child: Text(title, style: context.text.labelMedium?.copyWith(color: context.palette.muted)),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, this.value, this.onTap, this.trailing});
  final String title;
  final String? value;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: trailing == null ? 14 : 4),
        child: Row(
          children: [
            Expanded(child: Text(title, style: context.text.bodyMedium)),
            if (value != null)
              Flexible(
                child: Text(value!,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium?.copyWith(color: context.palette.muted)),
              ),
            ?trailing,
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 20, color: context.palette.muted),
            ],
          ],
        ),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch(this.title, this.value, this.onChanged);
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: onChanged,
      title: Text(title, style: context.text.bodyMedium),
    );
  }
}
