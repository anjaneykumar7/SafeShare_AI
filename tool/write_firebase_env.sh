#!/usr/bin/env bash
# Writes firebase.env.json (git-ignored) from FIREBASE_* environment
# variables, for `flutter build --dart-define-from-file=firebase.env.json`.
# CI fills the variables from repository secrets. Values are never printed.
# Prints "configured" when the four required values are present, otherwise
# "not-configured" and writes nothing (the app then runs without cloud AI).
set -euo pipefail

out="${1:-firebase.env.json}"
required=(FIREBASE_API_KEY FIREBASE_APP_ID FIREBASE_MESSAGING_SENDER_ID FIREBASE_PROJECT_ID)
for name in "${required[@]}"; do
  if [ -z "${!name:-}" ]; then
    rm -f "$out"
    echo "not-configured"
    exit 0
  fi
done

python3 - "$out" <<'PY'
import json, os, sys
keys = [
    "FIREBASE_API_KEY", "FIREBASE_APP_ID", "FIREBASE_MESSAGING_SENDER_ID", "FIREBASE_PROJECT_ID",
    "FIREBASE_AUTH_DOMAIN", "FIREBASE_STORAGE_BUCKET", "FIREBASE_IOS_BUNDLE_ID",
    "FIREBASE_RECAPTCHA_SITE_KEY", "FIREBASE_AI_MODEL", "FIREBASE_APP_CHECK_DEBUG",
    "FIREBASE_APP_CHECK_DEBUG_TOKEN",
]
values = {k: os.environ[k] for k in keys if os.environ.get(k)}
with open(sys.argv[1], "w") as f:
    json.dump(values, f)
PY
echo "configured"
