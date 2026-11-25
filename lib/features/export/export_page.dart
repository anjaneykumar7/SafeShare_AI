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
    context.read<ScanSessionCubit>().selectFindingsMatching([...out.residualText, ...out.residualPixels]);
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
              icon: Icons.auto_fix_high_rounded,
              title: 'Redactions changed',
              message: 'Apply your redactions again to generate a fresh, verified output.',
              action: FilledButton(onPressed: () => applyRedactionsAndContinue(context, next: Routes.export), child: const Text('Apply redactions')),
            ),
          );
        }
        final formats = ExportService.formatsFor(s.document!.kind);
        final format = _format ?? formats.first;
        final residual = [...out.residualText, ...out.residualPixels];
        return Scaffold(
          appBar: AppBar(title: const Text('Share securely')),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SurfaceCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 120,
                            child: out.pages.isNotEmpty
                                ? PageCanvas(png: out.pages.first.png, pageWidth: out.pages.first.width, pageHeight: out.pages.first.height)
                                : Container(
                                    height: 150,
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: context.palette.tint,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(out.sanitizedText,
                                        overflow: TextOverflow.fade,
                                        style: const TextStyle(fontFamily: 'monospace', fontSize: 8)),
                                  ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${s.document!.baseName}_redacted', style: context.text.titleMedium),
                                const SizedBox(height: 6),
                                Text('${out.redactionCount} redactions · ${out.style.name}', style: context.text.bodySmall),
                                const SizedBox(height: 10),
                                out.verified
                                    ? StatusPill.safe(context, 'Redacted & verified')
                                    : StatusPill.warn(context, 'Needs review'),
                                if (out.keptVisible > 0) ...[
                                  const SizedBox(height: 8),
                                  Text('${out.keptVisible} detected item${out.keptVisible == 1 ? '' : 's'} kept visible by you',
                                      style: context.text.bodySmall),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (residual.isNotEmpty)
                      InfoBanner(
                        icon: Icons.warning_amber_rounded,
                        title: 'Residual scan found ${residual.length} item${residual.length == 1 ? '' : 's'}',
                        message: residual.map((r) => '${r.category.label}: ${r.maskedValue}').take(5).join('\n'),
                        color: AppColors.risk,
                        background: context.palette.riskBg,
                        action: FilledButton.tonal(onPressed: () => _fixResidual(s), child: const Text('Redact these and re-check')),
                      )
                    else
                      InfoBanner(
                        icon: Icons.verified_rounded,
                        title: 'Residual scan passed',
                        message: out.pixelScanPerformed
                            ? 'Sanitized text and the redacted pixels (re-read with OCR) contain no unexpected sensitive items.'
                            : (out.pixelScanNote ?? 'The sanitized text contains no unexpected sensitive items.'),
                        color: AppColors.safe,
                        background: context.palette.safeBg,
                      ),
                    const SectionHeader('Format'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in formats)
                          ChoiceChip(
                            label: Text(f.label),
                            selected: f == format,
                            onSelected: (_) => setState(() => _format = f),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(format.description, style: context.text.bodySmall),
                    const SectionHeader('What gets removed'),
                    SurfaceCard(
                      child: Column(
                        children: [
                          for (final c in [
                            'Sensitive regions burned into pixels (not overlays)',
                            'Photo metadata (EXIF, GPS, camera) stripped',
                            if (s.document!.kind.label == 'PDF') 'Original PDF text layer, links and attachments dropped',
                            'Your original file is never modified',
                          ])
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  const Icon(Icons.check_circle_rounded, color: AppColors.safe, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(c, style: context.text.bodyMedium)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    GradientButton(
                      label: 'Share',
                      icon: Icons.ios_share_rounded,
                      busy: _busy,
                      onPressed: () => _run(s, share: true),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _run(s, share: false),
                      icon: const Icon(Icons.download_rounded),
                      label: Text(kIsWeb ? 'Download' : 'Save to device'),
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () => context.push(Routes.summary),
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text('Get AI summary of the sanitized document'),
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
