import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:detection_engine/detection_engine.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:privacy_guard/privacy_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/platform_services.dart';
import 'ai_models.dart';
import 'cloud_ai_service.dart';
import 'prompts.dart';
import 'rules_summarizer.dart';

/// Snapshot of what this device can do, for the dashboard and compatibility
/// screens. Always reflects reality, never intentions.
class AiStatus {
  const AiStatus({
    this.checked = false,
    this.onDevice = const OnDeviceCapability.unavailable('Not checked yet'),
    this.ocrAvailable = false,
    this.ocrLabel = '',
    this.cloudConfigured = false,
    this.cloudReady = false,
    this.cloudError,
    this.appCheckActive = false,
    this.online = true,
    this.cloudModel = '',
    this.log = const [],
  });

  final bool checked;
  final OnDeviceCapability onDevice;
  final bool ocrAvailable;
  final String ocrLabel;
  final bool cloudConfigured;
  final bool cloudReady;
  final String? cloudError;
  final bool appCheckActive;
  final bool online;
  final String cloudModel;
  final List<AiRequestLog> log;

  AiStatus copyWith({
    bool? checked,
    OnDeviceCapability? onDevice,
    bool? ocrAvailable,
    String? ocrLabel,
    bool? cloudConfigured,
    bool? cloudReady,
    String? cloudError,
    bool? appCheckActive,
    bool? online,
    String? cloudModel,
    List<AiRequestLog>? log,
  }) {
    return AiStatus(
      checked: checked ?? this.checked,
      onDevice: onDevice ?? this.onDevice,
      ocrAvailable: ocrAvailable ?? this.ocrAvailable,
      ocrLabel: ocrLabel ?? this.ocrLabel,
      cloudConfigured: cloudConfigured ?? this.cloudConfigured,
      cloudReady: cloudReady ?? this.cloudReady,
      cloudError: cloudError ?? this.cloudError,
      appCheckActive: appCheckActive ?? this.appCheckActive,
      online: online ?? this.online,
      cloudModel: cloudModel ?? this.cloudModel,
      log: log ?? this.log,
    );
  }
}

/// Result of on-device contextual detection.
class ContextualDetection {
  const ContextualDetection({
    required this.findings,
    required this.provider,
    required this.rejected,
    this.skippedReason,
  });

  const ContextualDetection.skipped(String reason)
      : findings = const [],
        provider = null,
        rejected = 0,
        skippedReason = reason;

  final List<Finding> findings;
  final AiProviderKind? provider;
  final int rejected;
  final String? skippedReason;
}

/// Routes every AI request according to [RoutingPolicy] and reports the
/// provider that actually ran.
class AiGateway extends Cubit<AiStatus> {
  AiGateway({
    required PlatformServices platform,
    required CloudAiService cloud,
    required SharedPreferences prefs,
    required bool Function() localOnlyMode,
    this.policy = const RoutingPolicy(),
    Connectivity? connectivity,
  })  : _platform = platform,
        _cloud = cloud,
        _prefs = prefs,
        _localOnly = localOnlyMode,
        _connectivity = connectivity ?? Connectivity(),
        super(const AiStatus()) {
    emit(state.copyWith(log: _loadLog()));
    _sub = _connectivity.onConnectivityChanged.listen(
      (r) => emit(state.copyWith(online: _isOnline(r))),
      onError: (_) {},
    );
  }

  final PlatformServices _platform;
  final CloudAiService _cloud;
  final SharedPreferences _prefs;
  final bool Function() _localOnly;
  final Connectivity _connectivity;
  final RoutingPolicy policy;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  static const _logKey = 'ai_log.v1';
  static const _rules = RulesSummarizer();
  static const _engine = DetectionEngine();

  CloudAiService get cloud => _cloud;

  /// On-device models have small context windows (Gemini Nano and Apple
  /// Foundation Models: ~4k tokens), so long sanitized text is truncated.
  static const onDeviceMaxChars = 6000;

  static String _fitOnDevice(String text) => text.length <= onDeviceMaxChars
      ? text
      : '${text.substring(0, onDeviceMaxChars)}\n[… truncated for the on-device model]';

