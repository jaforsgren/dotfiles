# dev cheatsheet

Run all lfant .NET apps (big-tusks-services + Sejfa.Internal) via [overmind](https://github.com/DarthSim/overmind), with combined logs in **lnav**. Defined in `.weapp_aliases`.

## Commands

| Command | Action |
|---|---|
| `dev up` / `dev u` | Start all / restart dead processes |
| `dev down` / `dev d` | Stop everything and close tmux |
| `dev reload` / `dev rl` | Apply changed Procfile commands (restarts only those processes) |
| `dev ls` / `dev l` | Process states, health and ports |
| `dev status` / `dev s` | Raw overmind status (PID/state) |
| `dev logs` / `dev lg [process...]` | View all or filtered logs in lnav |
| `dev attach` / `dev a <process>` | Attach to process (restarts if dead) |
| `dev restart` / `dev r <process...>` | Restart the given processes |
| `dev stop` / `dev st <process...>` | Stop the given processes (overmind keeps running) |
| `dev clear` / `dev c` | Clear combined log |
| `dev help` / `dev h` | Show help |
| `dev` | List process names |

**Tab completion:** `dev <TAB>` completes commands. After a command that takes processes (`logs`, `attach`, `restart`, `stop`), `<TAB>` completes process names and service shortcuts.

**Process arguments** take a full name, a unique partial name (`appapi`) or a service shortcut that selects every process of that service. Shortcuts are defined in `DEV_SERVICE_SHORTCUTS`:

| Shortcut | Service |
|---|---|
| `s` | sejfa |
| `i` | insurify |
| `c` | claimdocs |
| `ib` | iibproxy |
| `p` | payments |
| `pe` | persona |
| `w` | whisper |

`dev r s` restarts sejfa-appapi and sejfa-worker; `dev r s i` restarts sejfa and insurify; `dev lg pe` shows persona logs only. `dev st s` stops sejfa; `dev up` (or `dev r s`) starts it again. `attach` needs exactly one process.

**`dev up` is safe to rerun:**
- No session → start everything.
- Overmind stopped → restart it, preserve logs.
- Running → restart only dead processes.
- Procfile changed → show diff; run `dev reload`, or `dev down && dev up` if processes were added or removed.

## tmux & logs

Session: `ta overmind`

- `apps` — overmind (`--any-can-die`; crashes are isolated).
- `logs` — log collector + lnav.
- Detach from process: tmux prefix twice, then `d`.
- Copy text: tmux prefix twice, then `[`. `v` / `V` selects characters / lines, `y` copies to the clipboard.
- Never close a process's window (`prefix x` / `prefix &`) while attached: overmind can't recreate it. The process then shows as `no window` in `dev ls`, `dev a` and `dev r` can't reach it, and only `dev down && dev up` brings it back.

**lnav shortcuts**

| Key / Command | Action |
|---|---|
| `e` / `E` | Next / previous error |
| `w` / `W` | Next / previous warning |
| `V` | Mark / unmark line (same as `m`) |
| `J` / `K` | Mark line and move down / up |
| `M` | Mark all lines from the last mark to here |
| `y` | Copy marked lines to clipboard (same as `c`) |
| `C` | Clear marks |
| `Ctrl-W` | Toggle word wrap (lnav remembers it between restarts); `h` / `l` scroll horizontally when off |
| `G` | End of log / follow |
| `q` or `:q` `Enter` `Enter` | Quit (the first `Enter` only accepts the `:quit` completion) |
| `:set-min-log-level warning` | Hide info/debug |
| `:filter-expr :process = 'persona-grpc'` | Filter process |
| `0`–`7` | Service filter (see below) |

**lnav service filters** (`overmind/lnav/configs/overmind/keymap.json`)

Each key shows only that service's processes (`:filter-expr :process LIKE '<service>-%'`). These replace lnav's default `1`–`7` time jumps. `V` and `y` are bound there too, so they match tmux copy mode.

| Key | Shows |
|---|---|
| `0` | All services (clear filter) |
| `1` | claimdocs |
| `2` | iibproxy |
| `3` | insurify |
| `4` | payments |
| `5` | persona |
| `6` | sejfa |
| `7` | whisper |

Adding a service to `Procfile.lfant`? Add a key for it in `keymap.json` too.

Log format: `<timestamp> <process> | <line>`

## Changing the Procfile

Processes run with `DEVELOPHUB_LOCAL_PACKAGES=false` (set in `overmind/procshell.sh`), so they build against published DevelopHub packages. To build a process against the local `develophub.common` sources, prefix its Procfile command with `DEVELOPHUB_LOCAL_PACKAGES=true` (as `sejfa-appapi` does).

overmind reads `Procfile.lfant` only at start. `dev reload` applies changed commands to the running instance and restarts only the processes whose line changed. It rewrites the per-process script overmind runs from its temp dir (`overmind/reload.sh` explains why that works), so it depends on overmind internals: verified on 2.5.1, and it refuses rather than guessing if a process isn't run from such a script. Adding or removing a process still needs `dev down && dev up`.


