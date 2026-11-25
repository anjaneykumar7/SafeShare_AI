import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/document/document_processor.dart';
import '../../core/models/document.dart';
import '../../core/storage/settings_store.dart';
import '../../core/widgets/common.dart';

/// Screen 11 (text editor) and 29 (developer privacy mode).
class TextInputPage extends StatefulWidget {
  const TextInputPage({super.key});

  @override
  State<TextInputPage> createState() => _TextInputPageState();
}

class _TextInputPageState extends State<TextInputPage> {
  final _controller = TextEditingController();
  final _name = TextEditingController(text: 'Pasted text');

  @override
  void dispose() {
    _controller.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) {
      if (mounted) showSnack(context, 'Clipboard is empty.');
      return;
    }
    _controller.text = text;
    setState(() {});
  }

  void _analyze() {
    try {
      final name = _name.text.trim().isEmpty ? 'Pasted text' : _name.text.trim();
      final doc = const DocumentProcessor().fromText(
        id: 'doc_${DateTime.now().microsecondsSinceEpoch}',
        name: name.endsWith('.txt') ? name : '$name.txt',
        text: _controller.text,
        source: ImportSource.paste,
      );
      final session = context.services.session..load(doc);
      session.analyze();
      context.pushReplacement(Routes.analyze);
    } on ImportException catch (e) {
      showSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dev = context.select<SettingsCubit, bool>((s) => s.state.developerMode);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Paste text'),
        actions: [
          TextButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste_rounded), label: const Text('Paste')),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Name (optional)', prefixIcon: Icon(Icons.label_outline)),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      textAlignVertical: TextAlignVertical.top,
                      keyboardType: TextInputType.multiline,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.5),
                      decoration: const InputDecoration(
                        hintText: 'Paste a chat, email, log file, JSON or .env content…',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: dev,
                      onChanged: (v) => context.read<SettingsCubit>().setDeveloperMode(v),
                      secondary: const Icon(Icons.terminal_rounded),
                      title: const Text('Developer privacy mode'),
                      subtitle: const Text('Extra rules for .env files, logs and high-entropy secrets'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.smartphone_rounded, size: 16, color: context.palette.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('${_controller.text.length} characters · analyzed on this device',
                            style: context.text.bodySmall),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GradientButton(
                    label: 'Analyze text',
                    icon: Icons.manage_search_rounded,
                    onPressed: _controller.text.trim().isEmpty ? null : _analyze,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
