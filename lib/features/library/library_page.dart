import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/storage/library_store.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/illustrations.dart';
import '../../core/widgets/motion.dart';
import '../document_import/import_actions.dart';
import '../home/app_shell.dart';

/// Screen 28: library of redacted outputs the user chose to keep.
/// Originals are never stored here.
class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  Future<void> _open(BuildContext context, LibraryItem item) async {
    final store = context.read<LibraryStore>();
    final bytes = await store.read(item);
    if (!context.mounted) return;
    if (bytes == null) {
      showSnack(context, 'This file is no longer available.');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(item.name, style: sheet.text.titleMedium),
              const SizedBox(height: 12),
              if (item.isImage)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.55),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                )
              else
                IconWell(icon: item.isPdf ? Icons.picture_as_pdf_rounded : Icons.notes_rounded, size: 72),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => SharePlus.instance.share(
                  ShareParams(
                    files: [XFile.fromData(bytes, mimeType: item.mimeType, name: item.name)],
                    fileNameOverrides: [item.name],
                  ),
                ),
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Share'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await store.remove(item);
                  if (sheet.mounted) Navigator.pop(sheet);
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete from Library'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Library')),
      body: BlocBuilder<LibraryStore, LibraryState>(
        builder: (context, s) {
          if (s.items.isEmpty) {
            return EmptyState(
              art: const StackedPages(size: 132),
              title: 'Nothing kept yet',
              message: s.persistent
                  ? 'Blacked-out copies you keep show up here.'
                  : 'Blacked-out copies you keep stay here until you close this tab.',
              action: OutlinedButton.icon(
                onPressed: () => ImportActions.pickImage(context, ImageSource.gallery),
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
                label: const Text('Choose a photo'),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 24),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                      child: Text(
                        s.persistent ? 'Only blacked-out copies are kept.' : 'Kept until you close this tab.',
                        style: context.text.bodySmall,
                      ),
                    ),
                    Entrance(
                      child: GroupCard(
                        title: '${s.items.length} kept',
                        dividerIndent: 64,
                        children: [
                          for (final item in s.items)
                            DocRow(
                              icon: item.isPdf
                                  ? Icons.picture_as_pdf_outlined
                                  : item.isImage
                                  ? Icons.image_outlined
                                  : Icons.notes,
                              tone: TileTone.redacted,
                              title: item.name,
                              subtitle: '${item.redactions} blacked out · ${formatBytes(item.sizeBytes)}',
                              trailing: DateFormat('d MMM').format(item.createdAt),
                              onTap: () => _open(context, item),
                            ),
                        ],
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
