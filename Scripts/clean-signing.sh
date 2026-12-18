#!/usr/bin/env bash
set -euo pipefail

sign_dir="${RUNNER_TEMP:?}/survival-signing"
if [[ ! -d "$sign_dir" ]]; then exit 0; fi
if [[ -f "$sign_dir/profile-uuid.txt" ]]; then
  uuid="$(cat "$sign_dir/profile-uuid.txt")"
  rm -f "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles/$uuid.mobileprovision"
  rm -f "$HOME/Library/MobileDevice/Provisioning Profiles/$uuid.mobileprovision"
fi
if [[ -f "$sign_dir/original-keychains.txt" ]]; then
  python3 - "$sign_dir/original-keychains.txt" <<'PY'
import pathlib, shlex, subprocess, sys
existing = shlex.split(pathlib.Path(sys.argv[1]).read_text())
subprocess.run(["security", "list-keychains", "-d", "user", "-s", *existing], check=False)
PY
fi
if [[ -f "$sign_dir/signing.keychain-db" ]]; then
  security delete-keychain "$sign_dir/signing.keychain-db" || true
fi
rm -rf "$sign_dir"
