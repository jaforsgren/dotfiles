# Shared by tmux-sessions/start-overmind.sh and the `dev` helper in .weapp_aliases.
OVERMIND_LFANT_SESSION=overmind
OVERMIND_LFANT_APP_ROOT="${HOME}/DEV/lfant"
OVERMIND_LFANT_SOCKET=/tmp/overmind-lfant.sock
OVERMIND_LFANT_LOG_FILE=/tmp/overmind-lfant.log
# Copy of the Procfile taken when overmind starts: overmind never re-reads the Procfile, so this
# is what the running instance actually uses.
OVERMIND_LFANT_PROCFILE_SNAPSHOT=/tmp/overmind-lfant.Procfile
# Sourced into interactive shells too, where cd may be wrapped or CDPATH set and print extra output.
OVERMIND_LFANT_DOTFILES_DIR="$(CDPATH= builtin cd -- "$(dirname "${BASH_SOURCE[0]}")/.." >/dev/null && builtin pwd)"
OVERMIND_LFANT_LNAV_SCRIPT="${OVERMIND_LFANT_DOTFILES_DIR}/overmind/lnav.sh"

# Procfile lines use the cd-* aliases, which non-interactive shells don't have by default.
overmind_lfant_load_aliases() {
  shopt -s expand_aliases
  # .bash_aliases echoes progress lines, which would otherwise land in every process's log.
  source "${OVERMIND_LFANT_DOTFILES_DIR}/.bash_aliases" >/dev/null 2>&1
}

# Asks overmind itself instead of testing for the socket file: a crashed overmind leaves a stale socket behind.
overmind_lfant_is_running() {
  overmind status -s "$OVERMIND_LFANT_SOCKET" >/dev/null 2>&1
}

# Prints "<process> <state>" per line, without the header.
overmind_lfant_statuses() {
  overmind status -s "$OVERMIND_LFANT_SOCKET" 2>/dev/null | awk 'NR > 1 { print $1, $NF }'
}

overmind_lfant_dead_processes() {
  overmind_lfant_statuses | awk '$2 == "dead" { print $1 }'
}

OVERMIND_LFANT_WINDOWLESS_PID=0
# Closing a process's tmux window (e.g. prefix+x while attached) is unrecoverable for overmind:
# it keeps reporting "running" with PID 0, restart is a no-op and connect fails with
# "can't find window". Only a full `dev down && dev up` brings the process back.
overmind_lfant_windowless_processes() {
  overmind status -s "$OVERMIND_LFANT_SOCKET" 2>/dev/null |
    awk -v pid="$OVERMIND_LFANT_WINDOWLESS_PID" 'NR > 1 && $2 == pid && $NF == "running" { print $1 }'
}

# Procfile lines are "<process>: <command>".
overmind_lfant_procfile_processes() {
  cut -d: -f1 "$1"
}

# Process names are "<service>-<role>"; prints each service once, sorted.
overmind_lfant_procfile_services() {
  overmind_lfant_procfile_processes "$1" | cut -d- -f1 | sort -u
}

overmind_lfant_procfile_command() {
  sed -n "s/^${2}: //p" "$1"
}
