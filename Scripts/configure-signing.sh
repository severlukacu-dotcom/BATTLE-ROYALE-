#!/usr/bin/env bash
set -euo pipefail

if [[ "${SIGNING_MODE:-auto}" == unsigned ]]; then
  echo 'signed=false' >> "$GITHUB_OUTPUT"
  exit 0
fi
if [[ -z "${IOS_CERTIFICATE_BASE64:-}" || -z "${IOS_CERTIFICATE_PASSWORD:-}" || -z "${IOS_PROVISIONING_PROFILE_BASE64:-}" ]]; then
  if [[ "${SIGNING_MODE:-auto}" == signed ]]; then
    echo 'Signed build requires all three IOS signing secrets.' >&2
    exit 1
  fi
  echo 'signed=false' >> "$GITHUB_OUTPUT"
  echo 'Signing configuration is incomplete. Building an unsigned IPA.'
  exit 0
fi

umask 077
sign_dir="$RUNNER_TEMP/survival-signing"
mkdir -p "$sign_dir"
keychain="$sign_dir/signing.keychain-db"
profile="$sign_dir/profile.mobileprovision"
p12="$sign_dir/identity.p12"
printf '%s' "$IOS_CERTIFICATE_BASE64" | /usr/bin/base64 -D -o "$p12"
printf '%s' "$IOS_PROVISIONING_PROFILE_BASE64" | /usr/bin/base64 -D -o "$profile"

security cms -D -i "$profile" -o "$sign_dir/profile.plist"
password="$(openssl rand -hex 24)"
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 7200 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$p12" -P "$IOS_CERTIFICATE_PASSWORD" -A -t cert -f pkcs12 -k "$keychain"
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user > "$sign_dir/original-keychains.txt"
python3 - "$keychain" "$sign_dir/original-keychains.txt" <<'PY'
import pathlib, shlex, subprocess, sys
existing = shlex.split(pathlib.Path(sys.argv[2]).read_text())
subprocess.run(["security", "list-keychains", "-d", "user", "-s", sys.argv[1], *existing], check=True)
PY
security find-identity -v -p codesigning "$keychain" > "$sign_dir/identities.txt"

python3 - "$sign_dir" <<'PY'
from datetime import datetime, timezone
from fnmatch import fnmatchcase
from hashlib import sha1
from pathlib import Path
import os
import plistlib
import re
import sys

folder = Path(sys.argv[1])
with (folder / "profile.plist").open("rb") as handle:
    profile = plistlib.load(handle)
if profile["ExpirationDate"].replace(tzinfo=timezone.utc) <= datetime.now(timezone.utc):
    sys.exit("The provisioning profile has expired.")
if "iOS" not in profile.get("Platform", []):
    sys.exit("The provisioning profile must target iOS.")
if not (profile.get("ProvisionedDevices") or profile.get("ProvisionsAllDevices")):
    sys.exit("Use a development, Ad Hoc or eligible in-house profile for direct device installation.")

team = profile["TeamIdentifier"][0]
uuid = profile["UUID"]
application = profile["Entitlements"]["application-identifier"]
bundle_pattern = application.split(".", 1)[1]
bundle = os.environ.get("IOS_BUNDLE_ID") or bundle_pattern
if not re.fullmatch(r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", bundle) or not fnmatchcase(bundle, bundle_pattern):
    sys.exit("Set IOS_BUNDLE_ID to a concrete bundle ID covered by the profile.")

allowed = {sha1(certificate).hexdigest().upper() for certificate in profile["DeveloperCertificates"]}
identities = re.findall(r'^\s*\d+\) ([0-9A-F]{40}) "', (folder / "identities.txt").read_text(), re.M)
identity = next((fingerprint for fingerprint in identities if fingerprint in allowed), None)
if identity is None:
    sys.exit("The imported signing identity does not match any certificate in the profile.")

with open(os.environ["GITHUB_ENV"], "a") as handle:
    for key, value in {
        "VIP_SIGN_TEAM": team, "VIP_SIGN_PROFILE": uuid, "VIP_SIGN_IDENTITY": identity,
        "VIP_SIGN_KEYCHAIN": str(folder / "signing.keychain-db"), "VIP_SIGN_BUNDLE": bundle,
    }.items():
        handle.write(f"{key}={value}\n")
(folder / "profile-uuid.txt").write_text(uuid)
PY

uuid="$(cat "$sign_dir/profile-uuid.txt")"
for directory in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" "$HOME/Library/MobileDevice/Provisioning Profiles"; do
  mkdir -p "$directory"
  cp "$profile" "$directory/$uuid.mobileprovision"
done
rm -f "$p12"
echo 'signed=true' >> "$GITHUB_OUTPUT"
echo 'Provisioning profile and matching signing identity prepared.'
