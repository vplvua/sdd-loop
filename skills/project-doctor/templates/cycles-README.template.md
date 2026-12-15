# Slice retrospectives

`lessons.md` — the lessons file: rules that act at one moment of a
slice (proposal, task list, review), read at that moment; retros append
to it. CLAUDE.md keeps only what acts in every session.

Two files per slice:

- `S-NN.sessions.md` — the session ledger: created by the slice's
  proposal session, one row appended by every session that works on
  the slice with an empty cost cell; `{{SESSION_COSTS_COMMAND}}` fills
  the cost of every session from the status line's files. Template:

```markdown
# S-NN — sessions

<!-- prettier-ignore -->
| Session id | Repo | Change · tasks | Model | Started | Cost |
| --- | --- | --- | --- | --- | --- |
| <full id> | <repo> | <change> · <task group> | <model> | MM-DD HH:MM | |
```

- `S-NN.md` — the retro, written by `/sdd-loop:slice-retro` at the end
  of the slice. Template:

```markdown
# S-NN — <name>: retro

## Metrics

- Time: <calendar> / <net human, estimate>
- Tokens/cost: <sum of the ledger cells after `session-costs.py --self`; every `not measured` row by name, its estimate marked>
- Iterations: <verify-gate blocks, re-work loops, flaky tests × contexts seen>
- Defects leaked from earlier slices: <n>
- Spec adherence: <deviations, unescalated decisions>

## Review dispositions

<!-- slice-reviewer findings: accepted/rejected, with evidence. -->

## Friction

<!-- Top issues from the 4 signal sources. -->

## Applied now (≤3)

1. …

## Proposed (needs user decision)

- …
```
