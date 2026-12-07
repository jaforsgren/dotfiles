#!/usr/bin/env bash

set -euo pipefail

# Kept literal (not from lfant.sh): the tmux session listing in .bash_aliases greps for it.
SESSION=overmind
SCRIPT_DIR="$(CDPATH= builtin cd -- "$(dirname "${BASH_SOURCE[0]}")" >/dev/null && builtin pwd)"
OVERMIND_DIR="$(CDPATH= builtin cd -- "${SCRIPT_DIR}/../overmind" >/dev/null && builtin pwd)"
PROCFILE="${OVERMIND_DIR}/Procfile.lfant"
# shellcheck source=../overmind/lfant.sh
source "${OVERMIND_DIR}/lfant.sh"
APP_ROOT="$OVERMIND_LFANT_APP_ROOT"
SOCKET="$OVERMIND_LFANT_SOCKET"
LOG_FILE="$OVERMIND_LFANT_LOG_FILE"
PROCFILE_SNAPSHOT="$OVERMIND_LFANT_PROCFILE_SNAPSHOT"
APPS_WINDOW=apps
LOGS_WINDOW=logs
ECHO_RETRY_SECONDS=2
TRIM_LOG_INTERVAL_SECONDS=300

# Process names to launch, already resolved by `dev up`; none launches every Procfile process.
SELECTED_PROCESSES=("$@")

