import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/widgets/common.dart';
import '../home/app_shell.dart';

/// Screens 36 & 37: help, privacy policy summary and about.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const _faq = <(String, String)>[
    (
      'Does SafeShare AI upload my documents?',
      'No. Import, OCR, detection, redaction and export all run on your device. On the web they run inside your browser. '
          'Cloud AI is optional and only ever receives sanitized text you approve on the consent screen.'
    ),
    (
      'Are redactions permanent?',
      'Yes. Opaque boxes are burned into the pixels of a new image, and PDFs are rebuilt from those images without the original text layer, '
          'links, attachments or metadata. Blur and pixelation are not offered because they can be reversed.'
    ),
    (
      'Can detection miss something?',
      'Yes. Automatic detection is a helper, not a guarantee. Always review the document, use Draw or Term to add redactions, '
          'and check the residual scan before sharing.'
    ),
    (
      'What does the risk score mean?',
      'It is a documented heuristic based on severity, confidence, quantity and risky combinations. It is not a calibrated probability.'
    ),
    (
      'What is stored on my device?',
      'History stores metadata only (file name, counts, timestamps) and can be turned off. The Library stores only redacted copies you choose to keep. '
          'Originals are kept in memory for the current session and cleared when you finish.'
    ),
    (
      'Why does the web version download OCR files?',
      'Text recognition on the web uses Tesseract.js (WebAssembly). Its engine files are downloaded once; your image is processed inside the page and never uploaded. '
          'Self-hosting the engine is supported (see tool/setup_web_ocr.sh).'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & about')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.page),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: AppLogo(size: 72)),
                const SizedBox(height: 12),
                Text('SafeShare AI', textAlign: TextAlign.center, style: context.text.headlineSmall),
                Text('Share everything. Expose nothing.', textAlign: TextAlign.center, style: context.text.bodyMedium),
                const SizedBox(height: 4),
                Text('Version 1.0.0 · Built for the Firebase Hybrid AI Hackathon 2026',
                    textAlign: TextAlign.center, style: context.text.bodySmall),
                const SectionHeader('Help'),
                SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final q in _faq)
                        ExpansionTile(
                          shape: const Border(),
                          title: Text(q.$1, style: context.text.titleSmall),
                          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          children: [Text(q.$2, style: context.text.bodyMedium)],
                        ),
                    ],
                  ),
                ),
                const SectionHeader('Privacy policy (summary)'),
                SurfaceCard(
                  child: Text(
                    '• No account is required and no advertising or analytics SDKs are included.\n'
                    '• Documents are processed locally. Nothing is uploaded unless you approve a specific cloud request.\n'
                    '• Approved cloud requests contain only the sanitized text shown on the consent screen and are processed by '
                    'Google via Firebase AI Logic under its terms and data retention policy.\n'
                    '• Consent is bound to a SHA-256 digest of the exact payload and expires after 30 minutes.\n'
                    '• Deleting data in the app removes app-managed copies only, not files you already shared.\n'
                    '• SafeShare AI does not guarantee anonymity or regulatory compliance.',
                    style: context.text.bodyMedium,
                  ),
                ),
                const SectionHeader('Open source'),
                SurfaceCard(
                  child: Text(
                    'Licensed under Apache 2.0. Uses Flutter, Google ML Kit, Tesseract.js, PDFium (pdfrx), Firebase and the Inter typeface (SIL OFL).',
                    style: context.text.bodyMedium,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => showLicensePage(context: context, applicationName: 'SafeShare AI'),
                  icon: const Icon(Icons.article_outlined),
                  label: const Text('Third-party licenses'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
