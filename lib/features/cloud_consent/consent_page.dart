import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privacy_guard/privacy_guard.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/ai/ai_gateway.dart';
import '../../core/ai/prompts.dart';
import '../../core/widgets/common.dart';
import '../document_preview/preview_page.dart';
import '../home/app_shell.dart';
import '../redaction/apply_redactions.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';

class ConsentArgs {
  const ConsentArgs.summary()
      : task = CloudTask.summarize,
        question = null;
  const ConsentArgs.question(String this.question) : task = CloudTask.question;

  final CloudTask task;
  final String? question;
}

/// Screens 19 & 20: cloud consent with the exact payload preview.
///
/// Consent is bound to the SHA-256 digest of exactly what is displayed here.
/// Any change (new redaction, different question) produces a new payload and
/// requires approval again.
class ConsentPage extends StatefulWidget {
  const ConsentPage({super.key, required this.args});
  final ConsentArgs args;

  @override
  State<ConsentPage> createState() => _ConsentPageState();
}

class _ConsentPageState extends State<ConsentPage> {
  var _confirmed = false;
  var _sending = false;
  var _showInstructions = false;
  String? _error;

  SanitizedPayload? _prepare(ScanSessionState s) {
    final out = s.output;
    if (out == null) return null;
    try {
      return context.services.guard().prepare(
            out.sanitizedText,
            task: widget.args.task,
            question: widget.args.question,
            excludedCounts: out.excludedCounts,
          );
    } on PrivacyViolation catch (e) {
      _error = e.message;
      return null;
    }
  }

  Future<void> _approve(SanitizedPayload payload) async {
    final services = context.services;
    final session = context.read<ScanSessionCubit>();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final approved = services.guard().approve(payload, displayedDigest: payload.digest, userConfirmed: _confirmed);
      session.recordConsent(approved);
      if (approved.task == CloudTask.summarize) {
        final summary = await services.ai.summarizeInCloud(approved);
        session.setSummary(summary);
      } else {
        final answer = await services.ai.answerInCloud(approved);
        session.addAnswer(answer);
      }
      if (mounted) context.pushReplacement(Routes.summary);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is PrivacyViolation ? e.message : 'Cloud request failed: $e. Nothing else was sent.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _redactResidual(ScanSessionState s, ResidualScan residual) async {
    context.read<ScanSessionCubit>().selectFindingsMatching(residual.findings);
    await applyRedactionsAndContinue(context, next: null);
    if (mounted) setState(() => _confirmed = false);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScanSessionCubit, ScanSessionState>(
      builder: (context, s) {
        if (s.document == null) return const MissingDocumentPage();
        final ai = context.watch<AiGateway>();
        final payload = _prepare(s);
        final canCloud = ai.cloudPossible;
        return Scaffold(
          appBar: AppBar(title: const Text('Cloud AI consent')),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              ContentWidth(
                child: payload == null
                    ? EmptyState(
                        icon: Icons.auto_fix_high_rounded,
                        title: 'Nothing approved to send',
                        message: _error ?? 'Apply redactions first so a sanitized payload can be prepared.',
                        action: FilledButton(
                          onPressed: () => applyRedactionsAndContinue(context, next: null),
                          child: const Text('Apply redactions'),
                        ),
                      )
                    : _body(context, s, ai, payload, canCloud),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, ScanSessionState s, AiGateway ai, SanitizedPayload payload, bool canCloud) {
    final residual = payload.residual;
    final excluded = payload.excludedCounts.entries.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Review before sending', style: context.text.headlineSmall),
        const SizedBox(height: 6),
        Text(
          widget.args.task == CloudTask.summarize
              ? 'Cloud AI will summarize the sanitized text below. Nothing is sent until you approve.'
              : 'Cloud AI will answer your question using the sanitized text below. Nothing is sent until you approve.',
          style: context.text.bodyMedium?.copyWith(color: context.palette.muted),
        ),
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
                    Text('Destination', style: context.text.bodySmall),
                    Text('Firebase AI Logic · ${ai.cloud.modelName}', style: context.text.titleSmall),
                    Text(ai.state.appCheckActive ? 'App Check attestation on' : 'App Check not active',
                        style: context.text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!canCloud) ...[
          const SizedBox(height: 12),
          InfoBanner(
            icon: Icons.cloud_off_rounded,
            title: 'Cloud AI is unavailable',
            message: '${ai.cloudBlockedReason} Your document stays on this device. You can keep using on-device features.',
            color: AppColors.warning,
            background: context.palette.warningBg,
          ),
        ],
        const SectionHeader('Exactly what will be sent'),
        Container(
          constraints: const BoxConstraints(maxHeight: 320),
          decoration: BoxDecoration(
            color: context.palette.card,
            border: Border.all(color: context.colors.primary.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Scrollbar(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: SelectableText(
                payload.question == null ? payload.text : '${payload.text}\n\nQuestion: ${payload.question}',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.5),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('${payload.byteLength} bytes · digest ${payload.shortDigest}…', style: context.text.bodySmall),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() => _showInstructions = !_showInstructions),
              child: Text(_showInstructions ? 'Hide instructions' : 'Show fixed instructions'),
            ),
          ],
        ),
        if (_showInstructions)
          SurfaceCard(
            child: Text(
              widget.args.task == CloudTask.summarize ? Prompts.summaryInstructions : Prompts.answerInstructions,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
            ),
          ),
        const SectionHeader('Excluded from this request'),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (excluded.isEmpty)
                Text('No values were replaced.', style: context.text.bodyMedium)
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final e in excluded) StatusPill.info(context, '${e.key}: ${e.value}')],
                ),
              const SizedBox(height: 12),
              for (final n in [
                'Your original file and page images',
                'Values behind every placeholder',
                'File metadata, location and device information',
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      const Icon(Icons.block_rounded, size: 18, color: AppColors.safe),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Never sent: $n', style: context.text.bodySmall?.copyWith(color: context.palette.title))),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (residual.clean)
          InfoBanner(
            icon: Icons.verified_rounded,
            title: 'Residual scan passed',
            message: 'No detectable sensitive values remain in this payload.',
            color: AppColors.safe,
            background: context.palette.safeBg,
          )
        else
          InfoBanner(
            icon: Icons.gpp_bad_outlined,
            title: 'Residual scan found ${residual.findings.length} sensitive item${residual.findings.length == 1 ? '' : 's'}',
            message: '${residual.findings.map((f) => '${f.category.label}: ${f.maskedValue}').take(5).join('\n')}\nApproval is blocked until these are removed.',
            color: AppColors.risk,
            background: context.palette.riskBg,
            action: widget.args.task == CloudTask.summarize || residual.findings.any((f) => s.output!.sanitizedText.contains(f.value))
                ? FilledButton.tonal(onPressed: () => _redactResidual(s, residual), child: const Text('Redact these too'))
                : const Text('Edit your question to remove them.'),
          ),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: _confirmed,
          onChanged: residual.clean && canCloud ? (v) => setState(() => _confirmed = v ?? false) : null,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: const Text('I approve sending exactly this text to Cloud AI'),
          subtitle: Text('Consent is bound to digest ${payload.shortDigest} and expires in 30 minutes. '
              'Provider retention follows Firebase AI Logic terms.'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          InfoBanner(icon: Icons.error_outline, title: _error!, color: AppColors.risk, background: context.palette.riskBg),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(onPressed: _sending ? null : () => context.pop(), child: const Text('Cancel')),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GradientButton(
                label: 'Approve & send',
                icon: Icons.send_rounded,
                busy: _sending,
                onPressed: _confirmed && residual.clean && canCloud ? () => _approve(payload) : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
