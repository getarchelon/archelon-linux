# shellcheck shell=bash
# AI command-line tools that Arch doesn't package, and CommandSlate, installed from their
# vendors into your home (no root). They download in the background while pacman installs
# the system.
# Codex comes from the Arch repos instead (packages/apps.txt), except on ARM.

USER_APP_LOG_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/archelon
declare -A USER_APP_PIDS=()

app_claude() {
  has_cmd claude || [[ -x $HOME/.local/bin/claude ]] && { echo "already installed"; return 0; }
  curl -fsSL https://claude.ai/install.sh | bash
  echo "installed $("$HOME/.local/bin/claude" --version 2>/dev/null | head -1)"
}

app_grok() {
  has_cmd grok || [[ -x $HOME/.grok/bin/grok ]] && { echo "already installed"; return 0; }
  curl -fsSL https://x.ai/cli/install.sh | bash
  echo "installed $("$HOME/.grok/bin/grok" --version 2>/dev/null | head -1)"
}

app_antigravity_cli() {
  has_cmd agy || [[ -x $HOME/.local/bin/agy ]] && { echo "already installed"; return 0; }
  curl -fsSL https://antigravity.google/cli/install.sh | bash
  echo "installed $("$HOME/.local/bin/agy" --version 2>/dev/null | head -1)"
}

# Codex on ARM: Arch Linux ARM doesn't package it (x86_64 gets openai-codex from Arch),
# so OpenAI's own build, from its latest GitHub release.
app_codex() {
  has_cmd codex || [[ -x $HOME/.local/bin/codex ]] && { echo "already installed"; return 0; }
  local tmp
  tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/codex.tar.gz" \
    https://github.com/openai/codex/releases/latest/download/codex-aarch64-unknown-linux-musl.tar.gz
  tar -xzf "$tmp/codex.tar.gz" -C "$tmp"
  install -Dm755 "$tmp/codex-aarch64-unknown-linux-musl" "$HOME/.local/bin/codex"
  rm -rf "$tmp"
  echo "installed $("$HOME/.local/bin/codex" --version 2>/dev/null | head -1)"
}

# CommandSlate, the agentic workspace (x86_64 only: it has no ARM build for Linux), with
# the agents above wired in and Archelon's theme (archelon-commandslate configure).
# Offline (the USB stick) it is left for later: the marker has archelon-session install it
# at the first login that is online.
app_commandslate() {
  local cs=$ARCHELON_ROOT/system/usr/local/bin/archelon-commandslate
  local pending=${XDG_STATE_HOME:-$HOME/.local/state}/archelon/commandslate-pending
  "$cs" install --if-online
  mkdir -p "${pending%/*}"
  if grep -q '^CommandSlate ' <<<"$("$cs" status)"; then rm -f "$pending"; else touch "$pending"; fi
}

user_app_list() {
  USER_APPS=(claude grok antigravity_cli)
  if is_arm; then USER_APPS+=(codex); else USER_APPS+=(commandslate); fi
}

start_user_apps() {
  step "AI tools"
  local a USER_APPS apps
  user_app_list
  apps=("${USER_APPS[@]}")
  if [[ $DRY_RUN = 1 ]]; then
    for a in "${apps[@]}"; do info "[dry-run] would install ${a//_/ } into your home"; done
    return 0
  fi
  mkdir -p "$USER_APP_LOG_DIR"
  for a in "${apps[@]}"; do
    ( set -Eeuo pipefail; "app_$a" ) >"$USER_APP_LOG_DIR/$a.log" 2>&1 </dev/null &
    USER_APP_PIDS[$a]=$!
  done
  if is_arm; then ok "Claude Code, Grok, Antigravity and Codex downloading in the background"
  else ok "Claude Code, Grok, Antigravity and CommandSlate downloading in the background"; fi
}

wait_user_apps() {
  [[ $DRY_RUN = 1 ]] && return 0
  step "AI tools ready"
  local a failed=0 done=() USER_APPS
  user_app_list
  for a in "${USER_APPS[@]}"; do
    [[ -n ${USER_APP_PIDS[$a]:-} ]] || continue
    if wait "${USER_APP_PIDS[$a]}"; then
      log "$a: $(tail -1 "$USER_APP_LOG_DIR/$a.log")"
      done+=("$a")
    else
      warn "${a//_/ } failed; see $USER_APP_LOG_DIR/$a.log"
      failed=1
    fi
  done
  local names=() a2
  for a2 in "${done[@]}"; do
    case $a2 in claude) names+=("Claude Code") ;; grok) names+=("Grok") ;; antigravity_cli) names+=("Antigravity") ;;
      codex) names+=("Codex") ;;
      commandslate)
        if grep -q skipped "$USER_APP_LOG_DIR/commandslate.log"; then info "CommandSlate: installs at your first login that's online"
        else names+=("CommandSlate"); fi ;;
    esac
  done
  is_arm || names+=("Codex")   # x86_64: from the Arch repos
  local joined
  printf -v joined '%s, ' "${names[@]}"
  ok "${joined%, }"
  ((failed)) && warn "re-run ./install.sh to retry the ones that failed"
  return 0
}
