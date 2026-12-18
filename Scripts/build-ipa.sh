#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/build"
logs="${LOG_DIR:-$build/logs}"
ipa="${IPA_PATH:-$root/dist/Survival-BattleRoyale-VIP.ipa}"
stage="$build/staging"
verified="$build/verified"
result="$build/Build.xcresult"
product='SurvivalBattleRoyale.app'
mkdir -p "$logs" "$(dirname "$ipa")"
rm -rf "$stage" "$verified" "$result"
rm -f "$ipa"

flags=()
if [[ "${SIGNED_BUILD:-false}" == true ]]; then
  flags=(
    CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_STYLE=Manual
    "DEVELOPMENT_TEAM=${VIP_SIGN_TEAM:?}"
    "PROVISIONING_PROFILE_SPECIFIER=${VIP_SIGN_PROFILE:?}"
    "CODE_SIGN_IDENTITY=${VIP_SIGN_IDENTITY:?}"
    "OTHER_CODE_SIGN_FLAGS=--keychain ${VIP_SIGN_KEYCHAIN:?}"
    "PRODUCT_BUNDLE_IDENTIFIER=${VIP_SIGN_BUNDLE:?}"
  )
else
  flags=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO 'CODE_SIGN_IDENTITY=')
fi
xcodebuild -project "$root/SurvivalBattleRoyale.xcodeproj" -scheme SurvivalBattleRoyale \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$build/DerivedData" -resultBundlePath "$result" \
  "${flags[@]}" build 2>&1 | tee "$logs/xcodebuild.log"

app="$build/DerivedData/Build/Products/Release-iphoneos/$product"
test -d "$app"
mkdir -p "$stage/Payload" "$verified"
ditto "$app" "$stage/Payload/$product"
(cd "$stage" && /usr/bin/zip -qry "$ipa" Payload)

/usr/bin/unzip -tq "$ipa"
/usr/bin/unzip -q "$ipa" -d "$verified"
bundle="$verified/Payload/$product"
plist="$bundle/Info.plist"
test -f "$plist"
test -f "$bundle/Assets.car"
test -f "$bundle/PrivacyInfo.xcprivacy"
for cue in rifle sniper_alt sniper_distant reload_sniper reload_pump impact; do
  test -s "$bundle/$cue.wav"
done
python3 "$root/Scripts/CharacterArt/check_models.py" "$bundle"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$plist")" = APPL
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleSupportedPlatforms:0' "$plist")" = iPhoneOS
test "$(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$plist")" = 15.0
executable="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$plist")"
test -x "$bundle/$executable"
xcrun lipo -archs "$bundle/$executable" | tr ' ' '\n' | grep -qx arm64
xcrun vtool -show-build "$bundle/$executable" | grep -E 'platform[[:space:]]+IOS[[:space:]]*$'

if [[ "${SIGNED_BUILD:-false}" == true ]]; then
  test -f "$bundle/embedded.mobileprovision"
  test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" = "$VIP_SIGN_BUNDLE"
  codesign --verify --strict --deep "$bundle"
else
  test ! -e "$bundle/embedded.mobileprovision"
  test ! -e "$bundle/_CodeSignature/CodeResources"
fi
shasum -a 256 "$ipa"
ls -lh "$ipa"
