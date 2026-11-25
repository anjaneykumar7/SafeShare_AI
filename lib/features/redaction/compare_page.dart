import 'package:detection_engine/detection_engine.dart';
import 'package:document_engine/document_engine.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_canvas.dart';
import '../document_preview/preview_page.dart';
import '../risk_report/results_page.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';

/// Screen 17: before/after comparison.
class ComparePage extends StatefulWidget {
  const ComparePage({super.key});

  @override
  State<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends State<ComparePage> {
  var _split = 0.5;
  var _page = 0;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScanSessionCubit, ScanSessionState>(
      builder: (context, s) {
        if (s.document == null || s.phase != SessionPhase.reviewed) return const MissingDocumentPage();
        final cubit = context.read<ScanSessionCubit>();
        return Scaffold(
          appBar: AppBar(title: const Text('Before / after')),
          body: SafeArea(
            child: s.isText ? _textCompare(context, s, cubit) : _imageCompare(context, s),
          ),
        );
      },
    );
  }

  Widget _textCompare(BuildContext context, ScanSessionState s, ScanSessionCubit cubit) {
    final sanitized = s.output?.sanitizedText ?? cubit.buildSanitizedText();
    Widget pane(String title, String text, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: StatusPill(label: title, color: color),
              ),
              Expanded(
                child: SurfaceCard(
                  child: SingleChildScrollView(
                    child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.5)),
                  ),
                ),
              ),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.page),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 700;
        final children = [
          pane('Before (stays on device)', s.textPage!.text, AppColors.risk),
          SizedBox(width: wide ? 12 : 0, height: wide ? 0 : 12),
          pane('After (sanitized)', sanitized, AppColors.safe),
        ];
        return wide ? Row(children: children) : Column(children: children);
      }),
    );
  }

  Widget _imageCompare(BuildContext context, ScanSessionState s) {
    final page = _page.clamp(0, s.pages.length - 1);
    final p = s.pages[page];
    final burned = s.output != null && s.output!.pages.length > page ? s.output!.pages[page].png : null;
    final boxes = [
      for (final f in s.findings.where((f) => f.pageIndex == page))
        for (final b in s.findingBoxes[f.id] ?? const <TextBox>[])
          CanvasBox(id: f.id, rect: b, selected: s.selected.contains(f.id)),
      for (final m in s.manual.where((m) => m.pageIndex == page))
        CanvasBox(id: m.id, rect: m.rect, selected: true, manual: true),
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: Row(
            children: [
              StatusPill.risk(context, 'Before', icon: Icons.visibility_outlined),
              const Spacer(),
              Text(burned != null ? 'Burned output' : 'Preview', style: context.text.bodySmall),
              const Spacer(),
              StatusPill.safe(context, 'After'),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Center(
              child: LayoutBuilder(builder: (context, c) {
                return GestureDetector(
                  onHorizontalDragUpdate: (d) =>
                      setState(() => _split = (_split + d.delta.dx / c.maxWidth).clamp(0.0, 1.0)),
                  child: Stack(
                    children: [
                      // After (full)
                      burned != null
                          ? PageCanvas(png: burned, pageWidth: p.width, pageHeight: p.height)
                          : PageCanvas(
                              png: p.png,
                              pageWidth: p.width,
                              pageHeight: p.height,
                              mode: CanvasMode.preview,
                              whiteout: s.style == RedactionStyle.whiteout,
                              boxes: boxes,
                            ),
                      // Before (clipped to the left part)
                      Positioned.fill(
                        child: ClipRect(
                          clipper: _LeftClipper(_split),
                          child: PageCanvas(png: p.png, pageWidth: p.width, pageHeight: p.height),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Align(
                            alignment: Alignment(_split * 2 - 1, 0),
                            child: Container(
                              width: 3,
                              color: AppColors.primary,
                              child: const OverflowBox(
                                maxWidth: 40,
                                child: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: AppColors.primary,
                                  child: Icon(Icons.compare_arrows_rounded, color: Colors.white, size: 20),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ),
        Slider(value: _split, onChanged: (v) => setState(() => _split = v)),
        if (s.pages.length > 1) PageNavigator(page: page, count: s.pages.length, onPage: (v) => setState(() => _page = v)),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 16),
          child: Text(
            'Redactions are burned into the pixels on export; the "before" image never leaves this device.',
            textAlign: TextAlign.center,
            style: context.text.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  _LeftClipper(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_LeftClipper old) => old.fraction != fraction;
}
