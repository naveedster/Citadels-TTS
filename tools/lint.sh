#!/usr/bin/env bash
# Lint Citadels TTS Global.lua. Requires python3; uses luac5.2 when available.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec python3 "$ROOT/tools/lint.py" --root "$ROOT" "$@"
