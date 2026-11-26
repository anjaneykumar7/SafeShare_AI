import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/storage/activity_log.dart';
import '../../core/widgets/common.dart';
import '../document_import/import_actions.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';
import 'app_shell.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.page, 8, AppSpacing.page, 28),
          child: ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const BrandTitle(),
                    const Spacer(),
                    IconButton(
                      tooltip: 'AI on this phone',
                      onPressed: () => context.push(Routes.aiDashboard),
                      icon: const Icon(Icons.tune),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const _Specimen(),
                const SizedBox(height: 22),
                Text('Black it out\nbefore you share.', style: context.text.headlineLarge),
                const SizedBox(height: 22),
                const _ContinueCard(),
                GradientButton(
                  label: 'Choose a photo or screenshot',
                  height: 54,
                  onPressed: () => ImportActions.pickImage(context, ImageSource.gallery),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => ImportActions.pickFile(context),
                        icon: const Icon(Icons.description_outlined, size: 20),
                        label: const Text('PDF or file'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => ImportActions.pickImage(context, ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 20),
                        label: const Text('Camera'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () => ImportActions.openTextEditor(context),
                      child: const Text('Paste text'),
                    ),
                    TextButton(
                      onPressed: () => ImportActions.showSamplesSheet(context),
                      child: const Text('Try a sample'),
                    ),
                  ],
                ),
                const _RecentDocuments(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small drawing of a document after ShareLess: one line found and
/// highlighted, two blacked out. Shows what the app does without a slogan.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = p.title.withValues(alpha: context.isDark ? 0.22 : 0.13);
    Widget line(double w, {Color? color}) => Container(
          height: 9,
          width: w,
          decoration: BoxDecoration(color: color ?? text, borderRadius: BorderRadius.circular(1.5)),
        );
    Widget label(String t) => SizedBox(
          width: 74,
          child: Text(t, style: context.text.labelSmall?.copyWith(fontSize: 11, letterSpacing: 0.2)),
        );
    final redact = context.isDark ? Colors.black : AppColors.ink;
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: p.card,
          border: Border.all(color: p.border),
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [line(120), const Spacer(), line(44)]),
            const SizedBox(height: 14),
            Row(children: [label('Name'), line(132, color: redact)]),
            const SizedBox(height: 10),
            Row(children: [label('Aadhaar'), line(112, color: redact), const SizedBox(width: 6), line(34)]),
            const SizedBox(height: 10),
            Row(
              children: [
                label('Address'),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  decoration: BoxDecoration(color: p.marker, borderRadius: BorderRadius.circular(2)),
                  child: line(150, color: AppColors.ink.withValues(alpha: 0.28)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(children: [label('Amount'), line(58)]),
          ],
        ),
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScanSessionCubit, ScanSessionState>(
      builder: (context, s) {
        final doc = s.document;
        if (doc == null) return const SizedBox.shrink();
        final reviewed = s.phase == SessionPhase.reviewed;
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: SurfaceCard(
            padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
            onTap: () => context.push(reviewed ? Routes.results : Routes.preview),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Continue with ${doc.name}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                      Text(
                        reviewed
                            ? '${s.findings.length} found, ${s.redactionCount} marked to black out'
                            : 'Not checked yet',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close this file',
                  onPressed: () => context.read<ScanSessionCubit>().clear(),
                  icon: Icon(Icons.close, color: context.palette.muted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RecentDocuments extends StatelessWidget {
  const _RecentDocuments();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ActivityLog, ActivityState>(
      builder: (context, s) {
        final recent = s.entries.where((e) => e.kind == ActivityKind.redaction || e.kind == ActivityKind.scan).toList();
        final seen = <String>{};
        final unique = [for (final e in recent) if (seen.add(e.documentName)) e].take(3).toList();
        if (unique.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              'Recent',
              padding: const EdgeInsets.fromLTRB(0, 22, 0, 4),
              trailing: TextButton(onPressed: () => context.go(Routes.history), child: const Text('See all')),
            ),
            for (var i = 0; i < unique.length; i++) ...[
              const Divider(),
              _RecentRow(entry: unique[i]),
            ],
            const Divider(),
          ],
        );
      },
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.entry});
  final ActivityEntry entry;

  @override
  Widget build(BuildContext context) {
    final when = DateFormat('d MMM, h:mm a').format(entry.at);
    final redacted = entry.kind == ActivityKind.redaction;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.documentName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                const SizedBox(height: 2),
                Text(
                  redacted ? '${entry.redactions} blacked out' : '${entry.findings} found',
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(when, style: context.text.bodySmall),
        ],
      ),
    );
  }
}
