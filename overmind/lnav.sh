#!/usr/bin/env bash
# Runs lnav with the overmind_log format and key bindings. Arguments are passed on to lnav.
#
# Keys 1-9 filter the log to one service each, in alphabetical order, and 0 clears the filter.
# They are generated from the Procfile on every start, so adding a service needs no keymap edit.

set -euo pipefail

OVERMIND_DIR="$(CDPATH= builtin cd -- "$(dirname "${BASH_SOURCE[0]}")" >/dev/null && builtin pwd)"
PROCFILE="${OVERMIND_DIR}/Procfile.lfant"
# Format and the keys that don't depend on the Procfile (formats/overmind, configs/overmind).
STATIC_CONFIG_DIR="${OVERMIND_DIR}/lnav"
GENERATED_CONFIG_DIR=/tmp/overmind-lfant-lnav
GENERATED_KEYMAP="${GENERATED_CONFIG_DIR}/configs/overmind-services/keymap.json"
CLEAR_FILTER_KEY=0
MAX_SERVICE_KEYS=9

# shellcheck source=lfant.sh
source "${OVERMIND_DIR}/lfant.sh"

# lnav names keys by their hex code: "x31" is "1".
key_name() {
  printf 'x%x' "'$1"
}

write_service_keymap() {
  local services service_count key=1 service bindings
  services="$(overmind_lfant_procfile_services "$PROCFILE")"
  service_count="$(grep -c . <<<"$services")"
  if [[ "$service_count" -gt "$MAX_SERVICE_KEYS" ]]; then
    echo "lnav.sh: ${service_count} services but only keys 1-${MAX_SERVICE_KEYS}, the rest get no filter key" >&2
  fi

  bindings="$(jq -n --arg key "$(key_name "$CLEAR_FILTER_KEY")" '{($key): {command: ":clear-filter-expr"}}')"
  while read -r service && [[ "$key" -le "$MAX_SERVICE_KEYS" ]]; do
    bindings="$(jq --arg key "$(key_name "$key")" --arg service "$service" \
      '. + {($key): {command: ":filter-expr :process LIKE '\''\($service)-%'\''"}}' <<<"$bindings")"
    key=$((key + 1))
  done <<<"$services"

  mkdir -p "$(dirname "$GENERATED_KEYMAP")"
  jq '{"ui": {"keymap-defs": {"default": .}}}' <<<"$bindings" >"$GENERATED_KEYMAP"
}

write_service_keymap
exec lnav -I "$STATIC_CONFIG_DIR" -I "$GENERATED_CONFIG_DIR" "$@"
