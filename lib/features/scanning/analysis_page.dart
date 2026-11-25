import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/widgets/common.dart';
import '../document_preview/preview_page.dart';
import '../home/app_shell.dart';
import 'scan_session_cubit.dart';
import 'scan_session_state.dart';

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
        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) cubit.cancel();
          },
          child: Scaffold(
            appBar: AppBar(title: Text(failed ? 'Analysis failed' : 'Analyzing…')),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.page),
                child: ContentWidth(
                  maxWidth: 520,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      Center(
                        child: SizedBox(
                          width: 150,
                          height: 150,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: s.progress),
                                duration: const Duration(milliseconds: 400),
                                builder: (_, v, _) => CircularProgressIndicator(
                                  value: failed || cancelled ? 0 : (v <= 0 ? null : v),
                                  strokeWidth: 8,
                                  strokeCap: StrokeCap.round,
                                  backgroundColor: context.palette.tint,
                                ),
                              ),
                              Center(
                                child: Icon(
                                  failed ? Icons.error_outline_rounded : Icons.description_outlined,
                                  size: 58,
                                  color: failed ? AppColors.risk : context.colors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        failed
                            ? 'Something went wrong'
                            : cancelled
                                ? 'Analysis cancelled'
                                : 'Scanning your document',
                        textAlign: TextAlign.center,
                        style: context.text.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(s.document!.name, textAlign: TextAlign.center, style: context.text.bodySmall),
                      const SizedBox(height: 20),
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
                      const SizedBox(height: 20),
                      InfoBanner(
                        icon: Icons.phonelink_lock_rounded,
                        title: 'Processing on your device',
                        message: 'Your file is analyzed locally and is not uploaded.',
                        color: AppColors.safe,
                        background: context.palette.safeBg,
                      ),
                      const SizedBox(height: 20),
                      if (failed || cancelled)
                        GradientButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: cubit.analyze)
                      else
                        OutlinedButton.icon(
                          onPressed: () {
                            cubit.cancel();
                            context.pop();
                          },
                          icon: const Icon(Icons.close_rounded),
                          label: const Text('Cancel'),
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

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});
  final AnalysisStep step;

  @override
  Widget build(BuildContext context) {
    final (Widget icon, Color color) = switch (step.status) {
      StepStatus.done => (const Icon(Icons.check_circle_rounded, color: AppColors.primary), AppColors.primary),
      StepStatus.running => (
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
          context.palette.title,
        ),
      StepStatus.skipped => (const Icon(Icons.remove_circle_outline_rounded, color: AppColors.warning), AppColors.warning),
      StepStatus.failed => (const Icon(Icons.cancel_rounded, color: AppColors.risk), AppColors.risk),
      StepStatus.pending => (Icon(Icons.circle_outlined, color: context.palette.border), context.palette.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 26, child: Center(child: icon)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.label,
                    style: context.text.bodyMedium?.copyWith(
                      fontWeight: step.status == StepStatus.running ? FontWeight.w600 : FontWeight.w500,
                      color: step.status == StepStatus.pending ? context.palette.muted : null,
                    )),
                if (step.detail != null) Text(step.detail!, style: context.text.bodySmall?.copyWith(color: color)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
