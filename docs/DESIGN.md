# sdd-loop — design

Claude Code plugin that packages a spec-driven development (SDD) workflow
with a built-in self-improvement loop, extracted from the fwdays
"Agentic Engineering: Greenfield" POC (Сервіс-деск Mini, 8 slices,
$528.94 total). TypeScript-first, full setup (no minimal/standard tiers).

## The loop it encodes

```
PRD (coded requirements) → capability plan (vertical slices + DoD)
  → per slice: propose → implement (verify gate on every commit)
  → adversarial review (maker ≠ checker, clean context, different model)
  → archive specs → retro (metrics + ≤3 applied process fixes)
  → fixes land in the lessons file/CLAUDE.md/skills → next slice is cheaper
```

Differentiator vs spec-kit/BMAD-style frameworks: the retro step is a
mandatory DoD item that _edits the process itself_ — the framework
learns from its own sessions.

## Plugin contents

### Skills

| Skill            | Origin                           | Genericization                                                                                                                      |
| ---------------- | -------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `project-doctor` | new                              | the heart: idempotent readiness audit + step-by-step scaffold (see checklist below)                                                 |
| `slice-plan`     | POC `.claude/skills/slice-plan`  | drop course cycle-frame (Е-N) as hard requirement → optional "milestone frame"; paths from config                                   |
| `slice-retro`    | POC `.claude/skills/slice-retro` | drop fallow/Nx-specific wording → "project tooling" signal source; keep 4 signal sources, metrics, apply-now(≤3)/propose-only split |

### Agents

| Agent            | Origin                                 | Genericization                                                                                                                                                                                                                                       |
| ---------------- | -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `slice-reviewer` | POC `.claude/agents/slice-reviewer.md` | keep: adversarial stance, frozen SHA range, ≥5 examined candidates, BLOCK/PASS_WITH_NOTES/PASS verdict. Parameterize: normative-context paths (PRD/plan/ADR) read from project config; security-priority examples become placeholders filled at init |

### Hooks

| Hook                                              | Origin                     | Contract                                                                                                                   |
| ------------------------------------------------- | -------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| PostToolUse Write\|Edit → prettier + eslint --fix | POC `post-edit-format.sh`  | project has prettier + eslint (TS-first assumption)                                                                        |
| PreToolUse Bash `git commit` → `npm run verify`   | POC `pre-commit-verify.sh` | project defines a blocking `verify` npm script; plugin defines the _contract_, doctor scaffolds the stack-specific content |
| the same gate, before verify → test guard         | `test-guard.sh` (0.8.0)    | git repo with a HEAD; test files found by name (`*.test.*`, `*.spec.*`, `__tests__/`, `tests/`, `e2e/`, `.maestro/`)       |
| PreToolUse Write\|Edit, Bash → owner's file       | `owner-file-guard.sh`      | `.claude/allow-test-changes` is written by the owner only                                                                  |

The commit gate parses the command with `scripts/commit-parse.js`:
quoted strings and heredoc bodies are masked first, so a `git commit`
phrase or a parenthesis inside them is text, not shell. A step before
the commit other than `cd`, git's index/read commands, read-only
filters or a bare assignment (`P=/abs/path;`, no `$(…)`) is refused
before verify runs, and the refusal hands back the two calls to make
instead. A red format check names its files: the gate prints the
`prettier --write` call (re-adding only the files already staged).
A rule the agent breaks retro after retro is fixed here,
mechanically, not by a third wording (field lesson, 0.6.2).

**Test guard.** A tree whose red test was deleted, skipped or stripped
of assertions is green for the wrong reason, and verify cannot tell.
Before verify the gate compares the tree with HEAD and refuses a
deleted test file (one that held assertions), fewer assertions in a
changed test file (comment lines not counted), and more `.skip` /
`.only` / `xit`. Decisions:

- **Against HEAD, at the commit — not against `main`, at Stop.**
  Delivery is trunk-based: the merge-base with `main` is HEAD, so a
  Stop hook that diffs against `main` sees uncommitted changes only,
  and a weakening disappears from every later diff once committed. The
  commit is the moment it becomes permanent. A Stop hook also fires at
  the end of every turn, including a turn that only asks a question.
- **The tree, not the index.** Verify runs the tree's tests; a
  weakened test left unstaged still decides whether the gate is green.
- **The exception is a list of paths, and the owner's.**
  `.claude/allow-test-changes` names the files (or `dir/`) a commit
  may weaken — a requirement removed, a `test.each` refactor. A bare
  flag file would switch the whole guard off and stay forgotten; the
  gate names every loss an exception let through, on each commit.
  `owner-file-guard.sh` refuses an agent's Write/Edit to the file and
  a Bash command that names it (a commit message may). It closes the
  direct path only — a script written elsewhere still reaches the file.
- **What it cannot see** is left to the reviewer: an assertion made
  vacuous with the count kept (`toBe(5)` → `toBeDefined()`, an
  expected value bent to the bug) is the mutants' job, and a weakening
  spread over the commits of a slice is the reviewer's "Tests lost"
  list over the whole range.
