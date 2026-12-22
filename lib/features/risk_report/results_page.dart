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
import '../../core/platform/device_words.dart';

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
          appBar: AppBar(title: Text(s.document!.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, 4, AppSpacing.page, 24),
              children: [
                ContentWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Headline(state: s),
                      if (s.classification != null && s.classification!.type != DocumentType.general) ...[
                        const SizedBox(height: 8),
                        _DocumentTypeBadge(classification: s.classification!),
                      ],
                      const SizedBox(height: 14),
                      _DocumentPreview(
                        state: s,
                        page: _page.clamp(0, s.pages.isEmpty ? 0 : s.pages.length - 1),
                        onPage: (p) => setState(() => _page = p),
                        onTapFinding: (id) => showFindingDetails(context, s.findings.firstWhere((f) => f.id == id)),
                      ),
                      const SizedBox(height: 8),
                      if (groups.length > 1)
                        TextTabs<CategoryGroup?>(
                          items: [
                            (null, 'All ${s.findings.length}'),
                            for (final e in groups.entries) (e.key, '${_groupName(e.key)} ${e.value}'),
                          ],
                          selected: _filter,
                          onSelected: (g) => setState(() => _filter = g),
                        ),
                      if (s.findings.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            s.pages.isNotEmpty && s.pages.every((p) => p.text.tokens.isEmpty)
                                ? 'No text could be read. Use Edit to cover things by hand.'
                                : 'Nothing found. Look over the page, and use Edit for anything missed.',
                            style: context.text.bodyMedium?.copyWith(color: context.palette.muted),
                          ),
                        )
                      else ...[
                        Row(
                          children: [
                            const Spacer(),
                            TextButton(
                              onPressed: () => cubit.setAllSelected(s.selected.length != s.findings.length),
                              child: Text(s.selected.length == s.findings.length ? 'Keep all' : 'Select all'),
                            ),
                          ],
                        ),
                        for (var i = 0; i < visible.length; i++) ...[
                          const Divider(),
                          FindingTile(
                            finding: visible[i],
                            selected: s.selected.contains(visible[i].id),
                            onToggle: () => cubit.toggleFinding(visible[i].id),
                            onTap: () => showFindingDetails(context, visible[i]),
                          ),
                        ],
                        const Divider(),
                      ],
                      const SizedBox(height: 8),
                      _HowChecked(state: s),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: context.palette.border))),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.page, 10, AppSpacing.page, 12),
                child: ContentWidth(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: OutlinedButton(
                          onPressed: () => context.push(Routes.redact),
                          child: const Text('Edit'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: GradientButton(
                          label: 'Black out ${s.redactionCount}',
                          onPressed: () => applyRedactionsAndContinue(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

String _groupName(CategoryGroup g) => switch (g) {
      CategoryGroup.personal => 'Personal',
      CategoryGroup.identity => 'ID',
      CategoryGroup.financial => 'Money',
      CategoryGroup.credentials => 'Secrets',
      CategoryGroup.technical => 'Network',
      CategoryGroup.medicalLegal => 'Medical',
    };

class _Headline extends StatelessWidget {
  const _Headline({required this.state});
  final ScanSessionState state;

  @override
  Widget build(BuildContext context) {
    final n = state.findings.length;
    final style = context.text.headlineMedium;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: n == 0
              ? Text('Nothing found', style: style)
              : Text.rich(
                  TextSpan(children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: MarkerText('$n', style: style),
                    ),
                    TextSpan(text: ' found', style: style),
                  ]),
                ),
        ),
        if (n > 0)
          TextButton(
            onPressed: () => context.push(Routes.risk),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: riskColor(state.risk.level), shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(state.risk.level.label),
              ],
            ),
          ),
      ],
    );
  }
}

