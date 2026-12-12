# Provides an ssh-agent to every shell.
#
# In order: cm's per-session agent link, Rex's per-terminal agent socket, an agent forwarded into an ssh session, 1Password's, any other inherited agent that
# answers, or one agent on a fixed socket shared by every shell. A forwarded agent stays tied to its
# own connection, so two machines connected to the same host never fight over one. 1Password's beats
# launchd's on macOS, which would otherwise always be inherited.

if (( ! $+commands[ssh-agent] )); then
  return 1
fi

# Probe rather than stat: a socket file outlives the agent that bound it. Connecting is the probe:
# `ssh-add -l` exits 2 only when it cannot connect, and it took 47ms against 1Password's agent where
# zsocket takes 0.3ms, with the same answer for a live, a dead and a missing socket.
_ssh_agent_alive() {
  [[ -S "$1" ]] || return 1
  if zmodload zsh/net/socket 2> /dev/null; then
    zsocket "$1" 2> /dev/null || return 1
    exec {REPLY}>&-
    return 0
  fi
  SSH_AUTH_SOCK="$1" ssh-add -l > /dev/null 2>&1
  (( $? != 2 ))
}

# A function rather than top-level code so kitty.zsh can choose again after `cm get-env` replaces
# SSH_AUTH_SOCK with whatever the latest cm client had, which on macOS is launchd's agent.
ssh_agent_select() {
  # On macOS this is a link to the socket in 1Password's group container, whose path has a space in it.
  local sock="$HOME/.1password/agent.sock"
  # cm gives a session created from another host a link it repoints at the agent of whichever client is
  # typing. Kept even when nothing answers: the next client to attach brings an agent, and a shell that
  # switched away would never follow it.
  if [[ -n $CM_SESSION && $SSH_AUTH_SOCK == */agent-*.sock ]]; then
    return 0
  fi
  # Rex gives each terminal a socket it repoints at `rex forward ssh-agent`, or at the server host's
  # agent when no forward runs. Kept even when nothing answers, for the same reason as cm's. On macOS
  # the server's agent is launchd's, which holds no keys, so a terminal with no forward at start takes
  # 1Password's instead and misses a forward started later.
  if [[ -n $REX_SERVER && -n $SSH_AUTH_SOCK ]]; then
    if [[ ${SSH_AUTH_SOCK:A} == */com.apple.launchd.*/Listeners ]] && _ssh_agent_alive "$sock"; then
      export SSH_AUTH_SOCK="$sock"
      unset SSH_AGENT_PID
    fi
    return 0
  fi
  # sshd puts a forwarded agent at ssh-XXXXXXXXXX/agent.<pid> in its temp dir. $SSH_CONNECTION cannot
  # tell: a shell started by anything reached over ssh inherits it along with whatever agent it had.
  if [[ $SSH_AUTH_SOCK == */ssh-*/agent.<-> ]] && _ssh_agent_alive "$SSH_AUTH_SOCK"; then
    return 0
  elif _ssh_agent_alive "$sock"; then
    export SSH_AUTH_SOCK="$sock"
    unset SSH_AGENT_PID
    return 0
  fi

  _ssh_agent_alive "$SSH_AUTH_SOCK" && return 0

  sock="${XDG_CACHE_HOME:-$HOME/.cache}/ssh/agent.sock"
  if ! _ssh_agent_alive "$sock"; then
    mkdir -p -m 700 "$sock:h"

    # Shells starting at once all get here. Only one process can bind the socket, so they end up
    # sharing one agent. A socket left by a dead agent, as after a reboot, blocks the bind and must be
    # removed first. The lock covers that: unlocked, one shell could remove the socket another just
    # bound, orphaning its agent.
    #
    # `zsystem flock` does not create the lock file, and a wedged holder only delays startup by 5s.
    (
      if zmodload zsh/system 2> /dev/null && zsystem supports flock 2> /dev/null; then
        : >> "$sock.lock"
        zsystem flock -t 5 "$sock.lock" 2> /dev/null
      fi
      _ssh_agent_alive "$sock" && exit 0
      rm -f "$sock"
      ssh-agent -a "$sock" > /dev/null
    )
  fi

  export SSH_AUTH_SOCK="$sock"
  unset SSH_AGENT_PID
}

ssh_agent_select
