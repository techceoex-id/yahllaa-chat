#!/usr/bin/env bash
# Fails if the media provider's name is in anything that ships: text, base64 (decoded), binaries, archives.
# Usage: scripts/check_provider_name.sh [dir]   (dir = package root or an unpacked `dart pub publish` archive)
set -euo pipefail
py=$(command -v python3 || command -v python)
exec "$py" -I "$(dirname "$0")/check_provider_name.py" "$@"
