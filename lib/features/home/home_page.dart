import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/storage/activity_log.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/illustrations.dart';
import '../../core/widgets/motion.dart';
import '../document_import/import_actions.dart';
import '../history/history_page.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';
import 'app_shell.dart';
import '../../core/platform/device_words.dart';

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
                      tooltip: 'AI on this ${Here.device}',
                      onPressed: () => context.push(Routes.aiDashboard),
                      icon: const Icon(Icons.tune),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Entrance(child: _Specimen()),
                const SizedBox(height: 22),
                Entrance(
                  delay: Entrance.step(1),
                  child: Text('Black it out\nbefore you share.', style: context.text.headlineLarge),
                ),
                const SizedBox(height: 22),
                const _ContinueCard(),
                Entrance(
                  delay: Entrance.step(2),
                  child: GradientButton(
                    label: 'Choose a photo or screenshot',
                    icon: Icons.add_photo_alternate_outlined,
                    height: 54,
                    onPressed: () => ImportActions.pickImage(context, ImageSource.gallery),
                  ),
                ),
                const SizedBox(height: 10),
                Entrance(
                  delay: Entrance.step(3),
                  child: Row(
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
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton(onPressed: () => ImportActions.openTextEditor(context), child: const Text('Paste text')),
                    TextButton(
                      onPressed: () => ImportActions.showSamplesSheet(context),
                      child: const Text('Try a sample'),
                    ),
                  ],
                ),
                Entrance(delay: Entrance.step(4), child: const _RecentDocuments()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small drawing of a document going through ShareLess: three private
/// lines are found, two are blacked out and the address is left marked.
/// Plays once when the home screen opens.
class _Specimen extends StatefulWidget {
  const _Specimen();

  @override
  State<_Specimen> createState() => _SpecimenState();
}

class _SpecimenState extends State<_Specimen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _c.value = 1;
    } else {
      _c.forward(from: 0.05);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RedactDemo(progress: _c, blackenAll: false);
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
                      Text(
                        'Continue with ${doc.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall,
                      ),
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
        final unique = [
          for (final e in recent)
            if (seen.add(e.documentName)) e,
        ].take(3).toList();
        if (unique.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              'Recent',
              padding: const EdgeInsets.fromLTRB(4, 22, 0, 6),
              trailing: TextButton(onPressed: () => context.go(Routes.history), child: const Text('See all')),
            ),
            GroupCard(dividerIndent: 64, children: [for (final e in unique) _RecentRow(entry: e)]),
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
    final redacted = entry.kind == ActivityKind.redaction;
    return DocRow(
      icon: activityIcon(entry.kind),
      tone: activityTone(entry.kind),
      title: entry.documentName,
      subtitle: redacted ? '${entry.redactions} blacked out' : '${entry.findings} found',
      trailing: _when(entry.at),
      onTap: () => context.go(Routes.history),
    );
  }
}

String _when(DateTime at) {
  final now = DateTime.now();
  final sameDay = at.year == now.year && at.month == now.month && at.day == now.day;
  return DateFormat(sameDay ? 'h:mm a' : 'd MMM').format(at);
}
