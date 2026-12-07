#!/usr/bin/env bash
# Keeps the combined overmind log from growing without bound: once it passes MAX_BYTES, only the
# last KEEP_LINES lines are kept.
#
# The file is rewritten in place rather than replaced, so the collector's `>>` and lnav keep
# their open handle on it. Lines appended between the tail and the rewrite are lost; at one
# trim per interval that is an acceptable gap.

set -euo pipefail

OVERMIND_DIR="$(CDPATH= builtin cd -- "$(dirname "${BASH_SOURCE[0]}")" >/dev/null && builtin pwd)"
MAX_BYTES=$((50 * 1024 * 1024))
KEEP_LINES=50000

# shellcheck source=lfant.sh
source "${OVERMIND_DIR}/lfant.sh"

[[ -f "$OVERMIND_LFANT_LOG_FILE" ]] || exit 0
[[ "$(stat -f %z "$OVERMIND_LFANT_LOG_FILE")" -gt "$MAX_BYTES" ]] || exit 0

kept="$(mktemp)"
trap 'command rm -f "$kept"' EXIT
tail -n "$KEEP_LINES" "$OVERMIND_LFANT_LOG_FILE" >"$kept"
cat "$kept" >"$OVERMIND_LFANT_LOG_FILE"
