#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
mkdir bin
cp "$root/bin/firebase-config" bin/
cp "$root/AndroidManifest.xml" .
cat > config.json <<'JSON'
{
  "project_info":{"project_number":"123456789012","project_id":"fixture-project"},
  "client":[
    {"client_info":{"android_client_info":{"package_name":"other.app"}}},
    {"client_info":{"android_client_info":{"package_name":"dev.example.app"},
                    "mobilesdk_app_id":"1:123456789012:android:0123456789abcdef"},
     "api_key":[{"current_key":"fixture-key"}]}
  ]
}
JSON
php bin/firebase-config config.json dev.example.app
unzip -p firebase-config.aar res/values/firebase.xml | grep -F '>fixture-key</string>'
unzip -p firebase-config.aar AndroidManifest.xml | grep -F 'dev.surfacephp.plugins.firebase.Messages'
if php bin/firebase-config config.json missing.app 2>/dev/null; then exit 1; fi
test ! -e firebase-config.aar
