"""Writes scenes/levels/silent_outbreak/silent_outbreak_mission.tres (SILENT
OUTBREAK, the Six-Room Slice) from the tables below. Run from the project root:
    python -I tools/outbreak/make_mission.py
The definition is data; the places are the overlay's (silent_outbreak_overlay.gd)."""
import os

OUT = 'scenes/levels/silent_outbreak/silent_outbreak_mission.tres'

STAGES = [
    # id, objective, goals, next, ends
    ('awaken', 'GET OUT OF THE SECURITY OFFICE', ['reached_pump'], 'search', False),
    ('search', 'FIND OUT WHAT HAPPENED TO THE RESPONSE TEAM', ['pistol_taken'], 'key', False),
    ('key', 'FIND THE FREIGHT LIFT KEY - THE DUTY TECHNICIAN, SERVICE CORRIDOR C', ['key_taken'], 'call', False),
    ('call', 'CALL FREIGHT LIFT 2 FROM THE LOADING DOCK', ['lift_called'], 'lift', False),
    ('lift', 'SURVIVE UNTIL THE LIFT ARRIVES', ['lift_arrived'], 'board', False),
    ('board', 'GET ON THE LIFT', ['boarded'], 'done', False),
    ('done', '', [], '', True),
]
# id, kind (0 station, 1 area, 4 script), station, signal, area, seconds, stage
TRIGGERS = [
    ('reached_pump', 4, '', '', '', 0.0, 'awaken'),
    ('pistol_taken', 0, 'so_pistol', 'taken', '', 0.0, ''),
    ('suppressor_taken', 0, 'so_kitbag', 'taken', '', 0.0, ''),
    ('ammo_taken', 0, 'so_ammo_dock', 'taken', '', 0.0, ''),
    ('key_taken', 0, 'so_key', 'taken', '', 0.0, ''),
    ('lift_called', 0, 'lift_panel', 'done', '', 0.0, 'call'),
    ('lift_arrived', 4, '', '', '', 0.0, 'lift'),
    ('boarded', 1, '', '', 'extraction', 0.6, 'board'),
]
# name, on, delay, only_in_stage, respawn marker
CHECKPOINTS = [
    ('the office', 'stage:awaken', 0.5, 'awaken', ''),
    ('the last stand', 'pistol_taken', 0.4, '', 'so/respawn/gallery'),
    ('the medic', 'suppressor_taken', 0.5, '', 'so/respawn/tunnel'),
    ('the lift key', 'key_taken', 0.6, '', 'so/respawn/dock'),
]
# id, dormant, variant
ROSTER = [
    ('so_feed', False, {'state': 'feed', 'outfit': 'coverall', 'hat': 'none'}),
    ('so_pump_w', False, {'outfit': 'hivis', 'hat': 'hardhat'}),
    ('so_gal_s1', True, {'pose': 'lie', 'outfit': 'coverall', 'hat': 'none'}),
    ('so_gal_s2', True, {'pose': 'lie', 'outfit': 'hivis', 'hat': 'none'}),
    ('so_tunnel', False, {'outfit': 'coverall', 'hat': 'hardhat', 'ear_defenders': True, 'tint': 0.9}),
    ('so_batter', False, {'state': 'batter', 'door': 'D2', 'agitation': 0.85, 'outfit': 'coverall', 'hat': 'none'}),
    ('so_cor_w', False, {'outfit': 'hivis', 'hat': 'hardhat_white'}),
    ('so_cor_i', False, {'outfit': 'labcoat', 'hat': 'none'}),
    ('so_cor_s', True, {'pose': 'sit', 'outfit': 'coverall', 'hat': 'hardhat'}),
    ('so_dock_w', False, {'outfit': 'coverall', 'hat': 'none', 'visor': True}),
    ('so_dock_s', True, {'pose': 'lie', 'outfit': 'hivis', 'hat': 'hardhat'}),
    ('so_hall_1', True, {'pose': 'sit', 'outfit': 'coverall', 'hat': 'none'}),
    ('so_hall_2', True, {'pose': 'sit', 'outfit': 'hivis', 'hat': 'hardhat'}),
    ('so_hall_3', True, {'pose': 'sit', 'outfit': 'labcoat', 'hat': 'none'}),
]
KIT = '''{
"ammo": {
"pistol": [0, 0]
},
"pistol_start": false,
"health_segment": 25.0,
"hud": "res://scripts/outbreak/outbreak_hud.gd",
"loadout": {
"muzzle": "none"
},
"overrides": {
"pistol": {
"name": "P-12 DUTY PISTOL",
"reserve": 30,
"slots": ["muzzle"]
}
},
"tools": "res://scripts/outbreak/outbreak_kit.gd",
"weapons": ["pistol"]
}'''


def gd_val(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, str):
        return '"%s"' % v
    if isinstance(v, dict):
        return '{\n' + ',\n'.join('"%s": %s' % (k, gd_val(x)) for k, x in v.items()) + '\n}'
    if isinstance(v, list):
        return '[' + ', '.join(gd_val(x) for x in v) + ']'
    raise TypeError(v)


def strarr(a):
    return 'Array[String]([%s])' % ', '.join('"%s"' % x for x in a)