  /// Starts the platform's model download (user-initiated) and polls until
  /// the model becomes available or the download stops.
  Future<bool> downloadOnDeviceModel() async {
    final started = await _platform.languageModel.requestDownload();
    if (!started) {
      await refresh();
      return false;
    }
    emit(state.copyWith(onDevice: OnDeviceCapability(
      available: false,
      provider: state.onDevice.provider,
      status: 'downloading',
      reason: 'Downloading the on-device model…',
    )));
    for (var i = 0; i < 120 && !isClosed; i++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      if (isClosed) return false;
      final s = await refresh();
      if (s.onDevice.available) return true;
      if (s.onDevice.status != 'downloading' && i > 2) return false;
    }
    return state.onDevice.available;
  }

  static bool _isOnline(List<ConnectivityResult> r) =>
      r.isEmpty || r.any((x) => x != ConnectivityResult.none);

  Future<AiStatus> refresh() async {
    final results = await Future.wait<Object>([
      _platform.languageModel.capability(),
      _platform.ocr.isAvailable(),
      _connectivity.checkConnectivity().then(_isOnline).catchError((_) => true),
    ]);
    final next = state.copyWith(
      checked: true,
      onDevice: results[0] as OnDeviceCapability,
      ocrAvailable: results[1] as bool,
      ocrLabel: _platform.ocr.label,
      online: results[2] as bool,
      cloudConfigured: _cloud.configured,
      cloudReady: _cloud.ready,
      cloudError: _cloud.initError,
      appCheckActive: _cloud.appCheckActive,
      cloudModel: _cloud.modelName,
    );
    emit(next);
    return next;
  }

  /// Whether a cloud request could be made right now (before consent).
  bool get cloudPossible =>
      _cloud.ready &&
      policy.isAllowed(ContentClass.sanitizedApproved, ExecutionTarget.cloud,
          localOnlyMode: _localOnly(), online: state.online);

  String get cloudBlockedReason {
    if (!_cloud.configured) return 'Cloud AI is not configured in this build.';
    if (!_cloud.ready) return _cloud.initError ?? 'Cloud AI failed to initialise.';
    if (_localOnly()) return 'Local-only mode is on.';
    if (!state.online) return 'You are offline.';
    return '';
  }

  // ---------------------------------------------------------------------------
  // On-device contextual detection (original content → on-device only)
  // ---------------------------------------------------------------------------

  Future<ContextualDetection> detectContextual(
    TokenizedPage page, {
    bool Function()? isCancelled,
  }) async {
    // Hard invariant: original content may only be processed on-device.
    assert(policy.isAllowed(ContentClass.original, ExecutionTarget.onDevice,
        localOnlyMode: true, online: false));
    final cap = state.checked ? state.onDevice : (await refresh()).onDevice;
    if (!cap.available || cap.provider == null) {
      return ContextualDetection.skipped(cap.reason ?? 'No on-device model available');
    }
    if (page.tokens.isEmpty) return const ContextualDetection.skipped('No text on this page');
    final findings = <Finding>[];
    var rejected = 0;
    const chunk = 300;
    for (var from = 0; from < page.tokens.length; from += chunk) {
      if (isCancelled?.call() ?? false) break;
      final sw = Stopwatch()..start();
      final end = (from + chunk).clamp(0, page.tokens.length);
      final allowed = {for (var i = from; i < end; i++) page.tokens[i].id};
      try {
        final raw = await _platform.languageModel
            .generate(
              instructions: 'You are an on-device privacy detector. Output JSON only.',
              prompt: buildDetectionPrompt(page, fromToken: from, maxTokens: chunk),
            )
            .timeout(const Duration(seconds: 40));
        final parsed = parseAiDetection(raw, page: page, allowedTokenIds: allowed);
        findings.addAll(parsed.findings);
        rejected += parsed.rejected.length;
        _log(cap.provider!, 'detect', parsed.schemaValid ? 'ok' : 'invalid_json', sw);
      } catch (e) {
        _log(cap.provider!, 'detect', 'error', sw);
        return ContextualDetection(
          findings: findings,
          provider: cap.provider,
          rejected: rejected,
          skippedReason: 'On-device model error: $e',
        );
      }
    }
    return ContextualDetection(findings: findings, provider: cap.provider, rejected: rejected);
  }

