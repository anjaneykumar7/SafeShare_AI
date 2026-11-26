import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/ai/ai_gateway.dart';
import '../../core/widgets/common.dart';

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
      appBar: AppBar(
        title: const Text(''),
        automaticallyImplyLeading: !widget.fromOnboarding,
      ),
      body: BlocBuilder<AiGateway, AiStatus>(
        builder: (context, s) {
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              Text('What this ${platform.platformName == 'Web' ? 'browser' : 'phone'} can do',
                  style: context.text.headlineSmall),
              const SizedBox(height: 16),
              const _CheckRow(title: 'Find ID numbers and keys', status: 'Ready', ok: true),
              _CheckRow(
                title: 'Read text in images',
                status: !s.checked ? '…' : (s.ocrAvailable ? 'Ready' : 'No, mark by hand'),
                detail: s.checked && s.ocrAvailable ? s.ocrLabel : null,
                ok: s.ocrAvailable,
              ),
              _CheckRow(
                title: 'Phone AI',
                status: !s.checked
                    ? '…'
                    : s.onDevice.available
                        ? (s.onDevice.provider?.label ?? 'Ready')
                        : 'Not available',
                ok: s.onDevice.available,
              ),
              if (s.onDevice.status == 'downloadable' || s.onDevice.status == 'downloading') ...[
                const SizedBox(height: 8),
                ModelDownloadCard(status: s.onDevice.status!),
              ],
              _CheckRow(
                title: 'Cloud AI',
                status: s.cloudReady ? 'Asks each time' : 'Off',
                ok: s.cloudReady,
              ),
              _CheckRow(title: 'Internet', status: s.online ? 'Online' : 'Offline, still works', ok: true),
              const Divider(),
              const SizedBox(height: 24),
              GradientButton(
                label: widget.fromOnboarding ? 'Get started' : 'Done',
                onPressed: widget.fromOnboarding ? _continue : () => context.pop(),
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
        title: downloading ? 'Downloading phone AI…' : 'Phone AI can be downloaded',
        message: downloading ? 'Keep the app open on Wi-Fi.' : 'Finds more and writes summaries, offline.',
        action: downloading
            ? const LinearProgressIndicator()
            : FilledButton(onPressed: _download, child: const Text('Download')),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.title, required this.status, required this.ok, this.detail});

  final String title;
  final String status;
  final bool ok;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.bodyMedium),
                    if (detail != null) Text(detail!, style: context.text.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                status,
                style: context.text.bodyMedium?.copyWith(
                  color: ok ? context.palette.title : context.palette.muted,
                  fontWeight: ok ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