- **Preventive, not a field lesson.** No retro reported a weakened
  test before 0.8.0; the count heuristic may prove noisy on refactors
  — the retros will say.

### Templates (assets the doctor scaffolds from)

PRD skeleton (coded FR/NFR/TC/BC requirements + changelog), MADR ADR
template + registry README, capability-plan skeleton (slice entry format

- shared DoD), `current-state.md` (memory bank), traceability matrix,
  assumptions/open-questions journal (Р-/П-/В-), `docs/cycles/` retro
  template, CLAUDE.md section blocks (handoff protocol, quality gates,
  slice workflow), the lessons file (rules read at one moment of a
  slice), `verify` script wiring for package.json, the session-costs
  script and the status line wrapper that feeds it.

## /project-doctor

Idempotent: run on day 1 (scaffolds everything, interview-style) or on
an existing project (audits, reports a readiness matrix, offers to fix
gaps). Every check: **verify → status → offer scaffold**.

Checklist (full set):

1. **Config** — `.sdd/config.json` exists (docs language, docs paths,
   stack facts). First run: interview (incl. docs language — Ukrainian /
   English / other), write config.
2. **Spec layer** — PRD with stable requirement codes + changelog;
   glossary; ADR dir + registry. _Completeness audit is agentic, not
   file-existence_: every requirement testable, coded, NFRs present.
3. **Plan layer** — capability plan with vertical slices + per-slice DoD;
   traceability matrix; assumptions journal.
4. **Memory layer** — `current-state.md`; CLAUDE.md contains the handoff
   protocol (read order: state → plan → specs → ADRs).
5. **Verification layer** — `verify` npm script exists, is blocking, and
   passes; hooks active (format-on-edit, verify-on-commit).
6. **Maker ≠ checker** — `slice-reviewer` agent available (from plugin),
   CLAUDE.md documents the freeze-range rule and DoD review step.
7. **Improvement loop** — `docs/cycles/` with template; retro wired as
   the final DoD step; ledger costs filled by a script from the status
   line's files.
8. **SDD working layer** — OpenSpec installed and initialized
   (`openspec/config.yaml`); doctor checks/points to `npx openspec init`,
   does NOT vendor OpenSpec skills.
9. **Tooling** — recommended MCP servers for the stack; static analysis
   (fallow or equivalent) wired into verify. Recommend, don't hard-fail.

Output: readiness matrix (layer → status → gap → offered fix), then
step-by-step scaffolding of accepted fixes. Re-run must converge to all
green. Acceptance test: doctor run on the originating POC repo reports
green (modulo course-specific items).

## Project-side state

Everything the plugin writes into a target project lives in normal
project files (docs/, CLAUDE.md, package.json, .claude/settings.json for
project-local hook config if needed) + `.sdd/config.json` for doctor
state. The plugin itself stays read-only/upgradeable; drift between
scaffolded docs and templates is expected and fine. Rules added to the
templates in later releases reach an existing project only through the
doctor's rule-by-rule reconciliation, keyed by `templatesVersion` in
`.sdd/config.json` (slice-retro proposes it when the plugin is newer)
— the doctor proposes merges, never
reverts.

### Field pattern: a second SDD project on a long-lived branch

Not scaffolded by the doctor yet — recorded from moeosbb-platform
(ADR-P-0023), where the board admin panel is its own SDD project in a
worktree (`../moeosbb-admin`, branch `admin`) sharing code, specs and
ADRs with `main`:

- **Branch-only layer.** The SDD paths that belong to one project
  (`.sdd/config.json`, `CLAUDE.md`, `openspec/config.yaml`, its docs
  dir) carry a git attribute (`sdd-branch-only`) in a `.gitattributes`
  kept identical on both branches. A plain `git merge` clobbers them
  silently — a merge driver never runs for a path only one side
  changed or added — so every merge goes through a script that merges
  with `--no-commit`, resets each attributed path to the target
  branch's state (restore, or drop what only the source has), and
  stops before the commit so the verify hook gates the merged tree.
- **Direction and timing.** `main → branch` before every proposal, before
  taking a shared number (ADR), and before `branch → main`;
  `branch → main` after every archived slice, run from a session in the
  main checkout — the closing session hands it over, never runs it
  across worktrees (the verify hook gates `CLAUDE_PROJECT_DIR`, i.e.
  the wrong tree).
- **The sync script must survive being merged.** bash reads a script as
  it runs; a merge that rewrites the script mid-run executes the rest
  from the new file. Wrap the body in a function called on the last
  line with `exit` (field lesson: the first sync after a fix to the
  script ran half old, half new and split a path with spaces). It also
  checks that a merge actually started (`MERGE_HEAD`) instead of
  swallowing the failure.
