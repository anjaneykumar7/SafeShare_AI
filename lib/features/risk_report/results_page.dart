import 'package:detection_engine/detection_engine.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_canvas.dart';
import '../document_preview/preview_page.dart';
import '../home/app_shell.dart';
import '../redaction/apply_redactions.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';

/// Screen 13: scan results with review controls.
class ResultsPage extends StatefulWidget {
  const ResultsPage({super.key});

  @override
  State<ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends State<ResultsPage> {
  var _page = 0;
  CategoryGroup? _filter;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScanSessionCubit, ScanSessionState>(
      builder: (context, s) {
        if (s.document == null || s.phase != SessionPhase.reviewed) return const MissingDocumentPage();
        final cubit = context.read<ScanSessionCubit>();
        final groups = <CategoryGroup, int>{};
        for (final f in s.findings) {
          groups[f.category.group] = (groups[f.category.group] ?? 0) + 1;
        }
        final visible = _filter == null ? s.findings : s.findings.where((f) => f.category.group == _filter).toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text('Scan Results'),
            actions: [
              IconButton(
                tooltip: 'Privacy risk report',
                onPressed: () => context.push(Routes.risk),
                icon: const Icon(Icons.assessment_outlined),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, 4, AppSpacing.page, 24),
              children: [
                ContentWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SummaryCard(state: s),
                      const SizedBox(height: 12),
                      _EngineLine(state: s),
                      if (groups.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text('All (${s.findings.length})'),
                              selected: _filter == null,
                              onSelected: (_) => setState(() => _filter = null),
                            ),
                            for (final e in groups.entries)
                              ChoiceChip(
                                avatar: Icon(groupIcon(e.key), size: 18),
                                label: Text('${e.key.label.split(' ').first} (${e.value})'),
                                selected: _filter == e.key,
                                onSelected: (_) => setState(() => _filter = _filter == e.key ? null : e.key),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      _DocumentPreview(
                        state: s,
                        page: _page.clamp(0, s.pages.isEmpty ? 0 : s.pages.length - 1),
                        onPage: (p) => setState(() => _page = p),
                        onTapFinding: (id) => showFindingDetails(context, s.findings.firstWhere((f) => f.id == id)),
                      ),
                      SectionHeader(
                        'Detected items',
                        trailing: s.findings.isEmpty
                            ? null
                            : TextButton(
                                onPressed: () => cubit.setAllSelected(s.selected.length != s.findings.length),
                                child: Text(s.selected.length == s.findings.length ? 'Keep all' : 'Select all'),
                              ),
                      ),
                      if (s.findings.isEmpty)
                        InfoBanner(
                          icon: Icons.verified_user_outlined,
                          title: 'No sensitive items detected',
                          message: s.pages.isNotEmpty && s.pages.every((p) => p.text.tokens.isEmpty)
                              ? 'No text could be recognised. You can still draw redactions manually.'
                              : 'Automatic detection is not perfect. Review the document and add manual redactions if needed.',
                          color: AppColors.safe,
                          background: context.palette.safeBg,
                        )
                      else
                        SurfaceCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0; i < visible.length; i++) ...[
                                if (i > 0) const Divider(indent: 64),
                                FindingTile(
                                  finding: visible[i],
                                  selected: s.selected.contains(visible[i].id),
                                  onToggle: () => cubit.toggleFinding(visible[i].id),
                                  onTap: () => showFindingDetails(context, visible[i]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      const SizedBox(height: 10),
                      Text(
                        'Detection is automated and can miss things. Review mandatory before export.',
                        textAlign: TextAlign.center,
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, 8, AppSpacing.page, 12),
              child: ContentWidth(
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.push(Routes.redact),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Review & Edit'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GradientButton(
                        label: 'Apply Redactions',
                        icon: Icons.auto_fix_high_rounded,
                        onPressed: () => applyRedactionsAndContinue(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.state});
  final ScanSessionState state;

  @override
  Widget build(BuildContext context) {
    final n = state.findings.length;
    return SurfaceCard(
      onTap: () => context.push(Routes.risk),
      child: Row(
        children: [
          Icon(n == 0 ? Icons.verified_user_outlined : Icons.gpp_maybe_outlined,
              size: 40, color: n == 0 ? AppColors.safe : context.colors.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n == 0 ? 'Nothing detected' : '$n item${n == 1 ? '' : 's'} detected',
                    style: context.text.titleLarge?.copyWith(fontSize: 20)),
                Text(n == 0 ? 'Review the document before sharing' : 'Review and apply redactions',
                    style: context.text.bodySmall),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              RiskBadge(level: state.risk.level),
              const SizedBox(height: 4),
              Text('${state.risk.score}/100', style: context.text.labelSmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _EngineLine extends StatelessWidget {
  const _EngineLine({required this.state});
  final ScanSessionState state;

  @override
  Widget build(BuildContext context) {
    final ai = state.contextualProvider;
    final rows = <(IconData, String)>[
      if (state.ocrEngine != null) (Icons.document_scanner_outlined, 'Text: ${state.ocrEngine}'),
      if (state.visualEngine != null) (Icons.face_retouching_off_outlined, 'Photos & codes: ${state.visualEngine}'),
      (Icons.rule_rounded, 'Rules: patterns + Luhn/Verhoeff checksums'),
      (
        Icons.memory_rounded,
        ai != null
            ? 'Contextual AI: ${ai.label} (on-device) · '
                '${state.findings.where((f) => f.source == DetectionSource.onDeviceAi).length} added'
                '${state.aiRejected > 0 ? ', ${state.aiRejected} unverifiable rejected' : ''}'
            : 'Contextual AI: not used${state.contextualNote != null ? ' (${state.contextualNote})' : ''}'
      ),
      (Icons.timer_outlined, 'Analyzed locally in ${(state.analysisMs / 1000).toStringAsFixed(1)} s'),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.palette.safeBg, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(r.$1, size: 16, color: AppColors.safe),
                  const SizedBox(width: 8),
                  Expanded(child: Text(r.$2, style: context.text.bodySmall?.copyWith(color: context.palette.title))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DocumentPreview extends StatelessWidget {
  const _DocumentPreview({
    required this.state,
    required this.page,
    required this.onPage,
    required this.onTapFinding,
  });

  final ScanSessionState state;
  final int page;
  final ValueChanged<int> onPage;
  final ValueChanged<String> onTapFinding;

  @override
  Widget build(BuildContext context) {
    final doc = state.document!;
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              StatusPill(
                label: doc.kind.label.toUpperCase(),
                color: Colors.white,
                background: doc.kind.label == 'PDF' ? AppColors.risk : context.colors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(doc.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
              ),
              Text(
                state.isText ? '${doc.text!.length} chars' : '${state.pages.length} page${state.pages.length == 1 ? '' : 's'}',
                style: context.text.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (state.isText)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: SingleChildScrollView(
                child: HighlightedText(
                  text: state.textPage!.text,
                  spans: [
                    for (final f in state.findings) (f.start, f.end, f.id, state.selected.contains(f.id), false),
                  ],
                  onTapSpan: onTapFinding,
                ),
              ),
            )
          else if (state.pages.isNotEmpty) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 520),
              child: Center(
                child: PageCanvas(
                  png: state.pages[page].png,
                  pageWidth: state.pages[page].width,
                  pageHeight: state.pages[page].height,
                  mode: CanvasMode.preview,
                  whiteout: state.style.name == 'whiteout',
                  onTapBox: onTapFinding,
                  boxes: [
                    for (final f in state.findings.where((f) => f.pageIndex == page))
                      for (final b in state.findingBoxes[f.id] ?? const <TextBox>[])
                        CanvasBox(id: f.id, rect: b, selected: state.selected.contains(f.id)),
                    for (final m in state.manual.where((m) => m.pageIndex == page))
                      CanvasBox(id: m.id, rect: m.rect, selected: true, manual: true),
                  ],
                ),
              ),
            ),
            if (state.pages.length > 1) PageNavigator(page: page, count: state.pages.length, onPage: onPage),
          ],
        ],
      ),
    );
  }
}

class PageNavigator extends StatelessWidget {
  const PageNavigator({super.key, required this.page, required this.count, required this.onPage});
  final int page;
  final int count;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton.filledTonal(
            tooltip: 'Previous page',
            onPressed: page > 0 ? () => onPage(page - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('${page + 1} / $count', style: context.text.titleSmall),
          ),
          IconButton.filledTonal(
            tooltip: 'Next page',
            onPressed: page < count - 1 ? () => onPage(page + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class FindingTile extends StatelessWidget {
  const FindingTile({
    super.key,
    required this.finding,
    required this.selected,
    required this.onToggle,
    this.onTap,
  });

  final Finding finding;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final f = finding;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(
          children: [
            IconWell(
              icon: categoryIcon(f.category),
              size: 40,
              color: severityColor(f.severity),
              background: severityColor(f.severity).withValues(alpha: 0.1),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f.category.label, style: context.text.titleSmall),
                  Text(f.value.isEmpty ? 'Image region on page ${f.pageIndex + 1}' : f.maskedValue,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                  const SizedBox(height: 2),
                  Text(
                    '${f.severity.name} · ${(f.confidence * 100).round()}% · ${f.source.label}'
                    '${f.checksumVerified ? ' · checksum ✓' : ''}',
                    style: context.text.labelSmall?.copyWith(color: severityColor(f.severity)),
                  ),
                ],
              ),
            ),
            Semantics(
              label: selected ? 'Will be redacted' : 'Will stay visible',
              child: Checkbox(value: selected, onChanged: (_) => onToggle()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Screen 14: sensitive item details.
Future<void> showFindingDetails(BuildContext context, Finding f) {
  final cubit = context.read<ScanSessionCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => BlocProvider.value(
      value: cubit,
      child: _FindingDetails(finding: f),
    ),
  );
}

class _FindingDetails extends StatefulWidget {
  const _FindingDetails({required this.finding});
  final Finding finding;

  @override
  State<_FindingDetails> createState() => _FindingDetailsState();
}

class _FindingDetailsState extends State<_FindingDetails> {
  var _reveal = false;

  @override
  Widget build(BuildContext context) {
    final f = widget.finding;
    final selected = context.select<ScanSessionCubit, bool>((c) => c.state.selected.contains(f.id));
    final s = context.read<ScanSessionCubit>().state;
    final line = s.isText
        ? '\n'.allMatches(s.textPage!.text.substring(0, f.start)).length + 1
        : null;
    final rows = <(String, String)>[
      ('Category', f.category.label),
      ('Group', f.category.group.label),
      ('Severity', f.severity.name),
      ('Confidence', '${(f.confidence * 100).round()}% (heuristic estimate)'),
      ('Detected by', f.source.label),
      ('Checksum', f.checksumVerified ? 'Verified' : 'Not applicable / not verified'),
      ('Location', s.isText ? 'Line $line' : 'Page ${f.pageIndex + 1}'),
      ('Suggested action', 'Blackout (permanent)'),
      if (f.reason != null) ('Why', f.reason!),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconWell(icon: categoryIcon(f.category), color: severityColor(f.severity)),
                const SizedBox(width: 12),
                Expanded(child: Text(f.category.label, style: context.text.titleLarge)),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: context.palette.tint, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      f.value.isEmpty ? 'Image region (no text)' : (_reveal ? f.value : f.maskedValue),
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
                    ),
                  ),
                  if (f.value.isNotEmpty)
                  IconButton(
                    tooltip: _reveal ? 'Hide value' : 'Reveal value (on this device only)',
                    onPressed: () => setState(() => _reveal = !_reveal),
                    icon: Icon(_reveal ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 130, child: Text(r.$1, style: context.text.bodySmall)),
                    Expanded(child: Text(r.$2, style: context.text.bodyMedium)),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            selected
                ? OutlinedButton.icon(
                    onPressed: () => context.read<ScanSessionCubit>().toggleFinding(f.id),
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Keep visible (not sensitive)'),
                  )
                : GradientButton(
                    label: 'Redact this item',
                    icon: Icons.format_color_fill_rounded,
                    onPressed: () => context.read<ScanSessionCubit>().toggleFinding(f.id),
                  ),
          ],
        ),
      ),
    );
  }
}
