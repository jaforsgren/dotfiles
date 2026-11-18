ALIASES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

# Search loaded aliases by name/definition. Kept separate from the `alias`
# builtin itself: ble.sh calls `alias` on a hot path (syntax highlighting),
# and overriding it as a function there caused a severe interactive slowdown.
als() {
  if [ $# -eq 0 ]; then
    builtin alias
  else
    builtin alias | grep -i -- "$@"
  fi
}

# Copy last command + its output to clipboard (macOS)
cprev() {
  cmd=$(fc -ln -1)
  printf '%s\n%s\n' "$cmd" "$(eval "$cmd" 2>&1)" | pbcopy
}

# yy/yY read the previous command's output straight from tmux scrollback
# (no re-execution, so it's safe for non-idempotent commands). PS1 starts
# with "user@host ", so prompt lines are found by that prefix; the previous
# command/output is whatever sits between the last two prompt lines. We
# anchor on the last *two* prompt matches rather than "drop the last line"
# because ble.sh draws a persistent "-- INSERT --" status line below the
# cursor, so the literal last line of the pane is never the yy/yY invocation.
_tmux_prev_cmd_and_output() {
  local capture total last_n prev_n
  capture=$(tmux capture-pane -p -S -2000)
  total=$(printf '%s\n' "$capture" | grep -n "^${USER}@")
  last_n=$(printf '%s\n' "$total" | tail -1 | cut -d: -f1)
  prev_n=$(printf '%s\n' "$total" | tail -2 | head -1 | cut -d: -f1)
  if [ -z "$last_n" ] || [ "$prev_n" = "$last_n" ]; then
    return 1
  fi
  _YY_CMD=$(printf '%s\n' "$capture" | sed -n "${prev_n}p" | sed -E 's/.*\$ //')
  _YY_OUTPUT=$(printf '%s\n' "$capture" | sed -n "$((prev_n + 1)),$((last_n - 1))p")
}

# Copy just the previous command's output (as printed, not re-run)
yy() {
  if [ -z "$TMUX" ]; then
    echo "yy: requires tmux to read terminal scrollback" >&2
    return 1
  fi
  if ! _tmux_prev_cmd_and_output; then
    echo "yy: couldn't find a previous command in scrollback" >&2
    return 1
  fi
  printf '%s\n' "$_YY_OUTPUT" | pbcopy
}

# Copy the previous command + its output (as printed, not re-run)
yY() {
  if [ -z "$TMUX" ]; then
    echo "yY: requires tmux to read terminal scrollback" >&2
    return 1
  fi
  if ! _tmux_prev_cmd_and_output; then
    echo "yY: couldn't find a previous command in scrollback" >&2
    return 1
  fi
  printf '%s\n%s\n' "$_YY_CMD" "$_YY_OUTPUT" | pbcopy
}

alias yp='pwd | pbcopy'

# Write in a scratch markdown buffer; on :wq the contents land in the clipboard.
# Quitting without writing (:q!) leaves the file empty, so the clipboard is untouched.
# Any args (-i, -a, --resume, ...) are forwarded to clp.
# The prompt is passed as an argument rather than via stdin, because clp -i reads
# follow-up turns from stdin and would hit EOF immediately if it were redirected.
cln() {
  local scratch_dir scratch_file
  scratch_dir=$(mktemp -d "${TMPDIR:-/tmp}/yn.XXXXXX") || return 1
  scratch_file="$scratch_dir/scratch.md"
  nvim "$scratch_file"
  if [ -s "$scratch_file" ]; then
    clp "$@" "$(<"$scratch_file")"
    echo "cln: copied to clp"
  fi
  rm -rf -- "$scratch_dir"
}

alias clr='clp -a "ok, review the current branch against main , like a pr . organise it in file paths -> line numbers. write to a markdown ./diff-report.md in swedish. short senances. lots of whitespace"'

# Misc setup stuff
# ---------------------------------------------
alias pipenv='python3.6 -m pipenv'
alias update='source ~/.bashrc'
alias bashrc="cd-notes &&  nvim ./setup/.bashrc ./setup/.bash_aliases"
alias nvimconf="cd ~/.config/nvim && nvim"
alias cd-nvim="cd ~/.config/nvim/"
alias cbashrc="cat ~/.bashrc"
alias reload="source ~/.bashrc && tmux source-file ~/.tmux.conf"
DOTFILES_DOCS_DIR="$DEVDIR/dotfiles/docs"
alias thelp="glow $DOTFILES_DOCS_DIR/tmux.md"
alias nhelp="glow $DOTFILES_DOCS_DIR/nvim.md"
alias ahelp="glow $DOTFILES_DOCS_DIR/azurite.md"
alias chelp="glow $DOTFILES_DOCS_DIR/clp.md"

# Bare `help` lists the *help aliases and renders every doc in docs/.
# Any args fall through to the bash builtin, because ble.sh calls `help <name>`
# internally and `help cd` etc. must keep working.
help() {
  if (($#)); then
    builtin help "$@"
    return
  fi

  local help_aliases doc
  help_aliases=$(alias | sed -nE "s|^alias ([a-z]+help)='glow $DOTFILES_DOCS_DIR/(.+)'$|  \1  ->  \2|p")
  {
    printf '# Help aliases\n\n```\n%s\n```\n\n' "$help_aliases"
    for doc in "$DOTFILES_DOCS_DIR"/*.md; do
      cat "$doc"
      printf '\n\n---\n\n'
    done
  } | glow -p -
}

# Point the az CLI at local Azurite for this shell (see docs/azurite.md)
alias azconn='export AZURE_STORAGE_CONNECTION_STRING="$AZURITE_CONNECTION_STRING" && echo "az CLI connected to local Azurite (devstoreaccount1)"'
alias openwebui="docker run -d -p 3000:8080 --add-host=host.docker.internal:host-gateway -v open-webui:/app/backend/data --name open-webui --restart always ghcr.io/open-webui/open-webui:main"

# some more ls aliases
alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'
alias rm='rm -i'
alias cp='cp'
alias mv='mv'

# # -> Prevents accidentally clobbering files.
alias mkdir='mkdir -p'

alias h='history'
alias j='jobs -l'
alias which='type -a'

alias homebrew="/opt/homebrew"

# AI aliases
# ---------------------------------------------

alias qwen='aider --model ollama_chat/qwen2.5-coder:7b'
alias sonnet='aider --model openai/claude-3.7-sonnet'

# git aliases
# ---------------------------------------------

alias gut='git'
alias got='git'
alias lg=log_git
alias gd="git diff -w -- ':!*json' ':!yarn.lock'"
alias st="git status"
alias diff=difffunc
alias difflog="git diff -G '.*(console\.log|Log(Trace|Debug|Information|Warning|Error|Critical)).*'"
alias diffcom="git diff -G '^\s*(//|/\*|\*|\*/)'"
alias br="git br"

alias rebasei="git rebase -i HEAD~"
alias gitconsole="git diff --name-only | xargs -I {} grep -Hn 'console.log' {}"
alias consolelogs="gitconsole"

alias cm="git commit"
alias pull="git pull && lg"
alias bm="merged_branches"
alias brm="bdm"
alias rebased="git pull --rebase origin develop"
alias rbd="rebased"
alias rebasem="git pull --rebase origin main"
alias rbm="rebasem"

alias gsl="git stash list"
alias github='open "$(git remote get-url origin 2>/dev/null | sed -E '\''s/git@github.com:(.*)\.git/https:\/\/github.com\/\1/; s/\.git$//'\'' )"'
alias ghb=github

# rebase interactive against all comits in branch (agains develop)
alias rbdi='git rebase -i $(git merge-base HEAD $(git for-each-ref --format="%(upstream:short)" "$(git symbolic-ref -q HEAD)" || echo origin/develop))'

# alias cm='git commit -m'

alias ghpr='gh pr view && gh api repos/$(gh repo view --json owner,name --jq ".owner.login + \"/\" + .name")/pulls/$(gh pr view --json number --jq .number)/comments --paginate --jq ".[] | {path: .path, line: .line, author: .user.login, body: .body}"'
alias pr='git remote get-url origin | \
sed -E "s#git@ssh.dev.azure.com:v3/([^/]+)/([^/]+)/(.+)#https://dev.azure.com/\1/\2/_git/\3/pullrequests?_a=mine#" | \
xargs open'

# cd aliases
# --------------------------------------------
alias cd-dev='cd ~/DEV/'
alias cd-notes='cd $HOME/DEV/weapp-notes'
alias cd-kanban='cd-notes && cd kanban'
alias notes="cd-notes && glow"
alias ..="cd .."
alias cd-p="cd-dev && cd PERSONAL"
alias cd-n="cd-dev && cd personal-notes"
alias cd-dot="cd-dev && cd dotfiles"
alias cd-d=cd-dot

# notes sync
# --------------------------------------------
NOTES_REPOS=("$HOME/DEV/weapp-notes" "$HOME/DEV/personal-notes")
NOTES_LINK_SCRIPTS=("$HOME/DEV/weapp-notes/link-lfant-docs.sh" "$HOME/DEV/personal-notes/link-personal-docs.sh")
NOTES_STASH_MESSAGE="push-notes autostash"

sync_notes() {
  local script
  for script in "${NOTES_LINK_SCRIPTS[@]}"; do
    if [[ ! -x "$script" ]]; then
      echo "sync-notes: skipping $script (missing or not executable)" >&2
      continue
    fi
    echo "sync-notes: running $script"
    "$script" || echo "sync-notes: $script failed" >&2
  done
}

_push_notes_repo() {
  local repo="$1"
  local stashed=false

  if [[ -n "$(git -C "$repo" status --porcelain)" ]]; then
    git -C "$repo" stash push --include-untracked -m "$NOTES_STASH_MESSAGE" || return 1
    stashed=true
  fi

  if ! git -C "$repo" pull; then
    echo "push-notes: pull failed in $repo" >&2
    $stashed && git -C "$repo" stash pop
    return 1
  fi

  if $stashed; then
    # Drop only on a clean apply so conflicting changes stay recoverable in the stash
    if ! git -C "$repo" stash apply; then
      echo "push-notes: stash apply conflicted in $repo, resolve manually (stash kept)" >&2
      return 1
    fi
    git -C "$repo" stash drop
  fi

  git -C "$repo" add --all
  if ! git -C "$repo" diff --cached --quiet; then
    git -C "$repo" commit -m "docs: notes_update $(date '+%Y-%m-%d %H:%M')" || return 1
  fi

  git -C "$repo" push
}

push_notes() {
  local repo
  for repo in "${NOTES_REPOS[@]}"; do
    echo "push-notes: $repo"
    _push_notes_repo "$repo" || echo "push-notes: failed for $repo" >&2
  done
}

alias sync-notes=sync_notes
alias syncnotes=sync_notes
alias push-notes=push_notes
alias pushnotes=push_notes

# docker / k8s stuff
# --------------------------------------------

alias dcb="docker compose build"
alias dcu="docker compose up -d"
alias dcd="docker compose down"

alias cd-docker-conf="cd ~/Library/Containers/com.docker.docker/"
alias cd-docekr-conf-user="cd ~/.docker"

alias dc="docker compose"

alias k9sconf="nvim $HOME/Library/Application Support/k9s/config.yml"

alias kubetest="az aks get-credentials --resource-group rg-upplysa-test --name aks-upplysa-test"
alias kubedev="az aks get-credentials --resource-group rg-upplysa-dev --name aks-upplysa-dev"

alias get-ctx="kubectl config get-contexts"
alias contestdocker="kubectl config use-context docker-desktop"
alias contestUpplysa="kubectl config use-context aks-upplysa-dev"
alias contestUpplysatest="kubectl config use-context aks-upplysa-test"
alias upplysa-dev="kubedev && contestUpplysa"
alias upplysa-test="kubetest && contestUpplysatest"

alias resetDocker="sudo pkill -f docker && sudo rm -rf ~/Library/Group\ Containers/group.com.docker && sudo rm -rf ~/Library/Containers/com.docker.* && rm -rf $HOME/.docker && rm -rf Library/Application\ Support/Docker\ Desktop"

# npm
# --------------------------------------------
alias nrd="npm run dev"
alias nrb="npm run build"
alias ni="npm install"
alias nu="npm uninstall"
alias nr="npm run"
alias nrp="npm run prisma:studio"
alias cdk="yarn cdk"

# AWS
# --------------------------------------------

alias cf='aws cloudformation'
alias awsgetDB="aws rds describe-db-instances --query \"DBInstances[*].{DBInstance:DBInstanceIdentifier,Endpoint:Endpoint.Address,Port:Endpoint.Port}\" --output table"
alias getstack="cf describe-stacks --stack-name"

# tmux
# --------------------------------------------

unalias tls 2>/dev/null

tls() {
  local current
  current="$(tmux list-sessions -F '#{session_name}' 2>/dev/null)"

  tmux list-sessions -F '#{session_id}: #{session_name}' 2>/dev/null

  echo "--- restorable (not running) ---"

  local script assignment
  for script in "${ALIASES_DIR}"/tmux-sessions/start-*.sh; do
    [[ -e "$script" ]] || continue
    [[ "$(basename -- "$script")" == "start-all.sh" ]] && continue

    local SESSION=""
    assignment="$(grep -m1 '^SESSION=' "$script")"
    eval "$assignment"

    if [[ -n "$SESSION" ]] && ! grep -qxF "$SESSION" <<<"$current"; then
      echo "$SESSION"
    fi
  done
}

alias tn="tmux new -s"

ta() {
  if [ $# -eq 0 ]; then
    tmux attach
  elif [[ "$1" =~ ^[0-9]+$ ]]; then
    tmux attach -t "\$$1"
  else
    local session="$1"
    local start_script="${ALIASES_DIR}/tmux-sessions/start-${session}.sh"

    if ! tmux has-session -t "=${session}" 2>/dev/null && [ -x "$start_script" ]; then
      "$start_script"
    fi

    tmux attach -t "$session"
  fi
}

# Attach by session ID or name
taid() {
  tmux attach -t "$1"
}

# Switch to a session from inside tmux
ts() {
  tmux switch-client -t "$1"
}

# Kill a session by ID or name
tkill() {
  tmux kill-session -t "$1"
}

alias t-save="${ALIASES_DIR}/save-tmux-sessions.sh"
alias tsave="t-save"
alias t-restore="${ALIASES_DIR}/tmux-sessions/start-all.sh"
alias tres="t-restore"
alias trestore="tres"

# Runs the start script every time (creates the session if missing, or checks
# each pane and starts dotnet in any that are idle) before attaching.
alias grpc="${ALIASES_DIR}/tmux-sessions/start-bigtuskgrpc.sh && tmux attach -t bigtuskgrpc"
alias worker="${ALIASES_DIR}/tmux-sessions/start-bigtuskworkers.sh && tmux attach -t bigtuskworkers"
alias workers="worker"

# Misc weird stuff
# --------------------------------------------

alias godot='/Applications/Godot_mono.app/Contents/MacOS/Godot'

alias startsshagent='eval "$(ssh-agent -s)"' # start sshagent i bg

alias teamsclear="rm -rf ~/Library/Containers/com.microsoft.teams2 && rm -rf ~/Library/Group Containers/UBF8T346G9.com.microsoft.teams && rm -rf ~/Library/Containers/com.microsoft.teams2.notificationcenter && rm -rf ~/Library/Application\ Support/Microsoft/Teams && rm -rf ~/Library/Application\ Support/Teams"

alias pyclear="find . \( -name '__pycache__' -or -name '*.pyc' \) -delete"

alias codi="code-insiders"

alias cl='claude'
alias cla='claude --allowedTools "mcp__azure-devops__*" -p'
alias oc='opencode'

# OpenCode OCR aliases
# Automatically quote the prompt for 'oc run --auto' and 'oc run --auto --continue'
ocr() {
  oc run --auto "$*"
}

ocrc() {
  oc run --auto --continue "$*"
}

alias occ="ocrc"

# Open a .thmp.md file in nvim, then pipe content to oc prompt --auto on save/exit
ocv() {
  local file="${1:-$(date +%Y%m%d_%H%M%S).thmp.md}"
  nvim "$file"
  cat "$file" | oc prompt --auto
  rm "$file"
}

# Swedish personnummer: append Luhn control digit to YYMMDDNNN or YYYYMMDDNNN, prints and copies YYYYMMDDNNNC
# Luhn is computed over the 10-digit form only (century excluded)
ssn() {
  local digits="${1//[^0-9]/}"
  local short_length=9 long_length=11
  local short

  case ${#digits} in
    "$short_length")
      local yy=${digits:0:2} current_yy century
      current_yy=$(date +%y)
      century=$(( 10#$yy > 10#$current_yy ? 19 : 20 ))
      short=$digits
      digits="$century$digits"
      ;;
    "$long_length")
      short=${digits:2}
      ;;
    *)
      echo "usage: ssn <YYMMDDNNN|YYYYMMDDNNN> (got ${#digits} digits)" >&2
      return 1
      ;;
  esac

  local sum=0 i product
  for (( i = 0; i < short_length; i++ )); do
    product=$(( ${short:i:1} * (i % 2 == 0 ? 2 : 1) ))
    sum=$(( sum + product / 10 + product % 10 ))
  done

  local result="$digits$(( (10 - sum % 10) % 10 ))"
  printf '%s' "$result" | pbcopy
  echo "$result"
}

alias lgtm='/Users/johanforsgren/DEV/PERSONAL/LGTMFaster/lgtmfaster'
alias postoffice='/Users/johanforsgren/DEV/PERSONAL/postOffice/postOffice'
alias po='postoffice'
alias cmdban='/Users/johanforsgren/DEV/PERSONAL/cmdban/cmdban'
alias kanban='cmdban'
alias ban='cmdban'
alias dotnet9="/opt/homebrew/opt/dotnet@9/libexec/dotnet"
alias dtest="dotnet build && dotnet test --no-build"
alias drun="dotnet run --launch-profile http"

alias rider='open -a "Rider" .'
alias rec='/Users/johanforsgren/DEV/dotfiles/scripts/rec.sh'

source $HOME/DEV/dotfiles/.weapp_aliases

echo "Aliases loaded..."
