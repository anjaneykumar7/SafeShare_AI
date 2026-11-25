import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/storage/library_store.dart';
import '../../core/widgets/common.dart';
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
                onPressed: () => SharePlus.instance.share(ShareParams(
                  files: [XFile.fromData(bytes, mimeType: item.mimeType, name: item.name)],
                  fileNameOverrides: [item.name],
                )),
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
      appBar: AppBar(title: const Text('Library'), centerTitle: false),
      body: BlocBuilder<LibraryStore, LibraryState>(
        builder: (context, s) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 24),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InfoBanner(
                      icon: Icons.lock_outline_rounded,
                      title: 'Redacted copies only',
                      message: s.persistent
                          ? 'Items are stored in this app\'s private storage, never in your gallery. Originals are never saved.'
                          : 'On the web, saved items last for this browser session only. Originals are never saved.',
                      color: AppColors.safe,
                      background: context.palette.safeBg,
                    ),
                    const SizedBox(height: 12),
                    if (s.items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: EmptyState(
                          icon: Icons.folder_open_rounded,
                          title: 'Your library is empty',
                          message: 'After exporting, choose "Keep redacted copy in Library" to find it here.',
                        ),
                      )
                    else ...[
                      Text('${s.items.length} item${s.items.length == 1 ? '' : 's'} · ${formatBytes(s.totalBytes)}',
                          style: context.text.bodySmall),
                      const SizedBox(height: 8),
                      for (final item in s.items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SurfaceCard(
                            padding: const EdgeInsets.all(12),
                            onTap: () => _open(context, item),
                            child: Row(
                              children: [
                                IconWell(
                                  icon: item.isPdf
                                      ? Icons.picture_as_pdf_rounded
                                      : item.isImage
                                          ? Icons.image_rounded
                                          : Icons.notes_rounded,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                                      Text(
                                        '${DateFormat('d MMM, h:mm a').format(item.createdAt)} · ${formatBytes(item.sizeBytes)} · ${item.redactions} redactions',
                                        style: context.text.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                item.verified ? StatusPill.safe(context, 'Safe') : StatusPill.warn(context, 'Review'),
                              ],
                            ),
                          ),
                        ),
                    ],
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
