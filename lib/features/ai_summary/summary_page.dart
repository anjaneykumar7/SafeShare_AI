import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/ai/ai_gateway.dart';
import '../../core/ai/ai_models.dart';
import '../../core/widgets/common.dart';
import '../cloud_consent/consent_page.dart';
import '../document_preview/preview_page.dart';
import '../home/app_shell.dart';
import '../redaction/apply_redactions.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';

enum _Tab { summary, keyInfo, actions }

/// Screens 21 & 22: AI summary and document Q&A on sanitized content only.
class SummaryPage extends StatefulWidget {
  const SummaryPage({super.key});

  @override
  State<SummaryPage> createState() => _SummaryPageState();
}

class _SummaryPageState extends State<SummaryPage> {
  var _tab = _Tab.summary;
  var _loading = false;
  var _asking = false;
  final _question = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureLocalSummary());
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _ensureLocalSummary() async {
    final session = context.read<ScanSessionCubit>();
    final out = session.state.output;
    if (out == null || session.state.summary != null) return;
    setState(() => _loading = true);
    try {
      // Sanitized + unapproved → on-device only (routing policy).
      final summary = await context.services.ai.summarizeOnDevice(out.sanitizedText);
      session.setSummary(summary);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _ask(ScanSessionState s) async {
    final q = _question.text.trim();
    if (q.isEmpty || s.output == null) return;
    final ai = context.services.ai;
    if (ai.state.onDevice.available) {
      setState(() => _asking = true);
      try {
        final answer = await ai.answerOnDevice(s.output!.sanitizedText, q);
        if (mounted) context.read<ScanSessionCubit>().addAnswer(answer);
        _question.clear();
      } catch (e) {
        if (mounted) showSnack(context, 'On-device answer failed: $e');
      } finally {
        if (mounted) setState(() => _asking = false);
      }
      return;
    }
    if (!ai.cloudPossible) {
      showSnack(context, 'Q&A needs an on-device model or Cloud AI. ${ai.cloudBlockedReason}');
      return;
    }
    // New question → new payload → renewed consent.
    await context.push(Routes.consent, extra: ConsentArgs.question(q));
    _question.clear();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScanSessionCubit, ScanSessionState>(
      builder: (context, s) {
        if (s.document == null) return const MissingDocumentPage();
        if (s.output == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('AI Summary')),
            body: EmptyState(
              icon: Icons.auto_awesome_rounded,
              title: 'Redact first',
              message: 'AI only ever sees the sanitized version of your document.',
              action: FilledButton(
                onPressed: () async {
                  await applyRedactionsAndContinue(context, next: null);
                  if (mounted) _ensureLocalSummary();
                },
                child: const Text('Apply redactions'),
              ),
            ),
          );
        }
        final summary = s.summary;
        final ai = context.watch<AiGateway>();
        return Scaffold(
          appBar: AppBar(title: const Text('AI Summary')),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<_Tab>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: _Tab.summary, label: Text('Summary')),
                        ButtonSegment(value: _Tab.keyInfo, label: Text('Key info')),
                        ButtonSegment(value: _Tab.actions, label: Text('Actions')),
                      ],
                      selected: {_tab},
                      onSelectionChanged: (v) => setState(() => _tab = v.first),
                    ),
                    const SizedBox(height: 16),
                    if (_loading || summary == null)
                      const SurfaceCard(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      )
                    else
                      _content(context, summary),
                    if (summary != null) ...[
                      const SizedBox(height: 12),
                      ProviderBadge(provider: summary.provider),
                      if (summary.note != null) ...[
                        const SizedBox(height: 6),
                        Text(summary.note!, style: context.text.bodySmall),
                      ],
                      if (summary.removedFromOutput > 0) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Output check removed ${summary.removedFromOutput} value(s) that looked sensitive.',
                          style: context.text.bodySmall?.copyWith(color: AppColors.warning),
                        ),
                      ],
                    ],
                    if (summary != null && summary.provider.mode == AiMode.onDevice) ...[
                      const SizedBox(height: 16),
                      SurfaceCard(
                        child: Row(
                          children: [
                            const IconWell(icon: Icons.cloud_outlined),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Deeper summary with Cloud AI', style: context.text.titleSmall),
                                  Text(
                                    ai.cloudPossible
                                        ? 'Review the exact sanitized text first. Nothing is sent without your approval.'
                                        : ai.cloudBlockedReason,
                                    style: context.text.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: ai.cloudPossible
                                  ? () => context.push(Routes.consent, extra: const ConsentArgs.summary())
                                  : null,
                              child: const Text('Review'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SectionHeader('Ask about this document'),
                    for (final a in s.answers)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.question, style: context.text.titleSmall),
                              const SizedBox(height: 6),
                              Text(a.answer, style: context.text.bodyMedium),
                              const SizedBox(height: 8),
                              Text('${a.provider.mode.label} · ${a.provider.label}', style: context.text.bodySmall),
                            ],
                          ),
                        ),
                      ),
                    TextField(
                      controller: _question,
                      enabled: !_asking,
                      onSubmitted: (_) => _ask(s),
                      decoration: InputDecoration(
                        hintText: ai.state.onDevice.available
                            ? 'Ask on-device, e.g. "When is the payment due?"'
                            : 'Ask with Cloud AI (needs approval), e.g. "What is due?"',
                        suffixIcon: _asking
                            ? const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2))
                            : IconButton(onPressed: () => _ask(s), icon: const Icon(Icons.send_rounded)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Questions are checked for sensitive data too. Each new question needs fresh approval before it reaches the cloud.',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, AiSummary summary) {
    switch (_tab) {
      case _Tab.summary:
        return SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill.info(context, summary.documentType, icon: Icons.description_outlined),
              const SizedBox(height: 12),
              Text('Document Summary', style: context.text.titleMedium),
              const SizedBox(height: 6),
              Text(summary.summary, style: context.text.bodyLarge),
            ],
          ),
        );
      case _Tab.keyInfo:
        final rows = [...summary.keyFacts, ...summary.importantDates];
        return SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Key Details (Sanitized)', style: context.text.titleMedium),
              const SizedBox(height: 8),
              if (rows.isEmpty) Text('No key facts found.', style: context.text.bodyMedium),
              for (final f in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.label_outline_rounded, size: 18, color: context.colors.primary),
                      const SizedBox(width: 8),
                      Expanded(child: Text(f.label, style: context.text.bodyMedium)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(f.value, textAlign: TextAlign.right, style: context.text.titleSmall),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case _Tab.actions:
        return SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Suggested actions', style: context.text.titleMedium),
              const SizedBox(height: 8),
              if (summary.actions.isEmpty) Text('No actions found.', style: context.text.bodyMedium),
              for (final a in summary.actions)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.task_alt_rounded, size: 20, color: AppColors.safe),
                      const SizedBox(width: 10),
                      Expanded(child: Text(a, style: context.text.bodyMedium)),
                    ],
                  ),
                ),
            ],
          ),
        );
    }
  }
}