# -N: overmind would otherwise inject $PORT, but ports come from each app's appsettings.
# --any-can-die: by default one crashing app makes overmind stop all the others.
# -H: run processes through procshell.sh so Procfile lines can use the cd-* aliases.
# -l: launch only the selected processes. The others don't exist for this overmind run, so
#     `dev restart` can't start them later; that needs `dev down && dev up <process...>`.
# `command` skips interactive rm/cp aliases (e.g. rm -i) in the pane's shell.
overmind_start_cmd() {
    local cmd="command rm -f '${SOCKET}' && command cp '${PROCFILE}' '${PROCFILE_SNAPSHOT}' && overmind start -N --any-can-die -H '${OVERMIND_DIR}/procshell.sh' -f '${PROCFILE}' -d '${APP_ROOT}' -s '${SOCKET}'"
    if [[ ${#SELECTED_PROCESSES[@]} -gt 0 ]]; then
        cmd+=" -l '$(IFS=,; echo "${SELECTED_PROCESSES[*]}")'"
    fi
    echo "$cmd"
}
# overmind echo exits when the master isn't up yet or restarts, so keep reattaching.
# stamp-log.pl adds the timestamps lnav needs and strips color codes.
# The trim loop runs as a background job of the same pane, so it dies with the logs window.
ECHO_LOOP_CMD="(while true; do '${OVERMIND_DIR}/trim-log.sh'; sleep ${TRIM_LOG_INTERVAL_SECONDS}; done) & while true; do overmind echo -s '${SOCKET}' 2>/dev/null | '${OVERMIND_DIR}/stamp-log.pl' >> '${LOG_FILE}'; sleep ${ECHO_RETRY_SECONDS}; done"

INFRA_COMPOSE_FILE="${APP_ROOT}/develophub-docker/docker-compose.yml"

# Services with restart "no" are one-shots (e.g. azurite-init) that exit when done, so they
# never count as down.
infra_services_down() {
    local long_running running
    long_running="$(docker compose -f "$INFRA_COMPOSE_FILE" config --format json |
        jq -r '.services | to_entries[] | select(.value.restart != "no") | .key' | sort)"
    running="$(docker compose -f "$INFRA_COMPOSE_FILE" ps --status running --services | sort)"
    comm -23 <(echo "$long_running") <(echo "$running")
}

# The apps crash on start without their emulators and databases, so bring those up first.
# compose is only invoked when something is down: `up` resolves every service's image, even for
# running containers, so a compose file edit (e.g. a new emulator tag) would otherwise pull or
# fail on every dev up. --no-recreate keeps running containers, and their data, as they are.
ensure_infra_running() {
    local down
    if ! docker info >/dev/null 2>&1; then
        echo "Docker is not running, start Docker Desktop and rerun 'dev up'."
        exit 1
    fi
    down="$(infra_services_down)"
    [[ -n "$down" ]] || return 0
    echo "Starting infra that is down: $(tr '\n' ' ' <<<"$down")"
    docker compose -f "$INFRA_COMPOSE_FILE" up -d --no-recreate
}

window_exists() {
    tmux list-windows -t "=${SESSION}" -F '#{window_name}' | grep -qxF "$1"
}

create_logs_window() {
    tmux new-window -d -t "=${SESSION}" -n "$LOGS_WINDOW" -c "$APP_ROOT"
    tmux send-keys -t "=${SESSION}:${LOGS_WINDOW}" "$ECHO_LOOP_CMD" C-m
    tmux split-window -t "=${SESSION}:${LOGS_WINDOW}" -p 90 -c "$APP_ROOT" "'${OVERMIND_LFANT_LNAV_SCRIPT}' '${LOG_FILE}'"
}

# A pane still running the previous overmind (e.g. stuck shutting down) would swallow the
# start command as input, so the apps window is replaced rather than reused. It is inserted
# before the logs window, which always exists by the time this runs.
start_overmind_in_new_apps_window() {
    if window_exists "$APPS_WINDOW"; then
        tmux kill-window -t "=${SESSION}:${APPS_WINDOW}"
    fi
    tmux new-window -d -b -t "=${SESSION}:${LOGS_WINDOW}" -n "$APPS_WINDOW" -c "$APP_ROOT"
    tmux send-keys -t "=${SESSION}:${APPS_WINDOW}" "$(overmind_start_cmd)" C-m
    tmux move-window -r -t "=${SESSION}:"
}

warn_windowless_processes() {
    local windowless
    windowless="$(overmind_lfant_windowless_processes | tr '\n' ' ')"

    if [[ -n "${windowless// /}" ]]; then
        echo "Can't restart ${windowless}- their tmux windows were closed. Run 'dev down && dev up' to bring them back."
    fi
}

restart_dead_processes() {
    local dead
    dead="$(overmind_lfant_dead_processes | tr '\n' ' ')"

    if [[ -z "${dead// /}" ]]; then
        echo "All processes running, nothing to restart"
        return
    fi

    echo "Restarting dead processes: ${dead}"
    # shellcheck disable=SC2086 # word splitting into separate process names is intended
    overmind restart -s "$SOCKET" $dead
}

# Restarting dead processes would silently reuse the commands overmind loaded at start, so a
# changed Procfile needs a full restart instead.
procfile_changed_since_start() {
    if [[ ! -f "$PROCFILE_SNAPSHOT" ]]; then
        echo "No snapshot of the Procfile overmind started with, can't tell if it changed."
        return 0
    fi

    if cmp -s "$PROCFILE" "$PROCFILE_SNAPSHOT"; then
        return 1
    fi

    echo "Procfile changed since overmind started:"
    diff "$PROCFILE_SNAPSHOT" "$PROCFILE" | grep -E '^[<>]' | sed -e 's/^</  running:/' -e 's/^>/  new:    /'
    return 0
}

ensure_infra_running

if ! tmux has-session -t "=${SESSION}" 2>/dev/null; then
    : > "$LOG_FILE"
    tmux new-session -d -s "$SESSION" -n "$APPS_WINDOW" -c "$APP_ROOT"
    tmux send-keys -t "=${SESSION}:${APPS_WINDOW}" "$(overmind_start_cmd)" C-m
    create_logs_window
    tmux select-window -t "=${SESSION}:${LOGS_WINDOW}"

    echo "Started session: ${SESSION}"
    echo "Attach with: tmux attach-session -t \"=${SESSION}\""
    exit 0
fi

# Sessions started before the trim loop existed have no loop in their logs window.
"${OVERMIND_DIR}/trim-log.sh"

if ! window_exists "$LOGS_WINDOW"; then
    echo "Recreating missing ${LOGS_WINDOW} window"
    create_logs_window
fi

if overmind_lfant_is_running; then
    if [[ ${#SELECTED_PROCESSES[@]} -gt 0 ]]; then
        echo "overmind is already running, it can't change which processes it launched. Run 'dev down && dev up ${SELECTED_PROCESSES[*]}'."
        exit 1
    fi
    if procfile_changed_since_start; then
        echo "Not restarting anything. Run 'dev reload' to apply changed commands, or 'dev down && dev up' if processes were added or removed."
        exit 1
    fi
    restart_dead_processes
    warn_windowless_processes
else
    echo "Session ${SESSION} exists but overmind is not running, starting it"
    start_overmind_in_new_apps_window
fi
