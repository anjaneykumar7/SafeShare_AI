# Hackathon notes

## Acceptance criteria (PRD §15)

| Criterion | Status | Evidence |
|---|---|---|
| Original content never enters a cloud-capable request | Met | `CloudAiService` only accepts `ApprovedSanitizedPayload`; `RoutingPolicy` test "original content never goes to cloud"; browser e2e saw zero external requests |
| Offline screenshot analysis and export work | Met on web | Self-hosted OCR + engine; e2e invoice flow with no network requests |
| Genuine on-device inference on supported hardware | Partial | Web: Chrome Prompt API bridge; iOS 26+: Apple Foundation Models bridge. Needs a demo on supported hardware. Android bridge not enabled |
| Cloud fallback uses only approved sanitized payload | Met | Digest-bound consent, network-boundary validation, residual scan (tests in `privacy_guard`) |
| Exported PDF contains no removed underlying text | Met | `document_engine` test + inspection of a downloaded PDF (0 text objects, no fonts or metadata) |
| Image metadata stripped | Met | Tests + downloaded JPEG had no EXIF |
| Changed payload invalidates consent | Met | `privacy_guard` tests |
| No account required for local workflow | Met | |
| Unsupported devices use deterministic local mode | Met | Compatibility screen; analysis step reports "skipped: using deterministic detection" |
| Actual inference provider displayed accurately | Met | Results engine line, summary provider badge, AI dashboard log |

## 3-minute demo script

1. **0:00 Problem.** Screenshots leak Aadhaar, PAN, UPI, API keys.
2. **0:20 Product.** Home screen, privacy status, compatibility check.
3. **0:40 Airplane mode.** Turn off the network, open *Try a sample → Invoice*,
   analyze. Show the "Processing on your device" banner and the OCR engine line.
4. **1:10 Detection.** 9 items with checksum badges; open an item's details;
   show the risk report.
5. **1:35 Permanent redaction.** Editor: draw a box and redact a term;
   before/after slider; Apply. Residual scan passes.
6. **1:55 Consent.** Back online. *Get AI summary → Deeper summary with Cloud AI*.
   Show the exact payload, the excluded counts and the digest.
7. **2:15 Hybrid.** Approve. The summary shows "Generated in the cloud · Firebase
   AI Logic". Ask a question; consent is requested again.
8. **2:40 Export.** PDF/JPEG export; mention the PDF has no text layer and no
   metadata; native share sheet.
9. **2:55 Tagline.** Share everything. Expose nothing.

Use only the synthetic samples in `assets/samples/`.
