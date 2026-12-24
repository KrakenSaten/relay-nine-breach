<#
.SYNOPSIS
  Runs the targeted validation set and fails if any run does not end as expected.

.DESCRIPTION
  Each run is judged on BOTH its process exit code and the verdict in its
  result.json (see scripts/test/validation.gd):
      0 PASS / NO_CHECKS    1 FAIL (application)    2 INVALID (machine)    3 INCOMPLETE
      4 SKIPPED (the mode needs a rendering device this process does not have)
  A run that leaves no result.json, or leaves it INCOMPLETE, is never a pass.

  Every run belongs to one category:
      logic      GPU-independent: game logic, level and checkpoint state,
                 navigation, mission flow. Runs headless (no GPU, no window).
                 Captures such a run takes for a person to look at are not
                 taken headless; result.json lists them ("captures_skipped").
      rendering  judged on rendered pictures (golden captures). Needs a GPU.
      machine    judged on this machine's frame times, window or input
                 device. Needs a real display and GPU.
  Manual gameplay acceptance (playing the mission, judging look, sound and
  feel) is not automated by any set.
  Nor is a run during which the Windows session state changed (lock, unlock,
  display or lid): it is listed as NOT ACCEPTED and the set ends with exit 2.
  The display and the machine are kept awake while the set runs.

  The harness self-tests are expected to end 1, 2 and 3: they prove that the
  harness can report failure at all. The "detect-" runs of the regression set
  change the level on purpose and are expected to end 1 (FAIL): they prove
  that the fingerprint and the golden captures notice a change.

.PARAMETER Set
  quick   stability, mouse, licence notices, harness self-tests           (about 2 minutes)
  full    quick + forced slow-frame combat + the scripted M4 mission   (about 6 minutes)
  regression   full + the level safety net of M5.2 stage 0          (about 20 minutes):
               level fingerprint and golden captures against validation/baseline/
               (each twice, to show the result repeats), seven runs with a
               deliberate change that must be caught, and the navigation,
               checkpoint, door and crawlway tests.
  logic   every run of the regression set in the "logic" category, and
          nothing else: the GPU-independent suite. With -Headless it is what
          CI runs on every pull request and every push to the default branch.

.PARAMETER Headless
  Start every run with --headless (dummy renderer, no window, no GPU work).
  Runs of the "rendering" and "machine" categories are then not started: the
  summary lists them as SKIPPED with the reason, they never count as passed,
  and the set ends with exit code 4 if any was skipped. Headless runs are not
  GPU validation. References are never recorded headless.

.PARAMETER Level
  baked (default)   the facility as the game ships it: the scenes under
                    scenes/levels/ and scenes/components/. Compared with its
                    own references (validation/baseline/substation_9b/scene_level)
                    and, as a lineage check, with the frozen stage 0 references.
                    From the editor it is also compared directly with the
                    level built in code.
  procedural        the level built in code by tools/legacy_level/ (legacy
                    tooling; editor only, it is not part of an export),
                    against the frozen stage 0 references.

.PARAMETER RecordBaseline
  Do not validate: overwrite the references of the scene-based level
  (validation/baseline/substation_9b/scene_level) with the fingerprint, golden
  captures, component state and checkpoint dumps of the current build. See
  validation/README.md for when that is legitimate. The stage 0 references
  are frozen and are never written.

.PARAMETER Exe
  Run an exported validation build instead of the editor binary.
  The executable must come from tools/build_release.ps1 -Preset Validation:
  the BUILD_INFO.json beside it must match the file (SHA-256) and name the
  commit this repository is at, built from a clean tree, and this tree must
  still be clean. Otherwise nothing is run (exit 2).

.PARAMETER AllowUnverifiedExe
  Run an executable that fails the check above. The summary says so.

.PARAMETER RenderingDriver
  Start every run with --rendering-driver <name> (vulkan or d3d12) instead of
  the project's default. Each run's result.json records the driver that was
  actually used.

