#!/bin/bash
# Show a Rex block in the Rex app: switch to its session and tab, then focus it.
#
# Usage: focus-rex-block.sh REX SERVER BLOCK
#
#   REX     absolute path to the rex CLI
#   SERVER  the block's server address ($REX_SERVER)
#   BLOCK   full block ID ($REX_BLOCK)
#
# Run from a notification click, which gets a minimal environment, hence the
# explicit paths. A block keeps its ID when its tab moves to another session, so the
# session and window are looked up now rather than when the notification was posted.

REX=("$1" -S "$2")
BLOCK="$3"
PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

session=$("${REX[@]}" session inspect "$BLOCK" --json | jq -r '.session_id // empty') || exit 1
window=$("${REX[@]}" block inspect "$BLOCK" --json | jq -r '.block.window_id // empty') || exit 1
[ -n "$session" ] && [ -n "$window" ] || exit 1

"${REX[@]}" focus -s "$BLOCK" "$BLOCK"
# shellcheck disable=SC1010 # "do" is a rex subcommand
"${REX[@]}" do session.select session_id="$session" window_id="$window"