class _DocumentTypeBadge extends StatelessWidget {
  const _DocumentTypeBadge({required this.classification});
  final DocumentClassification classification;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: classification.cues.isEmpty
            ? null
            : () => showDialog<void>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: Row(
                      children: [
                        Icon(documentTypeIcon(classification.type), size: 22),
                        const SizedBox(width: 8),
                        Expanded(child: Text(classification.type.label)),
                      ],
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${classification.type.groupLabel} · ${(classification.confidence * 100).round()}% match',
                          style: context.text.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        for (final cue in classification.cues)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('• '),
                                Expanded(child: Text(cue, style: context.text.bodyMedium)),
                              ],
                            ),
                          ),
                      ],
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d), child: const Text('Close')),
                    ],
                  ),
                ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: context.palette.tint,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.palette.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(documentTypeIcon(classification.type), size: 16, color: context.palette.title),
              const SizedBox(width: 6),
              Text(
                'Looks like: ${classification.type.label}',
                style: context.text.labelMedium?.copyWith(color: context.palette.title),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Collapsed by default: which engines ran and the text the phone read.
class _HowChecked extends StatelessWidget {
  const _HowChecked({required this.state});
  final ScanSessionState state;

  @override
  Widget build(BuildContext context) {
    final ai = state.contextualProvider;
    final aiAdded = state.findings.where((f) => f.source == DetectionSource.onDeviceAi).length;
    final rows = <(String, String)>[
      if (state.classification != null && state.classification!.type != DocumentType.general)
        ('Document', '${state.classification!.type.label} (${(state.classification!.confidence * 100).round()}%)'),
      if (state.ocrEngine != null) ('Text', state.ocrEngine!),
      if (state.visualEngine != null) ('Photos, codes', state.visualEngine!),
      ('Rules', 'Patterns and checksums'),
      ('AI', ai != null ? '${ai.label}, $aiAdded added' : (state.contextualNote ?? 'Not used')),
      if (state.aiRejected > 0) ('AI ignored', '${state.aiRejected} unverified'),
      ('Time', '${(state.analysisMs / 1000).toStringAsFixed(1)} s on this ${Here.device}'),
    ];
    final read = state.isText
        ? null
        : [for (final p in state.pages) p.text.text].where((t) => t.trim().isNotEmpty).join('\n\n');
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 12),
        title: Text('How it was checked', style: context.text.bodyMedium?.copyWith(color: context.palette.muted)),
        iconColor: context.palette.muted,
        collapsedIconColor: context.palette.muted,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 104, child: Text(r.$1, style: context.text.bodySmall)),
                  Expanded(child: Text(r.$2, style: context.text.bodySmall?.copyWith(color: context.palette.title))),
                ],
              ),
            ),
          if (read != null) ...[
            const SizedBox(height: 12),
            Text('Text the phone read', style: context.text.bodySmall),
            const SizedBox(height: 6),
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: context.palette.tint, borderRadius: BorderRadius.circular(6)),
              child: SingleChildScrollView(
                child: SelectableText(
                  read.isEmpty ? '(no text)' : read,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text('Detection can miss things. Look over the page before sharing.', style: context.text.bodySmall),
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
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.palette.tint,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Previous page',
            onPressed: page > 0 ? () => onPage(page - 1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('${page + 1} of $count', style: context.text.bodySmall),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: page < count - 1 ? () => onPage(page + 1) : null,
            icon: const Icon(Icons.chevron_right),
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
    final strong = f.severity == Severity.high || f.severity == Severity.critical;
    final phoneCountry = f.category == SensitiveCategory.phone ? identifyPhoneCountry(f.value) : null;
    final title = phoneCountry != null ? '${f.category.label} · ${phoneCountry.name}' : f.category.label;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    f.value.isEmpty ? 'On page ${f.pageIndex + 1}' : f.maskedValue,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      fontFamily: f.value.isEmpty ? null : 'monospace',
                      color: strong ? context.palette.title : null,
                    ),
                  ),
                ],
              ),
            ),
            Semantics(
              label: selected ? 'Will be blacked out' : 'Will stay visible',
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
    final phoneCountry = f.category == SensitiveCategory.phone ? identifyPhoneCountry(f.value) : null;
    final rows = <(String, String)>[
      ('Found by', '${f.source.label}${f.checksumVerified ? ', checksum ok' : ''}'),
      if (phoneCountry != null) ('Country code', '${phoneCountry.dialCode} (${phoneCountry.name})'),
      ('Confidence', '${(f.confidence * 100).round()}%'),
      ('Where', s.isText ? 'Line $line' : 'Page ${f.pageIndex + 1}'),
      if (f.reason != null) ('Why', f.reason!),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(f.category.label, style: context.text.titleLarge),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: context.palette.tint, borderRadius: BorderRadius.circular(8)),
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
                    tooltip: _reveal ? 'Hide' : 'Show',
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
                    SizedBox(width: 104, child: Text(r.$1, style: context.text.bodySmall)),
                    Expanded(child: Text(r.$2, style: context.text.bodyMedium)),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            selected
                ? OutlinedButton(
                    onPressed: () => context.read<ScanSessionCubit>().toggleFinding(f.id),
                    child: const Text('Keep visible'),
                  )
                : GradientButton(
                    label: 'Black this out',
                    onPressed: () => context.read<ScanSessionCubit>().toggleFinding(f.id),
                  ),
          ],
        ),
      ),
    );
  }
}
