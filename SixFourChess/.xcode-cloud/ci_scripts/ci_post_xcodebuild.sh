#!/bin/sh
# Keep existing local invocations working after moving the hooks beside the project.
exec "$(dirname "$0")/../../ci_scripts/$(basename "$0")" "$@"
