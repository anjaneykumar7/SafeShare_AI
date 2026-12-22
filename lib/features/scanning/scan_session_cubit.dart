import 'dart:async';

import 'package:detection_engine/detection_engine.dart';
import 'package:document_engine/document_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:privacy_guard/privacy_guard.dart';

import '../../core/ai/ai_gateway.dart';
import '../../core/ai/ai_models.dart';
import '../../core/document/document_processor.dart';
import '../../core/models/document.dart';
import '../../core/platform/platform_services.dart';
import '../../core/storage/activity_log.dart';
import '../../core/storage/settings_store.dart';
import 'scan_session_state.dart';
import '../../core/platform/device_words.dart';

class _Cancelled implements Exception {
  const _Cancelled();
}

/// Drives one document through import → analysis → review → redaction.
///
/// The original document only ever lives in this object's memory. Nothing
/// here talks to the network; cloud requests go through [AiGateway] with an
/// [ApprovedSanitizedPayload] built from [RedactionOutput.sanitizedText].
class ScanSessionCubit extends Cubit<ScanSessionState> {
  ScanSessionCubit({
    required PlatformServices platform,
    required AiGateway ai,
    required ActivityLog activity,
    required SettingsCubit settings,
    this.processor = const DocumentProcessor(),
    this.engine = const DetectionEngine(),
  })  : _platform = platform,
        _ai = ai,
        _activity = activity,
        _settings = settings,
        super(const ScanSessionState());

  final PlatformServices _platform;
  final AiGateway _ai;
  final ActivityLog _activity;
  final SettingsCubit _settings;
  final DocumentProcessor processor;
  final DetectionEngine engine;
  var _runId = 0;
  var _cancelled = false;

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  void load(ImportedDocument doc) {
    _cancelled = true; // stop any previous run
    emit(ScanSessionState(
      document: doc,
      phase: SessionPhase.imported,
      style: _settings.state.redactionStyle,
    ));
  }

  /// Discards the current document and everything derived from it.
  void clear() {
    _cancelled = true;
    emit(const ScanSessionState());
  }

  void cancel() {
    if (state.phase != SessionPhase.analyzing) return;
    _cancelled = true;
    emit(state.copyWith(
      phase: SessionPhase.imported,
      steps: const [],
      progress: 0,
      error: 'Analysis cancelled.',
    ));
  }

  // ---------------------------------------------------------------------------
  // Analysis pipeline
  // ---------------------------------------------------------------------------

