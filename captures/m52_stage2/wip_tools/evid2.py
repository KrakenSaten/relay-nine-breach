import os, glob, shutil, re, json, statistics
from PIL import Image

E = 'rnb/captures/m52_stage2'
shutil.rmtree(E, ignore_errors=True)
os.makedirs(E)


def scrub(t):
    t = re.sub(r'[A-Za-z]:[\\/]+Users[\\/]+[^\\/"\s]+[\\/]+AppData[\\/]+Local[\\/]+Temp[\\/]+claude[\\/]+s[\\/]+\d+[\\/]+scratchpad[\\/]+r[\\/]+', '<work>/', t)
    t = re.sub(r'[A-Za-z]:[\\/]+Users[\\/]+[^\\/"\s]+', '<home>', t)
    return t


def cp(src, dst):
    b = open(src, 'rb').read()
    t = None
    for enc in ('utf-8-sig', 'utf-16'):
        try:
            t = b.decode(enc)
            break
        except Exception:
            t = None
    if t is None:
        t = b.decode('latin-1')
    open(dst, 'w', encoding='utf-8', newline='\n').write(scrub(t).replace('\r\n', '\n'))


LOGS = ('fingerprint-1', 'fingerprint-lineage', 'cross-fingerprint', 'cross-state', 'cross-golden', 'golden-1', 'golden-lineage', 'component-state',
        'checkpoint-state-objectives', 'checkpoint-state-relay_core', 'checkpoint-state-extraction', 'scene-lint', 'detect-scene-lint')
for cfg in ('exe_baked', 'editor_baked', 'editor_procedural'):
    d = f'{E}/{cfg}'
    os.makedirs(d)
    cp(f'out/s2/{cfg}.txt', f'{d}/summary.txt')
    for n in ('summary.json', 'executable.json'):
        if os.path.exists(f'out/s2/{cfg}/{n}'):
            cp(f'out/s2/{cfg}/{n}', f'{d}/{n}')
    for run in sorted(os.listdir(f'out/s2/{cfg}')):
        r = f'out/s2/{cfg}/{run}/result.json'
        if os.path.exists(r):
            cp(r, f'{d}/{run}.result.json')
        l = f'out/s2/{cfg}/{run}/autotest_log.txt'
        if run in LOGS and os.path.exists(l):
            cp(l, f'{d}/{run}.log.txt')
cp('out/exp2/BUILD_INFO.json', f'{E}/BUILD_INFO_validation.json')
cp('f3/dist/BREACH_0.5.1/BUILD_INFO.json', f'{E}/BUILD_INFO_release.json')
for n in ('build_val.txt', 'build_rel.txt'):
    cp(f'out/s2/{n}', f'{E}/{n}')

# the two earlier acceptance passes, kept because runs failed in them
for name, src in (('pass_1_0bf5546', 's2_first'), ('pass_2_a1abc36', 's2_second')):
    os.makedirs(f'{E}/earlier_passes/{name}')
    for cfg in ('exe_baked', 'editor_baked', 'editor_procedural'):
        cp(f'out/{src}/{cfg}.txt', f'{E}/earlier_passes/{name}/{cfg}.summary.txt')
r = 'out/s2_first/editor_baked/checkpoint-state-relay_core'
for n in ('autotest_log.txt', 'checkpoint_relay_core_fingerprint_diff.txt'):
    cp(f'{r}/{n}', f'{E}/earlier_passes/pass_1_0bf5546/checkpoint-state-relay_core.{n}')
r = 'out/s2_second'
cp(f'{r}/editor_baked/checkpoint-state-extraction/checkpoint_extraction_fingerprint_diff.txt', f'{E}/earlier_passes/pass_2_a1abc36/checkpoint-state-extraction.fingerprint_diff.txt')
cp(f'{r}/exe_baked/golden-2/autotest_log.txt', f'{E}/earlier_passes/pass_2_a1abc36/exe_golden-2.log.txt')
cp(f'{r}/exe_baked/slowframes/stdout.txt', f'{E}/earlier_passes/pass_2_a1abc36/exe_slowframes.stdout.txt')

# load times
rows = {}
for l in open('out/final_s2.log', encoding='utf-8', errors='replace'):
    m = re.match(r'(exe|editor) (procedural|baked) (\d).*ready in (\d+) ms', l)
    if m:
        rows.setdefault((m.group(1), m.group(2)), []).append(int(m.group(4)))
with open(f'{E}/load_times.txt', 'w', encoding='utf-8', newline='\n') as f:
    f.write('Level ready time in ms (from creating the level to the end of its build() call, as the game records it).\n5 runs each, alternating, one session. "exe" is the exported validation build; it has no legacy builder.\n\n')
    for k in [('exe', 'baked'), ('editor', 'baked'), ('editor', 'procedural')]:
        v = sorted(rows[k])
        f.write(f'{k[0]:7s}{k[1]:11s} runs {rows[k]}  median {v[len(v)//2]}  min {v[0]}  max {v[-1]}\n')
    if os.path.exists('out/lt_stage1_vs_stage2.txt'):
        f.write('\n' + open('out/lt_stage1_vs_stage2.txt', encoding='utf-8').read())
print(open(f'{E}/load_times.txt').read())

# editing demonstration
d = f'{E}/editing'
os.makedirs(d)
for n in ('1_terminal_before', '1_terminal_after', '2_lamp_before', '2_lamp_after', '3_prop_before', '3_prop_after', 'game_office_before_after'):
    shutil.copy(f'out/demo/{n}.jpg', f'{d}/{n}.jpg')
cp('out/demo/edit.patch', f'{d}/edit.patch')
cp('out/demo/edits.txt', f'{d}/edits.txt')
cp('out/demo/fp/fingerprint_diff.txt', f'{d}/fingerprint_diff.txt')
shutil.copy('out/stage2_known_poses.jpg', f'{E}/known_poses_shadow_atlas.jpg')
for n in ('crop_g06_hall_deep.png',):
    Image.open('out/' + n).convert('RGB').save(f'{E}/known_pose_g06_detail.jpg', quality=90)
if os.path.exists('out/editor_level_s2.jpg'):
    shutil.copy('out/editor_level_s2.jpg', f'{E}/editor_level.jpg')
cp('out/export_audit_stage1.txt', f'{E}/export_audit_before.txt')
n = sum(len(f) for _, _, f in os.walk(E))
sz = sum(os.path.getsize(os.path.join(a, x)) for a, _, f in os.walk(E) for x in f)
print(n, 'files', sz // 1024, 'KB')
bad = [os.path.join(a, x) for a, _, f in os.walk(E) for x in f if x.endswith(('.txt', '.json', '.patch')) and re.search(r'Andr|ANDRWG', open(os.path.join(a, x), encoding='utf-8', errors='replace').read())]
print('unscrubbed:', bad)
