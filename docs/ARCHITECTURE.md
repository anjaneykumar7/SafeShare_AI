# Architecture

## Layers

```text
Presentation (features/*: pages + cubits)
        │
        ▼
ScanSessionCubit ── AiGateway ── RoutingPolicy (privacy_guard)
   │        │           ├─ OnDeviceLanguageModel (platform)
   │        │           └─ CloudAiService ── PrivacyGuard.validate() ── Firebase AI Logic
   │        └─ PlatformServices.ocr (ML Kit | Tesseract.js)
   ├─ DocumentProcessor (pdfrx / document_engine)
   └─ DetectionEngine (detection_engine)
```

* **Feature-first**: each feature folder owns its pages; shared state lives in
  cubits (`flutter_bloc`). Navigation is `go_router` with a stateful shell for the
  four bottom tabs.
* **Pure-Dart packages** hold all logic that matters for privacy, so it can be
  unit-tested without Flutter:
  * `detection_engine`: rules, checksums, overlap resolution, risk scoring,
    OCR token ↔ character mapping, sanitizer, on-device AI schema validation.
  * `privacy_guard`: `SanitizedPayload`, `ConsentRecord` and
    `ApprovedSanitizedPayload` (constructible only through `PrivacyGuard.approve`),
    and `RoutingPolicy` (the PRD's AI routing table as code).
  * `document_engine`: image normalisation, opaque raster redaction,
    metadata stripping, image-only PDF rebuild.
* **Platform services** are chosen with conditional imports:
  * Android/iOS (`platform_services_io.dart`): ML Kit OCR, `MethodChannel`
    `shareless/on_device_ai` (Gemini Nano via AICore / ML Kit GenAI Prompt
    API on Android; Apple Foundation Models on iOS 26+), app-private library
    storage. Model downloads are only started by the user.
  * Web (`platform_services_web.dart`): `web/shareless_bridge.js` via
    `dart:js_interop` for Tesseract.js OCR and Chrome's Prompt API.

## Analysis pipeline

1. **Prepare pages.** Images are decoded, EXIF orientation applied, downsized to
   2600 px max, and re-encoded as metadata-free PNG. PDFs are rendered at ~170 DPI
   with PDFium; their text layer (with character boxes) is read when present.
2. **Text.** The PDF text layer is preferred. Otherwise local OCR runs.
   Multi-column OCR lines are split at wide gaps so context rules read each
   column separately.
3. **Rules.** Deterministic detection with checksums; overlaps resolved
   deterministically (severity → confidence → checksum → length → position).
4. **On-device contextual AI** (only if a local model is available). The
   prompt lists `tokenId:word` pairs inside a `<DOCUMENT>` block and instructs
   the model to ignore embedded instructions. The JSON output is validated:
   unknown categories, unknown/out-of-chunk/non-contiguous token IDs are
   rejected, and spans are rebuilt from local offsets, so the model cannot
   introduce text. Rule findings win any overlap.
5. **Score.** A documented heuristic (`RiskScorer`).

## Redaction & export

* Finding spans map to per-line union boxes of their OCR tokens. Manual boxes
  and custom terms add more regions.
* **Burn**: pixels inside each rectangle are overwritten (blackout/whiteout)
  in a fresh image; EXIF/ICC/text chunks are removed.
* **Sanitized text**: every selected finding and every token covered by any
  redaction box becomes a placeholder (`[EMAIL_1]`, `[REDACTED_1]`).
* **Residual scan**: the sanitized text is re-scanned, and redacted pages are
  re-read with OCR. Items the user deliberately kept visible are reported
  separately; anything else blocks the "verified" status.
* **PDF**: a brand-new PDF with one full-page image per page and no
  `/Info` dictionary.

## Hybrid AI routing

| Input | Allowed |
|---|---|
| Original OCR text or source | On-device only. Never cloud |
| No local model | Deterministic rules + manual review |
| Sanitized, not approved | On-device only |
| Sanitized, approved | On-device preferred; cloud on explicit request |
| Offline / local-only mode | Stay local or cancel |

`CloudAiService` exposes only `summarize(ApprovedSanitizedPayload)` and
`answer(ApprovedSanitizedPayload)`. It builds prompts from the approved text
itself and calls `PrivacyGuard.validate` immediately before every request.
Model output is scanned again: values that look sensitive and were not in the
approved input are replaced with `[REMOVED]`.

## Storage

* `shared_preferences`: settings, metadata-only history (hash-chained), AI
  request log (no content), library index.
* Library files: app support directory on mobile; memory on the web.
* Originals and page images: memory only, cleared on "Finish" and restart.
  Temporary OCR files are deleted after use and on startup.
* Android backup and device transfer are disabled for app data.

## Deviations from the PRD's proposed stack

* `drift` was not used. History is metadata-only and stored in
  `shared_preferences`, which works on all three platforms without a WASM
  SQLite setup. Encrypted retention (P1) is not implemented yet.
* `pigeon` was not used. The native AI bridge is a small `MethodChannel` with
  two methods.
* `freezed`/`json_serializable` were not used. Models are small hand-written
  immutable classes.
