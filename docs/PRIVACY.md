# ShareLess Privacy Policy

_Last updated: 30 November 2026._

ShareLess ("the app") finds sensitive details in screenshots, photos, PDFs and
text and permanently blacks them out before you share them. This policy explains
what the app does with your data. Contact: support@avcreations.in.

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
  [Firebase terms](https://firebase.google.com/terms) and its data
  retention policies. ShareLess does not store them on any server of its own.
* **Firebase App Check.** To stop abuse of the cloud AI, the app obtains an
  App Check token from Google, which uses device-integrity signals (Play
  Integrity). This happens only when the app talks to Firebase.
* **On-device AI model.** On supported phones, Gemini Nano is downloaded and
  managed by Android's AICore system service from Google. Your documents are
  not part of that download.
* **Web only: engine downloads.** If the OCR engine is not self-hosted, the
  browser downloads Tesseract.js engine files from jsDelivr the first time OCR
  runs. Your image is not sent.

Consent is bound to a SHA-256 digest of the exact payload and expires after 30
minutes. Any change (more redactions, a new question) needs fresh approval.
*Local-only mode* disables cloud requests entirely.

## Data deletion

ShareLess keeps your data only on your device: original files for the current
session, settings, the activity history, the AI request log and the Library.

**To delete it:**

* In the app, open **Privacy → Delete everything**. This removes the history,
  the AI request log, the Library and the open document. Your settings stay
  until you uninstall the app.
* Or uninstall the app, which removes all of its data from the device.
* To ask about or request deletion of any data, email
  **support@avcreations.in**. We reply within 30 days.

ShareLess has no account and no server of its own, so there is no copy of your
data held by us to delete. Text you approved for a cloud summary is processed
by Google through Firebase AI Logic under Google's terms; App Check tokens are
short-lived.

## Children

ShareLess is not directed at children under 13 and does not knowingly collect
data from them.

## Limits

Automatic detection can miss information or flag non-sensitive text. Always
review before sharing. ShareLess does not guarantee anonymity or compliance
with any regulation. Deleting data in the app removes the app's copies only,
not files you already shared.

## Changes and contact

If this policy changes, the new version will be published at this address with
a new date. Questions: **support@avcreations.in**.
