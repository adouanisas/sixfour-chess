#!/bin/bash
# Compose a complete native-size App Store set from the validated raw PNGs.

set -euo pipefail
cd "$(dirname "$0")"
source scripts/screenshot_python.sh
exec "$PYTHON" scripts/compose_store_screenshots.py
