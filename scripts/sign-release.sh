#!/usr/bin/env bash
# Use a temporary keychain on a fresh GitHub-hosted macOS runner.
set -euo pipefail
umask 077
: "${APPLE_CERTIFICATE_BASE64:?}" "${APPLE_CERTIFICATE_PASSWORD:?}"
: "${ASC_KEY_BASE64:?}" "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${VERSION:?}"
dir="$(mktemp -d "${RUNNER_TEMP:?}/maki.XXXXXXXX")"
keychain="$dir/signing.keychain-db"
existing_keychains=()
while IFS= read -r line; do
  line="${line#"${line%%[![:space:]]*}"}"
  line="${line%\"}"
  line="${line#\"}"
  [[ -n "$line" ]] && existing_keychains+=("$line")
done < <(security list-keychains -d user)
original_default_keychain="$(security default-keychain -d user 2>/dev/null | sed -E 's/^[[:space:]]*"?//; s/"?[[:space:]]*$//' || true)"
cleanup() {
  if ((${#existing_keychains[@]} > 0)); then
    security list-keychains -d user -s "${existing_keychains[@]}" >/dev/null 2>&1 || true
  fi
  if [[ -n "$original_default_keychain" ]]; then
    security default-keychain -d user -s "$original_default_keychain" >/dev/null 2>&1 || true
  fi
  security delete-keychain "$keychain" >/dev/null 2>&1 || true
  rm -rf "$dir"
}
trap cleanup EXIT
export ASC_KEY_PATH="$dir/AuthKey.p8"
printf '%s' "$ASC_KEY_BASE64" | base64 -D > "$ASC_KEY_PATH"
printf '%s' "$APPLE_CERTIFICATE_BASE64" | base64 -D > "$dir/signing.p12"
unset ASC_KEY_BASE64 APPLE_CERTIFICATE_BASE64
password="$(openssl rand -hex 32)"
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 7200 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$dir/signing.p12" -k "$keychain" -P "$APPLE_CERTIFICATE_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
unset APPLE_CERTIFICATE_PASSWORD
rm "$dir/signing.p12"
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
unset password
if ((${#existing_keychains[@]} > 0)); then
  security list-keychains -d user -s "$keychain" "${existing_keychains[@]}"
else
  security list-keychains -d user -s "$keychain"
fi
security default-keychain -d user -s "$keychain"
export SIGNING_KEYCHAIN="$keychain"
SIGNING_IDENTITY="$(security find-identity -v -p codesigning "$keychain" |
  awk '/"Developer ID Application: .* \(N9XXAPACM7\)"/ {print $2}')"
[[ "$SIGNING_IDENTITY" =~ ^[0-9A-Fa-f]{40}$ ]] || { echo "Expected one valid Chatbrilliant Developer ID Application identity" >&2; exit 1; }
export SIGNING_IDENTITY
"$(dirname "$0")/package-release.sh"
