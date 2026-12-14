#!/usr/bin/env python3
"""Repository hygiene checks that need no engine (CI runs them on every pull request).

    python -I tools/release/check_repository.py [--root <repo>]

  workflows      every third-party action in .github/workflows is pinned to a
                 full commit SHA (a tag can be moved; a SHA cannot), and every
                 workflow states its token permissions.
  private paths  no tracked text file contains a local user-profile path
                 (C:\\Users\\<name>\\..., /home/<name>/..., /Users/<name>/...).
                 Placeholders such as <user>, %USERNAME% or $env:... are fine.
                 Matches are printed with the name redacted, so the check
                 itself never repeats what it found.

Exit 0: clean. 1: a problem was found. 2: the checks could not run.
"""
import argparse
import os
import re
import subprocess
import sys

DEFAULT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

USES = re.compile(r'^\s*-?\s*uses:\s*([^\s#]+)\s*(#.*)?$')
PINNED = re.compile(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+@[0-9a-f]{40}$')
# A user-profile path with a real name in it: the name segment starts with a
# letter or a digit, so placeholders (<user>, %USERNAME%, $env:..., ${...},
# {user}) and this pattern's own source do not match.
PROFILE = re.compile(r'(?i)(?:\b[a-z]:[\\/]{1,2}users[\\/]{1,2}|(?<![\w.])/home/|(?<![\w.])/users/)([a-z0-9][^\\/\s"\'<>|:*?]*)')
# Generic accounts that are not a person.
NOT_PERSONAL = {'public', 'default', 'all users', 'runneradmin', 'runner', 'user', 'username', 'name', 'you', 'example'}


def tracked_files(root):
    out = subprocess.run(['git', '-C', root, 'ls-files', '-z'], capture_output=True, check=True)
    return [p for p in out.stdout.decode('utf-8', 'replace').split('\0') if p]


def check_workflows(root):
    problems = []
    wdir = os.path.join(root, '.github', 'workflows')
    if not os.path.isdir(wdir):
        return problems
    for name in sorted(os.listdir(wdir)):
        if not name.endswith(('.yml', '.yaml')):
            continue
        path = os.path.join(wdir, name)
        text = open(path, encoding='utf-8').read()
        if not re.search(r'(?m)^permissions:', text):
            problems.append('%s: no top-level "permissions:" (the token would get the repository default)' % name)
        for n, line in enumerate(text.splitlines(), 1):
            m = USES.match(line)
            if not m:
                continue
            ref = m.group(1)
            if ref.startswith('./') or ref.startswith('docker://'):
                continue
            if not PINNED.match(ref):
                problems.append('%s:%d: action "%s" is not pinned to a full commit SHA' % (name, n, ref))
            elif not (m.group(2) or '').strip():
                problems.append('%s:%d: pinned action "%s" has no "# vX.Y.Z" comment naming its release' % (name, n, ref))
    return problems


def redact(text, match):
    s, e = match.span(1)
    return text[max(0, match.start() - 20):s] + '<redacted>' + text[e:e + 40]


def check_private_paths(root):
    problems = []
    for rel in tracked_files(root):
        path = os.path.join(root, rel)
        try:
            with open(path, 'rb') as f:
                data = f.read(4 * 1024 * 1024)
        except OSError:
            continue
        if b'\0' in data[:8192]:
            continue   # binary
        text = data.decode('utf-8', 'replace')
        for n, line in enumerate(text.splitlines(), 1):
            for m in PROFILE.finditer(line):
                if m.group(1).lower() in NOT_PERSONAL:
                    continue
                problems.append('%s:%d: user-profile path: ...%s...' % (rel, n, redact(line, m)))
    return problems


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--root', default=DEFAULT_ROOT)
    args = ap.parse_args()
    try:
        results = [('workflows', check_workflows(args.root)), ('private paths', check_private_paths(args.root))]
    except (OSError, subprocess.SubprocessError) as e:
        print('repository checks could not run: %s' % e)
        return 2
    bad = 0
    for title, problems in results:
        if problems:
            bad += len(problems)
            print('%s: %d problem(s)' % (title, len(problems)))
            for p in problems[:50]:
                print('  - ' + p)
        else:
            print('%s: ok' % title)
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
