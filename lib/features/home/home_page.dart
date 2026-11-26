import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/ai/ai_gateway.dart';
import '../../core/storage/activity_log.dart';
import '../../core/storage/settings_store.dart';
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
          padding: const EdgeInsets.fromLTRB(AppSpacing.page, 12, AppSpacing.page, 24),
          child: ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const BrandTitle(),
                    const Spacer(),
                    IconButton(
                      tooltip: 'AI processing',
                      onPressed: () => context.push(Routes.aiDashboard),
                      icon: const Icon(Icons.memory_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('Check a file before you share it', style: context.text.headlineSmall),
                const SizedBox(height: 6),
                Text(
                  'ShareLess finds names, ID numbers and addresses, then blacks them out on this phone.',
                  style: context.text.bodyMedium?.copyWith(color: context.palette.muted),
                ),
                const SizedBox(height: 20),
                const _ContinueCard(),
                const _ActionList(),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => ImportActions.showImportSheet(context),
                    child: const Text('Try it with a sample document'),
                  ),
                ),
                const _PhoneStatus(),
                const _RecentDocuments(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionList extends StatelessWidget {
  const _ActionList();

  @override
  Widget build(BuildContext context) {
    final rows = [
      _ActionRow(Icons.image_outlined, 'Photo or screenshot', 'From your gallery',
          () => ImportActions.pickImage(context, ImageSource.gallery)),
      _ActionRow(Icons.photo_camera_outlined, 'Take a photo', 'Use the camera',
          () => ImportActions.pickImage(context, ImageSource.camera)),
      _ActionRow(Icons.description_outlined, 'PDF or file', 'PDF, image or text, up to 20 MB',
          () => ImportActions.pickFile(context)),
      _ActionRow(Icons.notes_outlined, 'Paste text', 'Chats, emails, logs, .env files',
          () => ImportActions.openTextEditor(context)),
    ];
    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(indent: 56),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow(this.icon, this.title, this.subtitle, this.onTap);
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: context.colors.primary, size: 24),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleSmall?.copyWith(fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: context.text.bodySmall),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: context.palette.muted),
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
          padding: const EdgeInsets.only(bottom: 12),
          child: SurfaceCard(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
            onTap: () => context.push(reviewed ? Routes.results : Routes.preview),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Open: ${doc.name}',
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
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PhoneStatus extends StatelessWidget {
  const _PhoneStatus();

  @override
  Widget build(BuildContext context) {
    final localOnly = context.select<SettingsCubit, bool>((s) => s.state.localOnlyMode);
    return BlocBuilder<AiGateway, AiStatus>(
      builder: (context, ai) {
        final rows = <(String, String, bool)>[
          ('Text recognition', ai.ocrAvailable ? 'Ready' : 'Not available, use Draw', ai.ocrAvailable),
          (
            'On-device AI',
            ai.onDevice.available
                ? (ai.onDevice.provider?.label ?? 'Ready')
                : ai.onDevice.status == 'downloadable'
                    ? 'Can be downloaded'
                    : 'Not on this phone, rules only',
            ai.onDevice.available,
          ),
          (
            'Cloud AI',
            localOnly
                ? 'Off (local-only mode)'
                : !ai.cloudReady
                    ? 'Not set up'
                    : 'Asks you every time',
            ai.cloudReady && !localOnly,
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              'On this phone',
              trailing: TextButton(onPressed: () => context.go(Routes.privacy), child: const Text('Settings')),
            ),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: rows[i].$3 ? AppColors.safe : context.palette.border,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(rows[i].$1, style: context.text.bodyMedium),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              rows[i].$2,
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text('Files are checked and redacted on this phone. Nothing is uploaded unless you approve it.',
                style: context.text.bodySmall),
          ],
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              'Recent',
              trailing: unique.isEmpty
                  ? null
                  : TextButton(onPressed: () => context.go(Routes.history), child: const Text('View all')),
            ),
            if (unique.isEmpty)
              Text('Nothing checked yet. History keeps file names and counts, not the files.',
                  style: context.text.bodySmall)
            else
              SurfaceCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < unique.length; i++) ...[
                      if (i > 0) const Divider(indent: 16),
                      _RecentRow(entry: unique[i]),
                    ],
                  ],
                ),
              ),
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.documentName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                const SizedBox(height: 2),
                Text(
                  redacted ? '$when · ${entry.redactions} blacked out' : '$when · ${entry.findings} found',
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          if (redacted)
            StatusPill(
              label: entry.verified ? 'Checked' : 'Review',
              color: entry.verified ? AppColors.safe : AppColors.warning,
              background: Colors.transparent,
            ),
        ],
      ),
    );
  }
}
