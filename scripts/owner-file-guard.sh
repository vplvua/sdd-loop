#!/usr/bin/env bash
# PreToolUse hook (Write|Edit and Bash): `.claude/allow-test-changes`
# is the OWNER's file — it lists the test files the test guard
# (test-guard.sh) lets a commit weaken. An exception the agent can
# grant itself is no exception, and a line in CLAUDE.md does not hold
# it back; this refusal does.
#
# Write|Edit: refused when the target is that file.
# Bash: refused when the command names the file outside quotes; inside
# quotes or a heredoc it is allowed only in a `git commit` command (a
# commit message may speak of it). This closes the direct path, not a
# determined one — a script written elsewhere still reaches the file,
# and the slice reviewer's "Tests lost" list is what catches that.
set -u

NAME='allow-test-changes'
input=$(cat)
tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)

refuse() {
  echo "sdd-loop test guard: .claude/$NAME is the owner's file — an agent does not create, edit, stage or remove it. NOTHING in this call ran. If a test really has to be deleted or loosened, stop and ask the owner to list its path there." >&2
  exit 2
}

if [ "$tool" != "Bash" ]; then
  f=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
  case "$f" in
    */.claude/$NAME | .claude/$NAME) refuse ;;
  esac
  exit 0
fi

cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)
case "$cmd" in
  *"$NAME"*) ;;
  *) exit 0 ;;
esac

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
masked=$(SDD_CMD="$cmd" SDD_MASK=1 node "$here/commit-parse.js" 2>/dev/null) || refuse
case "$masked" in
  *"$NAME"*) refuse ;;
esac
status=$(SDD_CMD="$cmd" node "$here/commit-parse.js" 2>/dev/null | jq -r '.status // "none"' 2>/dev/null)
[ "$status" = "ok" ] || [ "$status" = "chain" ] || refuse
exit 0
