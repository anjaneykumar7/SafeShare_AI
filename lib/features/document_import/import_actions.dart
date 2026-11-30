import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/document/document_processor.dart';
import '../../core/models/document.dart';
import '../../core/platform/share_intake.dart';
import '../../core/widgets/common.dart';

class SampleDocument {
  const SampleDocument(this.asset, this.name, this.description, this.icon);
  final String asset;
  final String name;
  final String description;
  final IconData icon;
}

const samples = [
  SampleDocument('assets/samples/sample_invoice.png', 'Invoice_RoadGear.png',
      'Screenshot of an invoice: name, email, phone, PAN, UPI, bank', Icons.image_outlined),
  SampleDocument('assets/samples/sample_statement.pdf', 'Bank_Statement.pdf',
      '2-page PDF: account, card, Aadhaar, PAN, DOB', Icons.picture_as_pdf_outlined),
  SampleDocument('assets/samples/sample_medical_note.txt', 'Discharge_Note.txt',
      'Medical note: patient ID, DOB, Aadhaar, address', Icons.local_hospital_outlined),
  SampleDocument('assets/samples/sample_dev_log.txt', 'debug_log.txt',
      'Developer log: JWT, AWS key, DB password, .env', Icons.terminal_rounded),
];

/// Import entry points shared by Home and the import sheet.
abstract final class ImportActions {
  static String _id() => 'doc_${DateTime.now().microsecondsSinceEpoch}';

  static void _open(BuildContext context, ImportedDocument doc) {
    context.services.session.load(doc);
    context.push(Routes.preview);
  }

  static void _fail(BuildContext context, Object e) {
    final msg = e is ImportException ? e.message : 'Could not open this file. ($e)';
    showSnack(context, msg);
  }

