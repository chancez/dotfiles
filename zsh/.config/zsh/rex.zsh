# Rex keeps no ssh variables in a pane, since its server starts the shell, so starship's hostname module
# cannot tell a pane viewed from another machine. Rex does not report a client's host either. Rex.app
# reaches a remote server by forwarding the socket over ssh, so the peer of such a client is sshd. Other
# clients, as RexPocket, run `rex` over ssh instead, so the peer is that process and sshd is its parent.
# A client over a network transport, as Tailscale, is remote too.
#
# Refreshed on every prompt, because clients attach and detach while the shell runs. Remote when any
# client viewing the session is: a local and a remote client can view one session at once, and Rex
# does not say which one is typing.
_rex_client_remote_precmd() {
  local entry pid
  for entry in $(rex client ls -s "$REX_BLOCK" --json 2>/dev/null | jq -r '
      .clients[].principal | if .transport != "unix" then "net" else .pid end'); do
    if [[ $entry == net ]]; then
      export REX_CLIENT_REMOTE=1
      return
    fi
    for pid in $entry ${$(ps -o ppid= -p $entry)// }; do
      if [[ ${$(ps -o comm= -p $pid):t} == sshd* ]]; then
        export REX_CLIENT_REMOTE=1
        return
      fi
    done
  done
  unset REX_CLIENT_REMOTE
}

if [[ -n ${REX_BLOCK-} ]] && (( $+commands[rex] && $+commands[jq] )); then
  autoload -Uz add-zsh-hook
  add-zsh-hook precmd _rex_client_remote_precmd
fi
