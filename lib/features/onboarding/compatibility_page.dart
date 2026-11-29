import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/ai/ai_gateway.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../home/app_shell.dart';
import '../settings/privacy_page.dart' show shortProvider;
import '../../core/platform/device_words.dart';

/// Screen 5: shows what this device can actually do, honestly.
class CompatibilityPage extends StatefulWidget {
  const CompatibilityPage({super.key, this.fromOnboarding = false});
  final bool fromOnboarding;

  @override
  State<CompatibilityPage> createState() => _CompatibilityPageState();
}

class _CompatibilityPageState extends State<CompatibilityPage> {
  @override
  void initState() {
    super.initState();
    context.services.ai.refresh();
  }

  Future<void> _continue() async {
    await context.services.settings.completeOnboarding();
    if (mounted) context.go(Routes.home);
  }

  @override
  Widget build(BuildContext context) {
    final platform = context.services.platform;
    return Scaffold(
      appBar: AppBar(title: const Text(''), automaticallyImplyLeading: !widget.fromOnboarding),
      body: BlocBuilder<AiGateway, AiStatus>(
        builder: (context, s) {
          final where = platform.platformName == 'Web' ? 'browser' : 'phone';
          final rows = [
            const _CheckRow(title: 'Find ID numbers and keys', status: 'Ready', ok: true),
            _CheckRow(
              title: 'Read text in images',
              status: !s.checked ? '…' : (s.ocrAvailable ? 'Ready' : 'Mark by hand'),
              ok: s.ocrAvailable,
            ),
            if (!kIsWeb || s.onDevice.available)
              _CheckRow(
                title: Here.ai,
                status: !s.checked
                    ? '…'
                    : s.onDevice.available
                    ? shortProvider(s.onDevice.provider?.label)
                    : 'Not available',
                ok: s.onDevice.available,
              ),
            _CheckRow(title: 'Cloud AI', status: s.cloudReady ? 'Asks each time' : 'Off', ok: s.cloudReady),
            _CheckRow(title: 'Internet', status: s.online ? 'Online' : 'Offline, still works', ok: true),
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 24),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Entrance(child: Text('What this $where can do', style: context.text.headlineSmall)),
                    const SizedBox(height: 6),
                    Entrance(
                      delay: Entrance.step(1),
                      child: GroupCard(dividerIndent: 52, children: [for (final r in rows) r]),
                    ),
                    if (s.onDevice.status == 'downloadable' || s.onDevice.status == 'downloading') ...[
                      const SizedBox(height: 12),
                      ModelDownloadCard(status: s.onDevice.status!),
                    ],
                    const SizedBox(height: 24),
                    Entrance(
                      delay: Entrance.step(2),
                      child: GradientButton(
                        label: widget.fromOnboarding ? 'Get started' : 'Done',
                        expand: true,
                        height: 54,
                        onPressed: widget.fromOnboarding ? _continue : () => context.pop(),
                      ),
                    ),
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

/// Lets the user start the on-device model download (Gemini Nano via AICore
/// on Android, Chrome's built-in model on the web). Never automatic.
class ModelDownloadCard extends StatefulWidget {
  const ModelDownloadCard({super.key, required this.status});
  final String status;

  @override
  State<ModelDownloadCard> createState() => _ModelDownloadCardState();
}

class _ModelDownloadCardState extends State<ModelDownloadCard> {
  var _busy = false;

  Future<void> _download() async {
    setState(() => _busy = true);
    final ok = await context.read<AiGateway>().downloadOnDeviceModel();
    if (!mounted) return;
    setState(() => _busy = false);
    showSnack(context, ok ? 'On-device model ready.' : 'The model is not ready yet. Try again later on Wi-Fi.');
  }

  @override
  Widget build(BuildContext context) {
    final downloading = _busy || widget.status == 'downloading';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InfoBanner(
        icon: Icons.download_for_offline_outlined,
        title: downloading ? 'Downloading ${Here.ai.toLowerCase()}…' : '${Here.ai} can be downloaded',
        message: downloading ? 'Keep the app open on Wi-Fi.' : 'Finds more and writes summaries, offline.',
        action: downloading
            ? const LinearProgressIndicator()
            : FilledButton(onPressed: _download, child: const Text('Download')),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.title, required this.status, required this.ok});

  final String title;
  final String status;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 16, 8),
        child: Row(
          children: [
            AnimatedSwitcher(
              duration: Motion.medium,
              transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
              child: Container(
                key: ValueKey(ok),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: ok ? context.colors.primary : null,
                  shape: BoxShape.circle,
                  border: ok ? null : Border.all(color: p.border, width: 1.5),
                ),
                child: Icon(ok ? Icons.check : Icons.remove, size: 15, color: ok ? context.colors.onPrimary : p.muted),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(title, style: context.text.bodyMedium)),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
              child: Text(
                status,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium?.copyWith(
                  color: ok ? p.title : p.muted,
                  fontWeight: ok ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
