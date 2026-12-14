#!/usr/bin/env python3
"""Export audit: what the release export carries, and whether the game can reach it.

    python -I tools/export_audit/export_audit.py [--godot <console exe>] [--list]

The release preset exports every resource of the project except what its
exclude filter names. This tool answers two questions about that filter:

  1. Does it exclude anything the shipped game can reach?  (an error: the
     game would lose a texture, a sound or a scene without any message)
  2. What does the export still carry that nothing can reach?  (a listing:
     candidates for the exclude filter)

"Reach" is worked out conservatively, from files, not by running the game:

  * the main scene and every resource path written in project.godot;
  * every "res://..." string in the scripts that ship (scripts/ without
    scripts/test, no tools/). A path with a %-placeholder reaches every file
    that fits the pattern;
  * a path that ends in "/" (the script builds file names under it) reaches
    those entries of that folder whose name appears as a string anywhere in
    the shipped scripts;
  * everything those files depend on, as Godot reports it, and every
    resource path a text resource (.tscn, .tres) holds as a plain string
    (an @export_file property: the game root names its mission, the mission
    its level, that way).

The audit needs the project's import (the UID cache resolves uid://
references): it refuses to judge without it, and when any uid:// reference
does not resolve. It also proves on every run that it can see what it must:
each file listed in known_reachable.txt (a chain from the game root through a
string path, a level scene, a binary mesh, its material, to a texture; and
files the scripts reach by building a path) must come out reachable, or the
audit's own answer is not trusted (exit 2).

What it cannot see: a path assembled at run time from parts that never
appear as a string, and strings inside binary resources. Its list of
"no static reference found" files is therefore NOT proof that a file is
unused; never exclude or delete a file on the strength of that list alone.

Exit code 0: nothing reachable is excluded. 1: something is. 2: could not run
reliably (no import, unresolved uid://, the self-test chain not seen).
"""
import argparse
import fnmatch
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHIPPED_SCRIPT_DIRS = ['scripts']
NOT_SHIPPED = ['scripts/test/', 'scenes/test/']
# Excluded on purpose although their folder is reached: the separate
# ambient-occlusion, roughness and metal maps of a texture set are sources of
# its packed arm.jpg. MatLib loads albedo, arm and normal only.
SOURCE_ONLY = ['assets/textures/*/ao.jpg', 'assets/textures/*/rough.jpg', 'assets/textures/*/metal.jpg']
KNOWN_REACHABLE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'known_reachable.txt')


def res(path):
    return 'res://' + path.replace('\\', '/')


def rel(respath):
    return respath[len('res://'):]


def preset_filters(name):
    text = open(os.path.join(ROOT, 'export_presets.cfg'), encoding='utf-8').read()
    for block in re.split(r'(?m)^\[preset\.\d+\]\s*$', text)[1:]:
        if re.search(r'(?m)^name="%s"\s*$' % re.escape(name), block):
            m = re.search(r'(?m)^exclude_filter="(.*)"\s*$', block)
            return [p.strip() for p in m.group(1).split(',') if p.strip()]
    raise SystemExit('preset %r not found' % name)


def excluded(path, patterns):
    return any(fnmatch.fnmatchcase(path, p) for p in patterns)


def known_reachable(path=KNOWN_REACHABLE):
    """The self-test list: res:// paths the shipped game must reach."""
    out = []
    for line in open(path, encoding='utf-8'):
        line = line.split('#', 1)[0].strip()
        if line:
            out.append(line)
    return out


def reachable(deps, roots):
    """Every file reached from `roots` by following `deps`."""
    reach = set()
    stack = list(roots)
    while stack:
        f = stack.pop()
        if f in reach:
            continue
        reach.add(f)
        stack.extend(deps.get(f) or [])
    return reach


