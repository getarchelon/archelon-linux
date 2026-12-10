# shellcheck shell=bash
# Your part of CommandSlate coming with Archelon (the system part: the migration before):
#   - installed already: set up for Archelon (the theme following archelon-theme, the
#     agents, ~/Developer; settings you changed in CommandSlate are kept)
#   - not installed, on x86_64, with Archelon's AI tools: installed in the background at
#     your next login (archelon-session), so this update doesn't wait on a 150 MB download

cs=$ARCHELON_ROOT/system/usr/local/bin/archelon-commandslate
[[ -x $cs ]] || exit 0
pending=${XDG_STATE_HOME:-$HOME/.local/state}/archelon/commandslate-pending

if grep -q '^CommandSlate ' <<<"$("$cs" status 2>/dev/null)"; then
  "$cs" configure >/dev/null 2>&1 || warn "CommandSlate: couldn't set it up; run archelon-commandslate configure"
  info "CommandSlate: Archelon's theme, agents and ~/Developer"
elif [[ $(uname -m) = x86_64 ]] && { has_cmd claude || has_cmd codex || has_cmd grok || has_cmd agy \
    || [[ -x $HOME/.local/bin/claude || -x $HOME/.grok/bin/grok || -x $HOME/.local/bin/agy ]]; }; then
  mkdir -p "${pending%/*}" && : > "$pending"
  info "CommandSlate: installs at your next login (archelon-commandslate install to do it now)"
fi
exit 0
