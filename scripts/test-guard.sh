#!/usr/bin/env bash
# Test guard — called by pre-commit-verify.sh before `npm run verify`.
# Refuses a commit whose tree holds WEAKER tests than HEAD:
#   1. a test file deleted (one that held assertions at HEAD);
#   2. fewer assertions in a changed test file;
#   3. more `.skip` / `.only` / `xit` in a changed test file.
#
# The tree (staged and unstaged) is compared with HEAD, not with the
# main branch: delivery is trunk-based, so the merge-base with main IS
# HEAD, and a weakening is invisible to any later diff once it is
# committed. The tree, not the index: verify runs the tree's tests, so
# a weakened test left unstaged still decides whether the gate is green.
#
# What it cannot see: an assertion made vacuous with the count kept
# (`toBe(5)` → `toBeDefined()`, an expected value bent to the bug).
# That is the slice reviewer's mutants.
#
# Exception: `.claude/allow-test-changes` in the project root — one
# path per line (`dir/` covers a directory, `#` starts a comment). The
# file is the OWNER's: owner-file-guard.sh refuses an agent's write to it.
#
# Usage: test-guard.sh <project dir>
# Exit 0 — nothing weaker (an exception in force is named on stdout);
# exit 2 — weaker, the list is on stderr.
# Runs on macOS's bash 3.2: no mapfile, no empty-array expansion.
set -u

proj="${1:-$PWD}"
root=$(git -C "$proj" rev-parse --show-toplevel 2>/dev/null) || exit 0
git -C "$root" rev-parse --verify -q HEAD >/dev/null 2>&1 || exit 0

TEST_RE='(\.(test|spec)\.[cm]?[jt]sx?$|(^|/)__tests__/|(^|/)(tests?|e2e|\.maestro)/|Test\.php$|_test\.(py|go)$|(^|/)test_[^/]*\.py$)'
ASSERT_RE='expect\(|assert'
SKIP_RE='\.(skip|only|fixme)([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_.])x(it|describe|test)\(|markTestSkipped|markTestIncomplete'

allow="$proj/.claude/allow-test-changes"

# Occurrences of $1 on stdin, comment lines left out — a check that was
# commented out is a check removed.
count() {
  grep -vE '^[[:space:]]*(//|#|\*|/\*)' | grep -oE "$1" | wc -l | tr -d ' '
}

allowed() {
  [ -f "$allow" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [ -n "$line" ] || continue
    [ "$1" = "$line" ] && return 0
    case "$line" in
      */) case "$1" in "$line"*) return 0 ;; esac ;;
    esac
  done <"$allow"
  return 1
}

problems=""
excused=""
note() {
  if allowed "$1"; then
    excused="${excused} - $2"$'\n'
  else
    problems="${problems} - $2"$'\n'
  fi
}

while IFS=$'\t' read -r st a b; do
  [ -n "$st" ] || continue
  case "$st" in
    D)
      printf '%s\n' "$a" | grep -qE "$TEST_RE" || continue
      before=$(git -C "$root" show "HEAD:$a" 2>/dev/null | count "$ASSERT_RE")
      [ "$before" -gt 0 ] || continue
      note "$a" "deleted test file: $a ($before assertions at HEAD)"
      ;;
    M | R*)
      old="$a"
      new="$a"
      case "$st" in R*) new="$b" ;; esac
      printf '%s\n' "$old" | grep -qE "$TEST_RE" || continue
      [ -f "$root/$new" ] || continue
      label="$new"
      [ "$old" = "$new" ] || label="$old → $new"
      before=$(git -C "$root" show "HEAD:$old" 2>/dev/null | count "$ASSERT_RE")
      after=$(count "$ASSERT_RE" <"$root/$new")
      [ "$after" -lt "$before" ] && note "$new" "fewer assertions: $label — $before → $after"
      before=$(git -C "$root" show "HEAD:$old" 2>/dev/null | count "$SKIP_RE")
      after=$(count "$SKIP_RE" <"$root/$new")
      [ "$after" -gt "$before" ] && note "$new" "new skip/only: $label — $before → $after"
      ;;
  esac
done < <(git -C "$root" -c core.quotepath=false diff HEAD -M --name-status 2>/dev/null)

if [ -n "$problems" ]; then
  {
    echo "sdd-loop test guard: the tests in this tree are weaker than at HEAD:"
    printf '%s' "$problems"
    echo "Restore the checks, or fix the code — not the test. Verify cannot tell a green tree from a tree whose red test was removed."
    echo "When a test really has to go (its requirement was removed; a refactor such as test.each keeps the checks in fewer lines), STOP and ask the owner: only the owner lists the path in .claude/allow-test-changes. An agent never creates or edits that file."
  } >&2
  exit 2
fi

if [ -n "$excused" ]; then
  echo "sdd-loop test guard: the owner's exception (.claude/allow-test-changes) let these through:"
  printf '%s' "$excused"
  echo "Remove the lines from the file once this commit lands."
fi
exit 0
