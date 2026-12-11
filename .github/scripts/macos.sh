#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

for key in APPLE_TEAM_ID MACOS_SIGNING_CERTIFICATE MACOS_SIGNING_CERTIFICATE_PASSWORD \
           APP_STORE_CONNECT_PRIVATE_KEY APP_STORE_CONNECT_KEY_ID APP_STORE_CONNECT_ISSUER_ID; do
    if [[ -z "${!key:-}" ]]; then
        echo "Missing repository secret: $key" >&2
        exit 1
    fi
done
[[ $APPLE_TEAM_ID =~ ^[A-Z0-9]{10}$ ]] || { echo "Invalid APPLE_TEAM_ID" >&2; exit 1; }

umask 077
work=$(mktemp -d "$RUNNER_TEMP/ff-sign.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
printf '%s' "$MACOS_SIGNING_CERTIFICATE" | base64 -D > "$work/developer.p12"
printf '%s' "$APP_STORE_CONNECT_PRIVATE_KEY" | base64 -D > "$work/notary.p8"

# Match the Developer ID certificate to the team before submitting the app to Apple.
cert=(pkcs12 -in "$work/developer.p12" -clcerts -nokeys -passin env:MACOS_SIGNING_CERTIFICATE_PASSWORD)
if ! openssl "${cert[@]}" > "$work/cert.pem" 2>"$work/openssl.log"; then
    # Keychain Access can export a legacy RC2-encrypted PKCS#12.
    openssl "${cert[@]}" -legacy > "$work/cert.pem"
fi
[[ $(grep -c 'BEGIN CERTIFICATE' "$work/cert.pem") == 1 ]] || { echo "Expected one signing identity" >&2; exit 1; }
openssl x509 -in "$work/cert.pem" -checkend 0 -noout
subject=$(openssl x509 -in "$work/cert.pem" -subject -noout -nameopt RFC2253)
if [[ $subject != *'CN=Developer ID Application:'* ]] || ! grep -Eq "(^|,)OU=$APPLE_TEAM_ID(,|$)" <<< "${subject#*=}"; then
    echo "Expected a Developer ID Application certificate for APPLE_TEAM_ID" >&2
    exit 1
fi
identity=$(openssl x509 -in "$work/cert.pem" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d :)
printf '%s\n' "$MACOS_SIGNING_CERTIFICATE_PASSWORD" | \
    sh "$RUNNER_TEMP/ludork/BuildTools/pack_project.sh" --dev --encrypt-data --compile-lua --use-ldpak \
        --ignore-environment --certificate "$work/developer.p12" --signing-identity "$identity" \
        --notarize --notary-key "$work/notary.p8" --notary-key-id "$APP_STORE_CONNECT_KEY_ID" \
        --notary-key-issuer "$APP_STORE_CONNECT_ISSUER_ID" "$GITHUB_WORKSPACE" "$work/dist"

apps=("$work"/dist/*.app)
[[ ${#apps[@]} == 1 ]] || { echo "Expected one macOS application." >&2; exit 1; }
app=${apps[0]}
for group in Assets Data Scripts; do
    test -s "$app/Contents/Resources/$group.ldpak"
done
archive="$RUNNER_TEMP/$(basename "$app" .app)-macos-arm64.zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
ditto -x -k "$archive" "$work/check"
restored="$work/check/$(basename "$app")"
codesign --verify --deep --strict "$restored"
xcrun stapler validate "$restored"
echo "PACKAGE_PATH=$archive" >> "$GITHUB_ENV"
