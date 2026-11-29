import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/models/document.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/illustrations.dart';
import '../../core/widgets/motion.dart';
import '../document_preview/preview_page.dart';
import '../home/app_shell.dart';
import 'scan_session_cubit.dart';
import 'scan_session_state.dart';
import '../../core/platform/device_words.dart';

/// Screen 12: analysis progress with cancellation and local indicator.
class AnalysisPage extends StatefulWidget {
  const AnalysisPage({super.key});

  @override
  State<AnalysisPage> createState() => _AnalysisPageState();
}

class _AnalysisPageState extends State<AnalysisPage> {
  @override
  void initState() {
    super.initState();
    // Short text documents can finish before this page subscribes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<ScanSessionCubit>().state.phase == SessionPhase.reviewed) {
        context.pushReplacement(Routes.results);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ScanSessionCubit, ScanSessionState>(
      listenWhen: (a, b) => a.phase != b.phase,
      listener: (context, s) {
        if (s.phase == SessionPhase.reviewed) context.pushReplacement(Routes.results);
      },
      builder: (context, s) {
        if (s.document == null) return const MissingDocumentPage();
        final cubit = context.read<ScanSessionCubit>();
        final failed = s.phase == SessionPhase.error;
        final cancelled = s.phase == SessionPhase.imported;
        final running = !failed && !cancelled && s.phase != SessionPhase.reviewed;
        final title = failed
            ? 'Something went wrong'
            : cancelled
            ? 'Stopped'
            : 'Checking';
        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) cubit.cancel();
          },
          child: Scaffold(
            appBar: AppBar(),
            body: SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 16),
                child: ContentWidth(
                  maxWidth: 520,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AnimatedSwitcher(
                        duration: Motion.medium,
                        layoutBuilder: (current, previous) =>
                            Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                        child: Text(title, key: ValueKey(title), style: context.text.headlineSmall),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s.document!.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      _PagePreview(state: s, running: running),
                      const SizedBox(height: 16),
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: failed || cancelled ? 0 : s.progress.clamp(0, 1)),
                        duration: const Duration(milliseconds: 450),
                        curve: Curves.easeOutCubic,
                        builder: (context, v, _) => ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(value: running && s.progress <= 0 ? null : v, minHeight: 4),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final step in s.steps) _StepRow(step: step),
                      if (s.error != null) ...[
                        const SizedBox(height: 12),
                        InfoBanner(
                          icon: Icons.error_outline_rounded,
                          title: s.error!,
                          color: AppColors.risk,
                          background: context.palette.riskBg,
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Icon(Icons.lock_outline, size: 15, color: context.palette.muted),
                          const SizedBox(width: 6),
                          Text('${Here.onThis}. Nothing is uploaded.', style: context.text.bodySmall),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.page, 8, AppSpacing.page, 12),
                child: ContentWidth(
                  maxWidth: 520,
                  child: failed || cancelled
                      ? GradientButton(label: 'Try again', icon: Icons.refresh, expand: true, onPressed: cubit.analyze)
                      : SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () {
                              cubit.cancel();
                              context.pop();
                            },
                            child: const Text('Stop'),
                          ),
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

/// The file being checked, with a scan line passing over it.
class _PagePreview extends StatelessWidget {
  const _PagePreview({required this.state, required this.running});
  final ScanSessionState state;
  final bool running;

  @override
  Widget build(BuildContext context) {
    final doc = state.document!;
    final height = (MediaQuery.sizeOf(context).height * 0.3).clamp(170.0, 280.0);
    final p = context.palette;
    final Widget content = switch (doc.kind) {
      DocumentKind.image when doc.bytes != null => Image.memory(
        doc.bytes!,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const _PageLines(),
      ),
      DocumentKind.text => Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          doc.text ?? '',
          maxLines: 14,
          overflow: TextOverflow.fade,
          style: context.text.bodySmall?.copyWith(fontFamily: 'monospace', fontSize: 11, height: 1.5),
        ),
      ),
      _ => const _PageLines(),
    };
    return Semantics(
      label: 'Preview of ${doc.name}',
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: p.tint,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(color: p.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ScanSweep(
          running: running,
          child: SizedBox.expand(child: content),
        ),
      ),
    );
  }
}

/// Stand-in page for PDFs: a sheet with grey lines.
class _PageLines extends StatelessWidget {
  const _PageLines();

  @override
  Widget build(BuildContext context) {
    final c = context.palette.title.withValues(alpha: context.isDark ? 0.2 : 0.12);
    const widths = [0.7, 0.92, 0.84, 0.5, 0.88, 0.76, 0.94, 0.6, 0.82, 0.4];
    return Center(
      child: AspectRatio(
        aspectRatio: 0.75,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: context.palette.card, borderRadius: BorderRadius.circular(4)),
          child: LayoutBuilder(
            builder: (context, box) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final w in widths)
                  Container(
                    width: box.maxWidth * w,
                    height: 5,
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(1)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});
  final AnalysisStep step;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Widget icon = switch (step.status) {
      StepStatus.done => Container(
        key: const ValueKey('done'),
        width: 20,
        height: 20,
        decoration: BoxDecoration(color: context.colors.primary, shape: BoxShape.circle),
        child: Icon(Icons.check, size: 13, color: context.colors.onPrimary),
      ),
      StepStatus.running => const SizedBox(
        key: ValueKey('running'),
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      StepStatus.skipped => Container(
        key: const ValueKey('skipped'),
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: p.border, width: 1.5),
        ),
        child: Icon(Icons.remove, size: 13, color: p.muted),
      ),
      StepStatus.failed => const Icon(Icons.cancel, key: ValueKey('failed'), size: 21, color: AppColors.risk),
      StepStatus.pending => Container(
        key: const ValueKey('pending'),
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: p.border, width: 1.5),
        ),
      ),
    };
    final pending = step.status == StepStatus.pending;
    return AnimatedOpacity(
      opacity: pending ? 0.55 : 1,
      duration: Motion.medium,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 22,
              child: Center(
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  switchInCurve: Curves.easeOutBack,
                  transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                  child: icon,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                step.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium?.copyWith(
                  fontWeight: step.status == StepStatus.running ? FontWeight.w600 : FontWeight.w400,
                  color: pending ? p.muted : null,
                ),
              ),
            ),
            if (step.detail != null) ...[
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: Motion.medium,
                child: Text(
                  step.detail!,
                  key: ValueKey(step.detail),
                  style: context.text.bodySmall?.copyWith(
                    color: step.status == StepStatus.failed ? AppColors.risk : p.muted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
