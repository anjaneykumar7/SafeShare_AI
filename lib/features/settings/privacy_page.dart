import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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
import '../../core/platform/device_words.dart';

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
          'Clears history, library items, AI request log and the open document. Files already shared outside the app are not affected.',
        ),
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
                GroupCard(
                  title: 'AI',
                  children: [
                    if (!kIsWeb || ai.onDevice.available)
                      SettingRow(
                        title: Here.onThis,
                        value: ai.onDevice.available ? shortProvider(ai.onDevice.provider?.label) : 'Not available',
                        onTap: () => context.push(Routes.aiDashboard),
                      ),
                    SettingRow(
                      title: 'Cloud',
                      value: s.localOnlyMode ? 'Off' : (ai.cloudReady ? 'Asks each time' : 'Not set up'),
                      onTap: () => context.push(Routes.aiDashboard),
                    ),
                    SwitchRow(title: 'Never use the cloud', value: s.localOnlyMode, onChanged: settings.setLocalOnly),
                    if (!kIsWeb || ai.onDevice.available)
                      SwitchRow(
                        title: 'Use ${Here.device} AI to find more',
                        value: s.useOnDeviceAiForDetection,
                        onChanged: settings.setUseOnDeviceAi,
                      ),
                  ],
                ),
                if (ai.onDevice.status == 'downloadable' || ai.onDevice.status == 'downloading') ...[
                  const SizedBox(height: 10),
                  ModelDownloadCard(status: ai.onDevice.status!),
                ],
                GroupCard(
                  title: 'Finding',
                  children: [
                    SwitchRow(
                      title: 'Code secrets (.env, tokens)',
                      value: s.developerMode,
                      onChanged: settings.setDeveloperMode,
                    ),
                    SettingRow(
                      title: 'What to look for',
                      value: s.disabledCategories.isEmpty ? 'Everything' : '${s.disabledCategories.length} off',
                      onTap: () => context.push(Routes.detectionPrefs),
                    ),
                  ],
                ),
                GroupCard(
                  title: 'Storage',
                  children: [
                    SwitchRow(title: 'Keep history', value: s.keepHistory, onChanged: settings.setKeepHistory),
                    SettingRow(
                      title: 'Library',
                      value: library.items.isEmpty
                          ? 'Empty'
                          : '${library.items.length} · ${formatBytes(library.totalBytes)}',
                      trailing: library.items.isEmpty
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: TextButton(
                                onPressed: () => context.read<LibraryStore>().clear(),
                                child: const Text('Clear'),
                              ),
                            ),
                    ),
                    SettingRow(title: 'Delete everything', color: AppColors.risk, onTap: () => _clearAll(context)),
                  ],
                ),
                const _Group('Look'),
                SlidingChoice<ThemeMode>(
                  items: const [(ThemeMode.system, 'System'), (ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark')],
                  selected: s.themeMode,
                  onSelected: settings.setThemeMode,
                ),
                GroupCard(
                  title: 'More',
                  children: [
                    SettingRow(title: 'AI activity', onTap: () => context.push(Routes.aiDashboard)),
                    SettingRow(title: 'What this phone can do', onTap: () => context.push(Routes.compatibility)),
                    SettingRow(title: 'Help and about', onTap: () => context.push(Routes.about)),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_outline, size: 16, color: context.palette.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cloud AI always asks first and only gets blacked-out text.',
                        style: context.text.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Gemini Nano (Android AICore)" -> "Gemini Nano": fits a settings row.
String shortProvider(String? label) {
  if (label == null || label.isEmpty) return 'Ready';
  final i = label.indexOf(' (');
  return i > 0 ? label.substring(0, i) : label;
}

class _Group extends StatelessWidget {
  const _Group(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
      child: Text(title, style: context.text.labelMedium?.copyWith(color: context.palette.muted)),
    );
  }
}
