---
name: slice-retro
description: Post-slice session retrospective — collect metrics and process friction, write the cycles doc for the slice, apply small process improvements. Run as the final DoD step at the end of a slice session (after archive), or when the user asks for a session/slice retro.
---

# Slice Retrospective

Analyze the just-finished slice session and turn friction into process
improvements. Preferably run at the END of the slice session, while the
dialogue is still in context; when it runs later in a fresh session (or
the slice spanned several), first reconstruct the dialogue from the
transcripts — see "Dialogue from transcripts". The retro artifact is
`<cyclesDir>/S-NN.md` (path, template pointer, and documentation
language come from
`.sdd/config.json`; default `docs/cycles/`). With `role: satellite` the
cycles dir lives in the primary repo via `primaryRoot` — one retro per
slice covers all involved repos; if the path is unreachable, ask the
user to grant access (`--add-dir` or
`permissions.additionalDirectories`) first.

This step is what makes the process self-improving: fixes applied here
land in the lessons file, CLAUDE.md, skills, and configs — the next
slice starts cheaper.

## Dialogue from transcripts (only when it is not in context)

Skip this section when the retro runs inside the slice session.

- **Where**: `~/.claude/projects/<slug>/*.jsonl`, slug = the repo's
  absolute path with every `/` replaced by `-`; one file per session,
  file name = session id (what `claude --resume <id>` takes). Subagent
  transcripts (the reviewer) sit in `<id>/subagents/` and carry
  `isSidechain: true` — skip those lines when reading the owner dialogue.
  Multi-repo slices: repeat per involved repo.
- **Which sessions**: the session ledger `<cyclesDir>/S-NN.sessions.md`
  lists them by id — use it. Only for a slice without a ledger, fall
  back to the sessions whose first-to-last timestamps overlap the
  slice's commits (`git log --format='%h %ad' --date=iso <first>^..<end>`),
  plus the propose session just before the first commit — it often has
  no commit of its own. The first user turn names the command
  (`<command-name>/opsx:apply` + `<command-args>`), which confirms the
  change. Each such file is one paid context — that count, not the
  planned sessions, goes into the cost metric.
- **What to extract** — `transcript-signals.py <file> "<verifyCommand>"`
  next to this skill (stdlib Python) prints all of it:
  - owner turns: `type: "user"` text, excluding `isMeta` entries (skill
    bodies, subagent hand-backs) and `<local-command-caveat>`;
  - rejected tool calls: a `tool_result` containing "The user doesn't
    want to proceed with this tool use", paired with the `tool_use` it
    rejected (for `AskUserQuestion` — the questions asked) and the next
    owner turn: the escalation-quality signal;
  - verify-gate blocks: a `tool_result` with `PreToolUse` + `BLOCKED` +
    the verify command — git cannot show them. The script prints the
    blocked command and the failing lines of the gate's output: name
    the failing check of every block in the metrics, and count apart
    the blocks whose command had steps chained before `git commit` —
    those are a rule violation, not a red check (field lesson: the
    script used to print the gate's hint, so seven blocks of one
    slice went into its retro as "which check failed — not measured";
    seven of the next slice's eight were one guard test);
  - model switches: `/model` commands and changes of `message.model`
    (a proposal on one model and an apply on another is a cost and a
    maker ≠ checker fact); the reviewer's model is `message.model` of
    the subagent's transcript, never the agent definition's pin or
    the author's assumption — correct the record if they differ;
  - pasted `/cost` / `/usage` (a user turn starting `Session\n\nTotal
    cost:`): the measured figure and the share past 150k;
  - idle gaps: > 30 min between the agent's turn and the next user
    entry — they explain wall-vs-API time and the cache misses `/cost`
    reports.
- **Cost**: a session with no pasted `/cost` is priced from the
  transcript only as a floor, and not at all for models without known
  rates — ask the user for its `/cost`, naming the exact session id:
  typed in that session's own terminal if it is still open (a local
  command, it wakes nothing), and the block pasted HERE together with
  that id. A session whose terminal is gone stays `not measured`,
  with the transcript floor. A `/cost` block carries no session id: write it into the
  row whose id came with it, never by order or by an ordinal ("the
  third session" — the ledger also counts proposal and owner-probe
  rows); two blocks or no id → ask. Check the block's model and wall
  duration against the row before writing. A block from a resumed
  session whose total reads zero (`0.0000` dollars) is not a
  measurement: the cell gets
  `not measured: /cost after resume printed 0` and the transcript
  floor, marked as an estimate (field lesson: every `/cost` typed
  after `claude --resume` — four of four in a month — printed zero;
  the blocks taken in the still-open terminal were whole). Never write a dollar
  sign followed by a digit in a skill body: the harness reads it as an
  argument placeholder (field lesson: this very line reached a retro
  session as "reads `<slice id>.0000`").
- **Privacy**: the retro artifact quotes owner turns sparingly (the
  words that carry the lesson) and never pastes raw transcript content.

## Signal sources (walk all four)

1. **Dialogue**: where did the user have to correct or re-explain
   something; how many times was a decision escalated to the user; which
   decisions the agent made on its own that should have been escalated;
   misunderstandings and re-work loops.
2. **Git history of the slice**: `git log` for the slice's commits —
   commit count, reverts/fixups, how many times the pre-commit verify
   gate blocked a commit and why.
