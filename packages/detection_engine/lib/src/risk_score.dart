import 'dart:math' as math;

import 'categories.dart';
import 'finding.dart';

/// Risk band for a 0-100 score.
enum RiskLevel {
  none('No detected exposure'),
  low('Low risk'),
  moderate('Moderate risk'),
  high('High risk'),
  critical('Critical risk');

  const RiskLevel(this.label);
  final String label;

  static RiskLevel fromScore(int score) {
    if (score <= 0) return RiskLevel.none;
    if (score <= 30) return RiskLevel.low;
    if (score <= 60) return RiskLevel.moderate;
    if (score <= 80) return RiskLevel.high;
    return RiskLevel.critical;
  }
}

class RiskAssessment {
  const RiskAssessment({
    required this.score,
    required this.level,
    required this.byGroup,
    required this.bySeverity,
    required this.factors,
  });

  final int score;
  final RiskLevel level;
  final Map<CategoryGroup, int> byGroup;
  final Map<Severity, int> bySeverity;

  /// Human-readable list of what drove the score.
  final List<String> factors;

  static const RiskAssessment empty = RiskAssessment(
    score: 0,
    level: RiskLevel.none,
    byGroup: {},
    bySeverity: {},
    factors: [],
  );
}

/// Documented heuristic risk score (PRD §5 "Risk scoring").
///
/// This is NOT a calibrated probability and not a safety guarantee.
///
/// 1. Each finding contributes `weight(severity) × confidence`, where
///    weight is low 5, medium 14, high 24, critical 40.
/// 2. Repeats of the same category have diminishing impact: the n-th item of a
///    category is multiplied by 1/n.
/// 3. Combination bonuses for profiles that enable fraud or identity theft:
///    identity + (name or address) +15; financial + identity +15;
///    name + address + (phone or email) +12; any credential +10.
/// 4. The raw total is mapped smoothly onto 1-100 with
///    `score = 100 × (1 − e^(−raw / 60))`, so many items approach but rarely
///    hit 100.
/// 5. Floors by highest severity present: critical ≥ 81, high ≥ 61.
///    Bands: 0 none, 1-30 low, 31-60 moderate, 61-80 high, 81-100 critical.
class RiskScorer {
  const RiskScorer();

  static const Map<Severity, double> weights = {
    Severity.low: 5,
    Severity.medium: 14,
    Severity.high: 24,
    Severity.critical: 40,
  };

  RiskAssessment assess(Iterable<Finding> findings) {
    final list = findings.toList();
    if (list.isEmpty) return RiskAssessment.empty;

    final perCategory = <SensitiveCategory, int>{};
    final byGroup = <CategoryGroup, int>{};
    final bySeverity = <Severity, int>{};
    var total = 0.0;
    final sorted = [...list]..sort((a, b) => b.confidence.compareTo(a.confidence));
    for (final f in sorted) {
      final n = (perCategory[f.category] ?? 0) + 1;
      perCategory[f.category] = n;
      byGroup[f.category.group] = (byGroup[f.category.group] ?? 0) + 1;
      bySeverity[f.severity] = (bySeverity[f.severity] ?? 0) + 1;
      total += weights[f.severity]! * f.confidence.clamp(0, 1) / n;
    }

    final factors = <String>[];
    final cats = perCategory.keys.toSet();
    final hasIdentity = byGroup.containsKey(CategoryGroup.identity);
    final hasFinancial = byGroup.containsKey(CategoryGroup.financial);
    final hasName = cats.contains(SensitiveCategory.personalName);
    final hasAddress = cats.contains(SensitiveCategory.address);
    final hasContact = cats.contains(SensitiveCategory.phone) || cats.contains(SensitiveCategory.email);

    if (hasIdentity && (hasName || hasAddress)) {
      total += 15;
      factors.add('Government ID appears together with a name or address');
    }
    if (hasFinancial && hasIdentity) {
      total += 15;
      factors.add('Financial details appear together with a government ID');
    }
    if (hasName && hasAddress && hasContact) {
      total += 12;
      factors.add('Name, address and contact details form a complete profile');
    }
    if (byGroup.containsKey(CategoryGroup.credentials)) {
      total += 10;
      factors.add('Credentials or secrets can grant account access');
    }

    var score = (100 * (1 - math.exp(-total / 60))).round();
    if (bySeverity.containsKey(Severity.critical) && score < 81) {
      score = 81;
      factors.add('At least one critical item (e.g. card, Aadhaar or secret)');
    } else if (bySeverity.containsKey(Severity.high) && score < 61) {
      score = 61;
      factors.add('At least one high-severity item');
    }
    score = score.clamp(1, 100);
    if (factors.isEmpty) {
      factors.add('${list.length} sensitive item${list.length == 1 ? '' : 's'} detected');
    }
    return RiskAssessment(
      score: score,
      level: RiskLevel.fromScore(score),
      byGroup: byGroup,
      bySeverity: bySeverity,
      factors: factors,
    );
  }
}
