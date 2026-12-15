#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Fill the cost cells of the session ledgers (<cyclesDir>/*.sessions.md).

The status line keeps ~/.claude/session-costs/<session id>.json, the figure
/cost prints, up to date after every answer. This script copies it into the
ledger row with the same id, so nobody pastes or retypes a cost.

    python3 scripts/session-costs.py [--self] [<cycles dir> ...]

Without a directory: `paths.cyclesDir` of the .sdd/config.json next to the
script's parent directory, else docs/cycles there.

- An empty or "not measured" cell is filled; a figure below the file's is
  raised: the session went on after the cell was written, so an open session
  needs no special case.
- A cell with a pasted "(/cost)" figure is a measurement and is left alone.
- The running session's own row is skipped; --self (the retro, which sums the
  cells) fills it too.
- A session with more than one row is split by hand: reported, not written.

Scaffolded by sdd-loop's project-doctor (stdlib only).
"""
import glob
import json
import os
import re
import sys

COSTS = os.environ.get('SESSION_COSTS_DIR') or os.path.expanduser('~/.claude/session-costs')
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
ROW = re.compile(r'^\| *([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}) *\|.*\|([^|]*)\|\s*$')


def default_dir():
    try:
        with open(os.path.join(ROOT, '.sdd', 'config.json'), encoding='utf-8') as f:
            path = json.load(f)['paths']['cyclesDir']
    except (OSError, ValueError, KeyError, TypeError):
        path = 'docs/cycles'
    return os.path.normpath(os.path.join(ROOT, path))


def duration(ms):
    s = int(ms or 0) // 1000
    parts = [(s // 86400, 'd'), (s // 3600 % 24, 'h'), (s // 60 % 60, 'm'), (s % 60, 's')]
    return ' '.join('%d%s' % p for p in parts if p[0]) or '0s'


def measured(sid):
    try:
        with open(os.path.join(COSTS, sid + '.json'), encoding='utf-8') as f:
            d = json.load(f)
    except (OSError, ValueError):
        return None
    usd = round(d.get('cost_usd') or 0, 2)
    if usd <= 0:
        return None
    return usd, '$%.2f (API %s, wall %s)' % (usd, duration(d.get('api_ms')), duration(d.get('wall_ms')))


def main(argv):
    own = None if '--self' in argv else os.environ.get('CLAUDE_CODE_SESSION_ID')
    dirs = [a for a in argv if a != '--self'] or [default_dir()]
    files = [p for d in dirs for p in sorted(glob.glob(os.path.join(d, '*.sessions.md')))]
    if not files:
        sys.exit('no *.sessions.md in ' + ', '.join(dirs))
    text = {}
    for p in files:
        with open(p, encoding='utf-8', newline='') as f:
            text[p] = f.read().split('\n')
    rows = [(p, i, m) for p in files for i, l in enumerate(text[p]) for m in [ROW.match(l)] if m]
    ids = [m.group(1) for _, _, m in rows]
    changed = set()
    for p, i, m in rows:
        sid, cell = m.group(1), m.group(2).strip()
        where = '%s (%s)' % (sid, os.path.basename(p))
        if sid == own or '/cost)' in cell:
            continue
        blank = not cell or cell.startswith('not measured')
        found = measured(sid)
        if not found:
            if not cell:
                print('no cost file: ' + where)
            continue
        old = re.match(r'\$\s*(\d+(?:[.,]\d+)?)', cell)
        if not blank and (not old or found[0] - float(old.group(1).replace(',', '.')) < 0.005):
            continue
        if ids.count(sid) > 1:
            print('more than one row, split by hand: %s %s' % (where, found[1]))
            continue
        line = text[p][i]
        text[p][i] = line[:m.start(2)] + ' ' + found[1] + ' |'
        changed.add(p)
        print('%s: %s -> %s' % (where, cell or 'empty', found[1]))
    for p in changed:
        with open(p, 'w', encoding='utf-8', newline='') as f:
            f.write('\n'.join(text[p]))


if __name__ == '__main__':
    main(sys.argv[1:])
