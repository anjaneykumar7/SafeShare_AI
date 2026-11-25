import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/models/document.dart';
import '../../core/widgets/common.dart';
import '../home/app_shell.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';

/// Screen 10: document preview before local analysis.
class PreviewPage extends StatelessWidget {
  const PreviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScanSessionCubit, ScanSessionState>(
      buildWhen: (a, b) => a.document != b.document,
      builder: (context, s) {
        final doc = s.document;
        if (doc == null) return const MissingDocumentPage();
        return Scaffold(
          appBar: AppBar(title: const Text('Document preview')),
          body: SafeArea(
            child: ContentWidth(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.page, 8, AppSpacing.page, 12),
                    child: SurfaceCard(
                      child: Row(
                        children: [
                          IconWell(
                            icon: switch (doc.kind) {
                              DocumentKind.pdf => Icons.picture_as_pdf_rounded,
                              DocumentKind.image => Icons.image_rounded,
                              DocumentKind.text => Icons.notes_rounded,
                            },
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(doc.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                                Text('${doc.kind.label} · ${formatBytes(doc.sizeBytes)} · ${doc.source.label}',
                                    style: context.text.bodySmall),
                              ],
                            ),
                          ),
                          StatusPill.safe(context, 'Local', icon: Icons.smartphone_rounded),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.card),
                        child: ColoredBox(
                          color: context.palette.tint,
                          child: switch (doc.kind) {
                            DocumentKind.image => InteractiveViewer(
                                maxScale: 5,
                                child: Center(child: Image.memory(doc.bytes!, fit: BoxFit.contain)),
                              ),
                            DocumentKind.pdf => PdfViewer.data(
                                doc.bytes!,
                                sourceName: 'preview-${doc.id}',
                              ),
                            DocumentKind.text => SingleChildScrollView(
                                padding: const EdgeInsets.all(16),
                                child: SelectableText(
                                  doc.text!,
                                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.5),
                                ),
                              ),
                          },
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.page),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(Icons.lock_outline_rounded, size: 16, color: context.palette.muted),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Your original stays in memory on this device and is never modified or uploaded.',
                                style: context.text.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        GradientButton(
                          label: 'Analyze on this device',
                          icon: Icons.manage_search_rounded,
                          onPressed: () {
                            context.read<ScanSessionCubit>().analyze();
                            context.pushReplacement(Routes.analyze);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Shown when a deep link or refresh lands on a workflow page without a
/// document (documents are never persisted, by design).
class MissingDocumentPage extends StatelessWidget {
  const MissingDocumentPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: EmptyState(
        icon: Icons.description_outlined,
        title: 'No document open',
        message: 'Documents are kept in memory only and are cleared when the app restarts.',
        action: FilledButton(onPressed: () => context.go(Routes.home), child: const Text('Go to Home')),
      ),
    );
  }
}
