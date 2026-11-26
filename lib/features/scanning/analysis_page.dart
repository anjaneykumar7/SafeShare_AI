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
            appBar: AppBar(),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.page),
                child: ContentWidth(
                  maxWidth: 520,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        failed
                            ? 'Something went wrong'
                            : cancelled
                                ? 'Stopped'
                                : 'Checking the file',
                        style: context.text.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(s.document!.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                      const SizedBox(height: 20),
                      LinearProgressIndicator(
                        value: failed || cancelled ? 0 : (s.progress <= 0 ? null : s.progress),
                        minHeight: 3,
                      ),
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
                      const SizedBox(height: 24),
                      Text('This runs on your phone. The file is not uploaded.', style: context.text.bodySmall),
                      const SizedBox(height: 20),
                      if (failed || cancelled)
                        GradientButton(label: 'Try again', onPressed: cubit.analyze)
                      else
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () {
                              cubit.cancel();
                              context.pop();
                            },
                            child: const Text('Stop'),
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

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});
  final AnalysisStep step;

  @override
  Widget build(BuildContext context) {
    final (Widget icon, Color color) = switch (step.status) {
      StepStatus.done => (Icon(Icons.check, size: 20, color: context.palette.title), context.palette.muted),
      StepStatus.running => (
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          context.palette.muted,
        ),
      StepStatus.skipped => (Icon(Icons.remove, size: 20, color: context.palette.muted), AppColors.warning),
      StepStatus.failed => (const Icon(Icons.close, size: 20, color: AppColors.risk), AppColors.risk),
      StepStatus.pending => (const SizedBox.shrink(), context.palette.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 24, height: 22, child: Center(child: icon)),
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
