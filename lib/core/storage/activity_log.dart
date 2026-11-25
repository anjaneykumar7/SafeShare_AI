import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ActivityKind {
  scan('Scan', 'Document scanned'),
  redaction('Redaction', 'Redactions applied'),
  export('Export', 'Document exported'),
  share('Share', 'Document shared'),
  cloudConsent('Consent', 'Cloud AI consent'),
  aiSummary('AI', 'AI summary'),
  saved('Library', 'Saved to library');

  const ActivityKind(this.label, this.title);
  final String label;
  final String title;
}

/// One history entry. Minimal metadata only: never content, never values.
///
/// Entries form a hash chain (`hash = sha256(prevHash + canonical entry)`),
/// so edits or deletions in the middle of the stored log are detectable.
class ActivityEntry {
  const ActivityEntry({
    required this.id,
    required this.at,
    required this.kind,
    required this.documentName,
    required this.documentKind,
    this.findings = 0,
    this.redactions = 0,
    this.riskScore = 0,
    this.verified = false,
    this.provider,
    this.detail,
    required this.prevHash,
    required this.hash,
  });

  final String id;
  final DateTime at;
  final ActivityKind kind;
  final String documentName;
  final String documentKind;
  final int findings;
  final int redactions;
  final int riskScore;

  /// Residual scan passed for this output.
  final bool verified;
  final String? provider;
  final String? detail;
  final String prevHash;
  final String hash;

  Map<String, Object?> _body() => {
        'id': id,
        'at': at.toUtc().toIso8601String(),
        'kind': kind.name,
        'doc': documentName,
        'docKind': documentKind,
        'findings': findings,
        'redactions': redactions,
        'risk': riskScore,
        'verified': verified,
        'provider': provider,
        'detail': detail,
      };

  static String computeHash(String prevHash, Map<String, Object?> body) =>
      sha256.convert(utf8.encode('$prevHash|${jsonEncode(body)}')).toString();

  Map<String, Object?> toJson() => {..._body(), 'prev': prevHash, 'hash': hash};

  static ActivityEntry? fromJson(Map<String, Object?> j) {
    final kind = ActivityKind.values.where((k) => k.name == j['kind']).firstOrNull;
    final at = DateTime.tryParse('${j['at']}');
    if (kind == null || at == null) return null;
    return ActivityEntry(
      id: '${j['id']}',
      at: at.toLocal(),
      kind: kind,
      documentName: '${j['doc']}',
      documentKind: '${j['docKind']}',
      findings: (j['findings'] as num?)?.toInt() ?? 0,
      redactions: (j['redactions'] as num?)?.toInt() ?? 0,
      riskScore: (j['risk'] as num?)?.toInt() ?? 0,
      verified: j['verified'] == true,
      provider: j['provider'] as String?,
      detail: j['detail'] as String?,
      prevHash: '${j['prev']}',
      hash: '${j['hash']}',
    );
  }
}

class ActivityState {
  const ActivityState(this.entries, {this.chainValid = true});

  /// Newest first.
  final List<ActivityEntry> entries;
  final bool chainValid;

  int count(ActivityKind k) => entries.where((e) => e.kind == k).length;

  int get totalRedactions => entries
      .where((e) => e.kind == ActivityKind.redaction)
      .fold(0, (sum, e) => sum + e.redactions);

  int get verifiedPercent {
    final outputs = entries.where((e) => e.kind == ActivityKind.export || e.kind == ActivityKind.share);
    if (outputs.isEmpty) return 100;
    return (outputs.where((e) => e.verified).length * 100 / outputs.length).round();
  }
}

class ActivityLog extends Cubit<ActivityState> {
  ActivityLog(this._prefs, {required bool Function() enabled})
      : _enabled = enabled,
        super(const ActivityState([])) {
    _load();
  }

  static const _key = 'activity.v1';
  static const _maxEntries = 300;
  static const genesis = '0000000000000000000000000000000000000000000000000000000000000000';
  final SharedPreferences _prefs;
  final bool Function() _enabled;
  var _seq = 0;

  void _load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      final list = (jsonDecode(raw) as List)
          .map((e) => ActivityEntry.fromJson((e as Map).cast<String, Object?>()))
          .whereType<ActivityEntry>()
          .toList();
      emit(ActivityState(list.reversed.toList(), chainValid: verifyChain(list)));
    } catch (_) {
      emit(const ActivityState([], chainValid: false));
    }
  }

  /// Verifies the stored chain (oldest first).
  static bool verifyChain(List<ActivityEntry> oldestFirst) {
    for (var i = 0; i < oldestFirst.length; i++) {
      final e = oldestFirst[i];
      if (i > 0 && e.prevHash != oldestFirst[i - 1].hash) {
        // Entries older than the retention window were pruned; the first
        // retained entry keeps its original prevHash.
        return false;
      }
      if (ActivityEntry.computeHash(e.prevHash, e._body()) != e.hash) return false;
    }
    return true;
  }

  Future<void> record({
    required ActivityKind kind,
    required String documentName,
    required String documentKind,
    int findings = 0,
    int redactions = 0,
    int riskScore = 0,
    bool verified = false,
    String? provider,
    String? detail,
  }) async {
    if (!_enabled()) return;
    final prev = state.entries.isEmpty ? genesis : state.entries.first.hash;
    final now = DateTime.now();
    final id = 'act_${now.microsecondsSinceEpoch}_${_seq++}';
    final body = ActivityEntry(
      id: id,
      at: now,
      kind: kind,
      documentName: documentName,
      documentKind: documentKind,
      findings: findings,
      redactions: redactions,
      riskScore: riskScore,
      verified: verified,
      provider: provider,
      detail: detail,
      prevHash: prev,
      hash: '',
    );
    final entry = ActivityEntry(
      id: id,
      at: now,
      kind: kind,
      documentName: documentName,
      documentKind: documentKind,
      findings: findings,
      redactions: redactions,
      riskScore: riskScore,
      verified: verified,
      provider: provider,
      detail: detail,
      prevHash: prev,
      hash: ActivityEntry.computeHash(prev, body._body()),
    );
    var next = [entry, ...state.entries];
    if (next.length > _maxEntries) next = next.sublist(0, _maxEntries);
    emit(ActivityState(next, chainValid: state.chainValid));
    await _persist();
  }

  Future<void> _persist() async {
    final oldestFirst = state.entries.reversed.map((e) => e.toJson()).toList();
    await _prefs.setString(_key, jsonEncode(oldestFirst));
  }

  Future<void> clear() async {
    emit(const ActivityState([]));
    await _prefs.remove(_key);
  }
}
