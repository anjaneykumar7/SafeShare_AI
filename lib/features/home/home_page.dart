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
                    IconButton.filledTonal(
                      tooltip: 'AI processing dashboard',
                      onPressed: () => context.push(Routes.aiDashboard),
                      icon: const Icon(Icons.insights_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const _Hero(),
                const SizedBox(height: 16),
                const _ContinueCard(),
                const _ImportCard(),
                const SizedBox(height: 16),
                const _PrivacyStatusCard(),
                const _RecentDocuments(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SHARE SAFELY',
                    style: context.text.labelMedium?.copyWith(color: Colors.white70, letterSpacing: 1.4)),
                const SizedBox(height: 8),
                Text('Detect, redact and share with confidence.',
                    style: context.text.titleLarge?.copyWith(color: Colors.white, fontSize: 22, height: 1.2)),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.verified_user_rounded, color: Color(0xFF86EFAC), size: 18),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Privacy-first · Hybrid AI',
                              maxLines: 1, style: context.text.labelMedium?.copyWith(color: Colors.white)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const _HeroArt(),
        ],
      ),
    );
  }
}

class _HeroArt extends StatelessWidget {
  const _HeroArt();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      height: 110,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: Container(
              width: 78,
              height: 98,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final w in [48.0, 36.0, 52.0])
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      width: w,
                      height: 5,
                      decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(3)),
                    ),
                  Container(width: 44, height: 9, color: AppColors.navy),
                  const SizedBox(height: 6),
                  Container(
                    width: 30,
                    height: 5,
                    decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(3)),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.primaryDark,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
              ),
              child: const Icon(Icons.check_rounded, color: Colors.white, size: 28),
            ),
          ),
        ],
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
          padding: const EdgeInsets.only(bottom: 16),
          child: SurfaceCard(
            onTap: () => context.push(reviewed ? Routes.results : Routes.preview),
            child: Row(
              children: [
                IconWell(icon: s.isText ? Icons.notes_rounded : Icons.description_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Continue: ${doc.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                      Text(
                        reviewed
                            ? '${s.findings.length} items found · ${s.redactionCount} selected for redaction'
                            : 'Ready to analyze',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Discard',
                  onPressed: () => context.read<ScanSessionCubit>().clear(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ImportCard extends StatelessWidget {
  const _ImportCard();

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GradientButton(
            label: 'Scan or Upload Document',
            icon: Icons.document_scanner_outlined,
            trailingIcon: Icons.arrow_forward_rounded,
            onPressed: () => ImportActions.showImportSheet(context),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, c) {
            final tiles = [
              _Tile(Icons.image_outlined, 'Gallery', () => ImportActions.pickImage(context, ImageSource.gallery)),
              _Tile(Icons.photo_camera_outlined, 'Camera', () => ImportActions.pickImage(context, ImageSource.camera)),
              _Tile(Icons.picture_as_pdf_outlined, 'Document', () => ImportActions.pickFile(context)),
              _Tile(Icons.text_fields_rounded, 'Paste Text', () => ImportActions.openTextEditor(context)),
            ];
            return Row(
              children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: tiles[i]),
                ],
              ],
            );
          }),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              onPressed: () => ImportActions.showImportSheet(context),
              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
              label: const Text('Try a synthetic sample'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: context.colors.primary, size: 28),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, style: context.text.labelMedium),
          ),
        ],
      ),
    );
  }
}

class _PrivacyStatusCard extends StatelessWidget {
  const _PrivacyStatusCard();

  @override
  Widget build(BuildContext context) {
    final localOnly = context.select<SettingsCubit, bool>((s) => s.state.localOnlyMode);
    return BlocBuilder<AiGateway, AiStatus>(
      builder: (context, ai) {
        final onDevice = ai.onDevice.available;
        final cloudLabel = localOnly || !ai.cloudReady
            ? 'Off'
            : ai.online
                ? 'On consent'
                : 'Offline';
        return SurfaceCard(
          onTap: () => context.go(Routes.privacy),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.verified_user_rounded, color: AppColors.safe, size: 28),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Privacy Status', style: context.text.titleMedium?.copyWith(fontSize: 18))),
                  Icon(Icons.chevron_right_rounded, color: context.palette.muted),
                ],
              ),
              const Divider(height: 24),
              IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: _StatusColumn(
                        icon: Icons.smartphone_rounded,
                        title: 'On-device AI',
                        pill: onDevice
                            ? StatusPill.safe(context, 'Active', icon: Icons.check_circle_outline)
                            : StatusPill.info(context, 'Rules', icon: Icons.rule_rounded),
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: _StatusColumn(
                        icon: Icons.cloud_outlined,
                        title: 'Cloud AI',
                        pill: StatusPill.info(context, cloudLabel, icon: Icons.check_circle_outline),
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: _StatusColumn(
                        icon: Icons.lock_outline_rounded,
                        title: 'Data Safety',
                        pill: StatusPill.safe(context, 'Private', icon: Icons.check_circle_outline),
                      ),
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
}

class _StatusColumn extends StatelessWidget {
  const _StatusColumn({required this.icon, required this.title, required this.pill});
  final IconData icon;
  final String title;
  final Widget pill;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Icon(icon, color: context.colors.primary, size: 26),
          const SizedBox(height: 6),
          Text(title, textAlign: TextAlign.center, style: context.text.labelMedium?.copyWith(color: context.palette.title)),
          const SizedBox(height: 8),
          pill,
        ],
      ),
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
              'Recent Documents',
              trailing: TextButton(onPressed: () => context.go(Routes.history), child: const Text('View All')),
            ),
            if (unique.isEmpty)
              SurfaceCard(
                child: Row(
                  children: [
                    const IconWell(icon: Icons.inbox_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('No documents yet. Your history keeps metadata only, never content.',
                          style: context.text.bodySmall),
                    ),
                  ],
                ),
              )
            else
              SurfaceCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < unique.length; i++) ...[
                      if (i > 0) const Divider(),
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
    final isPdf = entry.documentKind == 'PDF';
    final isText = entry.documentKind == 'Text';
    final when = DateFormat('d MMM, h:mm a').format(entry.at);
    final redacted = entry.kind == ActivityKind.redaction;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          IconWell(
            icon: isPdf ? Icons.picture_as_pdf_rounded : (isText ? Icons.notes_rounded : Icons.image_rounded),
            color: isPdf ? AppColors.risk : null,
            background: isPdf ? context.palette.riskBg : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.documentName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                Text(
                  redacted ? '$when · ${entry.redactions} redactions' : '$when · ${entry.findings} items found',
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          redacted && entry.verified
              ? StatusPill.safe(context, 'Safe')
              : redacted
                  ? StatusPill.warn(context, 'Review')
                  : StatusPill.info(context, 'Scanned'),
        ],
      ),
    );
  }
}