.PARAMETER TimeoutSec
  Longest a single run may take. The game's own watchdog is set 30 s shorter
  (--timeout), so a run that hangs normally ends INCOMPLETE with its log
  written; if it does not, the process is killed and the run is INCOMPLETE.

.EXIT CODES
  0 every run ended as expected; 1 a run did not (application); 2 the only
  problems were machine problems (INVALID, session change), or nothing was
  run; 3 Godot not found; 4 every run that ran ended as expected, but some
  runs were skipped (not run: they need a rendering device).

.EXAMPLE
  pwsh tools/validate.ps1 -Set full
  pwsh tools/validate.ps1 -Set logic -Headless
#>
param(
    [ValidateSet('quick', 'full', 'regression', 'logic')] [string]$Set = 'quick',
    [string]$Exe = '',
    [ValidateSet('', 'vulkan', 'd3d12')] [string]$RenderingDriver = '',
    [string]$Out = '',
    [int]$TimeoutSec = 600,
    [switch]$RecordBaseline,
    [switch]$AllowUnverifiedExe,
    [ValidateSet('procedural', 'baked')] [string]$Level = 'baked',
    # Run only the runs whose name matches this wildcard (for repeating one run
    # after a machine problem). The summary of a partial set says so.
    [string]$Only = '',
    [switch]$Headless
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Out) { $Out = Join-Path $root 'captures\_validate' }

if ($Exe -and $Level -eq 'procedural') { Write-Host 'The level built in code is legacy tooling and is not part of an export: -Level procedural runs from the editor only.'; exit 2 }
if ($Headless -and $RecordBaseline) { Write-Host 'References are never recorded headless: the dummy renderer draws nothing. Record them on the reference machine.'; exit 2 }
if ($Headless -and $RenderingDriver) { Write-Host '-Headless and -RenderingDriver exclude each other.'; exit 2 }
if ($Exe) {
    $bin = (Resolve-Path $Exe).Path
    $pre = @()
    $problems = @()
    $infoPath = Join-Path (Split-Path -Parent $bin) 'BUILD_INFO.json'
    $exeHash = (Get-FileHash -LiteralPath $bin -Algorithm SHA256).Hash.ToLower()
    $head = 'unknown'; $treeNow = @('git not available')
    if (Get-Command git -ErrorAction SilentlyContinue) {
        $h = & git -C $root rev-parse HEAD 2>$null
        if ($LASTEXITCODE -eq 0 -and $h) { $head = "$h".Trim(); $treeNow = @(& git -C $root status --porcelain | ForEach-Object { "$_" }) }
    }
    $info = $null
    if (Test-Path -LiteralPath $infoPath) { $info = Get-Content -LiteralPath $infoPath -Raw | ConvertFrom-Json } else { $problems += 'no BUILD_INFO.json beside the executable' }
    if ($info) {
        if ($info.sha256 -ne $exeHash) { $problems += 'the executable is not the file BUILD_INFO.json describes (SHA-256 differs)' }
        if ($info.preset -notin @('Windows Validation', 'Windows Validation ARM64')) { $problems += "built with preset '$($info.preset)', not 'Windows Validation' or 'Windows Validation ARM64'" }
        if (-not $info.tree_clean) { $problems += 'built from a tree with uncommitted changes' }
        if ($info.commit -ne $head) { $problems += "built from commit $($info.commit), but this repository is at $head" }
    }
    if ($treeNow.Count -gt 0) { $problems += "this working tree has $($treeNow.Count) uncommitted change(s)" }
    $exeIdentity = [ordered]@{ executable = (Split-Path -Leaf $bin); architecture = $(if ($info -and $info.architecture) { $info.architecture } else { 'x64' }); sha256 = $exeHash; commit = $(if ($info) { $info.commit } else { 'unknown' }); repository_head = $head; verified = ($problems.Count -eq 0); problems = $problems }
    if ($problems.Count -gt 0) {
        Write-Host 'The executable cannot be tied to the code being validated:'
        $problems | ForEach-Object { Write-Host "  - $_" }
        if (-not $AllowUnverifiedExe) { Write-Host 'Nothing was run. Rebuild with tools/build_release.ps1 -Preset Validation from a clean tree, or pass -AllowUnverifiedExe.'; exit 2 }
        Write-Host 'Running anyway (-AllowUnverifiedExe); the results do not validate this commit.'
    } else {
        Write-Host "Executable verified: commit $head, SHA-256 $exeHash"
    }
} else {
    $bin = & (Join-Path $PSScriptRoot 'find_godot.ps1')
    if (-not $bin) { Write-Host 'Godot 4.7.2 not found (see README).'; exit 3 }
    $pre = @('--path', $root)
}
if ($RenderingDriver) { $pre += @('--rendering-driver', $RenderingDriver); Write-Host "Rendering driver forced: $RenderingDriver" }
if ($Headless) { $pre = @('--headless') + $pre; Write-Host 'Headless: dummy renderer, no window. Runs that need a rendering device are listed as SKIPPED and not started.' }

