import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/storage/activity_log.dart';
import '../../core/storage/settings_store.dart';
import '../../core/widgets/common.dart';
import '../home/app_shell.dart';

enum _Filter { all, scans, redactions, shares, ai }

/// Screens 26 & 27: activity & audit log (metadata only, hash-chained).
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  var _filter = _Filter.all;
  var _query = '';

  bool _matches(ActivityEntry e) {
    final kindOk = switch (_filter) {
      _Filter.all => true,
      _Filter.scans => e.kind == ActivityKind.scan,
      _Filter.redactions => e.kind == ActivityKind.redaction,
      _Filter.shares => e.kind == ActivityKind.share || e.kind == ActivityKind.export || e.kind == ActivityKind.saved,
      _Filter.ai => e.kind == ActivityKind.aiSummary || e.kind == ActivityKind.cloudConsent,
    };
    return kindOk && (_query.isEmpty || e.documentName.toLowerCase().contains(_query.toLowerCase()));
  }

  Future<void> _confirmClear(BuildContext context) async {
    final log = context.read<ActivityLog>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Clear history?'),
        content: const Text('This deletes all activity entries stored by SafeShare AI. Files you already shared are not affected.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok == true) await log.clear();
  }

  @override
  Widget build(BuildContext context) {
    final keep = context.select<SettingsCubit, bool>((s) => s.state.keepHistory);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity & Audit Log'),
        centerTitle: false,
        actions: [
          IconButton(tooltip: 'Clear history', onPressed: () => _confirmClear(context), icon: const Icon(Icons.delete_sweep_outlined)),
        ],
      ),
      body: BlocBuilder<ActivityLog, ActivityState>(
        builder: (context, s) {
          final entries = s.entries.where(_matches).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 24),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('A tamper-evident record of every scan, redaction and share. Metadata only, never content.',
                        style: context.text.bodySmall),
                    const SizedBox(height: 12),
                    if (!keep)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: InfoBanner(
                          icon: Icons.pause_circle_outline,
                          title: 'History is paused',
                          message: 'New activity is not recorded. Turn it on in Privacy settings.',
                          color: AppColors.warning,
                          background: context.palette.warningBg,
                        ),
                      ),
                    SurfaceCard(
                      child: Row(
                        children: [
                          _Stat(icon: Icons.document_scanner_outlined, value: '${s.count(ActivityKind.scan)}', label: 'Scans'),
                          _Stat(icon: Icons.edit_outlined, value: '${s.totalRedactions}', label: 'Redactions'),
                          _Stat(icon: Icons.share_outlined, value: '${s.count(ActivityKind.share) + s.count(ActivityKind.export)}', label: 'Shares'),
                          _Stat(
                            icon: s.chainValid ? Icons.verified_user_outlined : Icons.gpp_bad_outlined,
                            value: '${s.verifiedPercent}%',
                            label: 'Verified',
                            color: s.chainValid ? AppColors.safe : AppColors.risk,
                          ),
                        ],
                      ),
                    ),
                    if (!s.chainValid) ...[
                      const SizedBox(height: 10),
                      InfoBanner(
                        icon: Icons.gpp_bad_outlined,
                        title: 'Log integrity check failed',
                        message: 'Stored entries do not match their hash chain. They may have been modified outside the app.',
                        color: AppColors.risk,
                        background: context.palette.riskBg,
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'Search by file name',
                        prefixIcon: Icon(Icons.search_rounded),
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final f in _Filter.values)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(switch (f) {
                                  _Filter.all => 'All',
                                  _Filter.scans => 'Scans',
                                  _Filter.redactions => 'Redactions',
                                  _Filter.shares => 'Shares',
                                  _Filter.ai => 'AI',
                                }),
                                selected: _filter == f,
                                onSelected: (_) => setState(() => _filter = f),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (entries.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: EmptyState(
                          icon: Icons.history_rounded,
                          title: 'No activity yet',
                          message: 'Scans, redactions and shares will appear here.',
                        ),
                      )
                    else
                      ..._grouped(context, entries),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _grouped(BuildContext context, List<ActivityEntry> entries) {
    final out = <Widget>[];
    String? lastDay;
    final now = DateTime.now();
    for (final e in entries) {
      final d = DateTime(e.at.year, e.at.month, e.at.day);
      final diff = DateTime(now.year, now.month, now.day).difference(d).inDays;
      final day = diff == 0 ? 'Today' : diff == 1 ? 'Yesterday' : DateFormat('EEE, d MMM yyyy').format(e.at);
      if (day != lastDay) {
        out.add(SectionHeader(day, padding: const EdgeInsets.fromLTRB(0, 12, 0, 8)));
        lastDay = day;
      }
      out.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: _EntryTile(entry: e)));
    }
    return out;
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.label, this.color});
  final IconData icon;
  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color ?? context.colors.primary),
          const SizedBox(height: 4),
          Text(value, style: context.text.titleLarge?.copyWith(fontSize: 20)),
          Text(label, style: context.text.bodySmall),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});
  final ActivityEntry entry;

  IconData get _icon => switch (entry.kind) {
        ActivityKind.scan => Icons.document_scanner_outlined,
        ActivityKind.redaction => Icons.edit_outlined,
        ActivityKind.export => Icons.download_rounded,
        ActivityKind.share => Icons.share_outlined,
        ActivityKind.cloudConsent => Icons.cloud_done_outlined,
        ActivityKind.aiSummary => Icons.auto_awesome_outlined,
        ActivityKind.saved => Icons.folder_outlined,
      };

  String get _subtitle => switch (entry.kind) {
        ActivityKind.scan => 'Scan · ${entry.findings} sensitive item${entry.findings == 1 ? '' : 's'} found',
        ActivityKind.redaction => 'Redacted · ${entry.redactions} redaction${entry.redactions == 1 ? '' : 's'}',
        ActivityKind.export => 'Exported${entry.detail != null ? ' as ${entry.detail}' : ''}',
        ActivityKind.share => 'Shared${entry.detail != null ? ' as ${entry.detail}' : ''}',
        ActivityKind.cloudConsent => 'Cloud consent · ${entry.detail ?? ''}',
        ActivityKind.aiSummary => 'AI summary · ${entry.provider ?? ''}',
        ActivityKind.saved => 'Saved redacted copy to Library',
      };

  @override
  Widget build(BuildContext context) {
    final verifiedKinds = {ActivityKind.redaction, ActivityKind.export, ActivityKind.share, ActivityKind.saved};
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      onTap: () => _showDetails(context),
      child: Row(
        children: [
          IconWell(icon: _icon, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.documentName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                Text(_subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                Text(DateFormat('h:mm a').format(entry.at), style: context.text.labelSmall),
              ],
            ),
          ),
          if (verifiedKinds.contains(entry.kind))
            entry.verified ? StatusPill.safe(context, 'Verified') : StatusPill.warn(context, 'Review'),
          Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        ],
      ),
    );
  }

  void _showDetails(BuildContext context) {
    final rows = <(String, String)>[
      ('Event', entry.kind.title),
      ('File', entry.documentName),
      ('Type', entry.documentKind),
      ('When', DateFormat('d MMM yyyy, h:mm:ss a').format(entry.at)),
      if (entry.findings > 0) ('Items found', '${entry.findings}'),
      if (entry.redactions > 0) ('Redactions', '${entry.redactions}'),
      if (entry.riskScore > 0) ('Risk score', '${entry.riskScore}/100'),
      if (entry.provider != null) ('Provider', entry.provider!),
      if (entry.detail != null) ('Detail', entry.detail!),
      ('Residual scan', entry.verified ? 'Passed' : 'Not verified'),
      ('Entry hash', '${entry.hash.substring(0, 16)}…'),
      ('Previous hash', '${entry.prevHash.substring(0, 16)}…'),
    ];
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Document details', style: sheet.text.titleLarge),
              const SizedBox(height: 4),
              Text('Only this metadata is stored. No content, images or detected values.', style: sheet.text.bodySmall),
              const SizedBox(height: 12),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 120, child: Text(r.$1, style: sheet.text.bodySmall)),
                      Expanded(child: Text(r.$2, style: sheet.text.bodyMedium)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
