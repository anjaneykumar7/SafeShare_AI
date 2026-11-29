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

Flutter (Android, web, iOS) with three pure-Dart packages: `detection_engine` (rules, checksums, OCR row reconstruction, risk score), `privacy_guard` (consent digests and routing policy) and `document_engine` (pixel burning, EXIF stripping, image-only PDF rebuild). Native Kotlin bridges Flutter to the Firebase AI Logic hybrid SDK, because the Flutter `firebase_ai` package doesn't expose on-device inference yet. 127 automated tests, all with synthetic data.

## Challenges

- Two-language Indian ID cards: a Latin-only OCR engine reads the Kannada or Hindi half as noise, and tables come back as separate label and value columns. We rebuild rows from word positions so "Name" meets its value, and cover the regional-script copy of a name next to the English one.
- Keeping the hybrid story honest: the convenient `PREFER_ON_DEVICE` default would have let unconsented text reach the cloud when Nano is missing, so each feature uses the strictest mode its data allows.

## What's next

Android share-sheet integration (redact straight from WhatsApp), Firebase hybrid on iOS with Apple Foundation Models, and more document types.

## Built during the submission period

All code was written between 25 and 30 November 2026. There is no pre-existing code.

## Testing instructions

1. Download the APK from the Google Drive link on this page and install it (allow installs from your browser or file manager).
2. Open it, skip the intro, and tap **Try a sample** for synthetic documents, or choose any screenshot.
3. On a phone with Gemini Nano, **Privacy** shows "Gemini Nano" under *On this phone*; tap **Download** if offered. Detection then runs on the phone, also in airplane mode.
4. After a scan, tap **Black out**, then **Summarize**. Under *Longer summary from Cloud AI*, tap **Review** to see the consent screen with the exact blacked-out text. The answer is labelled with where it ran.

No account, no payment.

---

## Demo video (1:27)

`ShareLess_demo.mp4`: 1920×1080, English voice-over (Indian male voice), well under the 3-minute limit. Only synthetic data is shown: the specimen Aadhaar letter from the app's samples.

- **App footage (0:31–1:06):** a real screen recording of ShareLess (web build, shown in a phone frame) scanning and blacking out the specimen letter.
- **Firebase AI Logic scenes (0:16–0:31 and 1:06–1:21):** animated explanations of the two inference modes and the consent screen. The machine that recorded the footage has no Gemini Nano, so these can't be screen recordings yet (see below).

| Time | Shows | Voice-over |
|---|---|---|
| 0:00–0:09 | "Sent an Aadhaar card in a chat?" Chat cards fly in: Aadhaar, PAN card, voter slip, ABHA card, bank statement, passport | "Every day, we share ID cards and screenshots in chats. Each one carries a number, an address and a face that never needed to be shared." |
| 0:09–0:16 | Animated app icon, "ShareLess: Black out before you share" | "ShareLess blacks them out, with Firebase AI Logic and Gemini Nano on your phone." |
| 0:16–0:31 | Diagram: Firebase AI Logic hybrid inference SDK in the middle. On this phone: Gemini Nano, `ONLY_ON_DEVICE`, the original document. In the cloud: Gemini 3.5 Flash-Lite, `PREFER_IN_CLOUD`, blacked-out text only, after approval. "App Check protects every cloud request" | "Every model call goes through Firebase AI Logic. The original document is checked in only-on-device mode, with Gemini Nano, so it never leaves the phone. Only blacked-out text that you approve can reach the cloud." |
| 0:31–0:46 | App: pick the specimen Aadhaar letter, reading on the device, 8 private details found | "Pick a screenshot. ShareLess reads it on the device. Checksum rules find the Aadhaar and enrolment numbers, names, address, phone and date of birth. On a Gemini Nano phone, the on-device model adds what rules miss." |
| 0:46–1:06 | App: review the findings, draw an extra box, before/after slider, bars burned in and re-checked | "You stay in control. Draw over anything else, and compare before and after. The bars are burned into the pixels, and the result is checked again before you share." |
| 1:06–1:21 | Consent screen: "Exactly what would be sent" with the blacked-out text and Approve. `PREFER_IN_CLOUD`: online, Gemini in the cloud; offline, Gemini Nano on the phone. "Each answer shows where it ran (inferenceSource)" | "Want a summary? You see exactly what would be sent. Approve it, and Firebase AI Logic runs it in prefer-in-cloud mode: Gemini in the cloud when online, Gemini Nano when offline. Each answer shows where it ran." |
| 1:21–1:27 | "Share the picture. Not the details." App icon, "Built with Firebase AI Logic" | "Share the picture. Not the details. ShareLess." |

Upload it to YouTube as **Public** (not Unlisted) early, because processing can take hours. Then paste the link into Devpost's video field.

### Before uploading: record the AI running

The judges' checklist asks to see real on-device inference, offline use and the cloud fallback. Record two portrait screen recordings with the Firebase-enabled APK, on a phone with Gemini Nano, and they replace the two animated scenes (same phone frame and captions as the other footage; the voice-over stays the same). About 15 seconds each; longer is fine, it is trimmed.

1. **For 0:16–0:31:** Privacy shows "Gemini Nano" under *On this phone*; turn on airplane mode and scan a sample.
2. **For 1:06–1:21:** with airplane mode off, tap Summarize, then Review, then Approve; the answer is labelled "cloud". Turn airplane mode on and ask a question; the answer is labelled "on this phone".
