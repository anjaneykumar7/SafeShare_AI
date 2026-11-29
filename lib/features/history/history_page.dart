import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/storage/activity_log.dart';
import '../../core/storage/settings_store.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/illustrations.dart';
import '../../core/widgets/motion.dart';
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
        content: const Text(
          'This deletes all activity entries stored by ShareLess. Files you already shared are not affected.',
        ),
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
        title: const Text('History'),
        actions: [
          IconButton(
            tooltip: 'Clear history',
            onPressed: () => _confirmClear(context),
            icon: const Icon(Icons.delete_outline),
          ),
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
                    if (!keep)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('History is paused.', style: context.text.bodySmall),
                      ),
                    if (!s.chainValid)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'This log was changed outside the app.',
                          style: context.text.bodySmall?.copyWith(color: AppColors.risk),
                        ),
                      ),
                    TextTabs<_Filter>(
                      items: const [
                        (_Filter.all, 'All'),
                        (_Filter.redactions, 'Blacked out'),
                        (_Filter.shares, 'Shared'),
                        (_Filter.scans, 'Checked'),
                        (_Filter.ai, 'AI'),
                      ],
                      selected: _filter,
                      onSelected: (f) => setState(() => _filter = f),
                    ),
                    if (s.entries.length > 12) ...[
                      const SizedBox(height: 10),
                      TextField(
                        onChanged: (v) => setState(() => _query = v),
                        decoration: const InputDecoration(
                          hintText: 'Search',
                          prefixIcon: Icon(Icons.search),
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ],
                    if (entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 48),
                        child: EmptyState(
                          art: const StackedPages(size: 112),
                          title: s.entries.isEmpty ? 'No history yet' : 'Nothing here',
                          message: s.entries.isEmpty
                              ? 'Files you check show up here. Only names and counts are kept.'
                              : 'Nothing of this kind yet.',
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
    final days = <String, List<ActivityEntry>>{};
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final e in entries) {
      final diff = today.difference(DateTime(e.at.year, e.at.month, e.at.day)).inDays;
      final day = diff == 0
          ? 'Today'
          : diff == 1
          ? 'Yesterday'
          : DateFormat('EEE, d MMM yyyy').format(e.at);
      days.putIfAbsent(day, () => []).add(e);
    }
    var i = 0;
    return [
      for (final MapEntry(key: day, value: list) in days.entries)
        Entrance(
          key: ValueKey('$_filter-$day'),
          delay: Entrance.step(i++),
          child: GroupCard(
            title: day,
            dividerIndent: 64,
            children: [for (final e in list) _EntryTile(entry: e)],
          ),
        ),
    ];
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});
  final ActivityEntry entry;

  String get _subtitle => switch (entry.kind) {
    ActivityKind.scan => '${entry.findings} found',
    ActivityKind.redaction => '${entry.redactions} blacked out',
    ActivityKind.export => 'Saved${entry.detail != null ? ' as ${entry.detail}' : ''}',
    ActivityKind.share => 'Shared${entry.detail != null ? ' as ${entry.detail}' : ''}',
    ActivityKind.cloudConsent => 'Sent to cloud AI',
    ActivityKind.aiSummary => 'Summary',
    ActivityKind.saved => 'Saved to Library',
  };

  @override
  Widget build(BuildContext context) {
    final checkKinds = {ActivityKind.redaction, ActivityKind.export, ActivityKind.share, ActivityKind.saved};
    final unchecked = checkKinds.contains(entry.kind) && !entry.verified;
    return DocRow(
      icon: activityIcon(entry.kind),
      tone: activityTone(entry.kind),
      title: entry.documentName,
      subtitle: unchecked ? '$_subtitle, check it' : _subtitle,
      subtitleColor: unchecked ? AppColors.warning : null,
      trailing: DateFormat('h:mm a').format(entry.at),
      onTap: () => _showDetails(context),
    );
  }

  void _showDetails(BuildContext context) {
    final rows = <(String, String)>[
      ('Event', entry.kind.title),
      ('Type', entry.documentKind),
      ('When', DateFormat('d MMM yyyy, h:mm:ss a').format(entry.at)),
      if (entry.findings > 0) ('Items found', '${entry.findings}'),
      if (entry.redactions > 0) ('Redactions', '${entry.redactions}'),
      if (entry.riskScore > 0) ('Risk score', '${entry.riskScore}/100'),
      if (entry.provider != null) ('Provider', entry.provider!),
      if (entry.detail != null) ('Detail', entry.detail!),
      ('Re-checked', entry.verified ? 'Yes, nothing left' : 'No'),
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
              Text(entry.documentName, style: sheet.text.titleLarge),
              const SizedBox(height: 4),
              Text('Only these details are kept, never the file.', style: sheet.text.bodySmall),
              const SizedBox(height: 12),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 104, child: Text(r.$1, style: sheet.text.bodySmall)),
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

IconData activityIcon(ActivityKind kind) => switch (kind) {
  ActivityKind.scan => Icons.search,
  ActivityKind.redaction => Icons.visibility_off_outlined,
  ActivityKind.export => Icons.download_outlined,
  ActivityKind.share => Icons.ios_share,
  ActivityKind.cloudConsent => Icons.cloud_upload_outlined,
  ActivityKind.aiSummary => Icons.notes,
  ActivityKind.saved => Icons.folder_outlined,
};

/// Marker for "found", ink for "blacked out", plain for the rest.
TileTone activityTone(ActivityKind kind) => switch (kind) {
  ActivityKind.scan => TileTone.found,
  ActivityKind.redaction => TileTone.redacted,
  _ => TileTone.plain,
};
