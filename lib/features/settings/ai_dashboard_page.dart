import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/theme.dart';
import '../../core/ai/ai_gateway.dart';
import '../../core/ai/ai_models.dart';
import '../../core/storage/settings_store.dart';
import '../../core/widgets/common.dart';
import '../home/app_shell.dart';

/// Screen 30: AI processing dashboard. Reports actual providers only.
class AiDashboardPage extends StatelessWidget {
  const AiDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final localOnly = context.select<SettingsCubit, bool>((s) => s.state.localOnlyMode);
    final platform = context.services.platform;
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI processing'),
        actions: [
          IconButton(tooltip: 'Re-check', onPressed: () => context.read<AiGateway>().refresh(), icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: BlocBuilder<AiGateway, AiStatus>(
        builder: (context, s) {
          final onDevice = s.log.where((l) => l.provider.mode == AiMode.onDevice).length;
          final cloud = s.log.where((l) => l.provider.mode == AiMode.cloud).length;
          final rows = <(String, String, bool)>[
            ('Platform', platform.platformName, true),
            ('Text recognition', s.ocrAvailable ? s.ocrLabel : 'Unavailable', s.ocrAvailable),
            ('On-device model', s.onDevice.available ? s.onDevice.provider!.label : (s.onDevice.reason ?? 'Unavailable'), s.onDevice.available),
            ('Cloud AI', s.cloudReady ? 'Firebase AI Logic · ${s.cloudModel}' : (s.cloudConfigured ? (s.cloudError ?? 'Not ready') : 'Not configured'), s.cloudReady),
            ('App Check', s.appCheckActive ? 'Active' : 'Inactive', s.appCheckActive),
            ('Local-only mode', localOnly ? 'On (cloud disabled)' : 'Off', true),
            ('Network', s.online ? 'Online' : 'Offline', true),
          ];
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: _Counter(label: 'On-device requests', value: onDevice, color: AppColors.safe)),
                        const SizedBox(width: 12),
                        Expanded(child: _Counter(label: 'Cloud requests', value: cloud, color: context.colors.primary)),
                      ],
                    ),
                    const SectionHeader('Capabilities'),
                    SurfaceCard(
                      child: Column(
                        children: [
                          for (final r in rows)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(r.$3 ? Icons.check_circle_rounded : Icons.remove_circle_outline_rounded,
                                      size: 20, color: r.$3 ? AppColors.safe : context.palette.muted),
                                  const SizedBox(width: 10),
                                  SizedBox(width: 130, child: Text(r.$1, style: context.text.bodySmall)),
                                  Expanded(child: Text(r.$2, style: context.text.bodyMedium)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const InfoBanner(
                      icon: Icons.policy_outlined,
                      title: 'Routing policy',
                      message: 'Original content → on-device only, never cloud.\n'
                          'Sanitized but not approved → on-device only.\n'
                          'Sanitized and approved → on-device preferred, cloud on request.\n'
                          'Offline or local-only → stay local or cancel.',
                    ),
                    SectionHeader(
                      'Recent requests (metadata only)',
                      trailing: s.log.isEmpty
                          ? null
                          : TextButton(onPressed: () => context.read<AiGateway>().clearLog(), child: const Text('Clear')),
                    ),
                    if (s.log.isEmpty)
                      Text('No AI requests yet.', style: context.text.bodySmall)
                    else
                      SurfaceCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (final l in s.log.take(30))
                              ListTile(
                                dense: true,
                                leading: Icon(
                                  l.provider.mode == AiMode.cloud ? Icons.cloud_outlined : Icons.smartphone_rounded,
                                  color: l.provider.mode == AiMode.cloud ? context.colors.primary : AppColors.safe,
                                ),
                                title: Text('${l.task} · ${l.provider.label}'),
                                subtitle: Text('${DateFormat('d MMM, HH:mm:ss').format(l.at)} · ${l.durationMs} ms'),
                                trailing: Text(l.status,
                                    style: context.text.labelMedium?.copyWith(
                                      color: l.status == 'ok' ? AppColors.safe : AppColors.risk,
                                    )),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),
                    Text('The log never contains prompts, document text or model output.', style: context.text.bodySmall),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$value', style: context.text.headlineMedium?.copyWith(color: color)),
          Text(label, style: context.text.bodySmall),
        ],
      ),
    );
  }
}
