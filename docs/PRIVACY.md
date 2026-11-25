# Privacy Policy (draft)

_Last updated: 25 November 2026. This is a draft for the hackathon build and not legal advice._

## Summary

* No account. No advertising, analytics or tracking SDKs.
* Your documents are processed **on your device** (or inside your browser on
  the web). They are not uploaded.
* Cloud AI is **optional** and only runs after you approve the exact,
  sanitized text on the consent screen.

## What stays on your device

* Original files, page images, OCR text and detected values. These are held in
  memory for the current session and cleared when you tap *Finish* or restart
  the app.
* Settings, a metadata-only activity history (file name, type, counts, risk
  score, timestamps, a hash chain), and a metadata-only AI request log
  (provider, task, status, duration). You can turn history off and delete all
  of it.
* Redacted copies you explicitly keep in the Library.

## What can leave your device

* **Files you share or save.** These are redacted outputs you send through the
  system share sheet or save dialog.
* **Approved cloud AI requests.** These contain only the sanitized text and
  (for Q&A) your question, exactly as shown on the consent screen, plus fixed
  instructions. They are sent to Google through Firebase AI Logic and
  protected by Firebase App Check. Google processes them under the
  [Firebase AI Logic terms](https://firebase.google.com/terms) and its data
  retention policies.
* **Web only: engine downloads.** If the OCR engine is not self-hosted, the
  browser downloads Tesseract.js engine files from jsDelivr the first time OCR
  runs. Your image is not sent.

Consent is bound to a SHA-256 digest of the exact payload and expires after 30
minutes. Any change (more redactions, a new question) needs fresh approval.
*Local-only mode* disables cloud requests entirely.

## Limits

Automatic detection can miss information or flag non-sensitive text. Always
review before sharing. SafeShare AI does not guarantee anonymity or compliance
with any regulation. Deleting data in the app removes the app's copies only,
not files you already shared.