  static Future<void> pickImage(BuildContext context, ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(source: source, requestFullMetadata: false);
      if (file == null || !context.mounted) return;
      final bytes = await file.readAsBytes();
      if (!context.mounted) return;
      final name = file.name.isEmpty ? 'Image.png' : file.name;
      final doc = const DocumentProcessor().fromBytes(
        id: _id(),
        name: name,
        bytes: bytes,
        source: source == ImageSource.camera ? ImportSource.camera : ImportSource.gallery,
      );
      _open(context, doc);
    } on PlatformException catch (e) {
      if (context.mounted) {
        showSnack(context,
            e.code.contains('denied') ? 'Permission denied. Allow photo/camera access in system settings.' : 'Could not open the picker (${e.code}).');
      }
    } catch (e) {
      if (context.mounted) _fail(context, e);
    }
  }

  static Future<void> pickFile(BuildContext context) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'pdf',
          ...ImportLimits.imageExtensions,
          ...ImportLimits.textExtensions,
        ],
      );
      if (files.isEmpty || !context.mounted) return;
      final f = files.first;
      final bytes = await f.xFile.readAsBytes();
      if (!context.mounted) return;
      final doc = const DocumentProcessor().fromBytes(id: _id(), name: f.name, bytes: bytes, source: ImportSource.file);
      _open(context, doc);
    } catch (e) {
      if (context.mounted) _fail(context, e);
    }
  }

  static Future<void> openSample(BuildContext context, SampleDocument sample) async {
    try {
      final data = await rootBundle.load(sample.asset);
      if (!context.mounted) return;
      final doc = const DocumentProcessor().fromBytes(
        id: _id(),
        name: sample.name,
        bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        source: ImportSource.sample,
      );
      _open(context, doc);
    } catch (e) {
      if (context.mounted) _fail(context, e);
    }
  }

  /// Builds the document for something another app shared to ShareLess.
  /// Throws [ImportException] when it can't be opened.
  static ImportedDocument documentFromShare(SharedItem item, {String? id}) {
    final docId = id ?? _id();
    if (item.error != null) throw ImportException(item.error!);
    final bytes = item.bytes;
    if (bytes != null) {
      final name = (item.name ?? '').trim();
      return const DocumentProcessor().fromBytes(
        id: docId,
        name: name.isEmpty ? 'Shared file' : name,
        bytes: bytes,
        source: ImportSource.shared,
      );
    }
    final subject = (item.name ?? '').trim();
    final base = subject.isEmpty ? 'Shared text' : subject;
    return const DocumentProcessor().fromText(
      id: docId,
      name: base.endsWith('.txt') ? base : '$base.txt',
      text: item.text ?? '',
      source: ImportSource.shared,
    );
  }

  /// Opens a share from another app for review: images and PDFs go to the
  /// preview, text is scanned straight away (as with pasted text).
  static void openShared(BuildContext context, SharedItem item) {
    try {
      final doc = documentFromShare(item);
      if (doc.kind == DocumentKind.text) {
        context.services.session
          ..load(doc)
          ..analyze();
        context.push(Routes.analyze);
      } else {
        _open(context, doc);
      }
    } catch (e) {
      _fail(context, e);
    }
  }

  static void openTextEditor(BuildContext context) => context.push(Routes.text);

  /// The bundled synthetic documents, for trying the app without real data.
  static Future<void> showSamplesSheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Try a sample', style: sheet.text.titleLarge),
              const SizedBox(height: 4),
              Text('Made-up documents with fake numbers, so you can see what gets found.',
                  style: sheet.text.bodySmall),
              const SizedBox(height: 12),
              for (var i = 0; i < samples.length; i++) ...[
                if (i > 0) const Divider(),
                _SheetTile(
                  icon: samples[i].icon,
                  title: samples[i].name,
                  subtitle: samples[i].description,
                  onTap: () {
                    Navigator.pop(sheet);
                    openSample(context, samples[i]);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Screen 7: import source selection.
  static Future<void> showImportSheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add a document', style: sheet.text.titleLarge),
              const SizedBox(height: 4),
              Text('Everything is processed on this device.', style: sheet.text.bodySmall),
              const SizedBox(height: 16),
              _SheetTile(
                icon: Icons.image_outlined,
                title: 'Screenshot or photo',
                subtitle: 'From your gallery',
                onTap: () {
                  Navigator.pop(sheet);
                  pickImage(context, ImageSource.gallery);
                },
              ),
              _SheetTile(
                icon: Icons.photo_camera_outlined,
                title: 'Camera',
                subtitle: kIsWeb ? 'Uses your device camera if available' : 'Capture a document',
                onTap: () {
                  Navigator.pop(sheet);
                  pickImage(context, ImageSource.camera);
                },
              ),
              _SheetTile(
                icon: Icons.picture_as_pdf_outlined,
                title: 'Document',
                subtitle: 'PDF, image or text file (max 20 MB, 20 pages)',
                onTap: () {
                  Navigator.pop(sheet);
                  pickFile(context);
                },
              ),
              _SheetTile(
                icon: Icons.text_fields_rounded,
                title: 'Paste text',
                subtitle: 'Chats, emails, logs, JSON, .env files',
                onTap: () {
                  Navigator.pop(sheet);
                  openTextEditor(context);
                },
              ),
              const SizedBox(height: 8),
              Text('Try a synthetic sample', style: sheet.text.titleSmall),
              const SizedBox(height: 8),
              for (final s in samples)
                _SheetTile(
                  icon: s.icon,
                  title: s.name,
                  subtitle: s.description,
                  dense: true,
                  onTap: () {
                    Navigator.pop(sheet);
                    openSample(context, s);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetTile extends StatelessWidget {
  const _SheetTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.dense = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: dense ? 10 : 14),
        child: Row(
          children: [
            Icon(icon, size: 22, color: context.palette.muted),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleSmall),
                  Text(subtitle, style: context.text.bodySmall),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: context.palette.muted),
          ],
        ),
      ),
    );
  }
}
