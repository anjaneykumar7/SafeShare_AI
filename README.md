# ShareLess

**Share everything. Expose nothing.**

ShareLess is a privacy-first Flutter app for **Android, iOS and the web**. It detects sensitive information in screenshots, images, PDFs and text, permanently redacts it, and helps you share the result safely. Analysis runs on your device. Cloud AI is optional, receives only sanitized text you approve, and is bound to that exact text by a SHA-256 digest.

Built for **#BuildHybridAI 2026** (Firebase Hybrid AI Hackathon) between 25 and 30 November 2026; there is no code from before the submission period. Target platform: **Android with Gemini Nano**, and the web (Chrome). See [`docs/PRD.md`](docs/PRD.md) for the product requirements.

## Try it

- **Demo video (1:08):** https://youtu.be/_JLPFol0v9s. The app scenes are real screen recordings on an Android phone with Gemini Nano.
- **Google Play:** ShareLess is live on Google Play: https://play.google.com/store/apps/details?id=app.shareless. No sign-in, no payment.
- **Android APK:** a direct download link is on the Devpost project page. Allow installs from your browser or file manager, and open it.
- **Web:** https://share-less.web.app (Firebase Hosting). Reading and detection run in your browser. The cloud summary works after you approve the blacked-out text (Firebase AI Logic, App Check with reCAPTCHA Enterprise); on-device AI uses Chrome's Gemini Nano where the browser has it. Android is the main platform.
- **On-device AI** needs a phone with Gemini Nano (for example Pixel 9/10/11 or Galaxy S25/S26 series); ShareLess offers to download the model on first use, and prefers Gemini Nano 4 when the phone is enrolled in the AICore developer preview. On other phones detection still works with the rules engine, and cloud AI works for blacked-out text after you approve it.
- **No Gemini Nano phone?** **Try a sample** on the home screen loads synthetic documents (no real personal data anywhere in this repository), and the demo video shows the on-device flow recorded on a real phone.
- **Privacy policy:** https://share-less.web.app/privacy.html (also at https://anjaneykumar7.github.io/SafeShare_AI/privacy.html; source: [`docs/PRIVACY.md`](docs/PRIVACY.md)).

## How ShareLess uses Firebase AI Logic hybrid inference

Every model call goes through Firebase AI Logic; nothing calls a model API directly. ShareLess picks the inference mode per feature, so the documents people want to protect never leave the phone:

