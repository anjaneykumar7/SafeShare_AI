/// Where inference actually ran. Always reported as the *actual* provider.
enum AiMode {
  onDevice('On-device'),
  cloud('Cloud');

  const AiMode(this.label);
  final String label;
}

/// Concrete providers ShareLess can use.
enum AiProviderKind {
  rules('ShareLess rules engine', AiMode.onDevice, 'Deterministic, no ML model'),
  chromeBuiltIn('Gemini Nano (Chrome, via Firebase AI Logic)', AiMode.onDevice, 'Runs inside your browser'),
  appleFoundation('Apple Foundation Models', AiMode.onDevice, 'Apple Intelligence on this device'),
  androidGeminiNano('Gemini Nano (via Firebase AI Logic)', AiMode.onDevice, 'Runs on this phone'),
  firebaseCloud('Gemini (cloud, via Firebase AI Logic)', AiMode.cloud, 'Blacked-out text only, after your approval');

  const AiProviderKind(this.label, this.mode, this.description);
  final String label;
  final AiMode mode;
  final String description;

  static AiProviderKind? fromId(String id) {
    for (final k in values) {
      if (k.name == id) return k;
    }
    return switch (id) {
      'chrome_builtin' => AiProviderKind.chromeBuiltIn,
      'apple_foundation_models' => AiProviderKind.appleFoundation,
      'android_gemini_nano' => AiProviderKind.androidGeminiNano,
      _ => null,
    };
  }
}

/// Availability of an on-device language model.
class OnDeviceCapability {
  const OnDeviceCapability({
    required this.available,
    this.provider,
    this.reason,
    this.status,
  });

  const OnDeviceCapability.unavailable(String reason)
      : available = false,
        provider = null,
        status = 'unavailable',
        reason = reason;

  final bool available;
  final AiProviderKind? provider;

  /// Raw status from the platform (e.g. `downloadable`).
  final String? status;
  final String? reason;
}

class KeyFact {
  const KeyFact(this.label, this.value);
  final String label;
  final String value;

  Map<String, String> toJson() => {'label': label, 'value': value};
}

/// Structured summary (PRD §8 summary schema).
class AiSummary {
  const AiSummary({
    required this.documentType,
    required this.summary,
    required this.keyFacts,
    required this.importantDates,
    required this.actions,
    required this.provider,
    this.removedFromOutput = 0,
    this.durationMs = 0,
    this.note,
  });

  final String documentType;
  final String summary;
  final List<KeyFact> keyFacts;
  final List<KeyFact> importantDates;
  final List<String> actions;

  /// The provider that actually produced this summary.
  final AiProviderKind provider;

  /// Number of values removed by the output check (sensitive data the model
  /// tried to emit).
  final int removedFromOutput;
  final int durationMs;
  final String? note;

  AiSummary copyWith({int? removedFromOutput, int? durationMs, String? note}) => AiSummary(
        documentType: documentType,
        summary: summary,
        keyFacts: keyFacts,
        importantDates: importantDates,
        actions: actions,
        provider: provider,
        removedFromOutput: removedFromOutput ?? this.removedFromOutput,
        durationMs: durationMs ?? this.durationMs,
        note: note ?? this.note,
      );
}

class AiAnswer {
  const AiAnswer({required this.question, required this.answer, required this.provider});
  final String question;
  final String answer;
  final AiProviderKind provider;
}

/// Metadata-only log of AI requests for the AI processing dashboard.
/// Never contains document content, prompts or outputs.
class AiRequestLog {
  const AiRequestLog({
    required this.at,
    required this.provider,
    required this.task,
    required this.status,
    required this.durationMs,
  });

  final DateTime at;
  final AiProviderKind provider;
  final String task;
  final String status;
  final int durationMs;

  Map<String, Object> toJson() => {
        'at': at.toIso8601String(),
        'provider': provider.name,
        'task': task,
        'status': status,
        'ms': durationMs,
      };

  static AiRequestLog? fromJson(Map<String, Object?> j) {
    final provider = AiProviderKind.fromId('${j['provider']}');
    final at = DateTime.tryParse('${j['at']}');
    if (provider == null || at == null) return null;
    return AiRequestLog(
      at: at,
      provider: provider,
      task: '${j['task']}',
      status: '${j['status']}',
      durationMs: (j['ms'] as num?)?.toInt() ?? 0,
    );
  }
}

class AiUnavailable implements Exception {
  const AiUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}
