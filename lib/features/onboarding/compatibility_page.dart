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
        title: const Text('Device compatibility'),
        automaticallyImplyLeading: !widget.fromOnboarding,
      ),
      body: BlocBuilder<AiGateway, AiStatus>(
        builder: (context, s) {
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              Text('What runs on your ${platform.platformName.toLowerCase()} device',
                  style: context.text.headlineSmall),
              const SizedBox(height: 6),
              Text(
                'ShareLess adapts to your hardware. Unsupported features fall back to local deterministic mode. They never fall back silently to the cloud.',
                style: context.text.bodyMedium?.copyWith(color: context.palette.muted),
              ),
              const SizedBox(height: 20),
              _CheckRow(
                icon: Icons.rule_rounded,
                title: 'Pattern & checksum detection',
                subtitle: 'Aadhaar (Verhoeff), cards (Luhn), PAN, IFSC, UPI, secrets and more',
                ok: true,
                status: 'Ready',
              ),
              _CheckRow(
                icon: Icons.document_scanner_outlined,
                title: 'Local text recognition (OCR)',
                subtitle: s.checked ? s.ocrLabel : 'Checking…',
                ok: s.ocrAvailable,
                status: !s.checked ? '…' : (s.ocrAvailable ? 'Available' : 'Unavailable'),
                note: s.ocrAvailable ? null : 'Image text can still be redacted manually.',
              ),
              _CheckRow(
                icon: Icons.memory_rounded,
                title: 'On-device AI model',
                subtitle: s.onDevice.available
                    ? s.onDevice.provider?.label ?? 'Available'
                    : (s.onDevice.reason ?? 'Checking…'),
                ok: s.onDevice.available,
                status: !s.checked ? '…' : (s.onDevice.available ? 'Available' : 'Not available'),
                note: s.onDevice.available
                    ? 'Used for contextual detection and summaries.'
                    : 'Deterministic local mode will be used instead.',
              ),
              if (s.onDevice.status == 'downloadable' || s.onDevice.status == 'downloading')
                ModelDownloadCard(status: s.onDevice.status!),
              _CheckRow(
                icon: Icons.cloud_outlined,
                title: 'Cloud AI (Firebase AI Logic)',
                subtitle: s.cloudReady
                    ? '${s.cloudModel}${s.appCheckActive ? ' · App Check on' : ''}'
                    : (s.cloudConfigured ? (s.cloudError ?? 'Initialising…') : 'Not configured in this build'),
                ok: s.cloudReady,
                status: s.cloudReady ? 'On consent' : 'Off',
                note: 'Only ever receives sanitized text you approve.',
              ),
              _CheckRow(
                icon: s.online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                title: 'Network',
                subtitle: s.online ? 'Online' : 'Offline: local features keep working',
                ok: true,
                status: s.online ? 'Online' : 'Offline',
              ),
              const SizedBox(height: 16),
              InfoBanner(
                icon: Icons.lock_outline_rounded,
                title: 'No account required',
                message: 'Everything above works without signing in. History stores metadata only and can be turned off.',
                color: AppColors.safe,
                background: context.palette.safeBg,
              ),
              const SizedBox(height: 24),
              GradientButton(
                label: widget.fromOnboarding ? 'Get started' : 'Done',
                trailingIcon: Icons.arrow_forward_rounded,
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
        title: downloading ? 'Downloading the on-device model…' : 'On-device model available to download',
        message: downloading
            ? 'The system downloads the model in the background. This can take several minutes; keep the app open on Wi-Fi.'
            : 'Your device supports an on-device AI model. Download it once to enable private contextual detection, summaries and Q&A. No document data is sent.',
        action: downloading
            ? const LinearProgressIndicator()
            : FilledButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.download_rounded),
                label: const Text('Download model'),
              ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.ok,
    required this.status,
    this.note,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool ok;
  final String status;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SurfaceCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconWell(
              icon: icon,
              color: ok ? AppColors.safe : AppColors.warning,
              background: ok ? context.palette.safeBg : context.palette.warningBg,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleSmall),
                  const SizedBox(height: 2),
                  Text(subtitle, style: context.text.bodySmall),
                  if (note != null) ...[
                    const SizedBox(height: 4),
                    Text(note!, style: context.text.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            ok ? StatusPill.safe(context, status, icon: Icons.check_circle_outline) : StatusPill.warn(context, status),
          ],
        ),
      ),
    );
  }
}
