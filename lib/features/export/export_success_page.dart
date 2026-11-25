import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/storage/activity_log.dart';
import '../../core/widgets/common.dart';
import '../home/app_shell.dart';
import 'export_service.dart';

/// Screen 24: export success.
class ExportSuccessPage extends StatefulWidget {
  const ExportSuccessPage({super.key, required this.result});
  final ExportResult? result;

  @override
  State<ExportSuccessPage> createState() => _ExportSuccessPageState();
}

class _ExportSuccessPageState extends State<ExportSuccessPage> {
  var _savedToLibrary = false;

  Future<void> _saveToLibrary(ExportResult r) async {
    final services = context.services;
    for (final f in r.files) {
      await services.library.add(
        name: f.fileName,
        mimeType: f.mimeType,
        bytes: f.bytes,
        redactions: r.redactions,
        verified: r.verified,
      );
    }
    await services.activity.record(
      kind: ActivityKind.saved,
      documentName: r.files.first.fileName,
      documentKind: r.documentKind,
      redactions: r.redactions,
      verified: r.verified,
    );
    if (!mounted) return;
    setState(() => _savedToLibrary = true);
    showSnack(context, services.library.state.persistent
        ? 'Saved to your Library (redacted copy only).'
        : 'Added to Library for this browser session.');
  }

  void _finish() {
    // Clear the original and all derived data from memory (PRD §9).
    context.services.session.clear();
    context.go(Routes.home);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    if (r == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.check_circle_outline,
          title: 'Nothing to show',
          message: 'Export again from the document screen.',
          action: FilledButton(onPressed: () => context.go(Routes.home), child: const Text('Home')),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: true),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.page),
        children: [
          ContentWidth(
            maxWidth: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(color: context.palette.safeBg, shape: BoxShape.circle),
                    child: const Icon(Icons.verified_user_rounded, color: AppColors.safe, size: 54),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Ready to share', textAlign: TextAlign.center, style: context.text.headlineSmall),
                const SizedBox(height: 6),
                Text('Sensitive information has been redacted.',
                    textAlign: TextAlign.center, style: context.text.bodyMedium?.copyWith(color: context.palette.muted)),
                const SizedBox(height: 20),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final f in r.files)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              IconWell(icon: f.mimeType == 'application/pdf'
                                  ? Icons.picture_as_pdf_rounded
                                  : f.mimeType.startsWith('image/')
                                      ? Icons.image_rounded
                                      : Icons.notes_rounded),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(f.fileName, style: context.text.titleSmall),
                                    Text(formatBytes(f.bytes.length), style: context.text.bodySmall),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 20),
                      for (final c in r.checks)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.check_rounded, color: AppColors.safe, size: 18),
                              const SizedBox(width: 8),
                              Expanded(child: Text(c, style: context.text.bodySmall?.copyWith(color: context.palette.title))),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                GradientButton(
                  label: 'Share again',
                  icon: Icons.ios_share_rounded,
                  onPressed: () => ExportService.share(r),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => ExportService.save(r),
                  icon: const Icon(Icons.download_rounded),
                  label: Text(kIsWeb ? 'Download' : 'Save to device'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _savedToLibrary ? null : () => _saveToLibrary(r),
                  icon: Icon(_savedToLibrary ? Icons.check_rounded : Icons.folder_open_rounded),
                  label: Text(_savedToLibrary ? 'Saved to Library' : 'Keep redacted copy in Library'),
                ),
                const SizedBox(height: 20),
                TextButton(onPressed: _finish, child: const Text('Finish & clear document from memory')),
                Text(
                  'Files already shared outside SafeShare AI are not affected by deletion here.',
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
