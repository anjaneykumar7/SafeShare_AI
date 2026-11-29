import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/storage/activity_log.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_canvas.dart';
import '../document_preview/preview_page.dart';
import '../home/app_shell.dart';
import '../redaction/apply_redactions.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';
import 'export_service.dart';

export 'export_service.dart' show ExportResult;

/// Screen 23: export settings with residual scan result.
class ExportPage extends StatefulWidget {
  const ExportPage({super.key});

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  ExportFormat? _format;
  var _busy = false;

  Future<ExportResult?> _build(ScanSessionState s) async {
    setState(() => _busy = true);
    try {
      return await ExportService.build(s, _format ?? ExportService.formatsFor(s.document!.kind).first);
    } catch (e) {
      if (mounted) showSnack(context, 'Export failed: $e');
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run(ScanSessionState s, {required bool share}) async {
    final result = await _build(s);
    if (result == null || !mounted) return;
    final services = context.services;
    var ok = false;
    try {
      ok = share ? await ExportService.share(result) : await ExportService.save(result);
    } catch (e) {
      if (mounted) showSnack(context, '${share ? 'Share' : 'Save'} failed: $e');
      return;
    }
    if (!mounted) return;
    if (!ok && !share && !kIsWeb) {
      showSnack(context, 'Save cancelled.');
      return;
    }
    await services.activity.record(
      kind: share ? ActivityKind.share : ActivityKind.export,
      documentName: result.files.first.fileName,
      documentKind: s.document!.kind.label,
      redactions: result.redactions,
      verified: result.verified,
      riskScore: s.risk.score,
      detail: result.format.label,
    );
    if (mounted) context.push(Routes.exportDone, extra: result);
  }

  Future<void> _fixResidual(ScanSessionState s) async {
    final out = s.output!;
    context.read<ScanSessionCubit>().coverResidual(
      [...out.residualPixels, ...out.residualText],
      regions: out.residualPixelRegions,
    );
    await applyRedactionsAndContinue(context, next: null);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScanSessionCubit, ScanSessionState>(
      builder: (context, s) {
        if (s.document == null) return const MissingDocumentPage();
        final out = s.output;
        if (out == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Export')),
            body: EmptyState(
              icon: Icons.format_color_fill_outlined,
              title: 'Marks changed',
              message: 'Black them out again to make a new copy.',
              action: FilledButton(onPressed: () => applyRedactionsAndContinue(context, next: Routes.export), child: const Text('Black out')),
            ),
          );
        }
        final formats = ExportService.formatsFor(s.document!.kind);
        final format = _format ?? formats.first;
        final residual = [...out.residualText, ...out.residualPixels];
        return Scaffold(
          appBar: AppBar(title: const Text('Ready to share')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.page, 4, AppSpacing.page, AppSpacing.page),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.palette.tint,
                        borderRadius: BorderRadius.circular(AppRadii.card),
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 380),
                        child: out.pages.isNotEmpty
                            ? Center(
                                child: PageCanvas(
                                    png: out.pages.first.png,
                                    pageWidth: out.pages.first.width,
                                    pageHeight: out.pages.first.height),
                              )
                            : SingleChildScrollView(
                                child: Text(out.sanitizedText,
                                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.45)),
                              ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (residual.isNotEmpty) ...[
                      Text(
                        'Still visible: ${residual.map((r) => r.category.label).toSet().take(3).join(', ')}',
                        style: context.text.titleSmall?.copyWith(color: AppColors.risk),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(onPressed: () => _fixResidual(s), child: const Text('Black these out too')),
                    ] else
                      Row(
                        children: [
                          const Icon(Icons.check, size: 20, color: AppColors.safe),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${out.redactionCount} blacked out. Re-checked, metadata removed.',
                              style: context.text.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    if (formats.length > 1) ...[
                      const SizedBox(height: 16),
                      TextTabs<ExportFormat>(
                        items: [for (final f in formats) (f, f.label)],
                        selected: format,
                        onSelected: (f) => setState(() => _format = f),
                      ),
                    ],
                    const SizedBox(height: 20),
                    GradientButton(
                      label: 'Share',
                      height: 54,
                      busy: _busy,
                      onPressed: () => _run(s, share: true),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _run(s, share: false),
                      child: Text(kIsWeb ? 'Download' : 'Save'),
                    ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => context.push(Routes.summary),
                        child: const Text('Summarize'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