  Future<void> analyze() async {
    final doc = state.document;
    if (doc == null || state.phase == SessionPhase.analyzing) return;
    final run = ++_runId;
    _cancelled = false;
    final settings = _settings.state;
    final options = settings.detectionOptions;
    final sw = Stopwatch()..start();

    final steps = doc.kind == DocumentKind.text
        ? const [
            AnalysisStep('read', 'Reading text'),
            AnalysisStep('rules', 'Finding private details'),
            AnalysisStep('ai', 'Checking with ${Here.device} AI'),
            AnalysisStep('score', 'Getting it ready'),
          ]
        : const [
            AnalysisStep('prepare', 'Opening pages'),
            AnalysisStep('ocr', 'Reading the text'),
            AnalysisStep('visual', 'Looking for photos and QR codes'),
            AnalysisStep('rules', 'Finding private details'),
            AnalysisStep('ai', 'Checking with ${Here.device} AI'),
            AnalysisStep('score', 'Getting it ready'),
          ];
    emit(state.copyWith(
      phase: SessionPhase.analyzing,
      steps: steps,
      progress: 0,
      clearError: true,
      findings: const [],
      findingBoxes: const {},
      selected: const {},
      manual: const [],
      manualRanges: const [],
      undoStack: const [],
      redoStack: const [],
      clearOutput: true,
      clearSummary: true,
      answers: const [],
    ));

    void check() {
      if (_cancelled || run != _runId || isClosed) throw const _Cancelled();
    }

    void step(String id, StepStatus status, {String? detail, double? progress}) {
      check();
      emit(state.copyWith(
        steps: [
          for (final s in state.steps) s.id == id ? s.copyWith(status: status, detail: detail) : s,
        ],
        progress: progress ?? state.progress,
      ));
    }

    try {
      final pages = <PageData>[];
      TokenizedPage? textPage;
      String? ocrLabel;

      if (doc.kind == DocumentKind.text) {
        step('read', StepStatus.running);
        textPage = TokenizedPage.fromPlainText(doc.text!);
        step('read', StepStatus.done,
            detail: '${textPage.tokens.length} words', progress: 0.2);
      } else {
        step('prepare', StepStatus.running);
        final prepared = await processor.preparePages(
          doc,
          onProgress: (p) {
            if (!_cancelled && run == _runId && !isClosed) emit(state.copyWith(progress: 0.25 * p));
          },
          isCancelled: () => _cancelled || run != _runId,
        );
        check();
        step('prepare', StepStatus.done,
            detail: '${prepared.length} page${prepared.length == 1 ? '' : 's'}',
            progress: 0.25);

        step('ocr', StepStatus.running);
        final ocrOk = await _platform.ocr.isAvailable();
        var usedOcr = false;
        var usedLayer = false;
        for (final p in prepared) {
          check();
          TokenizedPage page;
          TextSource source;
          if (p.textLayer != null && p.textLayer!.tokens.length >= 3) {
            page = p.textLayer!;
            source = TextSource.pdfTextLayer;
            usedLayer = true;
          } else if (ocrOk) {
            // Split multi-column OCR lines so context rules read each column.
            final tokens = splitLinesAtGaps(await _recognize(p.png, p.index, p.width, p.height));
            check();
            page = TokenizedPage.fromTokens(tokens,
                pageIndex: p.index, width: p.width.toDouble(), height: p.height.toDouble());
            source = tokens.isEmpty ? TextSource.none : TextSource.ocr;
            usedOcr = true;
          } else {
            page = TokenizedPage.fromTokens(const [], pageIndex: p.index);
            source = TextSource.none;
          }
          pages.add(PageData(
            index: p.index,
            png: p.png,
            width: p.width,
            height: p.height,
            text: page,
            textSource: source,
          ));
          emit(state.copyWith(progress: 0.25 + 0.4 * (pages.length / prepared.length)));
        }
        ocrLabel = [
          if (usedLayer) 'PDF text layer',
          if (usedOcr) _platform.ocr.label,
        ].join(' + ');
        if (!usedLayer && !usedOcr) ocrLabel = null;
        final words = pages.fold<int>(0, (n, p) => n + p.text.tokens.length);
        if (!ocrOk && !usedLayer) {
          step('ocr', StepStatus.skipped,
              detail: 'Not available', progress: 0.65);
        } else {
          step('ocr', StepStatus.done, detail: '$words words', progress: 0.65);
        }
      }

      // Faces (ID photos) and QR codes / barcodes: image regions, not text.
      final visualFindings = <Finding>[];
      final visualBoxes = <String, List<TextBox>>{};
      String? visualLabel;
      if (doc.kind != DocumentKind.text) {
        step('visual', StepStatus.running);
        final wantFaces = !options.disabledCategories.contains(SensitiveCategory.facePhoto);
        final wantCodes = !options.disabledCategories.contains(SensitiveCategory.machineCode);
        if ((wantFaces || wantCodes) && await _platform.visual.isAvailable()) {
          visualLabel = _platform.visual.label;
          for (final p in pages) {
            check();
            List<VisualRegion> regions;
            try {
              regions = await _platform.visual.detect(p.png);
            } catch (_) {
              regions = const [];
            }
            for (final r in regions) {
              final face = r.kind == VisualKind.face;
              if (face ? !wantFaces : !wantCodes) continue;
              final b = r.box;
              // An ID photo is larger than the detected face: include hair,
              // ears and shoulders. QR codes get a small quiet-zone margin.
              final box = face
                  ? TextBox(b.left - b.width * 0.35, b.top - b.height * 0.55, b.right + b.width * 0.35,
                          b.bottom + b.height * 0.6)
                      .clamp(p.width.toDouble(), p.height.toDouble())
                  : b.inflate(6).clamp(p.width.toDouble(), p.height.toDouble());
              final id = 'vis_p${p.index}_${(visualFindings.length + 1).toString().padLeft(3, '0')}';
              visualFindings.add(Finding(
                id: id,
                category: face ? SensitiveCategory.facePhoto : SensitiveCategory.machineCode,
                severity: Severity.high,
                confidence: r.confidence,
                start: 0,
                end: 0,
                value: '',
                source: DetectionSource.visual,
                pageIndex: p.index,
                reason: face ? 'Face detected in the image (ID photo)' : 'QR code or barcode (can encode personal data)',
              ));
              visualBoxes[id] = [box];
            }
          }
          step('visual', StepStatus.done,
              detail: visualFindings.isEmpty
                  ? 'None'
                  : '${visualFindings.length} found');
        } else {
          step('visual', StepStatus.skipped,
              detail: wantFaces || wantCodes ? 'Not available' : 'Off');
        }
      }

      // Deterministic rules.
      step('rules', StepStatus.running);
      final ruleFindings = <Finding>[];
      if (textPage != null) {
        ruleFindings.addAll(engine.detect(textPage.text, options: options));
      } else {
        for (final p in pages) {
          ruleFindings.addAll(engine.detectPage(p.text, options: options));
        }
      }
      step('rules', StepStatus.done,
          detail: '${ruleFindings.length} found',
          progress: 0.75);

      // On-device contextual AI (original content → on-device only).
      var findings = <Finding>[...ruleFindings];
      AiProviderKind? provider;
      String? aiNote;
      var rejected = 0;
      if (!settings.useOnDeviceAiForDetection) {
        step('ai', StepStatus.skipped, detail: 'Off', progress: 0.9);
      } else {
        step('ai', StepStatus.running);
        final aiPages = textPage != null ? [textPage] : pages.map((p) => p.text).toList();
        final aiFindings = <Finding>[];
        for (final page in aiPages) {
          final r = await _ai.detectContextual(page, isCancelled: () => _cancelled || run != _runId);
          check();
          aiFindings.addAll(r.findings.where((f) => !options.disabledCategories.contains(f.category)));
          provider ??= r.provider;
          aiNote ??= r.skippedReason;
          rejected += r.rejected;
          if (r.provider == null) break;
        }
        findings = mergeFindings(ruleFindings, aiFindings);
        if (provider == null) {
          step('ai', StepStatus.skipped,
              detail: aiNote == null ? 'Not available' : 'Not used', progress: 0.9);
        } else {
          step('ai', StepStatus.done,
              detail: aiFindings.isEmpty ? 'Nothing more' : '${aiFindings.length} more',
              progress: 0.9);
        }
      }

      findings = [...visualFindings, ...findings];
      step('score', StepStatus.running);
      final boxes = <String, List<TextBox>>{...visualBoxes};
      for (final f in findings) {
        if (textPage != null || f.source == DetectionSource.visual) continue;
        final page = pages.firstWhere((p) => p.index == f.pageIndex);
        boxes[f.id] = page.text.boxesForRange(f.start, f.end, padding: 4);
      }
      final risk = const RiskScorer().assess(findings);
      final fullText = textPage != null
          ? textPage.text
          : pages.map((p) => p.text.text).join('\n\n');
      final classification = const DocumentClassifier().classify(fullText, findings);
      step('score', StepStatus.done, progress: 1);

      emit(state.copyWith(
        phase: SessionPhase.reviewed,
        pages: pages,
        textPage: textPage,
        findings: findings,
        findingBoxes: boxes,
        selected: {for (final f in findings) f.id},
        risk: risk,
        ocrEngine: ocrLabel,
        contextualProvider: provider,
        contextualNote: provider == null ? aiNote : null,
        aiRejected: rejected,
        analysisMs: sw.elapsedMilliseconds,
        visualEngine: visualLabel,
        classification: classification,
      ));
      unawaited(_activity.record(
        kind: ActivityKind.scan,
        documentName: doc.name,
        documentKind: doc.kind.label,
        findings: findings.length,
        riskScore: risk.score,
        provider: provider?.label ?? 'Rules',
      ));
    } on _Cancelled {
      // State already reset by cancel()/load().
    } catch (e, st) {
      debugPrint('analysis failed: $e\n$st');
      if (run != _runId || isClosed) return;
      emit(state.copyWith(
        phase: SessionPhase.error,
        error: e is ImportException ? e.message : 'Analysis failed: $e',
        steps: [
          for (final s in state.steps)
            s.status == StepStatus.running ? s.copyWith(status: StepStatus.failed) : s,
        ],
      ));
    }
  }

