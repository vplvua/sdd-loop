#!/usr/bin/env bash
# PreToolUse hook (Bash): quality gate — when the command contains
# `git commit`, run the project's blocking `verify` npm script first.
# On failure the commit is blocked (exit 2) and the tail of the output
# is fed back to the agent.
#
# Before verify the test guard (test-guard.sh) refuses a tree whose
# tests are weaker than at HEAD.
#
# Contract: the project defines a `verify` script in package.json
# (scaffolded by /sdd-loop:project-doctor). Projects without one are
# NOT gated — a warning is emitted instead of a hard block, so the
# plugin is safe to enable globally.
set -u

cmd=$(jq -r '.tool_input.command // empty' 2>/dev/null)

# Cheap prefilter: no `git … commit` anywhere → nothing to gate. The
# precise match is commit-parse.js, which masks quoted strings and
# heredoc bodies first, so a phrase or a parenthesis inside them is text.
if ! printf '%s\n' "$cmd" | grep -qE 'git[[:space:]].*commit'; then
  exit 0
fi

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if ! parsed=$(SDD_CMD="$cmd" node "$here/commit-parse.js" 2>/dev/null); then
  parsed='{"status":"ok"}'
fi
status=$(printf '%s' "$parsed" | jq -r '.status // "ok"' 2>/dev/null)
[ "$status" = "none" ] && exit 0

proj="${CLAUDE_PROJECT_DIR:-$PWD}"

if [ ! -f "$proj/package.json" ]; then
  exit 0
fi

if ! node -e "const p=require('$proj/package.json');process.exit(p.scripts&&p.scripts.verify?0:1)" 2>/dev/null; then
  echo "sdd-loop verify gate: no 'verify' script in package.json — commit is NOT gated. Run /sdd-loop:project-doctor to set it up." >&2
  exit 0
fi

# Chained commit: the gate sees the tree as it is BEFORE the whole
# command. A step chained before `git commit` (a fix, a formatter, an
# edit) is skipped when the gate is red — and committed UNVERIFIED when
# the tree before it was green. Refuse before paying for verify, and
# hand back the two commands to run instead (field lesson: the chain
# came back in six retros in a row; a block without the ready split
# made the next try a guess). Allowed before the commit: `cd`, git's
# index and read commands, read-only filters, a bare assignment.
if [ "$status" = "chain" ]; then
  step=$(printf '%s' "$parsed" | jq -r '.step')
  first=$(printf '%s' "$parsed" | jq -r '.first')
  then_=$(printf '%s' "$parsed" | jq -r '.then')
  echo "sdd-loop verify gate: chained commit — a step before 'git commit' in the same command: $step" >&2
  echo "BLOCKED: 'npm run verify' was not run and NOTHING in this command ran. The gate verifies the tree as it is BEFORE the whole command, so a step chained before 'git commit' is either skipped with a red gate or committed unverified. Run it as two Bash calls, checking the first one's result before the second:" >&2
  printf '\n--- call 1 ---\n%s\n--- call 2 ---\n%s\n' "$first" "$then_" >&2
  exit 2
fi

# Test guard, before verify: a tree whose red test was deleted, skipped
# or stripped of assertions is green for the wrong reason, and verify
# cannot tell. Compared with HEAD — on the trunk a weakening is
# invisible to any later diff once committed.
guard_note=""
if ! guard_note=$(bash "$here/test-guard.sh" "$proj"); then
  echo "BLOCKED: 'npm run verify' was not run and NOTHING in this command ran." >&2
  exit 2
fi

echo "sdd-loop verify gate: git commit detected — running 'npm run verify'" >&2
if ! out=$(cd "$proj" && npm run verify 2>&1); then
  printf '%s\n' "$out" | tail -60 >&2
  echo "" >&2
  # A format check that failed names its files: hand back the ready
  # fix instead of a guess (field lesson: prettier blocks in three
  # slices running — files written through Bash, a heredoc or sed,
  # never pass the format-on-edit hook). Only files already staged are
  # re-added; an unstaged file the check names is formatted, not added.
  fmt=$(printf '%s\n' "$out" | sed -n 's/^\[warn\] //p' | grep -v -E '^Code style issues' | grep -v '[[:space:]]')
  if [ -n "$fmt" ]; then
    staged=$(cd "$proj" && git diff --cached --name-only 2>/dev/null)
    add=$(printf '%s\n' "$fmt" | grep -Fx -f <(printf '%s\n' "$staged") 2>/dev/null | tr '\n' ' ')
    files=$(printf '%s\n' "$fmt" | tr '\n' ' ')
    echo "The format check named these files. Fix them as their own call, then commit alone:" >&2
    if [ -n "$add" ]; then
      printf -- '--- call 1 ---\nnpx prettier --write -- %s&& git add -- %s\n' "$files" "$add" >&2
    else
      printf -- '--- call 1 ---\nnpx prettier --write -- %s\n' "$files" >&2
    fi
    echo "--- call 2 --- the same 'git commit' again" >&2
    echo "" >&2
  fi
  echo "BLOCKED: 'npm run verify' failed — fix the issues above, then retry the commit. NOTHING in this command ran: the gate verifies the tree BEFORE the whole command, so every step chained before 'git commit' (fixes, formatters, edits, scripts — the work itself) was skipped too. Re-run those steps as separate commands, check them, then commit alone." >&2
  exit 2
fi

# An owner's exception that let a weaker test through is said aloud on
# every commit it acts on — a forgotten exception file is a guard
# switched off.
if [ -n "$guard_note" ]; then
  printf '%s\n' "$guard_note" >&2
  jq -n --arg m "$guard_note" '{systemMessage: $m}'
fi

exit 0