  // ---------------------------------------------------------------------------
  // Summaries
  // ---------------------------------------------------------------------------

  /// Summary of sanitized text without consent → on-device only.
  Future<AiSummary> summarizeOnDevice(String sanitizedText) async {
    final cap = state.checked ? state.onDevice : (await refresh()).onDevice;
    final sw = Stopwatch()..start();
    if (cap.available && cap.provider != null) {
      try {
        final raw = await _platform.languageModel
            .generate(
              instructions: Prompts.summaryInstructions,
              prompt: Prompts.summaryPrompt(_fitOnDevice(sanitizedText)),
            )
            .timeout(const Duration(seconds: 60));
        final parsed = _parseSummary(raw, cap.provider!);
        if (parsed != null) {
          _log(cap.provider!, 'summary', 'ok', sw);
          return _checkOutput(parsed, sanitizedText).copyWith(durationMs: sw.elapsedMilliseconds);
        }
        _log(cap.provider!, 'summary', 'invalid_json', sw);
      } catch (_) {
        _log(cap.provider!, 'summary', 'error', sw);
      }
    }
    final s = _rules.summarize(sanitizedText);
    _log(AiProviderKind.rules, 'summary', 'ok', sw);
    return s.copyWith(
      durationMs: sw.elapsedMilliseconds,
      note: cap.available ? 'On-device model failed; used deterministic rules.' : null,
    );
  }

  /// Cloud summary of an approved payload. Never falls back silently: the
  /// returned provider is the one that actually ran.
  Future<AiSummary> summarizeInCloud(ApprovedSanitizedPayload approved) async {
    _ensureCloudAllowed();
    final sw = Stopwatch()..start();
    try {
      final raw = await _cloud.summarize(approved);
      final ran = _cloud.lastRanOnDevice ? AiProviderKind.androidGeminiNano : AiProviderKind.firebaseCloud;
      final parsed = _parseSummary(raw, ran);
      if (parsed == null) {
        _log(ran, 'summary', 'invalid_json', sw);
        throw const FormatException('Cloud AI returned an invalid summary.');
      }
      _log(ran, 'summary', 'ok', sw);
      return _checkOutput(parsed, approved.text).copyWith(durationMs: sw.elapsedMilliseconds);
    } catch (e) {
      if (e is! FormatException) _log(AiProviderKind.firebaseCloud, 'summary', 'error', sw);
      rethrow;
    }
  }

  Future<AiAnswer> answerOnDevice(String sanitizedText, String question) async {
    final cap = state.checked ? state.onDevice : (await refresh()).onDevice;
    if (!cap.available || cap.provider == null) {
      throw AiUnavailable(cap.reason ?? 'No on-device model available');
    }
    // The question is user-typed; scan it too before it reaches any model.
    final sw = Stopwatch()..start();
    final raw = await _platform.languageModel
        .generate(
          instructions: Prompts.answerInstructions,
          prompt: Prompts.answerPrompt(_fitOnDevice(sanitizedText), question),
        )
        .timeout(const Duration(seconds: 60));
    _log(cap.provider!, 'question', 'ok', sw);
    return AiAnswer(question: question, answer: _scrub(raw.trim(), sanitizedText).$1, provider: cap.provider!);
  }

  Future<AiAnswer> answerInCloud(ApprovedSanitizedPayload approved) async {
    _ensureCloudAllowed();
    final sw = Stopwatch()..start();
    try {
      final raw = await _cloud.answer(approved);
      final ran = _cloud.lastRanOnDevice ? AiProviderKind.androidGeminiNano : AiProviderKind.firebaseCloud;
      _log(ran, 'question', 'ok', sw);
      return AiAnswer(
        question: approved.question!,
        answer: _scrub(raw.trim(), approved.text).$1,
        provider: ran,
      );
    } catch (e) {
      _log(AiProviderKind.firebaseCloud, 'question', 'error', sw);
      rethrow;
    }
  }

