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
      appBar: AppBar(title: const Text('AI & Privacy'), centerTitle: false),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 32),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader('Hybrid AI processing', padding: EdgeInsets.fromLTRB(0, 4, 0, 10)),
                SurfaceCard(
                  onTap: () => context.push(Routes.aiDashboard),
                  child: Row(
                    children: [
                      IconWell(
                        icon: Icons.smartphone_rounded,
                        color: AppColors.safe,
                        background: context.palette.safeBg,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('On-device AI', style: context.text.titleSmall),
                            Text(
                              ai.onDevice.available
                                  ? '${ai.onDevice.provider?.label}: private, offline analysis'
                                  : 'Not available here: deterministic rules + ${ai.ocrAvailable ? 'local OCR' : 'manual redaction'}',
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(ai.onDevice.available ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                          color: ai.onDevice.available ? AppColors.safe : AppColors.warning),
                    ],
                  ),
                ),
                if (ai.onDevice.status == 'downloadable' || ai.onDevice.status == 'downloading') ...[
                  const SizedBox(height: 8),
                  ModelDownloadCard(status: ai.onDevice.status!),
                ],
                const SizedBox(height: 8),
                SurfaceCard(
                  onTap: () => context.push(Routes.aiDashboard),
                  child: Row(
                    children: [
                      const IconWell(icon: Icons.cloud_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Cloud AI (Firebase AI Logic)', style: context.text.titleSmall),
                            Text(
                              ai.cloudReady
                                  ? 'Deeper summaries and Q&A on sanitized text only'
                                  : 'Not configured in this build',
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(ai.cloudReady ? Icons.check_circle_rounded : Icons.remove_circle_outline,
                          color: ai.cloudReady ? AppColors.safe : context.palette.muted),
                    ],
                  ),
                ),
                const SectionHeader('Cloud processing control'),
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: s.localOnlyMode,
                        onChanged: settings.setLocalOnly,
                        title: const Text('Local-only mode'),
                        subtitle: const Text('Never make cloud requests, even with consent'),
                      ),
                      const Divider(),
                      const _LockedRow('Always ask before using cloud AI'),
                      const _LockedRow('Never send original content'),
                      const _LockedRow('Send only sanitized, approved text'),
                      const _LockedRow('No advertising or tracking SDKs'),
                    ],
                  ),
                ),
                const SectionHeader('Detection'),
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: s.useOnDeviceAiForDetection,
                        onChanged: settings.setUseOnDeviceAi,
                        title: const Text('Use on-device AI for detection'),
                        subtitle: const Text('Only when a local model is available'),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: s.developerMode,
                        onChanged: settings.setDeveloperMode,
                        title: const Text('Developer privacy mode'),
                        subtitle: const Text('.env secrets and high-entropy tokens'),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Detection preferences'),
                        subtitle: Text(s.disabledCategories.isEmpty
                            ? 'All categories enabled'
                            : '${s.disabledCategories.length} categor${s.disabledCategories.length == 1 ? 'y' : 'ies'} off'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(Routes.detectionPrefs),
                      ),
                    ],
                  ),
                ),
                const SectionHeader('Retention & storage'),
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: s.keepHistory,
                        onChanged: settings.setKeepHistory,
                        title: const Text('Keep activity history'),
                        subtitle: const Text('Metadata only: file name, counts, timestamps'),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Library'),
                        subtitle: Text('${library.items.length} redacted item(s) · ${formatBytes(library.totalBytes)}'),
                        trailing: TextButton(
                          onPressed: library.items.isEmpty ? null : () => context.read<LibraryStore>().clear(),
                          child: const Text('Clear'),
                        ),
                      ),
                      const ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Session documents'),
                        subtitle: Text('Kept in memory only and cleared on finish or restart; temp files cleaned on startup'),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Delete all local data', style: TextStyle(color: AppColors.risk)),
                        leading: const Icon(Icons.delete_forever_outlined, color: AppColors.risk),
                        onTap: () => _clearAll(context),
                      ),
                    ],
                  ),
                ),
                const SectionHeader('Appearance'),
                SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto_outlined)),
                    ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
                  ],
                  selected: {s.themeMode},
                  onSelectionChanged: (v) => settings.setThemeMode(v.first),
                ),
                const SectionHeader('More'),
                SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.insights_rounded),
                        title: const Text('AI processing dashboard'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(Routes.aiDashboard),
                      ),
                      ListTile(
                        leading: const Icon(Icons.devices_rounded),
                        title: const Text('Device compatibility'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(Routes.compatibility),
                      ),
                      ListTile(
                        leading: const Icon(Icons.help_outline_rounded),
                        title: const Text('Help, privacy policy & about'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(Routes.about),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LockedRow extends StatelessWidget {
  const _LockedRow(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.text.bodyMedium)),
          const Tooltip(
            message: 'Privacy invariant: cannot be turned off',
            child: Icon(Icons.check_circle_rounded, color: AppColors.safe),
          ),
        ],
      ),
    );
  }
}
