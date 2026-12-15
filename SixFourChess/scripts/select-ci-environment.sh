#!/bin/bash
# Write assignments for GITHUB_ENV on stdout, diagnostics on stderr.
set -euo pipefail

minimum=27
has_sdk=false

for candidate in "${DEVELOPER_DIR:-}" /Applications/Xcode*.app/Contents/Developer; do
  [[ -d "$candidate" ]] || continue
  export DEVELOPER_DIR="$candidate"
  xcode=$(xcodebuild -version | awk '$1 == "Xcode" {print $2}') || continue
  [[ ${xcode%%.*} =~ ^[0-9]+$ && ${xcode%%.*} -ge $minimum ]] || continue
  ios=$(xcrun --sdk iphoneos --show-sdk-version) || continue
  simulator=$(xcrun --sdk iphonesimulator --show-sdk-version) || continue
  echo "$candidate — Xcode $xcode, iOS SDK $ios, Simulator SDK $simulator" >&2
  [[ ${ios%%.*} -ge $minimum && ${simulator%%.*} -ge $minimum ]] || continue
  has_sdk=true
  if [[ "${1:-}" == "--toolchain-only" ]]; then
    printf 'DEVELOPER_DIR=%s\n' "$DEVELOPER_DIR"
    exit 0
  fi
  command -v jq >/dev/null || { echo "jq is required to read simctl output." >&2; exit 1; }

  # Filter devices before picking the latest runtime so iPad-only runtimes are skipped.
  device=$(xcrun simctl list devices available -j | jq -er --argjson min "$minimum" '
    [.devices | to_entries[]
     | select(.key | test("[.]iOS-[0-9]+(-[0-9]+)*$"))
     | (.key | split("iOS-")[1] | split("-") | map(tonumber)) as $version
     | select($version[0] >= $min)
     | .value[]
     | select(.isAvailable and (.state == "Shutdown" or .state == "Booted"))
     | select(.deviceTypeIdentifier | contains(".iPhone-"))
     | {version: $version, name, udid}]
    | max_by(.version) // empty
    | [.udid, .name, (.version | join("."))] | @tsv
  ') || continue

  IFS=$'\t' read -r udid name runtime <<< "$device"
  echo "Using $name on iOS $runtime ($udid)" >&2
  printf 'DEVELOPER_DIR=%s\nSIMULATOR_UDID=%s\n' "$DEVELOPER_DIR" "$udid"
  exit 0
done

if [[ "$has_sdk" == true ]]; then
  echo "No available iPhone simulator with an iOS $minimum+ runtime was found." >&2
else
  echo "Xcode $minimum+ with iOS and iOS Simulator SDKs $minimum+ is required." >&2
fi
exit 1
