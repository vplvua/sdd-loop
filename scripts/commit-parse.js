#!/usr/bin/env node
// Parses a Bash command for the verify gate (pre-commit-verify.sh).
// Reads the command from SDD_CMD and prints one JSON object:
//   {"status":"none"}  — no `git commit` in command position
//   {"status":"ok"}    — a commit with nothing (or only allowed steps) before it
//   {"status":"chain","step":…,"first":…,"then":…} — a step chained before
//                        the commit, with the two commands to run instead
//                        (`then` keeps the `cd`/assignment context the
//                        commit needs)
//
// The command is MASKED before matching: the bodies of quoted strings and
// heredocs are blanked, so a phrase or a parenthesis inside them is text,
// not shell (field lessons: `'src/app/(tabs)/…'` read as a step, S-18; a
// heredoc or a grep pattern holding «git commit» blocked as a commit,
// release 1.3.0 С1b and S-34 twice). Positions are kept, so the original
// text is sliced by the masked match.

const cmd = process.env.SDD_CMD || "";

function mask(s) {
  const out = s.split("");
  let i = 0;
  const pending = []; // heredoc delimiters waiting for the next newline
  const blank = (a, b) => {
    for (let k = a; k < b; k++) if (out[k] !== "\n") out[k] = "_";
  };
  while (i < s.length) {
    const c = s[i];
    if (c === "\\") { i += 2; continue; }
    if (c === "'") {
      const j = s.indexOf("'", i + 1);
      const end = j < 0 ? s.length : j;
      blank(i + 1, end);
      i = end + 1;
      continue;
    }
    if (c === '"') {
      let j = i + 1;
      while (j < s.length && s[j] !== '"') j += s[j] === "\\" ? 2 : 1;
      blank(i + 1, Math.min(j, s.length));
      i = j + 1;
      continue;
    }
    if (c === "<" && s[i + 1] === "<" && s[i + 2] !== "<") {
      const m = /^<<(-?)[ \t]*(['"]?)([A-Za-z_][A-Za-z0-9_]*)\2/.exec(s.slice(i));
      if (m) { pending.push({ strip: m[1] === "-", tag: m[3] }); i += m[0].length; continue; }
    }
    if (c === "\n" && pending.length) {
      let p = i + 1;
      while (pending.length) {
        const { strip, tag } = pending.shift();
        for (;;) {
          if (p >= s.length) break;
          const nl = s.indexOf("\n", p);
          const lineEnd = nl < 0 ? s.length : nl;
          const line = s.slice(p, lineEnd);
          const closes = (strip ? line.replace(/^\t+/, "") : line) === tag;
          if (closes) { p = lineEnd; break; }
          blank(p, lineEnd);
          p = lineEnd + 1;
        }
      }
      i = p;
      continue;
    }
    i++;
  }
  return out.join("");
}

const masked = mask(cmd);
// SDD_MASK=1: print the masked command and stop (owner-file-guard.sh
// asks whether a file name stands in command text or only inside quotes).
if (process.env.SDD_MASK) { process.stdout.write(masked); process.exit(0); }
const re = /(^|[;&|(\n])[ \t]*git[ \t]+(-\S+[ \t]+(\S+[ \t]+)?)*commit([ \t]|$)/m;
const m = re.exec(masked);
if (!m) { console.log(JSON.stringify({ status: "none" })); process.exit(0); }

const start = m.index + m[1].length;
const prefixMasked = masked.slice(0, start).replace(/\d*>>?&?[ \t]*[^\s;&|]+/g, (r) => " ".repeat(r.length));

// Allowed before the commit: `cd`, git's index and read commands, read-only
// filters, and a bare assignment whose value runs nothing (field lesson:
// `P=/abs/path;` before `git -C "$P" commit` blocked three sessions of
// e2e-database-isolation).
const allowed = /^(cd\s+\S+|git\s+(-C\s+\S+\s+)?(add|status|diff|log|show|rev-parse|branch)\b[^]*|(head|tail|cut|wc|grep|sort|ls)\b[^]*|(export\s+)?[A-Za-z_][A-Za-z0-9_]*=\S*)$/;
const context = /^(cd\s+\S+|(export\s+)?[A-Za-z_][A-Za-z0-9_]*=\S*)$/;

// Split the masked prefix at separators, keeping offsets into the original.
const parts = [];
const sep = /&&|\|\||[;|&(\n]/g;
let last = 0, s;
while ((s = sep.exec(prefixMasked))) {
  parts.push([last, s.index]);
  last = s.index + s[0].length;
}
parts.push([last, prefixMasked.length]);

const steps = parts
  .map(([a, b]) => ({ masked: prefixMasked.slice(a, b).trim(), orig: cmd.slice(a, b).trim() }))
  .filter((p) => p.masked);

// An assignment that runs a command ($(…) or a backtick) is a step.
const runs = (p) => /\$\(|`/.test(p.orig) && /^(export\s+)?[A-Za-z_][A-Za-z0-9_]*=/.test(p.masked);
const bad = steps.filter((p) => !allowed.test(p.masked) || runs(p));
if (!bad.length) { console.log(JSON.stringify({ status: "ok" })); process.exit(0); }

const oneLine = (t) => t.replace(/\s+/g, " ").trim();
const cmd1 = cmd.slice(0, start).replace(/(\s|&&|\|\||;|&|\()*$/, "").trim();
const ctx = steps.filter((p) => context.test(p.masked) && !runs(p)).map((p) => p.orig);
const commitPart = cmd.slice(start).trim();
const cmd2 = [...ctx, commitPart].join(" && ");
console.log(JSON.stringify({ status: "chain", step: oneLine(bad[0].orig).slice(0, 120), first: cmd1, then: cmd2 }));