  /// Runs OCR on an enlarged copy of small pages and maps the word boxes back
  /// to page coordinates.
  /// Reads the page at its own size first. Only when the words are small
  /// (a photo of a printed letter, say) is the page enlarged and read again;
  /// enlarging normal text can make the engine skip lines.
  Future<List<OcrToken>> _recognize(Uint8List png, int pageIndex, int width, int height) async {
    final first = await _platform.ocr.recognize(png, pageIndex: pageIndex);
    final wordHeight = medianWordHeight(first.map((t) => t.box.bottom - t.box.top));
    final factor = ocrScaleFor(wordHeight, width > height ? width : height);
    if (factor == 1) return first;
    final up = await compute(_upscaleBy, (png, factor));
    if (up.factor == 1) return first;
    final tokens = await _platform.ocr.recognize(up.png, pageIndex: pageIndex);
    if (tokens.isEmpty) return first;
    final k = 1 / up.factor;
    return [
      for (final t in tokens)
        OcrToken(
          id: t.id,
          text: t.text,
          box: TextBox(t.box.left * k, t.box.top * k, t.box.right * k, t.box.bottom * k),
          lineIndex: t.lineIndex,
          pageIndex: t.pageIndex,
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Review & editing (undoable)
  // ---------------------------------------------------------------------------

  EditSnapshot get _snapshot =>
      EditSnapshot(state.selected, state.manual, state.manualRanges, state.style);

  void _edit({
    Set<String>? selected,
    List<ManualRegion>? manual,
    List<ManualRange>? manualRanges,
    RedactionStyle? style,
  }) {
    final undo = [...state.undoStack, _snapshot];
    emit(state.copyWith(
      selected: selected,
      manual: manual,
      manualRanges: manualRanges,
      style: style,
      undoStack: undo.length > 50 ? undo.sublist(undo.length - 50) : undo,
      redoStack: const [],
      clearOutput: true,
    ));
  }

  void toggleFinding(String id) {
    final next = {...state.selected};
    next.contains(id) ? next.remove(id) : next.add(id);
    _edit(selected: next);
  }

  void setAllSelected(bool value) =>
      _edit(selected: value ? {for (final f in state.findings) f.id} : <String>{});

  void setCategorySelected(SensitiveCategory c, bool value) {
    final ids = state.findings.where((f) => f.category == c).map((f) => f.id);
    final next = {...state.selected};
    value ? next.addAll(ids) : next.removeAll(ids);
    _edit(selected: next);
  }

  /// "Black these out too": covers items a residual scan found. Items that
  /// match a finding select it. Items the first scan never found (OCR can
  /// read a value differently the second time) are blacked out where the
  /// re-check saw them ([regions], same index as [residual]), or else by
  /// matching their text, like a custom term.
  void coverResidual(List<Finding> residual, {List<List<ManualRegion>> regions = const []}) {
    String key(Finding f) => f.value.trim().toLowerCase();
    final known = {for (final f in state.findings) key(f)};
    final values = residual.map(key).toSet();
    final ids = state.findings.where((f) => values.contains(key(f))).map((f) => f.id);
    final located = <ManualRegion>[];
    final unlocated = <String>[];
    for (var i = 0; i < residual.length; i++) {
      if (known.contains(key(residual[i]))) continue;
      final at = i < regions.length ? regions[i] : const <ManualRegion>[];
      at.isNotEmpty ? located.addAll(at) : unlocated.add(residual[i].value);
    }
    _edit(selected: {...state.selected, ...ids}, manual: [...state.manual, ...located]);
    for (final v in unlocated.toSet()) {
      addCustomTerm(v);
    }
  }

  void setStyle(RedactionStyle style) {
    if (style == state.style) return;
    _edit(style: style);
    unawaited(_settings.setRedactionStyle(style));
  }

  void addManualRegion(int pageIndex, TextBox rect) {
    if (rect.width < 4 || rect.height < 4) return;
    _edit(manual: [
      ...state.manual,
      ManualRegion(id: 'm_${DateTime.now().microsecondsSinceEpoch}', pageIndex: pageIndex, rect: rect),
    ]);
  }

  void removeManualRegion(String id) =>
      _edit(manual: state.manual.where((m) => m.id != id).toList());

  /// Redacts every occurrence of [term] (case-insensitive, or as a regex when
  /// [isRegex] is true). Returns the number of occurrences found, or `-1` when
  /// [isRegex] is true and [term] is not a valid regular expression.
  int addCustomTerm(String term, {bool isRegex = false}) {
    final t = term.trim();
    if (t.length < 2) return 0;
    final RegExp re;
    try {
      re = RegExp(isRegex ? t : RegExp.escape(t), caseSensitive: false);
    } on FormatException {
      return -1;
    }
    if (state.isText && state.textPage != null) {
      final ranges = [
        for (final m in re.allMatches(state.textPage!.text))
          if (m.end > m.start) ManualRange(m.start, m.end),
      ];
      if (ranges.isNotEmpty) _edit(manualRanges: [...state.manualRanges, ...ranges]);
      return ranges.length;
    }
    final regions = <ManualRegion>[];
    var n = 0;
    for (final p in state.pages) {
      for (final m in re.allMatches(p.text.text)) {
        if (m.end <= m.start) continue;
        for (final b in p.text.boxesForRange(m.start, m.end, padding: 4)) {
          regions.add(ManualRegion(id: 'm_${DateTime.now().microsecondsSinceEpoch}_$n', pageIndex: p.index, rect: b));
          n++;
        }
      }
    }
    if (regions.isNotEmpty) _edit(manual: [...state.manual, ...regions]);
    return regions.isEmpty
        ? 0
        : re.allMatches(state.pages.map((p) => p.text.text).join('\n')).where((m) => m.end > m.start).length;
  }

  void undo() {
    if (!state.canUndo) return;
    final prev = state.undoStack.last;
    emit(state.copyWith(
      selected: prev.selected,
      manual: prev.manual,
      manualRanges: prev.manualRanges,
      style: prev.style,
      undoStack: state.undoStack.sublist(0, state.undoStack.length - 1),
      redoStack: [...state.redoStack, _snapshot],
      clearOutput: true,
    ));
  }

  void redo() {
    if (!state.canRedo) return;
    final next = state.redoStack.last;
    emit(state.copyWith(
      selected: next.selected,
      manual: next.manual,
      manualRanges: next.manualRanges,
      style: next.style,
      redoStack: state.redoStack.sublist(0, state.redoStack.length - 1),
      undoStack: [...state.undoStack, _snapshot],
      clearOutput: true,
    ));
  }

  // ---------------------------------------------------------------------------
  // Permanent redaction
  // ---------------------------------------------------------------------------

  /// Rectangles that will be burned into [pageIndex].
  List<RedactionRect> rectsForPage(int pageIndex, {RedactionStyle? style}) {
    final s = style ?? state.style;
    return [
      for (final f in state.findings)
        if (f.pageIndex == pageIndex && state.selected.contains(f.id))
          for (final b in state.findingBoxes[f.id] ?? const <TextBox>[])
            RedactionRect(b.left, b.top, b.right, b.bottom, style: s),
      for (final m in state.manual)
        if (m.pageIndex == pageIndex)
          RedactionRect(m.rect.left, m.rect.top, m.rect.right, m.rect.bottom, style: s),
    ];
  }

  /// Builds the sanitized text: every selected finding and everything covered
  /// by a redaction box is replaced with a placeholder.
  String buildSanitizedText({Map<String, int>? countsOut}) {
    final counts = countsOut ?? <String, int>{};
    if (state.isText) {
      final text = state.textPage?.text ?? state.document?.text ?? '';
      final ranges = <RedactionRange>[
        for (final f in state.selectedFindings)
          RedactionRange(f.start, f.end, f.category.placeholderTag,
              valueKey: f.value.trim().toLowerCase()),
        for (final r in state.manualRanges)
          RedactionRange(r.start, r.end, manualRedactionTag,
              valueKey: text.substring(r.start, r.end).toLowerCase()),
      ];
      final s = sanitizeRanges(text, ranges);
      _countTags(s, counts);
      return s.text;
    }
    final parts = <String>[];
    for (final p in state.pages) {
      final page = p.text;
      final rects = rectsForPage(p.index);
      final boxes = [for (final r in rects) TextBox(r.left, r.top, r.right, r.bottom)];
      final covered = page.tokensCoveredBy(boxes);
      final ranges = <RedactionRange>[];
      final inFinding = <int>{};
      for (final f in state.selectedFindings.where((f) => f.pageIndex == p.index)) {
        ranges.add(RedactionRange(f.start, f.end, f.category.placeholderTag,
            valueKey: f.value.trim().toLowerCase()));
        inFinding.addAll(page.tokenIndicesInRange(f.start, f.end));
      }
      // Group remaining covered tokens into runs on the same line.
      final rest = covered.difference(inFinding).toList()..sort();
      var i = 0;
      while (i < rest.length) {
        var j = i;
        while (j + 1 < rest.length &&
            rest[j + 1] == rest[j] + 1 &&
            page.tokens[rest[j + 1]].lineIndex == page.tokens[rest[i]].lineIndex) {
          j++;
        }
        final start = page.tokenStart(rest[i]);
        final end = page.tokenEnd(rest[j]);
        ranges.add(RedactionRange(start, end, manualRedactionTag,
            valueKey: page.text.substring(start, end).toLowerCase()));
        i = j + 1;
      }
      final s = sanitizeRanges(page.text, ranges);
      _countTags(s, counts);
      parts.add(state.pages.length > 1 ? '--- Page ${p.index + 1} ---\n${s.text}' : s.text);
    }
    return parts.join('\n\n');
  }

  static void _countTags(SanitizedText s, Map<String, int> counts) {
    for (final tag in s.placeholders.values) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
  }

  /// Burns redactions, builds the sanitized text and runs the residual scans.
  Future<RedactionOutput?> applyRedactions({void Function(String status)? onStatus}) async {
    final doc = state.document;
    if (doc == null || state.phase != SessionPhase.reviewed) return null;
    final guard = PrivacyGuard(options: _settings.state.detectionOptions);
    final keptValues = state.findings
        .where((f) => !state.selected.contains(f.id))
        .map((f) => f.value.trim().toLowerCase())
        .toSet();
    bool unexpected(Finding f) => !keptValues.contains(f.value.trim().toLowerCase());

    onStatus?.call('Building sanitized text…');
    final counts = <String, int>{};
    final sanitized = buildSanitizedText(countsOut: counts);
    final residualText = guard.residualScan(sanitized).findings.where(unexpected).toList();

    final pages = <PageImage>[];
    final residualPixels = <Finding>[];
    final residualPixelRegions = <List<ManualRegion>>[];
    var pixelScan = false;
    String? pixelNote;
    if (!state.isText) {
      for (final p in state.pages) {
        onStatus?.call('Burning redactions into page ${p.index + 1} of ${state.pages.length}…');
        final rects = rectsForPage(p.index);
        final png = rects.isEmpty ? p.png : await compute(burnPage, BurnRequest(p.png, rects));
        pages.add(PageImage(png, p.width, p.height));
      }
      if (await _platform.ocr.isAvailable()) {
        pixelScan = true;
        for (final page in pages) {
          onStatus?.call('Residual scan: re-reading page ${pages.indexOf(page) + 1} with OCR…');
          try {
            final tokens = splitLinesAtGaps(await _recognize(page.png, pages.indexOf(page), page.width, page.height));
            final index = pages.indexOf(page);
            final read = TokenizedPage.fromTokens(tokens, pageIndex: index);
            for (final f in engine.detectPage(read, options: _settings.state.detectionOptions).where(unexpected)) {
              residualPixels.add(f);
              residualPixelRegions.add([
                for (final b in read.boxesForRange(f.start, f.end, padding: 4))
                  ManualRegion(id: 'r_${DateTime.now().microsecondsSinceEpoch}_${residualPixels.length}', pageIndex: index, rect: b),
              ]);
            }
          } catch (e) {
            pixelScan = false;
            pixelNote = 'Residual OCR failed: $e';
            break;
          }
        }
      } else {
        pixelNote = 'OCR is unavailable on this platform, so redacted pixels were not re-scanned.';
      }
    }
    final keptVisible = state.findings.length - state.selected.length;
    final output = RedactionOutput(
      pages: pages,
      sanitizedText: sanitized,
      excludedCounts: counts,
      redactionCount: state.redactionCount,
      residualText: residualText,
      residualPixels: residualPixels,
      residualPixelRegions: residualPixelRegions,
      keptVisible: keptVisible,
      pixelScanPerformed: pixelScan,
      pixelScanNote: pixelNote,
      style: state.style,
    );
    if (isClosed) return output;
    // New sanitized text: previous AI results no longer describe it.
    emit(state.copyWith(output: output, clearSummary: true, answers: const []));
    unawaited(_activity.record(
      kind: ActivityKind.redaction,
      documentName: doc.name,
      documentKind: doc.kind.label,
      findings: state.findings.length,
      redactions: output.redactionCount,
      riskScore: state.risk.score,
      verified: output.verified,
    ));
    return output;
  }

  // ---------------------------------------------------------------------------
  // AI results
  // ---------------------------------------------------------------------------

  void setSummary(AiSummary summary) {
    emit(state.copyWith(summary: summary));
    final doc = state.document;
    if (doc != null) {
      unawaited(_activity.record(
        kind: ActivityKind.aiSummary,
        documentName: doc.name,
        documentKind: doc.kind.label,
        provider: summary.provider.label,
        detail: summary.provider.mode.label,
      ));
    }
  }

  void addAnswer(AiAnswer answer) => emit(state.copyWith(answers: [...state.answers, answer]));

  void recordConsent(ApprovedSanitizedPayload approved) {
    final doc = state.document;
    if (doc == null) return;
    unawaited(_activity.record(
      kind: ActivityKind.cloudConsent,
      documentName: doc.name,
      documentKind: doc.kind.label,
      provider: AiProviderKind.firebaseCloud.label,
      detail: 'digest ${approved.consent.payloadDigest.substring(0, 12)}',
      verified: true,
    ));
  }
}

OcrImage _upscaleBy((Uint8List, double) args) => upscaleForOcr(args.$1, factor: args.$2);