| Feature | Content the model sees | Inference mode | Where it runs |
|---|---|---|---|
| Find names, addresses and other context-dependent details the rules miss | The original document | `ONLY_ON_DEVICE` | Gemini Nano on the phone (Chrome's Gemini Nano on the web). Offline works |
| Summary / questions without consent | Blacked-out text | `ONLY_ON_DEVICE` | Gemini Nano |
| Summary / questions after the user approves the exact text | Blacked-out text, digest-bound consent | `PREFER_IN_CLOUD` | Gemini 3.5 Flash-Lite in the cloud; Gemini Nano if the phone is offline. The app shows where it actually ran (`inferenceSource`) |

Where it lives: Android, [`MainActivity.kt`](android/app/src/main/kotlin/app/shareless/MainActivity.kt) (`firebase-ai` + `firebase-ai-ondevice`, one `GenerativeModel` per `InferenceMode`, `OnDeviceExtension` to check and download Gemini Nano). Web, [`web/shareless_bridge.js`](web/shareless_bridge.js) (Firebase JS SDK `getGenerativeModel(..., {mode: ONLY_ON_DEVICE})`). Cloud from Dart, [`cloud_ai_service.dart`](lib/core/ai/cloud_ai_service.dart) (`firebase_ai`). Routing rules: [`ai_gateway.dart`](lib/core/ai/ai_gateway.dart) and [`packages/privacy_guard`](packages/privacy_guard). Firebase App Check protects every cloud request (reCAPTCHA Enterprise on the web; on Android the hackathon build uses a registered debug token, and Play Integrity is the production provider in code).

| Home | Results | Redaction editor | Export | History | Privacy |
|---|---|---|---|---|---|
| ![](docs/screenshots/03_home.png) | ![](docs/screenshots/05_results.png) | ![](docs/screenshots/06_redaction_editor.png) | ![](docs/screenshots/07_export.png) | ![](docs/screenshots/08_history.png) | ![](docs/screenshots/09_privacy.png) |

## What works today

| Capability | Status |
|---|---|
| Import: gallery, camera, PDF, images, text files, paste, synthetic samples | Done: all platforms (camera uses the device camera app or browser capture) |
| Local OCR with word boxes | Android/iOS: Google ML Kit. Web: Tesseract.js (WebAssembly) in the browser |
| PDF text layer extraction and page rendering | Done: PDFium via `pdfrx`, max 20 MB / 20 pages |
| Detection: 25 categories (Aadhaar, PAN, passport, DL, voter ID (EPIC), ABHA health ID, cards, UPI, IFSC, bank, IBAN, phone, email, names, addresses, DOB, API keys, JWTs, passwords, private keys, connection strings, private URLs, IPs, GPS, patient and case IDs) | Done: regex + Luhn/Verhoeff/mod-97 checksums + context rules |
| On-device contextual AI | Android: Gemini Nano through the Firebase AI Logic hybrid SDK, with an in-app model download (Gemini Nano 4 when available). Web: Chrome's Gemini Nano through the Firebase JS SDK. iOS: rules engine only in this build. Unsupported devices use the deterministic rules engine |
| Visual detection: ID photos (faces) and QR codes / barcodes | Android/iOS: Google ML Kit face detection + barcode scanning. Web: the browser's Shape Detection API where available (e.g. Chrome on Android/macOS); otherwise use Draw |
| ID documents | Passports via the MRZ (ICAO 9303 check digits); PAN cards with and without labels; Aadhaar cards and letters (multi-line addresses, enrolment ID, VID); voter ID cards and slips; ABHA health cards (number and @abdm address). On two-language cards the name printed in the regional script, which a Latin OCR engine reads as noise, is covered with the English name. Tables are also read row by row from the word positions, so a label and its value are matched even when OCR returns the label and value columns as separate blocks |
| Risk report | Done: documented heuristic, 0–100 with bands |
| Redaction editor | Done: toggle findings, draw boxes, redact custom terms, blackout/whiteout, undo/redo, zoom, page navigation, before/after |
| Permanent redaction | Done: pixels overwritten; PDFs rebuilt image-only (no text layer, fonts, annotations, attachments or Info dictionary); EXIF/ICC/text chunks stripped |
| Residual scan | Done: sanitized text re-scanned; redacted pixels re-read with OCR |
| Export & share | Done: PNG / JPEG / PDF / sanitized TXT; native share sheet (Web Share or download on web) |
| Share into ShareLess | Done (Android, live on Google Play in 1.1.0): share an image, PDF or text from WhatsApp, Gallery or Files to ShareLess, review what it found, black it out and send it on. Read in memory from the sender's `content://` grant, never copied or uploaded ([`ShareIntentChannel.kt`](android/app/src/main/kotlin/app/shareless/ShareIntentChannel.kt), [`share_intake.dart`](lib/core/platform/share_intake.dart)) |
| Cloud consent & hybrid summary | Done: exact payload preview, excluded counts, residual scan, digest-bound consent (30 min), Firebase AI Logic with App Check. **Requires your Firebase config** (see below) |
| AI summary | On-device: Gemini Nano (Firebase AI Logic) if available, otherwise a deterministic rules summarizer (always offline). Cloud: Firebase AI Logic on approval (`PREFER_IN_CLOUD` on Android). Provider shown is always the one that actually ran |
| Document Q&A | On-device model, or cloud with fresh consent per question |
| History | Metadata only, hash-chained (tamper-evident), searchable, can be disabled and cleared |
| Library | Redacted copies you choose to keep (app-private storage on mobile; session-only on web) |
| Privacy settings, AI processing dashboard, detection preferences, compatibility check, help/about | Done |
| Light/dark theme, Inter font bundled (no font CDN) | Done |

**Not yet implemented** (PRD P1/P2): iOS share extension, encrypted library with biometric lock, signature and licence-plate detection, batch processing and custom regex rules, and subscriptions.

## Verified in this repository

- **141 automated tests.** The `detection_engine` package (91) covers patterns, checksums, scoring, token mapping, row-by-row table reading, sanitizer, AI output validation and a seeded recall fixture (100%). `privacy_guard` (13) covers digest-bound consent, tampering, expiry and the AI routing table. `document_engine` (9) checks EXIF stripping, pixel burning, when small print is enlarged for OCR, and that the rebuilt PDF has no text layer or metadata. The app tests (28) cover the full session pipeline, on-device AI validation (with a fake Gemini Nano), photo/QR region redaction, the cloud-refusal paths, the history hash chain, opening files and text shared from other apps, and widget smoke tests (including onboarding with system animations turned off).
- **The web build was exercised end-to-end in headless Chromium.** The run covered invoice image OCR → 9 findings → redaction → residual scan passed → JPEG export, then the PDF statement (2 pages, 11 findings) → rebuilt PDF, then the developer log → sanitized TXT. Downloaded files were inspected:
  - the PDF has 0 text objects, no `/Font`, `/Info` or `/Producer`, and no original values;
  - the JPEG has no EXIF;
  - the app made **zero network requests** (OCR engine and Flutter engine self-hosted).
- **Android and iOS are built by CI** (`.github/workflows/ci.yml`). They could not be compiled in the authoring sandbox.

## Run it

Requires Flutter **3.50+** (Dart 3.14). Android builds need **JDK 21** (Android lint in the current Gradle plugin crashes on JDK 17).

```bash
flutter pub get
```

```bash
flutter run -d chrome
```

```bash
flutter run -d android
```

For iOS, enable Swift Package Manager once (Google ML Kit's plugin is SwiftPM-only):

```bash
flutter config --enable-swift-package-manager
```

```bash
flutter run -d ios
```

ML Kit on iOS also needs `LatinOCRResources.bundle` (text) and `GoogleMVFaceDetectorResources.bundle` (faces) added to the Runner target's *Copy Bundle Resources* phase. Download it from the [`d-date/google-mlkit-swiftpm` 9.0.3 release](https://github.com/d-date/google-mlkit-swiftpm/releases/tag/9.0.3). Without them, iOS OCR or face detection returns nothing and the app falls back to manual redaction.

### Web: fully offline OCR

By default the web build downloads the Tesseract.js engine files from jsDelivr the first time OCR runs. Images are always processed inside the page. To self-host the engine so no third-party request is ever made:

```bash
tool/setup_web_ocr.sh
```

```bash
flutter build web --release --no-web-resources-cdn
```

`--no-web-resources-cdn` also self-hosts the Flutter engine (CanvasKit). The output in `build/web` can be deployed with `firebase deploy --only hosting` (see `firebase.json`).

### Enable AI (Firebase AI Logic)

All AI is off until you provide a Firebase project (the rules engine works without one):

1. Create a Firebase project, open **AI Services > AI Logic**, click **Get started** and choose the **Gemini Developer API** (no billing needed for `gemini-3.5-flash-lite`). This also enforces **App Check**.
2. Register the Android app with package name `app.shareless` (and a web app for the web build). In **App Check**, register Play Integrity for Play builds, or add a debug token (**Manage debug tokens**) for test builds and sideloaded APKs.
3. Copy `firebase.env.example.json` to `firebase.env.json` (git-ignored) and fill in the values for the platform you build. `FIREBASE_APP_CHECK_DEBUG_TOKEN` is that registered debug token.
4. Build or run with the config:

```bash
flutter run -d chrome --dart-define-from-file=firebase.env.json
```

```bash
flutter build apk --release --dart-define-from-file=firebase.env.json
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

CI builds read the same values from repository secrets (`FIREBASE_ANDROID_API_KEY`, `FIREBASE_ANDROID_APP_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_PROJECT_ID`, optional `FIREBASE_APP_CHECK_DEBUG_TOKEN`; `FIREBASE_WEB_API_KEY`, `FIREBASE_WEB_APP_ID`, `FIREBASE_RECAPTCHA_SITE_KEY` for the web). Publishing a GitHub Release builds the APK with them and attaches it to the release. Never commit these values or debug tokens.

The privacy invariants cannot be relaxed by configuration. Original content never reaches a cloud-capable request. Every cloud call requires an `ApprovedSanitizedPayload`, which is re-validated at the network boundary (digest, consent age, residual scan). Local-only mode blocks all cloud calls.

## Tests

```bash
flutter test
```

```bash
for p in detection_engine privacy_guard document_engine; do (cd packages/$p && dart pub get && dart test); done
```

## Repository layout

```text
lib/
  app/            theme (design tokens), router (GoRouter), dependency wiring
  core/           ai/ (gateway, cloud service, rules summarizer, prompts), document/,
                  platform/ (ML Kit, Tesseract.js, on-device model bridges), storage/, widgets/
  features/       onboarding, home, document_import, document_preview, scanning, risk_report,
                  redaction, cloud_consent, ai_summary, export, history, library, settings
packages/
  detection_engine/   pure-Dart detection, checksums, scoring, token mapping, sanitizer, AI schema
  privacy_guard/      ApprovedSanitizedPayload, digest-bound consent, routing policy
  document_engine/    raster redaction, metadata stripping, image-only PDF rebuild
web/shareless_bridge.js   browser OCR + Chrome built-in AI bridge
assets/samples/           synthetic documents (all data fictitious)
tool/                     sample/icon generators, web OCR self-hosting script
docs/                     PRD, architecture, privacy, hackathon notes, screenshots
```

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md), [`docs/PRIVACY.md`](docs/PRIVACY.md) and [`docs/HACKATHON.md`](docs/HACKATHON.md).

## Disclaimer

Automatic detection can miss information. Review every document before sharing. ShareLess does not guarantee anonymity or regulatory compliance. All sample documents are synthetic.

## License

Apache 2.0. Inter is licensed under the SIL Open Font License (`assets/fonts/OFL.txt`).
