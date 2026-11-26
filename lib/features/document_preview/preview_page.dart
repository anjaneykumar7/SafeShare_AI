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
          appBar: AppBar(title: Text(doc.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          body: SafeArea(
            child: ContentWidth(
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpacing.page, 4, AppSpacing.page, 0),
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
                    child: GradientButton(
                      label: 'Check this file',
                      expand: true,
                      height: 54,
                      onPressed: () {
                        context.read<ScanSessionCubit>().analyze();
                        context.pushReplacement(Routes.analyze);
                      },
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
        title: 'No file open',
        message: 'Files are not kept after the app closes.',
        action: FilledButton(onPressed: () => context.go(Routes.home), child: const Text('Home')),
      ),
    );
  }
}
