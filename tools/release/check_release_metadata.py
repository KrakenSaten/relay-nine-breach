#!/usr/bin/env python3
"""Release metadata check: one version, and export presets that agree.

    python -I tools/release/check_release_metadata.py [--root <project>]

The version authority is `config/version` in project.godot (X.Y.Z). Nothing
else may state a different version. This check fails (exit 1) when:

  * project.godot has no X.Y.Z version, or its description names another one;
  * an export preset's file_version or product_version is not X.Y.Z.0;
  * an export path names a version (dist/BREACH_<v>...) other than X.Y.Z;
  * the executable metadata shared by every preset differs between presets
    (company, product, description, copyright, trademarks, icon, signing);
  * a preset and its ARM64 counterpart would export different content
    (export filter, include and exclude filters, custom features apart
    from the ARM64 tag, texture formats, PCK embedding);
  * a preset's architecture does not match its name (x86_64 / arm64).

It changes nothing. tools/build_release.ps1 runs it before every build; CI
runs it on every pull request. Exit 0: consistent. 1: inconsistent. 2: a
file is missing or cannot be read.
"""
import argparse
import os
import re
import sys

DEFAULT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# Executable metadata every preset must carry identically.
SHARED_OPTIONS = [
    'application/company_name', 'application/product_name', 'application/file_description',
    'application/copyright', 'application/trademarks', 'application/icon', 'codesign/enable',
]
# What decides the content of an export: must match between a preset and its
# ARM64 counterpart, so the two packages carry the same game.
CONTENT_KEYS = ['export_filter', 'include_filter', 'exclude_filter', 'script_export_mode', 'encrypt_pck']
CONTENT_OPTIONS = ['texture_format/s3tc_bptc', 'texture_format/etc2_astc', 'binary_format/embed_pck']
ARM64_SUFFIX = ' ARM64'
ARM64_FEATURE = 'windows_arm64'


def parse_cfg(text):
    """Minimal reader for Godot's ConfigFile text: {section: {key: raw value}}."""
    sections = {}
    cur = None
    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith(';'):
            continue
        m = re.match(r'^\[([^\]]+)\]$', s)
        if m:
            cur = sections.setdefault(m.group(1), {})
            continue
        if cur is None or '=' not in s:
            continue
        k, v = s.split('=', 1)
        cur[k.strip()] = v.strip()
    return sections


def unquote(v):
    if v is not None and len(v) >= 2 and v[0] == '"' and v[-1] == '"':
        return v[1:-1]
    return v


def presets(cfg):
    """[(name, preset section, options section)] in file order."""
    out = []
    i = 0
    while 'preset.%d' % i in cfg:
        p = cfg['preset.%d' % i]
        out.append((unquote(p.get('name', '')), p, cfg.get('preset.%d.options' % i, {})))
        i += 1
    return out


def check(root):
    problems = []
    notes = []
    try:
        with open(os.path.join(root, 'project.godot'), encoding='utf-8') as f:
            project = f.read()
        with open(os.path.join(root, 'export_presets.cfg'), encoding='utf-8') as f:
            cfg = parse_cfg(f.read())
    except OSError as e:
        return None, ['cannot read project files: %s' % e], []

    m = re.search(r'(?m)^config/version="([^"]*)"\s*$', project)
    if not m or not re.fullmatch(r'\d+\.\d+\.\d+', m.group(1)):
        return None, ['project.godot: config/version is missing or not X.Y.Z (%r)' % (m.group(1) if m else None)], []
    version = m.group(1)
    file_version = version + '.0'
    notes.append('version authority: project.godot config/version = %s' % version)

    d = re.search(r'(?m)^config/description="([^"]*)"\s*$', project)
    if d:
        for v in re.findall(r'(?<![\d.])\d+\.\d+\.\d+(?![\d.])', d.group(1)):
            if v != version:
                problems.append('project.godot: config/description names version %s, not %s' % (v, version))

    ps = presets(cfg)
    if not ps:
        problems.append('export_presets.cfg: no presets found')
    by_name = {}
    for name, p, o in ps:
        by_name[name] = (p, o)
        for key in ('application/file_version', 'application/product_version'):
            got = unquote(o.get(key))
            if got != file_version:
                problems.append('preset "%s": %s is %r, expected "%s" (from config/version)' % (name, key, got, file_version))
        path = unquote(p.get('export_path', '')) or ''
        for v in re.findall(r'BREACH_(\d+\.\d+\.\d+)', path):
            if v != version:
                problems.append('preset "%s": export_path %r names version %s, not %s' % (name, path, v, version))
        arch = unquote(o.get('binary_format/architecture'))
        want_arch = 'arm64' if name.endswith(ARM64_SUFFIX) else 'x86_64'
        if arch != want_arch:
            problems.append('preset "%s": architecture is %r, expected %r' % (name, arch, want_arch))
        feats = [f.strip() for f in (unquote(p.get('custom_features', '')) or '').split(',') if f.strip()]
        if name.endswith(ARM64_SUFFIX) != (ARM64_FEATURE in feats):
            problems.append('preset "%s": the %s feature tag must be set on ARM64 presets and only there' % (name, ARM64_FEATURE))

    if ps:
        first_name, _, first_o = ps[0]
        for key in SHARED_OPTIONS:
            ref = first_o.get(key)
            for name, _, o in ps[1:]:
                if o.get(key) != ref:
                    problems.append('preset "%s": %s is %s, but preset "%s" has %s (executable metadata must be identical)' % (name, key, o.get(key), first_name, ref))

    for name, (p, o) in by_name.items():
        if name.endswith(ARM64_SUFFIX):
            continue
        twin = name + ARM64_SUFFIX
        if twin not in by_name:
            notes.append('preset "%s" has no ARM64 counterpart' % name)
            continue
        tp, to = by_name[twin]
        for key in CONTENT_KEYS:
            if p.get(key) != tp.get(key):
                problems.append('presets "%s" and "%s" differ in %s: the two packages would not carry the same game' % (name, twin, key))
        for key in CONTENT_OPTIONS:
            if o.get(key) != to.get(key):
                problems.append('presets "%s" and "%s" differ in %s' % (name, twin, key))
        feats = sorted(f.strip() for f in (unquote(p.get('custom_features', '')) or '').split(',') if f.strip())
        tfeats = sorted(f.strip() for f in (unquote(tp.get('custom_features', '')) or '').split(',') if f.strip() and f.strip() != ARM64_FEATURE)
        if feats != tfeats:
            problems.append('presets "%s" and "%s" differ in custom features (%s / %s, apart from %s)' % (name, twin, feats, tfeats, ARM64_FEATURE))
    return version, problems, notes


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--root', default=DEFAULT_ROOT)
    args = ap.parse_args()
    version, problems, notes = check(args.root)
    for n in notes:
        print('  ' + n)
    if version is None:
        print('release metadata check could not run:')
        for p in problems:
            print('  ' + p)
        return 2
    if problems:
        print('RELEASE METADATA INCONSISTENT (%d problem(s)):' % len(problems))
        for p in problems:
            print('  - ' + p)
        return 1
    print('release metadata consistent: version %s in project.godot and every export preset' % version)
    return 0


if __name__ == '__main__':
    sys.exit(main())