# name, user args, expected exit code, expected verdict[, category]
# The category is "logic" unless it is named (see the description above).
$runs = @(
    @('stability',           @('--rv_stability'),             0, 'PASS'),
    @('mouse',               @('--rv_mouse'),                 0, 'PASS', 'machine'),
    @('legal',               @('--rv_legal'),                 0, 'PASS'),
    @('selftest-pass',       @('--rv_selftest=pass'),         0, 'PASS'),
    @('selftest-fail',       @('--rv_selftest=fail'),         1, 'FAIL'),
    @('selftest-env',        @('--rv_selftest=env'),          2, 'INVALID'),
    @('selftest-incomplete', @('--rv_selftest=incomplete'),   3, 'INCOMPLETE'),
    @('selftest-skip',       @('--rv_selftest=skip'),         4, 'SKIPPED')
)
if ($Set -in 'full', 'regression', 'logic') {
    $runs += ,@('slowframes', @('--rv_slowframes'), 0, 'PASS', 'machine')
    $runs += ,@('m4mission', @('--m4mission'), 0, 'PASS')
}
if ($Set -in 'regression', 'logic') {
    # Two sets of references:
    #   $ref0   recorded from the level built in code (stage 0, plus the stage 1
    #           component state and the 0.5.1 checkpoint dumps). Frozen: nothing
    #           in this script writes there.
    #   $ref    recorded from the scene-based level, which is the level the game
    #           ships (validation/baseline/substation_9b/scene_level).
    $ref0 = (Join-Path $root 'validation/baseline/substation_9b').Replace([char]92, [char]47)
    $ref = "$ref0/scene_level"
    # Node-count lines of the census that differ between the two levels for
    # structural reasons, with the exact difference each must show, and the one
    # state line that differs by design (docs/REPORT_M52_STAGE2.md, section 4).
    # Since stage 3 the level also holds the mission's 45 named places (17
    # markers, 28 spawn points) as Marker3D nodes, and since stage 4 six more
    # (the debris field and five dust volumes): 28 + 45 + 6 = 79; and the
    # mission node has one child, its logic script.
    $lineage = @('--reference_is_subset', '--fp_structural=census:Level|Node3D:177', '--fp_structural=census:Level|Marker3D:79', '--fp_structural=census:Mission|Node:1',
                 '--fp_ignore=state:level|Node3D|0.000,0.000,0.000|var bed_table')
    # Since stage 3 the mission's stations are connected to the mission runner's
    # one trigger handler instead of nine handlers of the old mission script.
    # These nine "what is this signal connected to" lines therefore differ from
    # every reference recorded before stage 3 and are reported, not judged,
    # against those (docs/REPORT_M52_STAGE3.md); the references of the
    # scene-based level hold the new values and are compared in full.
    $rewired = @(
        'breaker_lever.gd|StaticBody3D|41.000,0.000,-2.150|signal done', 'breaker_lever.gd|StaticBody3D|49.850,4.200,-20.000|signal done',
        'capacitor_stack.gd|StaticBody3D|15.500,0.000,-47.500|signal destroyed', 'capacitor_stack.gd|StaticBody3D|22.000,0.000,-59.500|signal destroyed',
        'capacitor_stack.gd|StaticBody3D|28.500,0.000,-47.500|signal destroyed',
        'hold_station.gd|StaticBody3D|0.150,0.000,8.600|signal done', 'hold_station.gd|StaticBody3D|3.600,0.000,-12.850|signal done',
        'relay_console.gd|Node3D|27.000,0.000,-37.000|signal completed', 'relay_console.gd|Node3D|27.000,0.000,-37.000|signal connected'
    ) | ForEach-Object { "--fp_ignore=state:$_" }
    # The approved door-frame correction (commit 7a376c3, 2026-12-12) changed 12
    # mesh lines on purpose. Against references recorded before it, exactly
    # those lines must have changed exactly as listed; nothing else is excused.
    # The same edit moves five uniform-shadow captures past the limits (measured
    # against a pre-correction set on the same adapter and driver): reported,
    # not judged, against the stage 0 captures and the level built in code.
    # See validation/lineage_exceptions/README.md.
    $frameFix = '--fp_changed=' + (Join-Path $root 'validation/lineage_exceptions/2026-12-12_door_frames.txt').Replace([char]92, [char]47)
    $frameFixPoses = '--golden_known=g01_dock,g03_corridor,g04_office,g10_pump_floor,g11_tunnel'
    $runs += ,@('fingerprint-comparer', @('--rv_fingerprint_selftest'), 0, 'PASS')
    if ($Level -eq 'baked') {
        $fp = @('--rv_fingerprint', "--baseline=$ref/fingerprint.txt")
        $gold = @('--rv_golden', "--golden=$ref/golden")
        if (-not $Exe) {
            $runs += ,@('scene-lint', @('--rv_scene_lint'), 0, 'PASS')
            $runs += ,@('detect-scene-lint', @('--rv_scene_lint', '--lint_dir=res://validation/fixtures/scene_lint'), 1, 'FAIL')
        }
        $runs += ,@('component-state', @('--rv_state', "--baseline=$ref/component_state.txt"), 0, 'PASS')
        $runs += ,@('fingerprint-1', $fp, 0, 'PASS')
        $runs += ,@('fingerprint-2', $fp, 0, 'PASS')
        $runs += ,@('golden-1', $gold, 0, 'PASS', 'rendering')
        $runs += ,@('golden-2', $gold, 0, 'PASS', 'rendering')
        # The captures must not depend on how long the game took to start: the
        # same comparison with 60 more frames drawn before the capture profile.
        $runs += ,@('golden-late-start', ($gold + '--golden_pre_frames=60'), 0, 'PASS', 'rendering')
        # Against the stage 0 references: the fingerprint must hold every stage 0
        # line apart from the structural ones; the captures must match in all 18
        # poses, with every light given the same-sized shadow slot on both sides
        # (the reference set recorded that way by the stage 0 code; see
        # validation/README.md and docs/REPORT_M52_STAGE3.md, section 4a).
        $runs += ,@('fingerprint-lineage', (@('--rv_fingerprint', "--baseline=$ref0/fingerprint.txt") + $lineage + $frameFix), 0, 'PASS')
        $runs += ,@('golden-lineage', @('--rv_golden', '--golden_shadows=uniform', "--golden=$ref0/golden_uniform", $frameFixPoses), 0, 'PASS', 'rendering')
        if (-not $Exe) {
            # The legacy builder is not in an export, so these run from the
            # editor only: the scene-based level against the level built in
            # code, in the same session. Captures with equal shadow slots for
            # every light (all 18 poses judged); component state line by line.
            $xdir = ((Join-Path $Out 'cross-procedural') -replace [regex]::Escape([string][char]92), '/')
            # Made here, not by the first run that writes into it: headless, the
            # golden run that used to create it is not started.
            New-Item -ItemType Directory -Force $xdir | Out-Null
            $runs += ,@('cross-procedural-golden', @('--level=procedural', '--rv_golden', '--golden_shadows=uniform', "--write_golden=$xdir/golden"), 0, 'NO_CHECKS', 'rendering')
            $runs += ,@('cross-golden', @('--rv_golden', '--golden_shadows=uniform', "--golden=$xdir/golden", $frameFixPoses), 0, 'PASS', 'rendering')
            $runs += ,@('cross-procedural-state', @('--level=procedural', '--rv_state', "--write_baseline=$xdir/component_state.txt"), 0, 'NO_CHECKS')
            $runs += ,@('cross-state', (@('--rv_state', "--baseline=$xdir/component_state.txt") + $lineage), 0, 'PASS')
            # The level built in code fills its MultiMesh through the renderer,
            # which alone keeps the instances: headless (dummy renderer) its
            # bounds cannot be read back (the same reason tools/legacy_level's
            # baker refuses --headless). So this pair needs a renderer.
            $runs += ,@('cross-procedural-fingerprint', @('--level=procedural', '--rv_fingerprint', "--write_baseline=$xdir/fingerprint.txt"), 0, 'NO_CHECKS', 'rendering')
            $runs += ,@('cross-fingerprint', (@('--rv_fingerprint', "--baseline=$xdir/fingerprint.txt") + $lineage[1..2] + $frameFix), 0, 'PASS', 'rendering')
        }
        foreach ($cp in 'objectives', 'relay core', 'extraction') {
            $runs += ,@("checkpoint-state-$($cp.Replace(' ', '_'))", (@("--rv_cpstate=$cp", "--baseline_dir=$ref/checkpoint", "--lineage_dir=$ref0/checkpoint_0_5_1") + $lineage[1..4] + $rewired + $frameFix), 0, 'PASS')
        }
    } else {
        # The level built in code (legacy tooling, editor only), against the
        # frozen references it was recorded from. Variables added to scripts
        # since then appear as extra lines, which the lineage rule reports.
        # The fingerprint gained a section (reverb zones) in stage 2, so the
        # stage 0 file is compared as "nothing of it missing or changed".
        $fp = @('--rv_fingerprint', "--baseline=$ref0/fingerprint.txt", '--reference_is_subset', $lineage[3])
        $gold = @('--rv_golden', "--golden=$ref0/golden")
        $runs += ,@('component-state', (@('--rv_state', "--baseline=$ref0/component_state.txt", '--reference_is_subset') + $rewired), 0, 'PASS')
        $runs += ,@('fingerprint-1', $fp, 0, 'PASS')
        $runs += ,@('golden-1', $gold, 0, 'PASS', 'rendering')
        foreach ($cp in 'objectives', 'relay core', 'extraction') {
            $runs += ,@("checkpoint-state-$($cp.Replace(' ', '_'))", (@("--rv_cpstate=$cp", "--lineage_dir=$ref0/checkpoint_0_5_1", $lineage[3]) + $rewired), 0, 'PASS')
        }
    }
    foreach ($k in 'prop_shift', 'mesh_hide', 'light_dim', 'collider_shift') {
        $runs += ,@("detect-fingerprint-$k", ($fp + "--perturb=$k"), 1, 'FAIL')
    }
    foreach ($k in 'prop_shift', 'mesh_hide', 'light_dim') {
        $runs += ,@("detect-golden-$k", ($gold + "--perturb=$k"), 1, 'FAIL', 'rendering')
    }
    # The mission as data (stage 3): the shipped definition against its level,
    # and the same runner on a level and a mission that are not Substation 9-B.
    $runs += ,@('mission-definition', @('--rv_mission_def'), 0, 'PASS')
    if ($Level -eq 'baked') {
        $runs += ,@('mission-fixture', @('--mission=res://scenes/test/mission_fixture/fixture_mission.tres', '--rv_mission_fixture'), 0, 'PASS')
    }
    # The GameRoot (stage 4): what the root scene is, three restarts in a row,
    # and a mission definition that does not exist, which must end the run
    # (exit 3, nothing written) instead of leaving a window open.
    $runs += ,@('gameroot', @('--rv_gameroot'), 0, 'PASS')
    # The start as a player gets it: loading screen, briefing, DEPLOY, a restart
    # from a checkpoint and a restart of the mission, driven with real input
    # events. It needs a real window: pointer hover, mouse capture and the
    # transitions are judged, so it cannot pass headless.
    $runs += ,@('briefing-flow', @('--ui_flow', '--rv_briefing'), 0, 'PASS', 'machine')
    $runs += ,@('gameroot-missing-mission', @('--mission=res://scenes/test/no_such_mission.tres', '--rv_gameroot'), 3, 'MISSING')
    $runs += ,@('navigation', @('--m4nav'), 0, 'PASS')
    $runs += ,@('checkpoint', @('--m4cp'), 0, 'PASS')
    $runs += ,@('checkpoint-ammo', @('--rv_ammocp'), 0, 'PASS')
    $runs += ,@('checkpoint-extraction', @('--rv_cpx'), 0, 'PASS')
    $runs += ,@('doors', @('--rv_doors', "--baseline=$ref0/doors_audit.txt"), 0, 'PASS')
    $runs += ,@('crawlway', @('--rv_crawl'), 0, 'PASS')
    # M6.0: what a restart from a checkpoint restores, twice in a row, on the
    # test level (stage clock, timer triggers, door leaves, operator, units),
    # and the local telemetry store on synthetic events only.
    if ($Level -eq 'baked') {
        $runs += ,@('checkpoint-fidelity', @('--mission=res://scenes/test/mission_fixture/fixture_checkpoint_mission.tres', '--rv_cpfidelity'), 0, 'PASS')
    }
    $runs += ,@('telemetry', @('--rv_telemetry'), 0, 'PASS')
    # SILENT OUTBREAK: both missions load, and sound, alarm and bottles behave.
    if ($Level -eq 'baked') {
        $runs += ,@('outbreak-night', @('--mission=res://scenes/levels/substation_9b/night_shift_mission.tres', '--rv_outbreak'), 0, 'PASS')
        $runs += ,@('outbreak-surface', @('--mission=res://scenes/levels/surface_station/surface_mission.tres', '--rv_outbreak'), 0, 'PASS')
        # The story: its chapters follow one another, one scene load for each.
        $runs += ,@('story', @('--rv_story'), 0, 'PASS')
    }
}
if ($Set -eq 'logic') {
    $runs = @($runs | Where-Object { $_.Count -lt 5 -or $_[4] -eq 'logic' })
}

