#!/bin/sh
# Xcode Cloud invokes this hook beside SixFourChess.xcodeproj.
set -eu

project_dir=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
if [ -n "${CI_PRIMARY_REPOSITORY_PATH:-}" ]; then
    project_dir="$CI_PRIMARY_REPOSITORY_PATH/SixFourChess"
fi
project="$project_dir/SixFourChess.xcodeproj/project.pbxproj"
if [ ! -f "$project" ]; then
    echo "Missing project at $project" >&2
    exit 1
fi

xcodebuild -version
for platform in iphoneos iphonesimulator; do
    version=$(xcrun --sdk "$platform" --show-sdk-version)
    echo "$platform SDK $version"
    if [ "${version%%.*}" -lt 27 ]; then
        echo "Select Xcode 27 or later for this workflow." >&2
        exit 1
    fi
done
