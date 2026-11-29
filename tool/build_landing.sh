#!/usr/bin/env bash
# Builds docs/assets/landing.css (Tailwind CSS v3) for the landing page in
# docs/index.html. Run from anywhere; needs Node.js (npx).
set -euo pipefail
cd "$(dirname "$0")/.."
npx -y tailwindcss@3.4.17 -c tool/landing/tailwind.config.js -i tool/landing/input.css -o docs/assets/landing.css --minify
