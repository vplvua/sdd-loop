#!/usr/bin/env bash
# Keep each session's cost on disk: a wrapper around the status line.
#
#   "statusLine": { "type": "command",
#     "command": "bash ~/.claude/statusline-session-costs.sh '<your status line command>'" }
#
# Writes ~/.claude/session-costs/<session id>.json on every status line run,
# then hands the same JSON to the command given as the one argument and prints
# what it prints. Without an argument it prints the model and the cost.
# Needs jq; without it only the wrapped command runs.
#
# The figure is the one /cost prints. A resumed session may count from zero
# again: when a counter drops below its last reading, that reading joins the
# base, so cost_usd, api_ms and wall_ms stay totals over any number of resumes
# (each counter on its own: the wall clock may go on where the cost restarts).
# A zero cost never touches an existing file.
#
# Scaffolded by sdd-loop's project-doctor; scripts/session-costs.py reads it.

input=$(cat)

(
  dir="$HOME/.claude/session-costs"
  sid=$(printf '%s' "$input" | jq -r '.session_id // empty')
  [ -n "$sid" ] || exit 0
  mkdir -p "$dir"
  f="$dir/$sid.json"
  prev="{}"
  [ -f "$f" ] && prev=$(jq -c . "$f" 2>/dev/null || echo '{}')
  printf '%s' "$input" | jq -ce --argjson prev "$prev" --arg at "$(date '+%Y-%m-%d %H:%M:%S')" '
    def acc($name; $new):
      ($prev.base[$name] // 0) as $base
      | ($prev.last[$name] // $prev[$name] // 0) as $last
      | (if $new < $last then $base + $last else $base end) as $b
      | {total: ($b + $new), base: $b, last: $new};
    (.cost.total_cost_usd // 0) as $usd
    | if $usd <= 0 then empty else
        acc("cost_usd"; $usd) as $c
        | acc("api_ms"; .cost.total_api_duration_ms // 0) as $a
        | acc("wall_ms"; .cost.total_duration_ms // 0) as $w
        | {session_id, model: .model.id, cwd: (.workspace.current_dir // .cwd), updated_at: $at,
           cost_usd: $c.total, api_ms: $a.total, wall_ms: $w.total,
           base: {cost_usd: $c.base, api_ms: $a.base, wall_ms: $w.base},
           last: {cost_usd: $c.last, api_ms: $a.last, wall_ms: $w.last}}
      end' > "$f.tmp.$$" 2>/dev/null && mv "$f.tmp.$$" "$f" || rm -f "$f.tmp.$$"
) >/dev/null 2>&1

if [ -n "${1:-}" ]; then
  printf '%s' "$input" | bash -c "$1"
else
  printf '%s' "$input" | jq -r '"\(.model.display_name // "Claude") · \((.cost.total_cost_usd // 0) * 100 | round / 100) USD"' 2>/dev/null
fi
