# ShareLess: #BuildHybridAI 2026 submission kit

Copy the sections below into the Devpost form. Everything here is in English, as the rules require.

## Tagline

Share the picture, not the details. ShareLess finds and permanently blacks out ID numbers, addresses, faces and secrets in screenshots and PDFs, with Gemini Nano on your phone.

## Platforms

Live on Google Play: https://play.google.com/store/apps/details?id=app.shareless

Android (Gemini Nano through Firebase AI Logic), Web (Chrome's Gemini Nano through the Firebase JS SDK).

## What it does

People in India share screenshots of Aadhaar and PAN cards, bank statements, voter slips and health cards in family groups, with landlords and with agents every day. Those images carry far more than the sender means to share: a 12-digit Aadhaar number, a home address, a date of birth, a phone number, a face.

ShareLess takes a screenshot, photo, PDF or pasted text and:

1. Reads it on the phone (OCR, face and QR detection) and finds sensitive details with 25 rule-based detectors (Aadhaar with Verhoeff checksum, PAN, passport MRZ, voter ID, ABHA health ID, cards with Luhn, UPI, bank accounts, phone, email, address blocks, API keys and more).
2. Asks Gemini Nano, on the phone, to find what rules can't: names and context-dependent details. The original document never leaves the device.
3. Shows what it found, lets the user untick or add anything, and burns black bars into the pixels. PDFs are rebuilt as images with no text layer or metadata, so nothing can be copied out from under the bars.
4. Optionally summarises or answers questions about the blacked-out version. Only if the user approves the exact text does it go to Gemini in the cloud.
5. Works from the share sheet (new in 1.1.0): in WhatsApp, Gallery or Files, tap Share → ShareLess on a screenshot, photo, PDF or text. It opens for review, the user blacks it out and sends it on, without saving a copy first. The shared file is read in memory on the phone, never uploaded.

## How we used Firebase AI Logic

All inference goes through Firebase AI Logic. ShareLess chooses the inference mode per feature, based on what the model is allowed to see:

- **Detection on the original document: `ONLY_ON_DEVICE`.** Firebase AI Logic's hybrid SDK runs Gemini Nano on the phone (`firebase-ai` + `firebase-ai-ondevice` on Android; the Firebase JS SDK on Chrome). It works offline. The app checks the model status at start and downloads Gemini Nano in the background through the SDK's on-device extension, preferring Gemini Nano 4 when the phone has it.
- **Summary and Q&A on blacked-out text the user approved: `PREFER_IN_CLOUD`.** Gemini 3.5 Flash-Lite answers in the cloud; if the phone is offline the same request falls back to Gemini Nano. The response's `inferenceSource` tells the app where it really ran, and the UI shows that.
- **Without consent, everything stays `ONLY_ON_DEVICE`.**
- **Firebase App Check** protects every cloud request (limited-use tokens).

Consent is bound to the exact approved text by a SHA-256 digest and re-checked at the network boundary, together with a residual scan of the sanitized text, so a code change elsewhere can't quietly send original content to the cloud.

## How we built it

Flutter (Android, web, iOS) with three pure-Dart packages: `detection_engine` (rules, checksums, OCR row reconstruction, risk score), `privacy_guard` (consent digests and routing policy) and `document_engine` (pixel burning, EXIF stripping, image-only PDF rebuild). Native Kotlin bridges Flutter to the Firebase AI Logic hybrid SDK, because the Flutter `firebase_ai` package doesn't expose on-device inference yet. 141 automated tests, all with synthetic data.

## Challenges

- Two-language Indian ID cards: a Latin-only OCR engine reads the Kannada or Hindi half as noise, and tables come back as separate label and value columns. We rebuild rows from word positions so "Name" meets its value, and cover the regional-script copy of a name next to the English one.
- Keeping the hybrid story honest: the convenient `PREFER_ON_DEVICE` default would have let unconsented text reach the cloud when Nano is missing, so each feature uses the strictest mode its data allows.

## What's next

**ShareLess for iOS.** The Flutter app already builds for iOS; next is the same hybrid privacy model there: Firebase AI Logic hybrid inference with Apple Foundation Models on the iPhone for the original document, the cloud only for blacked-out text the user approved, and an iOS share extension so a screenshot can be blacked out straight from Photos, WhatsApp or Files. Then the App Store release and more document types.

## Built during the submission period

All code was written between 25 and 30 November 2026. There is no pre-existing code.

## Privacy policy

https://share-less.web.app/privacy.html (also at https://anjaneykumar7.github.io/SafeShare_AI/privacy.html; source: `docs/PRIVACY.md`).

## Testing instructions

1. Install ShareLess from Google Play: https://play.google.com/store/apps/details?id=app.shareless (or try it in a browser: https://share-less.web.app/).
2. Open it, skip the intro, and tap **Try a sample** for synthetic documents, or choose any screenshot.
3. On a phone with Gemini Nano, **Privacy** shows "Gemini Nano" under *On this phone*; tap **Download** if offered. Detection then runs on the phone, also in airplane mode.
4. After a scan, tap **Black out**, then **Summarize**. Under *Longer summary from Cloud AI*, tap **Review** to see the consent screen with the exact blacked-out text. The answer is labelled with where it ran.
5. Share into ShareLess (new in 1.1.0): in Gallery, WhatsApp or Files, tap **Share → ShareLess** on an image, PDF or text. It opens for review; black it out and share the result from Export.

A browser version is at https://share-less.web.app: detection runs in the browser, and the cloud summary works after approval (Android is the main platform).

No account, no payment.

---

## Demo video (1:08)

**YouTube:** https://youtu.be/_JLPFol0v9s

1920×1080, English voice-over, well under the 3-minute limit. Only synthetic data is shown: the app's sample invoice and an ICAO specimen travel document.

- **Real screen recordings (0:19–0:53):** ShareLess running on an Android phone with the Firebase-enabled APK. They show Gemini Nano available on the device, an offline scan in airplane mode, the consent screen, an answer from Gemini in the cloud, and the same feature answered by Gemini Nano offline. Every AI result on screen really ran; nothing in these scenes is animated.
- **Animated scenes:** the hook, the redaction explainer (a specimen travel document being scanned and blacked out) and the closing cards.

| Time | Shows | Voice-over |
|---|---|---|
| 0:00–0:08 | "Sent your passport in a chat?" Chat notifications with a passport scan, visa page, invoice, API-key screenshot, bank statement, insurance card | "Sent your passport in a chat? Passports, invoices, bank statements, screenshots. Your details, exposed." |
| 0:07–0:11 | App icon and "ShareLess: Black it out before you share" | "ShareLess. Black it out, before you share." |
| 0:11–0:19 | "Gemini Nano · on this phone": a specimen travel document is scanned; face, name, date of birth, passport number and MRZ (check digits) are flagged, then blacked out | "Gemini Nano, on your phone, finds the private details, through Firebase AI Logic. Then it blacks them out." |
| 0:19–0:26 | **Recording:** Privacy shows "Gemini Nano" on this phone; airplane mode turns on | "This is a real recording. Gemini Nano, on this phone. Now, airplane mode on." |
| 0:25–0:33 | **Recording:** the sample invoice is scanned offline (`ONLY_ON_DEVICE`): 8 found | "Scanned offline. Rules and Gemini Nano find eight details, and the original never leaves the phone." |
| 0:33–0:38 | **Recording:** Black out; "8 blacked out. Re-checked, metadata removed." | "Burned into the pixels, then checked again, so nothing slips through." |
| 0:38–0:45 | **Recording:** consent screen with the exact blacked-out text (placeholders), approve and send (`PREFER_IN_CLOUD`, App Check) | "For the cloud, you approve the exact text. Only blacked out text is sent, protected by App Check." |
| 0:45–0:48 | **Recording:** "Made by Gemini (cloud, via Firebase AI Logic)" | "Online, Gemini answers in the cloud." |
| 0:48–0:53 | **Recording:** airplane mode on; a question is answered "On-device · Gemini Nano (via Firebase AI Logic)" | "Offline, the same question is answered by Gemini Nano, on the phone." |
| 0:53–1:01 | "25 detectors" (IBAN, card, MRZ, JWT, IP, GPS, date of birth, API key); "Original never leaves your phone" | "Twenty-five detectors, with checksums for cards, passports, and bank numbers. The original never leaves your phone." |
| 1:01–1:08 | "Try it on Android" button (APK on Devpost, Apache 2.0); app icon, "Share the content, not the details" | "Try it on Android. ShareLess. Share the content, not the details." |
