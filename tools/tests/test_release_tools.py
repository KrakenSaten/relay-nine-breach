"""Unit tests of the engine-free release and audit tools (CI: Repository checks).

    python -I -m unittest discover -s tools/tests -t tools/tests -v

They build small synthetic projects in a temporary folder; nothing in the
repository is changed. The export-audit tests use synthetic dependency dumps
(--deps), so no Godot is needed.
"""
import contextlib
import importlib.util
import io
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

TOOLS = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO = os.path.dirname(TOOLS)


def rmtree(path):
    """shutil.rmtree that also removes read-only files (git objects on Windows)."""
    def force(func, p, _exc):
        os.chmod(p, stat.S_IWRITE)
        func(p)
    if sys.version_info >= (3, 12):
        shutil.rmtree(path, onexc=force)
    else:
        shutil.rmtree(path, onerror=force)


def load(name, rel):
    spec = importlib.util.spec_from_file_location(name, os.path.join(TOOLS, rel))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


meta = load('check_release_metadata', 'release/check_release_metadata.py')
repo = load('check_repository', 'release/check_repository.py')
audit = load('export_audit', 'export_audit/export_audit.py')

PRESET = '''[preset.{i}]

name="{name}"
platform="Windows Desktop"
custom_features="{features}"
export_filter="all_resources"
include_filter="*.ico"
exclude_filter="{exclude}"
export_path="dist/BREACH_{path_version}{suffix}/Breach.exe"
script_export_mode=2
encrypt_pck=false

[preset.{i}.options]

texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
binary_format/embed_pck=true
binary_format/architecture="{arch}"
codesign/enable=false
application/icon="res://icon.ico"
application/file_version="{fv}"
application/product_version="{fv}"
application/company_name="Example"
application/product_name="Example Game"
application/file_description="{desc}"
application/copyright="(c) Example"
application/trademarks=""
'''


def project(version='1.2.3', description='Example 1.2.3'):
    return '[application]\n\nconfig/name="Example"\nconfig/description="%s"\nconfig/version="%s"\n' % (description, version)


def presets(arm_fv='1.2.3.0', arm_path='1.2.3', arm_exclude='docs/*', desc_arm='Example (development build)'):
    rows = [
        dict(name='Windows Release', features='', exclude='docs/*', path_version='1.2.3', suffix='', arch='x86_64', fv='1.2.3.0', desc='Example (development build)'),
        dict(name='Windows Release ARM64', features='windows_arm64', exclude=arm_exclude, path_version=arm_path, suffix='_arm64', arch='arm64', fv=arm_fv, desc=desc_arm),
    ]
    return ''.join(PRESET.format(i=i, **r) for i, r in enumerate(rows))


class ReleaseMetadataTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(rmtree, self.dir)

    def run_check(self, proj, pres):
        with open(os.path.join(self.dir, 'project.godot'), 'w', encoding='utf-8') as f:
            f.write(proj)
        with open(os.path.join(self.dir, 'export_presets.cfg'), 'w', encoding='utf-8') as f:
            f.write(pres)
        return meta.check(self.dir)

    def test_consistent(self):
        version, problems, _ = self.run_check(project(), presets())
        self.assertEqual(version, '1.2.3')
        self.assertEqual(problems, [])

    def test_stale_arm64_version_is_reported(self):
        # The defect of audit finding BR-12: ARM64 presets one version behind.
        _, problems, _ = self.run_check(project(), presets(arm_fv='1.2.2.0', arm_path='1.2.2'))
        text = '\n'.join(problems)
        self.assertIn('file_version', text)
        self.assertIn('product_version', text)
        self.assertIn('export_path', text)

    def test_description_must_be_shared(self):
        _, problems, _ = self.run_check(project(), presets(desc_arm='Example (M4 mission)'))
        self.assertTrue(any('file_description' in p for p in problems), problems)

    def test_arm64_content_must_match(self):
        _, problems, _ = self.run_check(project(), presets(arm_exclude='docs/*, assets/*'))
        self.assertTrue(any('exclude_filter' in p for p in problems), problems)

    def test_project_description_version(self):
        _, problems, _ = self.run_check(project(description='Example 1.2.2'), presets())
        self.assertTrue(any('config/description' in p for p in problems), problems)

    def test_missing_version(self):
        version, problems, _ = self.run_check('[application]\n', presets())
        self.assertIsNone(version)
        self.assertTrue(problems)

    def test_repository_presets_are_consistent(self):
        # The real project: the check that build_release.ps1 and CI run.
        version, problems, _ = meta.check(REPO)
        self.assertIsNotNone(version)
        self.assertEqual(problems, [])


class RepositoryCheckTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(rmtree, self.dir)
        subprocess.run(['git', 'init', '-q', self.dir], check=True)

    def add(self, rel, text):
        path = os.path.join(self.dir, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'w', encoding='utf-8') as f:
            f.write(text)
        subprocess.run(['git', '-C', self.dir, 'add', rel], check=True)

    def test_unpinned_action_is_reported(self):
        self.add('.github/workflows/a.yml', 'permissions:\n  contents: read\njobs:\n  x:\n    steps:\n      - uses: actions/checkout@v4\n')
        problems = repo.check_workflows(self.dir)
        self.assertTrue(any('not pinned' in p for p in problems), problems)

    def test_pinned_action_passes(self):
        self.add('.github/workflows/a.yml', 'permissions:\n  contents: read\njobs:\n  x:\n    steps:\n      - uses: actions/checkout@' + 'a' * 40 + ' # v5.1.0\n      - uses: ./local\n')
        self.assertEqual(repo.check_workflows(self.dir), [])

    def test_missing_permissions_is_reported(self):
        self.add('.github/workflows/a.yml', 'jobs:\n  x:\n    steps:\n      - uses: ./local\n')
        self.assertTrue(repo.check_workflows(self.dir))

    def test_profile_path_is_found_and_redacted(self):
        # Built at run time, so this file does not itself hold such a path.
        self.add('logs/run.txt', 'capture C:/' + 'Users/SomePerson/AppData/Local/Temp/x.png\n')
        problems = repo.check_private_paths(self.dir)
        self.assertEqual(len(problems), 1)
        self.assertNotIn('SomePerson', problems[0])
        self.assertIn('<redacted>', problems[0])

    def test_placeholders_are_not_reported(self):
        self.add('docs/a.md', 'C:\\Users\\<user>\\AppData and %USERPROFILE% and /home/$USER/x and C:\\Users\\Public\n')
        self.assertEqual(repo.check_private_paths(self.dir), [])

    def test_repository_is_clean(self):
        self.assertEqual(repo.check_private_paths(REPO), [])
        self.assertEqual(repo.check_workflows(REPO), [])


class ExportAuditTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(rmtree, self.dir)

    def run_audit(self, deps):
        path = os.path.join(self.dir, 'deps.json')
        with open(path, 'w', encoding='utf-8') as f:
            json.dump(deps, f)
        argv = sys.argv
        sys.argv = ['export_audit.py', '--deps', path]
        out = io.StringIO()
        try:
            with contextlib.redirect_stdout(out):
                code = audit.main()
        finally:
            sys.argv = argv
        return code, out.getvalue()

    def complete_deps(self):
        """A dump in which every known-reachable file is reached the way the real project reaches it."""
        chain = audit.known_reachable()
        deps = {f: [] for f in chain}
        deps['res://scenes/game.tscn'] = ['res://scenes/levels/substation_9b/substation_9b_mission.tres']
        deps['res://scenes/levels/substation_9b/substation_9b_mission.tres'] = ['res://scenes/levels/substation_9b/substation_9b.tscn']
        deps['res://scenes/levels/substation_9b/substation_9b.tscn'] = ['res://scenes/levels/substation_9b/rooms/control.tscn']
        deps['res://scenes/levels/substation_9b/rooms/control.tscn'] = ['res://assets/models/meshes/SchoolChair_01/SchoolChair_01_Mesh.res', 'res://assets/decals/grime_streak_1.png']
        deps['res://assets/models/meshes/SchoolChair_01/SchoolChair_01_Mesh.res'] = ['res://assets/models/materials/SchoolChair_01/SchoolChair_01.tres']
        deps['res://assets/models/materials/SchoolChair_01/SchoolChair_01.tres'] = ['res://assets/models/ph/SchoolChair_01_SchoolChair_01_diff_1k.jpg', 'res://assets/models/ph/SchoolChair_01_SchoolChair_01_nor_gl_1k.jpg']
        deps['__meta__'] = {'uid_cache': True, 'unresolved_uids': 0, 'string_edges': 2}
        return deps

    def test_reachable_follows_edges(self):
        self.assertEqual(audit.reachable({'a': ['b'], 'b': ['c'], 'c': None}, ['a']), {'a', 'b', 'c'})

    def test_complete_dump_passes(self):
        code, out = self.run_audit(self.complete_deps())
        self.assertEqual(code, 0, out)

    def test_selftest_catches_the_string_path_blind_spot(self):
        # The dump before M6.0: no edge from the mission to its level scene.
        deps = self.complete_deps()
        deps['res://scenes/levels/substation_9b/substation_9b_mission.tres'] = []
        code, out = self.run_audit(deps)
        self.assertEqual(code, 2, out)
        self.assertIn('SELF-TEST FAILED', out)

    def test_no_uid_cache_is_refused(self):
        deps = self.complete_deps()
        deps['__meta__']['uid_cache'] = False
        self.assertEqual(self.run_audit(deps)[0], 2)

    def test_unresolved_uids_are_refused(self):
        deps = self.complete_deps()
        deps['__meta__']['unresolved_uids'] = 3
        self.assertEqual(self.run_audit(deps)[0], 2)

    def test_excluded_reachable_file_fails(self):
        deps = self.complete_deps()
        # A level room reaches a file the release preset excludes.
        deps['res://scenes/levels/substation_9b/rooms/control.tscn'].append('res://docs/secret_texture.png')
        deps['res://docs/secret_texture.png'] = []
        code, out = self.run_audit(deps)
        self.assertEqual(code, 1, out)


if __name__ == '__main__':
    unittest.main()
