#!/usr/bin/env bash
# Self-hosts the Tesseract.js OCR engine for the web build so OCR works
# offline and never touches a CDN. Files land in web/ocr/ (git-ignored) and are
# picked up automatically by web/safeshare_bridge.js.
#
# Usage: tool/setup_web_ocr.sh   (then: flutter build web)
set -euo pipefail

TESSERACT_VERSION="5.1.1"
CORE_VERSION="5.1.1"
LANG_VERSION="1.0.0"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/web/ocr"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cd "$TMP"
npm pack --silent "tesseract.js@${TESSERACT_VERSION}" "tesseract.js-core@${CORE_VERSION}" "@tesseract.js-data/eng@${LANG_VERSION}" >/dev/null
for f in *.tgz; do mkdir -p "${f%.tgz}" && tar -xzf "$f" -C "${f%.tgz}"; done

rm -rf "$OUT"
mkdir -p "$OUT/core" "$OUT/lang"
cp tesseract.js-${TESSERACT_VERSION}/package/dist/tesseract.min.js "$OUT/"
cp tesseract.js-${TESSERACT_VERSION}/package/dist/worker.min.js "$OUT/"
# OEM 1 (LSTM only) needs just the LSTM builds (SIMD and non-SIMD).
cp tesseract.js-core-${CORE_VERSION}/package/*lstm.wasm.js "$OUT/core/"
cp tesseract.js-data-eng-${LANG_VERSION}/package/4.0.0_best_int/eng.traineddata.gz "$OUT/lang/"
cp tesseract.js-${TESSERACT_VERSION}/package/LICENSE.md "$OUT/LICENSE-tesseract.js.md" 2>/dev/null || true

echo "Self-hosted OCR engine installed in web/ocr ($(du -sh "$OUT" | cut -f1))."