  void _ensureCloudAllowed() {
    final ok = policy.isAllowed(ContentClass.sanitizedApproved, ExecutionTarget.cloud,
        localOnlyMode: _localOnly(), online: state.online);
    if (!ok) throw AiUnavailable(cloudBlockedReason);
    if (!_cloud.ready) throw AiUnavailable(cloudBlockedReason);
  }

  // ---------------------------------------------------------------------------
  // Output validation
  // ---------------------------------------------------------------------------

  AiSummary? _parseSummary(String raw, AiProviderKind provider) {
    final j = extractJsonObject(raw);
    if (j == null) return null;
    String str(Object? v, int max) {
      final s = v is String ? v.trim() : '';
      return s.length > max ? '${s.substring(0, max)}…' : s;
    }

    List<KeyFact> facts(Object? v) {
      if (v is! List) return const [];
      return [
        for (final f in v.take(10))
          if (f is Map && f['value'] != null)
            KeyFact(str(f['label'] ?? 'Detail', 40), str('${f['value']}', 120))
          else if (f is String && f.isNotEmpty)
            KeyFact('Date', str(f, 120)),
      ];
    }

    final summary = str(j['summary'], 600);
    if (summary.isEmpty) return null;
    return AiSummary(
      documentType: str(j['documentType'], 40).isEmpty ? 'Document' : str(j['documentType'], 40),
      summary: summary,
      keyFacts: facts(j['keyFacts']),
      importantDates: facts(j['importantDates']),
      actions: [
        for (final a in (j['actions'] is List ? j['actions'] as List : const []).take(8))
          if (a is String && a.trim().isNotEmpty) str(a, 200),
      ],
      provider: provider,
    );
  }

  /// Removes any sensitive value the model emitted that is not already a
  /// placeholder in the input ("never reconstruct redacted values").
  (String, int) _scrub(String text, String input) {
    final found = _engine.detect(stripPlaceholders(text));
    if (found.isEmpty) return (text, 0);
    var out = text;
    var removed = 0;
    for (final f in found) {
      if (input.contains(f.value)) continue; // already present in the approved input
      out = out.replaceAll(f.value, '[REMOVED]');
      removed++;
    }
    return (out, removed);
  }

  AiSummary _checkOutput(AiSummary s, String input) {
    var removed = 0;
    String clean(String v) {
      final r = _scrub(v, input);
      removed += r.$2;
      return r.$1;
    }

    final out = AiSummary(
      documentType: clean(s.documentType),
      summary: clean(s.summary),
      keyFacts: [for (final f in s.keyFacts) KeyFact(clean(f.label), clean(f.value))],
      importantDates: [for (final f in s.importantDates) KeyFact(clean(f.label), clean(f.value))],
      actions: [for (final a in s.actions) clean(a)],
      provider: s.provider,
    );
    return out.copyWith(removedFromOutput: removed);
  }

  // ---------------------------------------------------------------------------
  // Metadata-only request log
  // ---------------------------------------------------------------------------

  List<AiRequestLog> _loadLog() {
    try {
      final raw = _prefs.getString(_logKey);
      if (raw == null) return const [];
      return (jsonDecode(raw) as List)
          .map((e) => AiRequestLog.fromJson((e as Map).cast<String, Object?>()))
          .whereType<AiRequestLog>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void _log(AiProviderKind provider, String task, String status, Stopwatch sw) {
    final entry = AiRequestLog(
      at: DateTime.now(),
      provider: provider,
      task: task,
      status: status,
      durationMs: sw.elapsedMilliseconds,
    );
    final next = [entry, ...state.log].take(50).toList();
    emit(state.copyWith(log: next));
    unawaited(_prefs.setString(_logKey, jsonEncode(next.map((e) => e.toJson()).toList())));
  }

  Future<void> clearLog() async {
    emit(state.copyWith(log: const []));
    await _prefs.remove(_logKey);
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
