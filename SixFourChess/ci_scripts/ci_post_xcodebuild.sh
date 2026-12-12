#!/bin/sh
set -eu

report() {
    echo 'SixFour build report'
    echo "Action: ${CI_XCODEBUILD_ACTION:-unknown}"
    echo "Commit: ${CI_COMMIT:-unknown}"
    echo "Exit code: ${CI_XCODEBUILD_EXIT_CODE:-unknown}"
    xcodebuild -version
}

if [ -n "${CI_DERIVED_DATA_PATH:-}" ] && [ -d "$CI_DERIVED_DATA_PATH" ]; then
    report > "$CI_DERIVED_DATA_PATH/build_report.txt"
    cat "$CI_DERIVED_DATA_PATH/build_report.txt"
else
    report
fi
