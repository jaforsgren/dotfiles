#!/usr/bin/env bash
# Applies changed Procfile commands to the running overmind without restarting everything.
#
# overmind has no reload: it reads the Procfile once, at start, and writes each process's command to
# a script in its temp dir, which the process's tmux pane runs. `overmind restart` reruns that script
# file (verified on overmind 2.5.1), so rewriting it and restarting the process applies the new
# command. That is overmind internals, not API: if a newer overmind stops running a script file, the
# pane start command check below fails instead of the reload silently doing nothing.
#
# Adding or removing a process still needs `dev down && dev up`: overmind fixes the process list and
# their tmux windows at start.

set -euo pipefail

OVERMIND_DIR="$(CDPATH= builtin cd -- "$(dirname "${BASH_SOURCE[0]}")" >/dev/null && builtin pwd)"
PROCFILE="${OVERMIND_DIR}/Procfile.lfant"
FULL_RESTART_REMEDY="Run: dev down && dev up"

# shellcheck source=lfant.sh
source "${OVERMIND_DIR}/lfant.sh"

fail() {
  echo "dev reload: $*" >&2
  exit 1
}

# overmind runs its processes on a private tmux server whose socket name only the master knows.
# Stale servers from earlier overmind runs can outlive their master, so pick the one it spawned.
running_tmux_socket_name() {
  local master_pids master_pid socket_name
  master_pids="$(pgrep -f "overmind start .*-s ${OVERMIND_LFANT_SOCKET}")" ||
    fail "can't find the overmind master process"
  [[ "$(grep -c . <<<"$master_pids")" -eq 1 ]] || fail "several overmind masters are running: $(tr "\n" " " <<<"$master_pids")"
  master_pid="$master_pids"

  socket_name="$(ps -axo ppid=,command= |
    awk -v pid="$master_pid" '$1 == pid && $2 == "tmux" && $3 == "-C" && $4 == "-L" { print $5; exit }')"
  [[ -n "$socket_name" ]] || fail "can't find the tmux server of overmind (pid ${master_pid})"
  echo "$socket_name"
}

process_script() {
  local socket_name="$1" process="$2" script
  script="$(tmux -L "$socket_name" list-panes -a -F '#{window_name} #{pane_start_command}' |
    awk -v name="$process" '$1 == name { print $2; exit }')"
  [[ -f "$script" && "$(basename "$script")" == "$process" ]] ||
    fail "${process} isn't run from an overmind script file (pane runs '${script}'), can't reload it. ${FULL_RESTART_REMEDY}"
  echo "$script"
}

# Keeps overmind's header (shebang, PS export) and replaces the command, the script's last line.
rewrite_script() {
  local script="$1" command="$2" header
  header="$(sed '$d' "$script")"
  printf '%s\n%s\n' "$header" "$command" >"$script"
}

overmind_lfant_is_running || fail "overmind is not running (start it with: dev up)"
[[ -f "$OVERMIND_LFANT_PROCFILE_SNAPSHOT" ]] ||
  fail "no snapshot of the Procfile overmind started with, can't tell what changed. ${FULL_RESTART_REMEDY}"

running_processes="$(overmind_lfant_procfile_processes "$OVERMIND_LFANT_PROCFILE_SNAPSHOT" | sort)"
procfile_processes="$(overmind_lfant_procfile_processes "$PROCFILE" | sort)"
if [[ "$running_processes" != "$procfile_processes" ]]; then
  echo "dev reload: processes were added or removed, overmind can't pick that up while running:" >&2
  diff <(echo "$running_processes") <(echo "$procfile_processes") | grep -E '^[<>]' |
    sed -e 's/^</  removed:/' -e 's/^>/  added:  /' >&2
  fail "$FULL_RESTART_REMEDY"
fi

# `dev up <process...>` launches a subset; the rest have no overmind script to rewrite and will
# read the new Procfile on the next `dev up` anyway.
launched_processes="$(overmind_lfant_statuses | cut -d' ' -f1)"
changed=()
while read -r process; do
  if [[ "$(overmind_lfant_procfile_command "$OVERMIND_LFANT_PROCFILE_SNAPSHOT" "$process")" != \
    "$(overmind_lfant_procfile_command "$PROCFILE" "$process")" ]]; then
    if grep -qxF "$process" <<<"$launched_processes"; then
      changed+=("$process")
    else
      echo "dev reload: ${process} changed but isn't launched, nothing to restart"
    fi
  fi
done <<<"$procfile_processes"

if [[ ${#changed[@]} -eq 0 ]]; then
  cp "$PROCFILE" "$OVERMIND_LFANT_PROCFILE_SNAPSHOT"
  echo "dev reload: no launched process changed, nothing to reload"
  exit 0
fi

windowless="$(overmind_lfant_windowless_processes)"
for process in "${changed[@]}"; do
  ! grep -qxF "$process" <<<"$windowless" ||
    fail "${process}: its tmux window was closed, overmind can't restart it. ${FULL_RESTART_REMEDY}"
done

# Every script is located before any is touched, so a failure leaves the running setup as it was.
socket_name="$(running_tmux_socket_name)"
scripts=()
for process in "${changed[@]}"; do
  scripts+=("$(process_script "$socket_name" "$process")")
done

for i in "${!changed[@]}"; do
  echo "dev reload: ${changed[$i]}: $(overmind_lfant_procfile_command "$PROCFILE" "${changed[$i]}")"
  rewrite_script "${scripts[$i]}" "$(overmind_lfant_procfile_command "$PROCFILE" "${changed[$i]}")"
done

overmind restart -s "$OVERMIND_LFANT_SOCKET" "${changed[@]}"
cp "$PROCFILE" "$OVERMIND_LFANT_PROCFILE_SNAPSHOT"
echo "dev reload: restarted ${changed[*]}"
