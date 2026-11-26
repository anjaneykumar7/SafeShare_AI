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
      appBar: AppBar(title: const Text('Library')),
      body: BlocBuilder<LibraryStore, LibraryState>(
        builder: (context, s) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 24),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.persistent ? 'Blacked-out copies you kept.' : 'Blacked-out copies, until you close this tab.',
                      style: context.text.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    if (s.items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Text('Nothing kept yet.', style: context.text.bodyMedium?.copyWith(color: context.palette.muted)),
                      )
                    else
                      for (var i = 0; i < s.items.length; i++) ...[
                        const Divider(),
                        InkWell(
                          onTap: () => _open(context, s.items[i]),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(s.items[i].name,
                                          maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                                      const SizedBox(height: 2),
                                      Text('${s.items[i].redactions} blacked out · ${formatBytes(s.items[i].sizeBytes)}',
                                          style: context.text.bodySmall),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(DateFormat('d MMM').format(s.items[i].createdAt), style: context.text.bodySmall),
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
