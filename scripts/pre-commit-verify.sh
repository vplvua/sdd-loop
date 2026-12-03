#!/usr/bin/env bash
# PreToolUse hook (Bash): quality gate — when the command contains
# `git commit`, run the project's blocking `verify` npm script first.
# On failure the commit is blocked (exit 2) and the tail of the output
# is fed back to the agent.
#
# Contract: the project defines a `verify` script in package.json
# (scaffolded by /sdd-loop:project-doctor). Projects without one are
# NOT gated — a warning is emitted instead of a hard block, so the
# plugin is safe to enable globally.
set -u

cmd=$(jq -r '.tool_input.command // empty' 2>/dev/null)

# Anchored match: fire only when `git commit` sits in command position
# (line start or after ; & | (), allowing `git -C dir` / `git -c k=v`.
# A heredoc or echo merely MENTIONING the phrase must not trigger the
# gate (first-field-run lesson: it blocked an unrelated write). A line
# inside a heredoc that literally starts with `git commit` still
# matches — acceptable: the failure mode is a needless verify run.
if ! printf '%s\n' "$cmd" |
  grep -qE '(^|[;&|(])[[:space:]]*git[[:space:]]+(-[^[:space:]]+[[:space:]]+([^[:space:]]+[[:space:]]+)?)*commit([[:space:]]|$)'; then
  exit 0
fi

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
# the tree before it was green (field lessons: five retros in two
# projects recorded the first as a broken prose rule; one commit took
# an unformatted file through a green gate the second way). Refuse
# before paying for verify. Allowed before the commit: `cd`, git's
# index and read commands, and read-only filters of their output.
if ! chained=$(SDD_CMD="$cmd" node -e '
  const cmd = process.env.SDD_CMD || "";
  const m = cmd.match(/(^|[;&|(])[ \t]*git[ \t]+(-\S+[ \t]+(\S+[ \t]+)?)*commit([ \t]|$)/m);
  if (!m) process.exit(0);
  const prefix = cmd.slice(0, m.index + m[1].length).replace(/\d*>>?&?[ \t]*[^\s;&|]+/g, " ");
  const ok = /^(cd\s+\S+|git\s+(-C\s+\S+\s+)?(add|status|diff|log|show|rev-parse|branch)\b[^]*|(head|tail|cut|wc|grep|sort|ls)\b[^]*)$/;
  const bad = prefix.split(/&&|\|\||[;|&(\n]/).map((s) => s.trim()).filter((s) => s && !ok.test(s));
  if (bad.length) { console.log(bad[0].replace(/\s+/g, " ").slice(0, 120)); process.exit(1); }
' 2>/dev/null); then
  echo "sdd-loop verify gate: chained commit — a step before 'git commit' in the same command: $chained" >&2
  echo "BLOCKED: 'npm run verify' was not run and NOTHING in this command ran. The gate verifies the tree as it is BEFORE the whole command, so a step chained before 'git commit' is either skipped with a red gate or committed unverified. Run those steps as their own command, check the result, then run the commit alone ('cd' and 'git add/status/diff/log' before it are fine)." >&2
  exit 2
fi

echo "sdd-loop verify gate: git commit detected — running 'npm run verify'" >&2
if ! out=$(cd "$proj" && npm run verify 2>&1); then
  printf '%s\n' "$out" | tail -60 >&2
  echo "" >&2
  echo "BLOCKED: 'npm run verify' failed — fix the issues above, then retry the commit. NOTHING in this command ran: the gate verifies the tree BEFORE the whole command, so every step chained before 'git commit' (fixes, formatters, edits, scripts — the work itself) was skipped too. Re-run those steps as separate commands, check them, then commit alone." >&2
  exit 2
fi

exit 0