- **One gate base for both branches.** A diff-scoped gate (fallow
  audit) measures from the merge-base with the branch's upstream — on
  the side branch every pushed commit becomes the base, so a duplicate
  split across commits passes there and blocks the hand-off on main.
  Pin the base to the merge-base with `origin/main` on both branches.
- **Separate local infra per worktree** (compose project name, ports):
  a `down -v` in one worktree must not wipe the other's database.

Open: whether the doctor should scaffold this (attribute file, sync
script, CLAUDE.md section) when a project declares a second SDD layer.

### Where a lesson lives: CLAUDE.md vs the lessons file (v0.6.0)

Until v0.6.0 every lesson — the plugin's template rules and each
retro's "lessons kept" block — was merged into the project's CLAUDE.md.
CLAUDE.md is part of every request, so the loop taxed itself: the
admin project's CLAUDE.md grew to 15k tokens per request, about 30% of
its owner's daily usage by `/usage`, and four retros applied no lesson
to keep it from growing — the self-improvement step had stopped.

Decision: a lesson has an address chosen by WHEN it acts.

- **CLAUDE.md** — rules that act in every session: the read order,
  writing code and tests, committing and the gates, session hygiene,
  the ledger. Template: `claude-md-sections.template.md`.
- **The lessons file** (`paths.lessons`, default
  `<cyclesDir>/lessons.md`, always English) — rules that act at one
  moment of a slice, in three sections: "Proposal and design", "Task
  list and handoffs", "Review and closing". CLAUDE.md names the
  moment each section is read at. Template: `lessons.template.md`.

Why a file read at its moment is cheaper than the same text in
CLAUDE.md: it enters the context once, late (a handoff is the last
thing a session writes), and only in sessions that reach that moment.

Rejected: dropping old lessons by age or by "caught nothing in the
last three slices" (the SA-12 retro's proposal) — a rule that prevents
a mistake leaves no catch to count; the moment criterion needs no
history. Rejected: one section per retro — a session at the proposal
would have to read every retro to find the proposal rules.

Mechanics: `slice-retro` writes each apply-now lesson to its address;
`project-doctor` scaffolds the file, measures CLAUDE.md, and for a
project scaffolded earlier proposes a one-time SPLIT — a verbatim
move the user accepts rule by rule, committed alone. Template drift
counts a rule as present in whichever file it lives.

### Session costs: from the status line, not from the owner (v0.7.0)

Until v0.7.0 the owner typed `/cost` in a finished session's terminal
and pasted the block, with its id, into the next session. Each failure
added a rule (where to paste, which row, never after a resume), and
cells still stayed empty.

Decision: two scripts, no person in between.

- **`statusline-session-costs.sh`** — Claude Code gives the status
  line the cost after every answer; a wrapper writes it to
  `~/.claude/session-costs/<id>.json` and runs the user's own status
  line unchanged. Each counter is compared with its own last reading
  and, when it dropped (a resume), that reading joins the base. Field:
  the cost restarts on resume; the docs say the wall clock goes on —
  hence each counter on its own.
- **`session-costs.py`** — copies the figures into ledger cells by id,
  and raises a figure that is lower than the file's.

Why a script and not "read the file and write the cell": two figures
an agent copied from open sessions stayed short for good; a script run
by every later session raises them.

Why a copy in the project: `${CLAUDE_PLUGIN_ROOT}` resolves in hooks
and plugin content, not in the commands a session runs, so CLAUDE.md
cannot name the plugin's path, and the cache path changes with every
version. A satellite calls the primary's copy — the ledgers are there.
The price: a fix to the script reaches a project only through the
doctor, which reports a difference and never overwrites.

Why the doctor installs the wrapper: the docs' list of plugin
components and manifest fields has no `statusLine` (checked
2026-12-15); it is a settings key, so it needs the user's consent.

Rejected: a SessionStart hook that runs the script — it fires in
unrelated and parallel sessions too and would edit ledgers in someone
else's working tree.

Known limits: a resume is seen only as a drop, so a session resumed
after a small total whose first new reading is already higher loses
that small total; a cloud session and `claude -p` leave no file —
`not measured: no cost file`, with the transcript estimate as a floor.

## Resolved questions

- OQ-1 (plugin layout): confirmed from official docs — manifest in
  `.claude-plugin/plugin.json`; `skills/<name>/SKILL.md`, `agents/*.md`,
  `hooks/hooks.json` + `scripts/` at plugin root; hook paths via
  `${CLAUDE_PLUGIN_ROOT}`; templates live inside the doctor skill dir
  (skill supporting files). Local dev: `claude --plugin-dir`.
- OQ-2 (marketplace): yes — this repo is both marketplace and plugin
  (`.claude-plugin/marketplace.json` with `source: "./"`). Install:
  `/plugin marketplace add <owner>/sdd-loop` →
  `/plugin install sdd-loop@sdd-loop`.

- OQ-3 (lessons: template vs project): generic rules are in the
  templates, tool-specific lessons stay in the project; since v0.6.0
  both kinds are split by moment between CLAUDE.md and the lessons
  file (see "Where a lesson lives").