3. **Tooling**: static-analysis false positives (needed config edits?),
   hook failures or annoyances, spec-validation errors, flaky tests,
   build-cache issues. Count each flaky test's appearances across ALL
   the slice's contexts — gate blocks in the transcripts, reviewer
   runs, "not reproduced" notes — and name the test with its count in
   the metrics; a test flaky in two or more contexts becomes a proposal
   for its own task, since a per-session "seen twice, fix it" rule
   never fires when every session sees it once (field lesson: one test
   stayed "recorded, not fixed" through four sessions and a proposal
   commit, each seeing it for the first time). The count runs ACROSS
   retros too: grep the cycles dir for the test's file name, and do the
   same for a row the DoD runs report as "known red". One that an
   earlier retro already named is not proposed a second time — it goes
   into the current-state doc's "Next" as a queued task of its own, as
   one of this retro's apply-now fixes (field lesson: a red row stood
   "known" in the records of at least five contexts and a flaky
   signature stub in five over two changes; retro after retro proposed
   a task, each session paid reruns to prove "not this change", and
   "1 failed — known" masks a new red in the same file).
4. **Documentation and settings vs reality**: which statements in the
   PRD / capability plan / CLAUDE.md / lessons file / skills / SDD
   rules turned out
   inaccurate, outdated, or missing; where the configured process
   diverged from what was actually practiced. If the installed plugin
   is newer than `templatesVersion` in the config, add "run
   `/sdd-loop:project-doctor` to reconcile template drift" to the
   proposals — the doctor does the rule-by-rule merge, not the retro.

## Metrics

Record in the artifact, marking estimates as estimates:

- **Time**: calendar session time; approximate net human time (reviews,
  answers, corrections).
- **Tokens/cost**: the session ledger `<cyclesDir>/S-NN.sessions.md` is
  the source — sum its cost cells, count its rows as paid contexts, and
  name every row still empty or `not measured` (for an empty one ask
  for its `/cost` from the still-open terminal before writing the
  metric; the retro session adds its own row too). Without a ledger: rough
  estimate from session length and tool usage;
  ask the user for the exact `/cost` figure and record theirs if given —
  never present an estimate as measured. For multi-session slices, sum
  per-session `/cost` figures — preferably the ones each session's
  closing task recorded; a past session is readable only while its
  terminal is open, a resumed one prints zero — and count paid contexts, not planned
  sessions (a session split by an owner pause is two contexts);
  transcript-derived estimates are a
  LOWER BOUND — subagent usage is billed separately (field data: ~11%
  undercount) — and must be marked as such. Also record the cost-vs-
  context distribution when available (share of spend past 150k) — it
  drives the session-hygiene guidance.
- **Iterations**: verify-gate blocks, re-work loops until DoD; flaky
  tests by name with the number of contexts each appeared in.
- **Defects**: bugs found in THIS slice that belong to previous slices.
- **Spec adherence**: deviations from FR/NFR/ADR; decisions the agent
  took without escalation.

## Improvements

Split findings into two buckets:

- **Apply now (max 3 per retro)** — small, reversible process fixes:
  skill wording, CLAUDE.md clarifications, hook tweaks, linter/SDD
  config rules. Apply, list them in the artifact, and commit with the
  retro (`chore(S-NN): retro ...`). A lesson has an ADDRESS, chosen
  by when it acts. CLAUDE.md is re-read on every request, so it takes
  only a lesson that must act in every session — writing code and
  tests, committing, opening or closing a session. A lesson that acts
  at one moment goes to the lessons file (`paths.lessons` in the
  config, default `<cyclesDir>/lessons.md`), into the section of that
  moment — "Proposal and design", "Task list and handoffs", "Review
  and closing" — as one bullet: the rule, then the field case in a
  clause. No lessons file yet → the lesson still goes to CLAUDE.md,
  and "run `/sdd-loop:project-doctor` to split the lessons out of
  CLAUDE.md" joins the proposals. Friction that broke a rule the
  project ALREADY has (in either file) is recorded as a violation,
  not written a second time (field lesson: an owner's `/usage` showed
  CLAUDE.md at 15k tokens per request, about 30% of the day's usage,
  and four retros applied nothing because of it). Count the violation
  ACROSS retros like a flaky test: grep the cycles dir for it. A rule
  an earlier retro already recorded as violated is not a prose
  problem — a third wording will be skipped like the first two.
  Propose what makes it mechanical: a hook or a gate check, a slot in
  the task line or the handoff that the session executes, a task in
  the current-state doc's "Next" (field lesson: "a fix chained before
  `git commit`" stood as "a violation, not a new lesson" in five
  retros of two repos, and "a session held its context waiting for
  the owner" in six).
- **Propose only** — anything normative or structural: PRD, ADRs,
  glossary, journal entries, DoD changes, new tools. NEVER edit these
  from the retro; record the proposal in the artifact and, where the
  project convention requires, draft the journal/ADR entry for the user
  to confirm.

## Procedure

1. Identify the slice ID (S-NN) and its commit range; if the slice's
   dialogue is not in this context, reconstruct it first (see
   "Dialogue from transcripts").
2. Walk the four signal sources; collect metrics.
3. Write `<cyclesDir>/S-NN.md` per the template in
   `<cyclesDir>/README.md`, in the documentation language from the
   config.
4. Apply the "apply now" fixes (≤3), each at its address (see
   "Improvements"), and stage them together with the artifact.
5. Update the current-state doc if the retro changed next steps.
6. Summarize to the user: metrics, top friction, what was changed, what
   awaits their decision.
