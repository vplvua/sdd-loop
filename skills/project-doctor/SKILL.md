---
name: project-doctor
description: Audit and scaffold a project's SDD readiness across seven layers (spec, plan, memory, verification, review, retro loop, tooling). Run on a fresh repo to set everything up step by step (interview mode), or on an existing project to get a readiness matrix with targeted fixes. Idempotent — safe to re-run anytime; a healthy project converges to all green.
argument-hint: "[audit|init]"
---

# Project Doctor

Check → status → offer scaffold, for every layer of the SDD loop. Never
overwrite an existing non-empty artifact without explicit confirmation;
report drift, don't revert it. Templates live in `templates/` next to
this skill — they are structural skeletons in English; when scaffolding,
translate headings and boilerplate into the project's documentation
language from the config and fill placeholders from the interview.

Prerequisites: the doctor audits and scaffolds the _process_ layer, not
the application. If the repo has no `package.json` / app scaffold, stop
and tell the user to scaffold their stack first (their framework's CLI),
pointing them to `docs/new-project-checklist.md` in the plugin repo —
then re-run.

Modes (auto-detected, or forced via argument):

- **init** — no `.sdd/config.json` in the project: run the interview,
  write the config, then walk the checklist scaffolding each missing
  layer, pausing for user input where content is needed (product idea
  for the PRD, stack facts for verify). Suggest one commit per layer.
- **audit** — config exists: run all checks read-only first, print the
  readiness matrix, then offer fixes for each gap (user picks).

## The interview (init mode)

Ask only what cannot be detected. Detect first: package manager, test
runner, linter/formatter, monorepo tool, e2e framework, existing docs.
Then ask:

1. Documentation language (code, commits, and CLAUDE.md are always
   English; this sets only the `docs/` language).
2. One-paragraph product idea (seeds the PRD draft).
3. Deployment target + environments (seeds ADR candidates and the DoD
   smoke/launch checks).
4. Anything already decided that should become day-0 ADRs (stack,
   architecture, auth approach, hosting).

Write the answers to `.sdd/config.json` from `templates/config.template.json`
(`templatesVersion` = the plugin version from
`../../.claude-plugin/plugin.json` — what the scaffold was built from).

## Config contract (`.sdd/config.json`)

All other sdd-loop skills and the `slice-reviewer` agent read this file.
Fields: `language` (BCP-47 code for docs), `docsDir`, `paths` (prd,
plan, currentState, traceability, journal, glossary, adrDir, cyclesDir,
lessons — the lessons file; absent in a config written before v0.6.0,
then `<cyclesDir>/lessons.md`),
`verifyCommand`, `openspec` (bool), `role` (`primary` | `satellite`,
default primary), `primaryRoot` (satellite only: relative path to the
primary repo checkout). Keep paths project-relative.

## Multi-repo projects (primary / satellite)

One SDD documentation set can serve several repositories (e.g. mobile
app + backend platform). Exactly one repo is the **primary** — it owns
the shared docs: PRD, capability plan, journal, glossary, ADRs,
current-state, cycles. Every other repo is a **satellite**; its config
declares `"role": "satellite"`, `"primaryRoot": "../<primary-repo>"`,
and its `paths.*` are written THROUGH primaryRoot (e.g.
`../app/docs/PRD.md`) — so every other sdd-loop skill keeps working
with no special logic.

Interview: before asking anything, look for sibling directories whose
`.sdd/config.json` has `role: primary` (or ask "is this repo part of an
existing sdd-loop project?"). If yes → satellite init.

Satellite deltas to the checklist:

- **Reachability first.** Try reading `<primaryRoot>/.sdd/config.json`.
  If the directory is not accessible, STOP and offer the durable fix:
  add the primary to `permissions.additionalDirectories` in this repo's
  `.claude/settings.json` (one-session alternative:
  `claude --add-dir <primaryRoot>`). Without access every cross-repo
  path silently breaks all sdd-loop skills — do not scaffold around it.
- Shared layers — Spec (2), Plan (3), current-state and cycles parts of
  Memory (4) / Improvement loop (7): owned by the primary. Verify they
  are reachable and report `N/A (primary: <path>)`; never scaffold or
  audit them from a satellite — run the full audit in the primary repo.
  One exception: a satellite MAY keep engineering ADRs that concern
  only this repo (its tooling, its verify chain, its infra) in a local
  registry under a repo-prefixed series (e.g. `ADR-P-NNNN`) so plain
  `ADR-NNNN` stays unambiguous across repos; product decisions and
  cross-repo engineering decisions always go to the primary. Record
  the series choice itself as the satellite's first local ADR. The
  same for lessons: `paths.lessons` of a satellite MAY point to a
  local file for the lessons of its own stack (its database, its
  test runner), next to its local CLAUDE.md.
- Local layers — scaffold as usual for THIS repo's stack: verify chain
  (5), hooks conflict check, OpenSpec working layer (8, per-repo
  specs), maker ≠ checker (6, plugin enabled at project scope here
  too), tooling (9), and the CLAUDE.md merge (4) — with cross-repo
  pointers: the handoff read order starts at the PRIMARY's
  current-state and plan, then this repo's specs and the primary's
  ADRs.

## Readiness checklist

Walk in order — each layer builds on the previous. For every item
report: `OK` / `GAP (what's missing)` / `N/A (why)`.

### 1. Config

`.sdd/config.json` exists and its paths resolve. Missing → interview.

### 2. Spec layer

- PRD at `paths.prd` with **stable requirement codes** (FR-/NFR-/TC-/BC-
  or the project's equivalent), a changelog section, and NFR coverage
  (security, performance, observability at minimum).
- This check is **agentic, not file-existence**: delegate the PRD part
  to `/sdd-loop:prd` in audit mode (testability, code uniqueness, NFR
  coverage, non-goals, changelog); its `READY` maps to OK, `NEEDS_WORK`
  to GAP with the blocking items as the gap list. When scaffolding a
  missing/skeletal PRD, offer `/sdd-loop:prd` interview mode instead of
  filling the template inline; when consolidating from existing project
  docs (brownfield), follow its consolidation flow — a decision log from
  the consolidator plus a ratification walk with the user are mandatory
  before the layer counts as OK.
- Glossary at `paths.glossary` — terms used consistently in the PRD.
- ADR dir at `paths.adrDir` with a README registry
  (`templates/adr-README.template.md`, MADR format per
  `templates/adr.template.md`). Day-0 decisions from the interview
  become the first ADRs.
- Scaffold sources: `templates/PRD.template.md`,
  `templates/glossary.template.md`.

### 3. Plan layer

- Capability plan at `paths.plan`: vertical slices with the entry format
  and the shared per-slice DoD (see `sdd-loop:slice-plan` — offer to run
  it in generate mode once the PRD is ready; scaffold skeleton:
  `templates/capability-plan.template.md`).
- Traceability matrix at `paths.traceability`
  (`templates/traceability-matrix.template.md`). If the project runs a
  Markdown formatter and the matrix is a padded table without the
  template's `<!-- prettier-ignore -->` marker, flag it: the formatter
  pads every row to the widest cell, so widening one cell rewrites the
  whole table (field: 287 changed lines for a one-cell edit, a 1.1 MB
  file that is 79 KB compact). Fix: one-time conversion to compact
  rows under the marker.
- Assumptions/open-questions journal at `paths.journal`
  (`templates/assumptions-journal.template.md`).

### 4. Memory layer

- Current-state doc at `paths.currentState` — a snapshot, not a log:
  phase / done / next 1–2 tasks / blockers
  (`templates/current-state.template.md`).
- CLAUDE.md contains the **handoff protocol**: read order state → plan →
  specs → ADRs, plus the quality-gates and slice-workflow sections
  (`templates/claude-md-sections.template.md`). Merge into an existing
  CLAUDE.md — never clobber it.
- The **lessons file** at `paths.lessons` (`templates/lessons.template.md`,
  always English) holds the rules that act at one moment of a slice —
  proposal and design, task list and handoffs, review and closing —
  and CLAUDE.md's slice-workflow section points to it with the moment
  each section is read at. CLAUDE.md is re-read on every request; the
  lessons file is read once, at its moment.
- **CLAUDE.md size.** Report `wc -c` of CLAUDE.md and the estimate
  bytes ÷ 4 as tokens per request. Past ~24 KB (≈ 6k tokens) it is a
  GAP whose fix is the SPLIT below — also the fix for a project
  scaffolded before v0.6.0, whose CLAUDE.md still carries the moment
  rules (field: a CLAUDE.md of 15k tokens per request was about 30%
  of its owner's daily usage, and four retros applied no lesson
  because of it).
- **The split** (once per project, then kept by the retro):
  1. Walk CLAUDE.md block by block — the plugin's sections and every
     "lessons kept from the … retro" block — and give each rule a
     destination by WHEN it acts. It stays if it acts in every
     session: the read order, writing code and tests, committing and
     the gates, opening or closing a session, the ledger. It moves if
     it acts at one moment: writing a proposal, a design, a task list,
     an owner task or a handoff; freezing a review range, fixing a
     finding, archiving, the retro. A rule of one technology (a
     database's locks, a build tool) acts when that code is written:
     it stays, unless the project has a convention doc for that layer
     that CLAUDE.md points to.
  2. Show the table (rule in a few words → stays | section of the
     lessons file) with the sizes before and after, and move only
     what the user accepts.
  3. Move VERBATIM — the project's wording and its field cases are not
     rewritten, shortened or merged; a rule that appears twice is
     reported, not deduplicated silently. In a satellite, or a project
     on a branch-only layer, the lessons file is written where that
     project's `paths.lessons` points.
  4. Add the pointer paragraph of the slice-workflow section to
     CLAUDE.md, add `paths.lessons` to the config, and commit the
     split alone (`chore(sdd): split lessons out of CLAUDE.md`) —
     the diff must read as a pure move.
- **Template drift.** Plugin releases add rules to the CLAUDE.md
  sections template, the lessons template and the DoD in
  `sdd-loop:slice-plan`; an already-scaffolded project never receives
  them on its own. Read the plugin version from
  `../../.claude-plugin/plugin.json` (relative to this skill) and
  compare with `templatesVersion` in the config. When it is older or
  absent, reconcile RULE BY RULE, by meaning, not text: a template
  rule present in CLAUDE.md, the lessons file or the plan's DoD in any
  wording — including a stronger, project-specific one — is OK, in
  whichever of them it lives; an absent rule is a GAP listed with the
  proposed text and the file the template keeps it in. Merge only
  what the user accepts, never rewrite project wording, then set
  `templatesVersion` to the plugin version.
- **Superseded rules: the manual `/cost`.** Since v0.7.0 the ledger's
  cost is filled by a script (layer 7), so a project rule about the
  manual `/cost` is drift to REPLACE with the template's new rule,
  never a rule "present in another wording" and never kept beside the
  new one — a session that reads both follows the old one. Run
  `git grep -n '/cost'` and look in CLAUDE.md, the lessons file, the
  cycles README, the plan's DoD, the project's own skills, and what is
  still in flight (the current-state doc, open task lists, ready
  lines). Superseded: asking the owner for the figure, "type `/cost`
  in this terminal now", the `; /cost <id>: …` slot, the rules about
  `claude --resume` and about matching a pasted block to its row, "cost
  cell left empty, id in the handoff" in a close task. Show old → new
  per place and replace what the user accepts. Not superseded: the
  ledger and its row at session start, "a finished session does not
  wait for the owner", and history — closed ledgers, retros, journal
  entries, cells marked `(/cost)`.

### 5. Verification layer

- `verify` script in package.json: a blocking chain of the project's
  gates (typical TS chain: format check → lint → typecheck → static
  analysis → spec validation → unit tests → build; e2e intentionally NOT
  in verify — run targeted per slice). Compose it from the tools
  detected in the project; propose additions (e.g. a dead-code/dupes
  auditor) as recommendations, not hard failures.
- Run it once: `OK` requires a passing verify, not just an existing one.
- Lint in verify fails on warnings (`--max-warnings 0` or equivalent).
  Existing warnings are a GAP whose fix is fixing the code — never
  inline disables, rule downgrades, or ignore patterns added to reach
  green. Count existing inline disables and report those without a
  recorded decision; `@ts-expect-error` in type-level tests (the
  expected error is the assertion) is not a bypass.
- The format check does not see machine-local files. Formatters read
  the project's ignore files, not the user's global git excludes, so a
  harness-written file ignored only globally (`.claude/settings.local.json`,
  rewritten by Claude Code on permission grants) turns verify red for
  every session in the checkout and blocks every commit. Run the format
  check once; if such a file fails it, add it to the formatter's ignore
  file (field: the mobile app's gate went red mid-slice this way).
- Hooks: this plugin ships format-on-edit and verify-on-commit hooks —
  active automatically wherever the plugin is enabled. The commit gate
  includes the test guard (tests weaker than at HEAD are refused);
  `.claude/allow-test-changes` is the owner's exception list — never
  scaffold it, and report one that exists with the paths it lists. Check only that
  the project does not have conflicting duplicate hooks in
  `.claude/settings.json`. Resolution guidance: while the plugin is
  dev-loaded (`--plugin-dir`), keep the project-local hooks (the repo
  stays self-sufficient) and accept the duplicate firing in plugin-dev
  sessions; once the plugin is permanently enabled at project scope,
  remove the project duplicates so verify does not run twice per commit.

### 6. Maker ≠ checker

- The `sdd-loop:slice-reviewer` agent is available (comes with this
  plugin — verify the plugin is enabled at project scope so teammates
  get it too).
- CLAUDE.md documents the review DoD step; the freeze-range rule
  (`<first slice commit>^..<explicit end SHA>`, no commits until the
  verdict lands) is in the lessons file's "Review and closing"
  section (or still in CLAUDE.md, before the split).

### 7. Improvement loop

- `paths.cyclesDir` exists with a README carrying the retro and
  session-ledger templates (`templates/cycles-README.template.md`);
  CLAUDE.md carries the session-ledger rules; the lessons file exists
  for the retro to append to.
- **Session-costs script.** The project's CLAUDE.md names the command
  that fills the ledger's cost cells, and the command resolves. Missing
  → copy `templates/session-costs.py` to the project's `scripts/`
  (a copy, because the commands a session runs do not know the
  plugin's path) and put `python3 scripts/session-costs.py` in place
  of `{{SESSION_COSTS_COMMAND}}`. It finds the ledgers through
  `paths.cyclesDir`. A project that already has the script, or whose
  CLAUDE.md names another repository's copy, is OK: never overwrite
  it; if it differs from the template, report how in one line. A
  satellite gets no copy: its command is
  `python3 <primaryRoot>/scripts/session-costs.py`. Needs `python3`.
- **Cost files from the status line.** The script reads
  `~/.claude/session-costs/<session id>.json`, which only a status line
  can write: Claude Code hands it the cost after every answer, and a
  plugin cannot ship a `statusLine`. Check
  `ls ~/.claude/session-costs/$CLAUDE_CODE_SESSION_ID.json`: there →
  OK. Absent in a cloud session or `claude -p` → N/A. Absent in a
  terminal session → GAP; propose, showing the exact change to the
  user's GLOBAL settings, and write only after a yes to that change:
  1. Copy `templates/statusline-session-costs.sh` to `~/.claude/`
     (needs `jq`). If it is already there, do not overwrite it.
  2. Read the `statusLine` in force: project settings
     (`.claude/settings.local.json`, then `.claude/settings.json`) win
     over `~/.claude/settings.json`. Wrap the command where it is
     set — its text becomes the ONE quoted argument:
     `bash ~/.claude/statusline-session-costs.sh '<existing command>'`
     — and keep the other fields (`padding`, `refreshInterval`). In
     the shared project file this reaches teammates who lack the
     script: ask the user where to set it instead. No status line →
     the same command without an argument, in `~/.claude/settings.json`.
     A command with single quotes of its own goes into a script file
     first, and that file is wrapped.
  3. Before writing, feed the old and the new command the same sample
     JSON with no `session_id` (so no cost file is written): the
     output must be the same.
  4. After the next answer the file of this session exists; only then
     the row is OK. Refused → the row stays a GAP, and ledger cells
     get `not measured: no cost file`.
- The retro (`/sdd-loop:slice-retro`) is wired as the final DoD step in
  the capability plan and CLAUDE.md.

### 8. SDD working layer (recommended)

- OpenSpec (or equivalent) initialized: `openspec/config.yaml` present,
  `openspec validate --all --strict` wired into verify. If absent,
  offer to run `npx openspec init` (non-interactive) as part of the
  scaffold — but do NOT vendor or replace its skills, and hand-fill
  `config.yaml` with project context when init skips it.

### 9. Tooling (recommended, never blocking)

- MCP servers useful for the detected stack (e.g. framework docs
  servers, a browser-automation server for e2e debugging).
- Static analysis beyond ESLint (dead code, duplication, complexity)
  wired into verify.

## Output: readiness matrix

Always end the audit with one table:

| #   | Layer | Status | Evidence | Gap → offered fix |
| --- | ----- | ------ | -------- | ----------------- |

For `OK` rows put the concrete proof in Evidence (what was checked and
found) and leave the fix cell empty; only `GAP` rows carry a fix offer.

Then scaffold accepted fixes one layer at a time (suggest a
`chore(sdd): …` commit per layer). Re-run at the end of a full init to
prove convergence: the matrix must be all green / N/A.