def find_godot():
    ps = os.path.join(ROOT, 'tools', 'find_godot.ps1')
    for shell in ('powershell', 'pwsh'):
        try:
            out = subprocess.run([shell, '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ps, '-Console'], capture_output=True, text=True, timeout=60)
            if out.returncode == 0 and out.stdout.strip():
                return out.stdout.strip().splitlines()[-1]
        except (OSError, subprocess.SubprocessError):
            continue
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--godot')
    ap.add_argument('--list', action='store_true', help='list every unreachable exported file')
    ap.add_argument('--deps', help='use an existing dependency dump instead of running Godot')
    args = ap.parse_args()

    if args.deps:
        deps = json.load(open(args.deps, encoding='utf-8'))
    else:
        if not os.path.exists(os.path.join(ROOT, '.godot', 'uid_cache.bin')):
            print('export audit: the project has not been imported (.godot/uid_cache.bin is missing); '
                  'uid:// references cannot be resolved. Run the import first.')
            return 2
        godot = args.godot or find_godot()
        if not godot:
            print('export audit: Godot not found (pass --godot)')
            return 2
        out = os.path.join(tempfile.mkdtemp(), 'deps.json')
        r = subprocess.run([godot, '--headless', '--path', ROOT, '--script', 'res://tools/export_audit/dump_dependencies.gd', '--', out.replace('\\', '/')], capture_output=True, text=True)
        if not os.path.exists(out):
            print('export audit: the dependency dump failed\n' + r.stdout[-2000:] + r.stderr[-2000:])
            return 2
        deps = json.load(open(out, encoding='utf-8'))
    meta = deps.pop('__meta__', None)
    if meta is not None:
        if not meta.get('uid_cache', False):
            print('export audit: the dependency dump ran without a UID cache; its result is not reliable')
            return 2
        if meta.get('unresolved_uids', 0):
            print('export audit: %d uid:// reference(s) did not resolve, e.g.:' % meta['unresolved_uids'])
            for x in meta.get('unresolved_samples', []):
                print('    ' + x)
            return 2
    files = set(f for f in deps if deps[f] is not None)

    # ---- what the shipped scripts name
    shipped = []
    for d in SHIPPED_SCRIPT_DIRS:
        for base, _dirs, names in os.walk(os.path.join(ROOT, d)):
            for n in names:
                p = os.path.relpath(os.path.join(base, n), ROOT).replace('\\', '/')
                if n.endswith('.gd') and not any(p.startswith(x) for x in NOT_SHIPPED):
                    shipped.append(p)
    literals = set()
    roots = {'res://project.godot'}
    patterns = []
    folders = []
    for p in shipped + ['project.godot']:
        text = open(os.path.join(ROOT, p), encoding='utf-8', errors='replace').read()
        for s in re.findall(r'"((?:[^"\\]|\\.)*)"', text):
            literals.add(s)
            if s.startswith('res://'):
                if '%' in s:
                    patterns.append(s)
                elif s.endswith('/'):
                    folders.append(s)
                else:
                    roots.add(s)
    for p in shipped:
        roots.add(res(p))
    for pat in patterns:
        rx = re.compile('^' + re.sub(r'%[0-9.]*[sdf]', '.*', re.escape(pat).replace('\\%', '%')) + '$')
        roots.update(f for f in files if rx.match(f))
    for folder in folders:
        for f in files:
            if f.startswith(folder):
                first = f[len(folder):].split('/')[0]
                if first in literals or os.path.splitext(first)[0] in literals:
                    roots.add(f)

    reach = reachable(deps, roots)

    # Self-test: the audit must see the chains it is known to have to see.
    blind = []
    for f in known_reachable():
        if f not in files:
            blind.append('%s (listed in known_reachable.txt, but not a resource of the project: update the list)' % f)
        elif f not in reach:
            blind.append(f)
    if blind:
        print('export audit: SELF-TEST FAILED - these files the game is known to reach were not found reachable:')
        for f in blind:
            print('    ' + f)
        print('  The audit cannot be trusted until it follows them again.')
        return 2

    excl = preset_filters('Windows Release')
    lost = sorted(f for f in reach if f in files and excluded(rel(f), excl) and not excluded(rel(f), SOURCE_ONLY) and not f.endswith('.gd') and f != 'res://project.godot')
    carried = sorted(f for f in files if f not in reach and not excluded(rel(f), excl) and not f.endswith('.gd'))

    def size(f):
        """Bytes this file puts into an export: its imported form if it has one, else itself."""
        path = os.path.join(ROOT, rel(f))
        imp = path + '.import'
        try:
            if os.path.exists(imp):
                dest = set(re.findall(r'"res://(\.godot/imported/[^"]+)"', open(imp, encoding='utf-8').read()))
                return sum(os.path.getsize(os.path.join(ROOT, d)) for d in dest if os.path.exists(os.path.join(ROOT, d)))
            return os.path.getsize(path)
        except OSError:
            return 0

    print('export audit (preset "Windows Release")')
    print('  project files considered: %d   reachable by the shipped game: %d   self-test: %d known chain files seen' % (len(files), len([f for f in reach if f in files]), len(known_reachable())))
    by_dir = {}
    for f in carried:
        k = '/'.join(rel(f).split('/')[:3])
        by_dir.setdefault(k, [0, 0])
        by_dir[k][0] += 1
        by_dir[k][1] += size(f)
    total = sum(v[1] for v in by_dir.values())
    print('  exported, no static reference found: %d files, %.1f MiB in the export' % (len(carried), total / 2 ** 20))
    print('  (not proof that they are unused: paths built at run time are invisible here; never exclude or delete on this list alone)')
    for k, v in sorted(by_dir.items(), key=lambda kv: -kv[1][1])[:12]:
        print('    %7.2f MiB  %4d  %s' % (v[1] / 2 ** 20, v[0], k))
    if args.list:
        for f in carried:
            print('    ' + f)
    if lost:
        print('  ERROR: the exclude filter removes %d file(s) the game can reach:' % len(lost))
        for f in lost:
            print('    ' + f)
        return 1
    print('  nothing the game can reach is excluded')
    return 0


if __name__ == '__main__':
    sys.exit(main())
