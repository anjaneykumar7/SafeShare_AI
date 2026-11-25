import 'package:detection_engine/detection_engine.dart';
import 'package:document_engine/document_engine.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_canvas.dart';
import '../document_preview/preview_page.dart';
import '../risk_report/results_page.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';
import 'apply_redactions.dart';

/// Screens 16 & 18: redaction editor with page navigation, selection,
/// manual boxes, custom terms, undo/redo, zoom and before/after.
class RedactionEditorPage extends StatefulWidget {
  const RedactionEditorPage({super.key});

  @override
  State<RedactionEditorPage> createState() => _RedactionEditorPageState();
}

class _RedactionEditorPageState extends State<RedactionEditorPage> {
  var _page = 0;
  var _draw = false;
  final _zoom = TransformationController();

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _addTerm(BuildContext context) async {
    final cubit = context.read<ScanSessionCubit>();
    final controller = TextEditingController();
    final term = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Redact a word or phrase'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. a company or project name'),
          onSubmitted: (v) => Navigator.pop(dialog, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialog, controller.text), child: const Text('Redact all')),
        ],
      ),
    );
    controller.dispose();
    if (term == null || term.trim().isEmpty || !context.mounted) return;
    final n = cubit.addCustomTerm(term);
    showSnack(context, n == 0 ? 'No matches for "$term".' : 'Redacting $n occurrence${n == 1 ? '' : 's'} of "$term".');
  }

  void _onTapBox(BuildContext context, ScanSessionState s, String id) {
    final cubit = context.read<ScanSessionCubit>();
    if (s.manual.any((m) => m.id == id)) {
      cubit.removeManualRegion(id);
      showSnack(context, 'Manual redaction removed.');
    } else {
      cubit.toggleFinding(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScanSessionCubit, ScanSessionState>(
      builder: (context, s) {
        if (s.document == null || s.phase != SessionPhase.reviewed) return const MissingDocumentPage();
        final cubit = context.read<ScanSessionCubit>();
        final page = s.pages.isEmpty ? 0 : _page.clamp(0, s.pages.length - 1);
        final whiteout = s.style == RedactionStyle.whiteout;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Redact'),
            actions: [
              IconButton(tooltip: 'Undo', onPressed: s.canUndo ? cubit.undo : null, icon: const Icon(Icons.undo_rounded)),
              IconButton(tooltip: 'Redo', onPressed: s.canRedo ? cubit.redo : null, icon: const Icon(Icons.redo_rounded)),
              IconButton(
                tooltip: 'Before / after',
                onPressed: () => context.push(Routes.compare),
                icon: const Icon(Icons.compare_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _draw
                              ? 'Drag on the page to draw a redaction box.'
                              : s.isText
                                  ? 'Tap highlighted text to keep or redact it.'
                                  : 'Tap a box to keep or redact it. Pinch or scroll to zoom.',
                          style: context.text.bodySmall,
                        ),
                      ),
                      StatusPill.info(context, '${s.redactionCount} to redact'),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: context.palette.tint,
                      borderRadius: BorderRadius.circular(AppRadii.card),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: s.isText
                        ? SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: HighlightedText(
                              text: s.textPage!.text,
                              spans: [
                                for (final f in s.findings) (f.start, f.end, f.id, s.selected.contains(f.id), false),
                                for (var i = 0; i < s.manualRanges.length; i++)
                                  (s.manualRanges[i].start, s.manualRanges[i].end, 'range_$i', true, true),
                              ],
                              onTapSpan: (id) {
                                if (!id.startsWith('range_')) cubit.toggleFinding(id);
                              },
                            ),
                          )
                        : InteractiveViewer(
                            transformationController: _zoom,
                            minScale: 1,
                            maxScale: 6,
                            panEnabled: !_draw,
                            scaleEnabled: !_draw,
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: PageCanvas(
                                  png: s.pages[page].png,
                                  pageWidth: s.pages[page].width,
                                  pageHeight: s.pages[page].height,
                                  mode: CanvasMode.review,
                                  whiteout: whiteout,
                                  drawEnabled: _draw,
                                  onDraw: (box) => cubit.addManualRegion(page, box),
                                  onTapBox: (id) => _onTapBox(context, s, id),
                                  boxes: [
                                    for (final f in s.findings.where((f) => f.pageIndex == page))
                                      for (final b in s.findingBoxes[f.id] ?? const <TextBox>[])
                                        CanvasBox(id: f.id, rect: b, selected: s.selected.contains(f.id)),
                                    for (final m in s.manual.where((m) => m.pageIndex == page))
                                      CanvasBox(id: m.id, rect: m.rect, selected: true, manual: true),
                                  ],
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
                if (s.pages.length > 1)
                  PageNavigator(
                    page: page,
                    count: s.pages.length,
                    onPage: (p) => setState(() {
                      _page = p;
                      _zoom.value = Matrix4.identity();
                    }),
                  ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      _Tool(
                        icon: Icons.auto_awesome_rounded,
                        label: 'Auto',
                        active: s.findings.isNotEmpty && s.selected.length == s.findings.length,
                        onTap: () => cubit.setAllSelected(true),
                      ),
                      if (!s.isText)
                        _Tool(
                          icon: Icons.crop_square_rounded,
                          label: 'Draw',
                          active: _draw,
                          onTap: () => setState(() => _draw = !_draw),
                        ),
                      _Tool(icon: Icons.text_fields_rounded, label: 'Term', onTap: () => _addTerm(context)),
                      _Tool(
                        icon: whiteout ? Icons.square_outlined : Icons.square_rounded,
                        label: whiteout ? 'Whiteout' : 'Blackout',
                        onTap: () => cubit.setStyle(whiteout ? RedactionStyle.blackout : RedactionStyle.whiteout),
                      ),
                      _Tool(
                        icon: Icons.deselect_rounded,
                        label: 'Clear',
                        onTap: () => cubit.setAllSelected(false),
                      ),
                      _Tool(
                        icon: Icons.blur_off_rounded,
                        label: 'No blur',
                        onTap: () => showSnack(context,
                            'Blur and pixelation can be reversed, so SafeShare only offers opaque redaction.'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.page, 10, AppSpacing.page, 12),
                  child: GradientButton(
                    label: 'Apply Redactions',
                    icon: Icons.auto_fix_high_rounded,
                    onPressed: () => applyRedactionsAndContinue(context),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({required this.icon, required this.label, required this.onTap, this.active = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(
        width: 76,
        child: SurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 10),
          color: active ? context.palette.tint : null,
          borderColor: active ? context.colors.primary : null,
          onTap: onTap,
          child: Column(
            children: [
              Icon(icon, color: context.colors.primary),
              const SizedBox(height: 4),
              Text(label, style: context.text.labelSmall?.copyWith(color: context.palette.title)),
            ],
          ),
        ),
      ),
    );
  }
}
