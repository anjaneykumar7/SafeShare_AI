import 'dart:typed_data';

import 'package:detection_engine/detection_engine.dart';
import 'package:document_engine/document_engine.dart';

import '../../core/ai/ai_models.dart';
import '../../core/models/document.dart';

enum StepStatus { pending, running, done, skipped, failed }

class AnalysisStep {
  const AnalysisStep(this.id, this.label, {this.status = StepStatus.pending, this.detail});

  final String id;
  final String label;
  final StepStatus status;
  final String? detail;

  AnalysisStep copyWith({StepStatus? status, String? detail}) =>
      AnalysisStep(id, label, status: status ?? this.status, detail: detail ?? this.detail);
}

enum SessionPhase { idle, imported, analyzing, reviewed, error }

/// A text range the user chose to redact (custom term in a text document).
class ManualRange {
  const ManualRange(this.start, this.end);
  final int start;
  final int end;
}

/// Snapshot for undo/redo of review edits.
class EditSnapshot {
  const EditSnapshot(this.selected, this.manual, this.manualRanges, this.style);
  final Set<String> selected;
  final List<ManualRegion> manual;
  final List<ManualRange> manualRanges;
  final RedactionStyle style;
}

/// Output of "Apply redactions". Contains only redacted/sanitized data.
class RedactionOutput {
  const RedactionOutput({
    required this.pages,
    required this.sanitizedText,
    required this.excludedCounts,
    required this.redactionCount,
    required this.residualText,
    required this.residualPixels,
    this.residualPixelRegions = const [],
    required this.keptVisible,
    required this.pixelScanPerformed,
    required this.pixelScanNote,
    required this.style,
  });

  /// Redacted page PNGs (empty for text documents).
  final List<PageImage> pages;

  /// Text with placeholders; the only text that can ever leave the device.
  final String sanitizedText;
  final Map<String, int> excludedCounts;
  final int redactionCount;

  /// Unexpected sensitive items still present in the sanitized text.
  final List<Finding> residualText;

  /// Unexpected sensitive items found by re-running OCR on redacted pixels.
  final List<Finding> residualPixels;

  /// Where the re-check saw each item of [residualPixels] (same index), in
  /// page coordinates. Used to black out items the first scan never found.
  final List<List<ManualRegion>> residualPixelRegions;

  /// Detected items the user deliberately left visible.
  final int keptVisible;
  final bool pixelScanPerformed;
  final String? pixelScanNote;
  final RedactionStyle style;

  bool get verified => residualText.isEmpty && residualPixels.isEmpty;
}

class ScanSessionState {
  const ScanSessionState({
    this.document,
    this.pages = const [],
    this.textPage,
    this.phase = SessionPhase.idle,
    this.steps = const [],
    this.progress = 0,
    this.error,
    this.findings = const [],
    this.findingBoxes = const {},
    this.selected = const {},
    this.manual = const [],
    this.manualRanges = const [],
    this.style = RedactionStyle.blackout,
    this.undoStack = const [],
    this.redoStack = const [],
    this.risk = RiskAssessment.empty,
    this.ocrEngine,
    this.contextualProvider,
    this.contextualNote,
    this.aiRejected = 0,
    this.output,
    this.summary,
    this.answers = const [],
    this.analysisMs = 0,
    this.downscaled = false,
    this.visualEngine,
    this.classification,
  });

  final ImportedDocument? document;
  final List<PageData> pages;

  /// Tokenized text for text documents.
  final TokenizedPage? textPage;
  final SessionPhase phase;
  final List<AnalysisStep> steps;
  final double progress;
  final String? error;
  final List<Finding> findings;

  /// Finding ID -> boxes in page pixel coordinates (image/PDF only).
  final Map<String, List<TextBox>> findingBoxes;

  /// IDs of findings the user wants redacted.
  final Set<String> selected;
  final List<ManualRegion> manual;
  final List<ManualRange> manualRanges;
  final RedactionStyle style;
  final List<EditSnapshot> undoStack;
  final List<EditSnapshot> redoStack;
  final RiskAssessment risk;

  /// OCR/text engine actually used (null for pasted text).
  final String? ocrEngine;

  /// On-device AI provider that actually ran contextual detection.
  final AiProviderKind? contextualProvider;
  final String? contextualNote;
  final int aiRejected;
  final RedactionOutput? output;
  final AiSummary? summary;
  final List<AiAnswer> answers;
  final int analysisMs;
  final bool downscaled;

  /// Face/barcode detector that actually ran (null when unavailable).
  final String? visualEngine;

  /// Offline-identified document type (e.g. Aadhaar card, Invoice, Passport).
  final DocumentClassification? classification;

  bool get isText => document?.kind == DocumentKind.text;
  bool get hasDocument => document != null;
  bool get canUndo => undoStack.isNotEmpty;
  bool get canRedo => redoStack.isNotEmpty;

  List<Finding> get selectedFindings => findings.where((f) => selected.contains(f.id)).toList();

  int get redactionCount => selected.length + manual.length + manualRanges.length;

  Uint8List? get firstPagePng => pages.isEmpty ? null : pages.first.png;

  ScanSessionState copyWith({
    ImportedDocument? document,
    List<PageData>? pages,
    TokenizedPage? textPage,
    SessionPhase? phase,
    List<AnalysisStep>? steps,
    double? progress,
    String? error,
    bool clearError = false,
    List<Finding>? findings,
    Map<String, List<TextBox>>? findingBoxes,
    Set<String>? selected,
    List<ManualRegion>? manual,
    List<ManualRange>? manualRanges,
    RedactionStyle? style,
    List<EditSnapshot>? undoStack,
    List<EditSnapshot>? redoStack,
    RiskAssessment? risk,
    String? ocrEngine,
    AiProviderKind? contextualProvider,
    String? contextualNote,
    int? aiRejected,
    RedactionOutput? output,
    bool clearOutput = false,
    AiSummary? summary,
    bool clearSummary = false,
    List<AiAnswer>? answers,
    int? analysisMs,
    bool? downscaled,
    String? visualEngine,
    DocumentClassification? classification,
  }) {
    return ScanSessionState(
      document: document ?? this.document,
      pages: pages ?? this.pages,
      textPage: textPage ?? this.textPage,
      phase: phase ?? this.phase,
      steps: steps ?? this.steps,
      progress: progress ?? this.progress,
      error: clearError ? null : (error ?? this.error),
      findings: findings ?? this.findings,
      findingBoxes: findingBoxes ?? this.findingBoxes,
      selected: selected ?? this.selected,
      manual: manual ?? this.manual,
      manualRanges: manualRanges ?? this.manualRanges,
      style: style ?? this.style,
      undoStack: undoStack ?? this.undoStack,
      redoStack: redoStack ?? this.redoStack,
      risk: risk ?? this.risk,
      ocrEngine: ocrEngine ?? this.ocrEngine,
      contextualProvider: contextualProvider ?? this.contextualProvider,
      contextualNote: contextualNote ?? this.contextualNote,
      aiRejected: aiRejected ?? this.aiRejected,
      output: clearOutput ? null : (output ?? this.output),
      summary: clearSummary ? null : (summary ?? this.summary),
      answers: answers ?? this.answers,
      analysisMs: analysisMs ?? this.analysisMs,
      downscaled: downscaled ?? this.downscaled,
      visualEngine: visualEngine ?? this.visualEngine,
      classification: classification ?? this.classification,
    );
  }
}
