#!/bin/sh
# Stop hook, run with asyncRewake: wake Claude when someone else reviews or replies in gr on the
# change for this session's branch. gr wait --session keeps one wait per session, and picks up
# reviews published while Claude was busy. Exit 2 wakes Claude with stderr; anything else is quiet.

command -v gr >/dev/null 2>&1 || exit 0
INPUT=$(cat)
SESSION_ID=$(printf '%s' "$INPUT" | jq -r '.session_id // empty')
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // empty')
[ -n "$SESSION_ID" ] || exit 0
[ -n "$CWD" ] && cd "$CWD" 2>/dev/null
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

out=$(GR_AUTHOR="${GR_AUTHOR:-Claude}" gr wait --session "$SESSION_ID" --timeout 30m 2>/dev/null) || exit 0
printf 'New gr feedback on this branch:\n\n%s\n\nUse the gr skill to address it.\n' "$out" >&2
exit 2
