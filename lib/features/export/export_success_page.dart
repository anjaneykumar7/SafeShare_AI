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
        ? 'Saved to Library.'
        : 'Saved to Library until you close this tab.');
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
                const Align(alignment: Alignment.centerLeft, child: Icon(Icons.check, color: AppColors.safe, size: 32)),
                const SizedBox(height: 10),
                Text('Done', style: context.text.headlineLarge),
                const SizedBox(height: 4),
                Text('${r.redactions} blacked out.', style: context.text.bodyMedium?.copyWith(color: context.palette.muted)),
                const SizedBox(height: 18),
                for (final f in r.files) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Expanded(child: Text(f.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall)),
                        const SizedBox(width: 12),
                        Text(formatBytes(f.bytes.length), style: context.text.bodySmall),
                      ],
                    ),
                  ),
                ],
                const Divider(),
                const SizedBox(height: 22),
                GradientButton(label: 'Share again', onPressed: () => ExportService.share(r)),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => ExportService.save(r),
                  child: Text(kIsWeb ? 'Download' : 'Save'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _savedToLibrary ? null : () => _saveToLibrary(r),
                  child: Text(_savedToLibrary ? 'In your Library' : 'Keep in Library'),
                ),
                const SizedBox(height: 12),
                TextButton(onPressed: _finish, child: const Text('Finish and clear')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