def main():
    ext = [
        ('mission_def', 'res://scripts/mission/mission_def.gd'),
        ('stage', 'res://scripts/mission/mission_stage.gd'),
        ('trigger', 'res://scripts/mission/mission_trigger.gd'),
        ('checkpoint', 'res://scripts/mission/mission_checkpoint.gd'),
        ('spawn', 'res://scripts/mission/mission_spawn.gd'),
        ('logic', 'res://scenes/levels/silent_outbreak/silent_outbreak_mission.gd'),
        ('infected', 'res://scripts/outbreak/infected.gd'),
    ]
    out = ['[gd_resource type="Resource" script_class="MissionDef" format=3]', '']
    for i, (n, p) in enumerate(ext):
        out.append('[ext_resource type="Script" path="%s" id="%s"]' % (p, n))
    out.append('[ext_resource type="PackedScene" path="res://scenes/levels/silent_outbreak/silent_outbreak_overlay.tscn" id="overlay"]')
    out.append('')
    subs = {'stages': [], 'triggers': [], 'checkpoints': [], 'roster': []}
    for sid, obj, goals, nxt, ends in STAGES:
        rid = 'st_' + sid
        subs['stages'].append(rid)
        out += ['[sub_resource type="Resource" id="%s"]' % rid, 'script = ExtResource("stage")', 'id = "%s"' % sid]
        if obj:
            out.append('objective = "%s"' % obj)
        if goals:
            out.append('goals = %s' % strarr(goals))
        if nxt:
            out.append('next = "%s"' % nxt)
        if ends:
            out.append('ends_mission = true')
        out.append('')
    for tid, kind, st, sig, area, secs, stage in TRIGGERS:
        rid = 'tr_' + tid
        subs['triggers'].append(rid)
        out += ['[sub_resource type="Resource" id="%s"]' % rid, 'script = ExtResource("trigger")', 'id = "%s"' % tid, 'kind = %d' % kind]
        if st:
            out.append('station = "%s"' % st)
        if sig:
            out.append('signal_name = "%s"' % sig)
        if area:
            out.append('area = "%s"' % area)
        if secs:
            out.append('seconds = %s' % secs)
        if stage:
            out.append('stage = "%s"' % stage)
        out.append('')
    for i, (name, on, delay, only, marker) in enumerate(CHECKPOINTS):
        rid = 'cp_%d' % i
        subs['checkpoints'].append(rid)
        out += ['[sub_resource type="Resource" id="%s"]' % rid, 'script = ExtResource("checkpoint")', 'name = "%s"' % name, 'on = "%s"' % on, 'delay = %s' % delay]
        if only:
            out.append('only_in_stage = "%s"' % only)
        if marker:
            out.append('respawn_marker = "%s"' % marker)
        out.append('label = "cp_%s"' % name.replace(' ', '_'))
        out.append('')
    for uid, dormant, variant in ROSTER:
        rid = 'un_' + uid
        subs['roster'].append(rid)
        out += ['[sub_resource type="Resource" id="%s"]' % rid, 'script = ExtResource("spawn")', 'id = "%s"' % uid, 'at_start = true']
        if dormant:
            out.append('dormant = true')
        out.append('unit = ExtResource("infected")')
        out.append('variant = %s' % gd_val(variant))
        out.append('')
    out += ['[resource]', 'script = ExtResource("mission_def")',
            'id = "substation_9b_silent_outbreak"', 'title = "Silent Outbreak"',
            'level_scene = "res://scenes/levels/substation_9b/substation_9b.tscn"',
            'logic = ExtResource("logic")', 'first_stage = "awaken"',
            'stages = Array[Resource]([%s])' % ', '.join('SubResource("%s")' % r for r in subs['stages']),
            'triggers = Array[Resource]([%s])' % ', '.join('SubResource("%s")' % r for r in subs['triggers']),
            'roster = Array[Resource]([%s])' % ', '.join('SubResource("%s")' % r for r in subs['roster']),
            'checkpoints = Array[Resource]([%s])' % ', '.join('SubResource("%s")' % r for r in subs['checkpoints']),
            'variables = {\n"taken": {}\n}',
            'tunables = {\n"lift_time": 50.0\n}',
            'restore_min_ammo = Array[int]([0])',
            'mode = "outbreak"',
            'card_note = "SUBSTATION 9-B  ·  NIGHT  ·  ALONE"',
            'card_summary = "Survival horror. You are the night-shift security officer of Substation 9-B, armed with a knife and a flashlight, the only quiet thing left in a building full of people who stopped being people. They hear you; they barely see you. Every sound has a cost."',
            'card_objective = "Reach Freight Lift 2. Survive the night."',
            'begin_label = "BEGIN"',
            'has_briefing = false',
            'title_card = Array[String](["SILENT OUTBREAK", "SUBSTATION 9-B  ·  02:47  ·  SECURITY OFFICE", "The lockdown has held for half an hour.", "A knife. A flashlight. Nothing else.", "Something is at the door."])',
            'kit = ' + KIT,
            'overlay = ExtResource("overlay")',
            'end_texts = %s' % gd_val({
                'win_kicker': 'SILENT OUTBREAK', 'win_title': 'YOU GOT OUT',
                'win_text': 'Freight Lift 2 carries you up out of Substation 9-B. Below, the building goes on listening.',
                'fail_kicker': 'SILENT OUTBREAK', 'fail_title': 'YOU WERE HEARD',
                'fail_text': 'The night shift of Substation 9-B has one more member.'}),
            '']
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(out))
    print('wrote', OUT)


if __name__ == '__main__':
    main()
