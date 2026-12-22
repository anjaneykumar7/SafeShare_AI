import 'dart:math' as math;

import 'package:detection_engine/detection_engine.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/widgets/common.dart';
import '../document_preview/preview_page.dart';
import '../home/app_shell.dart';
import '../scanning/scan_session_cubit.dart';
import '../scanning/scan_session_state.dart';

/// Screen 15: privacy risk report.
class RiskReportPage extends StatelessWidget {
  const RiskReportPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ScanSessionCubit, ScanSessionState>(
      builder: (context, s) {
        if (s.document == null) return const MissingDocumentPage();
        final risk = s.risk;
        final color = riskColor(risk.level);
        final maxGroup = risk.byGroup.values.fold<int>(1, math.max);
        return Scaffold(
          appBar: AppBar(title: const Text('Privacy risk report')),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SurfaceCard(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 120,
                            height: 120,
                            child: CustomPaint(
                              painter: _GaugePainter(risk.score / 100, color, context.palette.tint),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('${risk.score}',
                                        style: context.text.headlineLarge?.copyWith(color: color, fontSize: 36)),
                                    Text('of 100', style: context.text.bodySmall),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                RiskBadge(level: risk.level),
                                const SizedBox(height: 10),
                                Text(
                                  '${s.findings.length} sensitive item${s.findings.length == 1 ? '' : 's'} in ${s.document!.name}',
                                  style: context.text.bodyMedium,
                                ),
                                if (s.classification != null && s.classification!.type != DocumentType.general) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(documentTypeIcon(s.classification!.type), size: 15, color: context.palette.muted),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          s.classification!.type.label,
                                          style: context.text.bodySmall?.copyWith(color: context.palette.title),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SectionHeader('What drives this score'),
                    SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final f in risk.factors)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.arrow_right_rounded, color: color),
                                  Expanded(child: Text(f, style: context.text.bodyMedium)),
                                ],
                              ),
                            ),
                          if (risk.factors.isEmpty) Text('No detected exposure.', style: context.text.bodyMedium),
                        ],
                      ),
                    ),
                    if (risk.byGroup.isNotEmpty) ...[
                      const SectionHeader('By category'),
                      SurfaceCard(
                        child: Column(
                          children: [
                            for (final e in risk.byGroup.entries)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Row(
                                  children: [
                                    Icon(groupIcon(e.key), size: 20, color: context.colors.primary),
                                    const SizedBox(width: 10),
                                    SizedBox(width: 130, child: Text(e.key.label, style: context.text.bodySmall)),
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: LinearProgressIndicator(
                                          value: e.value / maxGroup,
                                          minHeight: 10,
                                          backgroundColor: context.palette.tint,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text('${e.value}', style: context.text.titleSmall),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SectionHeader('By specific type'),
                      Builder(
                        builder: (context) {
                          final byCat = <SensitiveCategory, int>{};
                          for (final f in s.findings) {
                            byCat[f.category] = (byCat[f.category] ?? 0) + 1;
                          }
                          final sorted = byCat.entries.toList()
                            ..sort((a, b) => b.value.compareTo(a.value));
                          return Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final e in sorted)
                                StatusPill(
                                  label: '${e.key.label}: ${e.value}',
                                  color: severityColor(e.key.defaultSeverity),
                                  icon: categoryIcon(e.key),
                                ),
                            ],
                          );
                        },
                      ),
                      const SectionHeader('By severity'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final sev in Severity.values.reversed)
                            if ((risk.bySeverity[sev] ?? 0) > 0)
                              StatusPill(
                                label: '${sev.name}: ${risk.bySeverity[sev]}',
                                color: severityColor(sev),
                                icon: Icons.circle,
                              ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                    InfoBanner(
                      icon: Icons.info_outline_rounded,
                      title: 'How the score works',
                      message:
                          'Each item adds weight by severity (low 5, medium 14, high 24, critical 40) times confidence, with diminishing weight for repeats, '
                          'plus bonuses for risky combinations (e.g. ID + name). Critical items set a floor of 81, high items 61. '
                          'Bands: 1–30 low, 31–60 moderate, 61–80 high, 81–100 critical. This is a heuristic, not a calibrated probability or a safety guarantee.',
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

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.value, this.color, this.track);
  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect.deflate(8), start, sweep, false, p..color = track);
    canvas.drawArc(rect.deflate(8), start, sweep * value.clamp(0, 1), false, p..color = color);
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.value != value || old.color != color;
}