if ($RecordBaseline) {
    # Replaces the references of the scene-based level with what the current
    # build produces. Only for an intended, reviewed change to the level; see
    # validation/README.md. The stage 0 references are never written.
    if ($Level -ne 'baked') { Write-Host 'References are recorded from the scene-based level only (-Level baked).'; exit 2 }
    $ref = (Join-Path $root 'validation/baseline/substation_9b/scene_level').Replace([char]92, [char]47)
    $runs = @(
        @('record-fingerprint', @('--rv_fingerprint', "--write_baseline=$ref/fingerprint.txt"), 0, 'NO_CHECKS'),
        @('record-golden',      @('--rv_golden', "--write_golden=$ref/golden"),                0, 'NO_CHECKS'),
        @('record-state',       @('--rv_state', "--write_baseline=$ref/component_state.txt"),  0, 'NO_CHECKS'),
        @('record-checkpoint-objectives', @('--rv_cpstate=objectives', "--write_baseline_dir=$ref/checkpoint"), 0, 'PASS'),
        @('record-checkpoint-relay_core', @('--rv_cpstate=relay core', "--write_baseline_dir=$ref/checkpoint"), 0, 'PASS'),
        @('record-checkpoint-extraction', @('--rv_cpstate=extraction', "--write_baseline_dir=$ref/checkpoint"), 0, 'PASS')
    )
}

