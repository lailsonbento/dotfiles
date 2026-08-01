# If not running interactively, don't do anything (leave this at the top of this file)
[[ $- != *i* ]] && return

# All the default Omarchy aliases and functions
# (don't mess with these directly, just overwrite them here!)
[[ -r /usr/share/omarchy/default/bash/env-bootstrap ]] && source /usr/share/omarchy/default/bash/env-bootstrap
source "$OMARCHY_PATH/default/bash/rc"

# Add your own exports, aliases, and functions here.
eval "$(mise activate bash)"

# Reuse one SSH agent across terminal sessions without sourcing an executable env file.
SSH_AGENT_SOCKET="$HOME/.ssh/agent.sock"
SSH_AGENT_LOCK="$HOME/.ssh/agent.lock"
exec {SSH_AGENT_LOCK_FD}>"$SSH_AGENT_LOCK"
flock "$SSH_AGENT_LOCK_FD"

export SSH_AUTH_SOCK="$SSH_AGENT_SOCKET"
SSH_ADD_STATUS=2
if [[ -S "$SSH_AGENT_SOCKET" ]]; then
  ssh-add -l >/dev/null 2>&1 || SSH_ADD_STATUS=$?
fi
if [[ "$SSH_ADD_STATUS" -eq 2 ]]; then
  rm -f "$SSH_AGENT_SOCKET"
  eval "$(ssh-agent -a "$SSH_AGENT_SOCKET" -s)"
fi

SSH_KEY="$HOME/.ssh/id_ed25519"
if [[ -r "$SSH_KEY" && -r "$SSH_KEY.pub" ]]; then
  SSH_PUBLIC_KEY=$(cut -d' ' -f1-2 "$SSH_KEY.pub")
  if ! ssh-add -L 2>/dev/null | awk '{print $1 " " $2}' | grep -Fqx "$SSH_PUBLIC_KEY"; then
    env -u SSH_ASKPASS -u SSH_ASKPASS_REQUIRE ssh-add "$SSH_KEY"
  fi
fi

flock -u "$SSH_AGENT_LOCK_FD"
exec {SSH_AGENT_LOCK_FD}>&-
unset SSH_AGENT_SOCKET SSH_AGENT_LOCK SSH_AGENT_LOCK_FD SSH_ADD_STATUS SSH_KEY SSH_PUBLIC_KEY
