# ShareLess: #BuildHybridAI 2026 submission kit

Copy the sections below into the Devpost form. Everything here is in English, as the rules require.

## Tagline

Share the picture, not the details. ShareLess finds and permanently blacks out ID numbers, addresses, faces and secrets in screenshots and PDFs, with Gemini Nano on your phone.

## Platforms

Android (Gemini Nano through Firebase AI Logic), Web (Chrome's Gemini Nano through the Firebase JS SDK).

## What it does

People in India share screenshots of Aadhaar and PAN cards, bank statements, voter slips and health cards in family groups, with landlords and with agents every day. Those images carry far more than the sender means to share: a 12-digit Aadhaar number, a home address, a date of birth, a phone number, a face.

ShareLess takes a screenshot, photo, PDF or pasted text and:

1. Reads it on the phone (OCR, face and QR detection) and finds sensitive details with 25 rule-based detectors (Aadhaar with Verhoeff checksum, PAN, passport MRZ, voter ID, ABHA health ID, cards with Luhn, UPI, bank accounts, phone, email, address blocks, API keys and more).
2. Asks Gemini Nano, on the phone, to find what rules can't: names and context-dependent details. The original document never leaves the device.
3. Shows what it found, lets the user untick or add anything, and burns black bars into the pixels. PDFs are rebuilt as images with no text layer or metadata, so nothing can be copied out from under the bars.
4. Optionally summarises or answers questions about the blacked-out version. Only if the user approves the exact text does it go to Gemini in the cloud.

## How we used Firebase AI Logic

All inference goes through Firebase AI Logic. ShareLess chooses the inference mode per feature, based on what the model is allowed to see:

- **Detection on the original document: `ONLY_ON_DEVICE`.** Firebase AI Logic's hybrid SDK runs Gemini Nano on the phone (`firebase-ai` + `firebase-ai-ondevice` on Android; the Firebase JS SDK on Chrome). It works offline. The app checks the model status at start and downloads Gemini Nano in the background through the SDK's on-device extension, preferring Gemini Nano 4 when the phone has it.
- **Summary and Q&A on blacked-out text the user approved: `PREFER_IN_CLOUD`.** Gemini 3.5 Flash-Lite answers in the cloud; if the phone is offline the same request falls back to Gemini Nano. The response's `inferenceSource` tells the app where it really ran, and the UI shows that.
- **Without consent, everything stays `ONLY_ON_DEVICE`.**
- **Firebase App Check** protects every cloud request (limited-use tokens).

Consent is bound to the exact approved text by a SHA-256 digest and re-checked at the network boundary, together with a residual scan of the sanitized text, so a code change elsewhere can't quietly send original content to the cloud.

## How we built it

Flutter (Android, web, iOS) with three pure-Dart packages: `detection_engine` (rules, checksums, OCR row reconstruction, risk score), `privacy_guard` (consent digests and routing policy) and `document_engine` (pixel burning, EXIF stripping, image-only PDF rebuild). Native Kotlin bridges Flutter to the Firebase AI Logic hybrid SDK, because the Flutter `firebase_ai` package doesn't expose on-device inference yet. 126 automated tests, all with synthetic data.

## Challenges

- Two-language Indian ID cards: a Latin-only OCR engine reads the Kannada or Hindi half as noise, and tables come back as separate label and value columns. We rebuild rows from word positions so "Name" meets its value, and cover the regional-script copy of a name next to the English one.
- Keeping the hybrid story honest: the convenient `PREFER_ON_DEVICE` default would have let unconsented text reach the cloud when Nano is missing, so each feature uses the strictest mode its data allows.

## What's next

Android share-sheet integration (redact straight from WhatsApp), Firebase hybrid on iOS with Apple Foundation Models, and more document types.

## Built during the submission period

All code was written between 25 and 30 November 2026. There is no pre-existing code.

## Testing instructions

1. Download `ShareLess-v1.0.0.apk` from the GitHub release and install it (allow installs from your browser).
2. Open it, skip the intro, and tap **Try a sample** for synthetic documents, or choose any screenshot.
3. On a phone with Gemini Nano, **Privacy** shows "Gemini Nano" under *On this phone*; tap **Download** if offered. Detection then runs on the phone, also in airplane mode.
4. After a scan, tap **Black out**, then **Summarize**. Under *Longer summary from Cloud AI*, tap **Review** to see the consent screen with the exact blacked-out text. The answer is labelled with where it ran.

No account, no payment.

---

## Demo video script (≤ 3:00)

Record on a phone with Gemini Nano (screen recording plus voice). Use only synthetic documents: the app's Samples, or cards you made yourself with fake data. Never show a real ID.

| Time | Show | Say |
|---|---|---|
| 0:00–0:25 | A family chat with an Aadhaar card screenshot about to be sent | "We share ID cards in chats every day. Each one carries a number, an address and a face that never needed to be shared. ShareLess blacks them out, using Firebase AI Logic with Gemini Nano on the phone." |
| 0:25–0:45 | Turn on airplane mode. Open ShareLess, Privacy: "Gemini Nano" ready under *On this phone* | "The scan runs fully on the device. Here the phone is offline." |
| 0:45–1:25 | Try a sample: the Aadhaar letter. The Checking screen runs; results show Aadhaar number, name, address, DOB, face | "Rules catch numbers with checksums. Gemini Nano, in ONLY_ON_DEVICE mode, finds names and context. The original never leaves the phone." |
| 1:25–1:50 | Untick one item, draw one extra box, tap Black out, show before/after | "You stay in control. The bars are burned into the pixels; the PDF is rebuilt with no text underneath." |
| 1:50–2:30 | Airplane mode off. Summarize > Review: consent screen shows the exact blacked-out text. Approve; answer appears labelled "cloud". Then airplane mode on, ask a question: labelled "on this phone" | "Only blacked-out text, only after you approve it. This request uses PREFER_IN_CLOUD: Gemini in the cloud when online, Gemini Nano when offline. The app shows where each answer ran." |
| 2:30–2:50 | Share sheet with the redacted image | "Share the picture, not the details." |
| 2:50–3:00 | App icon and name | "ShareLess. Built with Firebase AI Logic." |

Upload to YouTube as **Public** (not Unlisted) early: processing can take hours. Add English subtitles if the voice-over isn't English.