# Keep the display and the machine awake for the length of the set, and note
# every change of the Windows session state (lock, unlock, display or lid
# state: Kernel-Power event 566) that falls inside a run. One acceptance pass
# of M5.2 stage 2 had a run end without a verdict and a capture run that did
# not repeat, both within minutes of such a change and nowhere else; a run it
# falls in is therefore not accepted as evidence, whatever it reports.
try {
    Add-Type -Namespace Rnb -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);' -ErrorAction Stop
    $null = [Rnb.Power]::SetThreadExecutionState([uint32]2147483651)   # continuous | system required | display required
} catch { Write-Host 'Could not ask Windows to stay awake; continuing.' }
function Get-SessionChanges([datetime]$since) {
    try { @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 566; StartTime = $since } -ErrorAction Stop).Count } catch { 0 }
}

if ($Only) { $runs = @($runs | Where-Object { $_[0] -like $Only }); if ($runs.Count -eq 0) { Write-Host "No run of this set matches '$Only'."; exit 2 } }
New-Item -ItemType Directory -Force $Out | Out-Null
# The game's own watchdog ends a run that takes too long with its log written;
# the kill below is only for a process that does not even do that.
$watchdog = [math]::Max(30, $TimeoutSec - 30)
$rows = @()
$bad = 0
$skipped = 0
foreach ($r in $runs) {
    $name, $uargs, $wantCode, $wantVerdict = $r[0..3]
    $category = $(if ($r.Count -ge 5) { $r[4] } else { 'logic' })
    $dir = Join-Path $Out $name
    if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
    New-Item -ItemType Directory -Force $dir | Out-Null
    if ($Headless -and $category -ne 'logic') {
        # Not started: a headless process cannot judge it. Never a pass.
        $skipped++
        $rows += [pscustomobject]@{
            Run = $name; Category = $category; Exit = '-'; Verdict = 'SKIPPED'; Expected = "$wantCode $wantVerdict"
            Machine = 'headless'; Result = 'SKIPPED (not run)'; Seconds = 0; Captures = '-'
            Reason = "needs a rendering device and a display ($category); headless runs cannot judge it"
        }
        continue
    }
    $shots = ($dir -replace '\\', '/')
    if ($Level -eq 'procedural' -and -not ($uargs | Where-Object { $_ -like '--level=*' })) { $uargs = @('--level=procedural') + $uargs }
    $argv = $pre + @('--') + @('--autotest') + $uargs + @("--shots=$shots", "--timeout=$watchdog")
    # Start-Process joins arguments with spaces and does not quote them.
    $argv = $argv | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }
    $started = Get-Date
    $p = Start-Process -FilePath $bin -ArgumentList $argv -PassThru `
        -RedirectStandardOutput (Join-Path $dir 'stdout.txt') -RedirectStandardError (Join-Path $dir 'stderr.txt')
    $null = $p.Handle   # Windows PowerShell 5.1 loses ExitCode unless the handle is read first
    $killed = $false
    if (-not $p.WaitForExit($TimeoutSec * 1000)) {
        # Hung or far too slow: kill it. It is INCOMPLETE, whatever it wrote.
        Stop-Process -Id $p.Id -Force
        $p.WaitForExit()
        $code = 3
        $killed = $true
    } else {
        $code = $p.ExitCode
    }
    $secs = [math]::Round(((Get-Date) - $started).TotalSeconds)
    $verdict = 'MISSING'
    $reason = 'no result.json was written'
    $env = ''
    $captures = 0
    $failedChecks = @()
    $resFile = Join-Path $dir 'result.json'
    if (Test-Path $resFile) {
        $res = Get-Content $resFile -Raw | ConvertFrom-Json
        $verdict = $res.verdict
        $reason = $res.reason
        if ($res.environment.degraded) { $env = 'degraded' } else { $env = 'healthy' }
        if ($res.captures_skipped) { $captures = @($res.captures_skipped).Count }
        $failedChecks = @($res.checks | Where-Object { -not $_.ok } | ForEach-Object { "$($_.name) [$($_.detail)]" })
    }
    if ($killed) { $reason = "killed after $TimeoutSec s without exiting (the game's watchdog did not end it); last verdict on disk: $verdict" ; $verdict = 'INCOMPLETE' }
    $ok = ($code -eq $wantCode) -and ($verdict -eq $wantVerdict)
    $result = $(if ($ok) { 'as expected' } else { 'UNEXPECTED' })
    $changes = Get-SessionChanges $started
    if ($changes -gt 0) {
        $env = "$env, session changed".TrimStart(',', ' ')
        if ($ok) { $ok = $false; $result = 'NOT ACCEPTED (session changed)' }
    }
    if (-not $ok) {
        $bad++
        # Enough to see why without opening the run's folder.
        Write-Host "---- $name ended $code $verdict, expected $wantCode ${wantVerdict}: $reason"
        $failedChecks | Select-Object -First 8 | ForEach-Object { Write-Host "     failed check: $_" }
        if (Test-Path $resFile) {
            $engineErrors = (Get-Content $resFile -Raw | ConvertFrom-Json).engine_errors
            if ($engineErrors) { $engineErrors.script_samples | ForEach-Object { Write-Host "     script error: $_" } }
        }
        $so = Join-Path $dir 'stdout.txt'
        if (Test-Path $so) { Get-Content $so -Tail 25 | ForEach-Object { Write-Host "     | $_" } }
    }
    $rows += [pscustomobject]@{
        Run = $name; Category = $category; Exit = $code; Verdict = $verdict; Expected = "$wantCode $wantVerdict"
        Machine = $env; Result = $result; Seconds = $secs; Captures = $(if ($captures) { "$captures not taken" } else { '' })
        Reason = $reason
    }
}
$rows | Format-Table Run, Category, Exit, Verdict, Expected, Machine, Result, Seconds, Captures, Reason -AutoSize -Wrap | Out-String -Width 260 | Write-Host
$rows | ConvertTo-Json | Set-Content (Join-Path $Out 'summary.json')
# The same table as Markdown (CI shows it as the job summary).
$md = @("| Run | Category | Exit | Verdict | Expected | Result | s | Captures | Reason |", "|---|---|---|---|---|---|---|---|---|")
$md += $rows | ForEach-Object { "| $($_.Run) | $($_.Category) | $($_.Exit) | $($_.Verdict) | $($_.Expected) | $($_.Result) | $($_.Seconds) | $($_.Captures) | $(("$($_.Reason)" -replace '\|', '/')) |" }
$ran = $runs.Count - $skipped
$headline = "VALIDATION SET '$Set' (level: $Level$(if ($Headless) { ', headless' }))$(if ($Only) { ", ONLY '$Only'" }): $($ran - $bad) of $ran run(s) ended as expected; $bad did not; $skipped not run (SKIPPED)."
Set-Content -Path (Join-Path $Out 'summary.md') -Value (@("**$headline**", '') + $md) -Encoding UTF8
if ($Exe) { $exeIdentity | ConvertTo-Json | Set-Content (Join-Path $Out 'executable.json') }
Write-Host $headline
if ($bad -gt 0) {
    # A machine problem is reported as such, never as a pass.
    # So is a run during which the Windows session state changed: repeat it.
    $appFail = @($rows | Where-Object { $_.Result -eq 'UNEXPECTED' -and $_.Verdict -notin @('INVALID', 'SKIPPED') }).Count
    if ($appFail -eq 0) { exit 2 }
    exit 1
}
if ($skipped -gt 0) {
    Write-Host "$skipped run(s) were not run here and are not passed: run them on a machine with a GPU and a display."
    exit 4
}
exit 0
