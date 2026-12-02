#!/bin/bash
set -euo pipefail
umask 077

for key in IOS_DISTRIBUTION_P12_BASE64 IOS_P12_PASSWORD IOS_PROFILE_BASE64; do
    if [[ -z "${!key:-}" ]]; then
        echo "::error::Set $key in the testflight GitHub environment."
        exit 1
    fi
done

cd "$RUNNER_TEMP/testflight"
printf '%s' "$IOS_DISTRIBUTION_P12_BASE64" | base64 -D > distribution.p12
printf '%s' "$IOS_PROFILE_BASE64" | base64 -D > distribution.mobileprovision
security cms -D -i distribution.mobileprovision > profile.plist

team=$(plutil -extract TeamIdentifier.0 raw profile.plist)
profile_uuid=$(plutil -extract UUID raw profile.plist)
app_id=$(plutil -extract Entitlements.application-identifier raw profile.plist)
if [[ ! "$team" =~ ^[A-Z0-9]{10}$ || ! "$profile_uuid" =~ ^[a-fA-F0-9-]{36}$ ||
      "$app_id" != "$team.$IOS_BUNDLE_ID" ]] ||
   plutil -extract ProvisionedDevices xml1 -o /dev/null profile.plist 2>/dev/null ||
   [[ "$(plutil -extract Entitlements.get-task-allow raw profile.plist)" != false ]] ||
   [[ "$(plutil -extract ProvisionsAllDevices raw profile.plist 2>/dev/null || true)" == true ]]; then
    echo "::error::Use an App Store distribution profile for $IOS_BUNDLE_ID."
    exit 1
fi

keychain="$PWD/distribution.keychain-db"
profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
profile="$profile_dir/$profile_uuid.mobileprovision"
keychain_password=$(openssl rand -hex 24)
trap 'security delete-keychain "$keychain" >/dev/null 2>&1 || true; rm -f "$profile"' EXIT
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import distribution.p12 -k "$keychain" -P "$IOS_P12_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$keychain_password" "$keychain"
security list-keychains -d user -s "$keychain"
mkdir -p "$profile_dir"
cp distribution.mobileprovision "$profile"

python3 - "$team" "$profile_uuid" "$IOS_BUNDLE_ID" <<'PY'
import plistlib
import sys

team, profile, bundle = sys.argv[1:]
with open("ExportOptions.plist", "wb") as output:
    plistlib.dump({
        "method": "app-store-connect",
        "signingStyle": "manual",
        "signingCertificate": "Apple Distribution",
        "teamID": team,
        "provisioningProfiles": {bundle: profile},
        "manageAppVersionAndBuildNumber": False,
    }, output)
PY

settings=("CODE_SIGN_STYLE=Manual" "CODE_SIGN_IDENTITY=Apple Distribution"
          "DEVELOPMENT_TEAM=$team" "PROVISIONING_PROFILE_SPECIFIER=$profile_uuid")
# Older releases carry only a disabled macOS sandbox entitlement.
legacy=source/TongJiCanvas/TongJiCanvas.entitlements
if [[ -f "$legacy" ]] &&
   plutil -convert json -o - "$legacy" | jq -e '. == {"com.apple.security.app-sandbox": false}' >/dev/null; then
    settings+=("CODE_SIGN_ENTITLEMENTS=")
fi

xcodebuild -project source/TongJiCanvas.xcodeproj -scheme TongJiCanvas -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$PWD/TongJiCanvas.xcarchive" \
    "${settings[@]}" archive
xcodebuild -exportArchive -archivePath "$PWD/TongJiCanvas.xcarchive" \
    -exportPath "$PWD/export" -exportOptionsPlist "$PWD/ExportOptions.plist"
