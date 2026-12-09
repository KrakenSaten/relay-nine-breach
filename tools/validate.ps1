<#
.SYNOPSIS
  Runs the targeted validation set and fails if any run does not end as expected.

.DESCRIPTION
  Each run is judged on BOTH its process exit code and the verdict in its
  result.json (see scripts/test/validation.gd):
      0 PASS / NO_CHECKS    1 FAIL (application)    2 INVALID (machine)    3 INCOMPLETE
  A run that leaves no result.json, or leaves it INCOMPLETE, is never a pass.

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

.PARAMETER Level
  procedural (default)   the facility built in code
  baked                  the facility loaded from scenes/levels/ (--level=baked).
                         The same references are used. The fingerprint runs
                         additionally require the one known structural
                         difference: 52 more plain grouping nodes. Four golden
                         poses are reported instead of judged against the
                         stored set, and three extra runs compare baked with
                         procedural pose by pose (see the comment in the
                         regression set below).

.PARAMETER RecordBaseline
  Do not validate: overwrite validation/baseline/ with the fingerprint, golden
  captures and door audit of the current build. See validation/README.md for
  when that is legitimate.

.PARAMETER Exe
  Run an exported validation build instead of the editor binary.
  The executable must come from tools/build_release.ps1 -Preset Validation:
  the BUILD_INFO.json beside it must match the file (SHA-256) and name the
  commit this repository is at, built from a clean tree, and this tree must
  still be clean. Otherwise nothing is run (exit 2).

.PARAMETER AllowUnverifiedExe
  Run an executable that fails the check above. The summary says so.

.EXAMPLE
  pwsh tools/validate.ps1 -Set full
#>
param(
    [ValidateSet('quick', 'full', 'regression')] [string]$Set = 'quick',
    [string]$Exe = '',
    [string]$Out = '',
    [int]$TimeoutSec = 600,
    [switch]$RecordBaseline,
    [switch]$AllowUnverifiedExe,
    [ValidateSet('procedural', 'baked')] [string]$Level = 'procedural'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Out) { $Out = Join-Path $root 'captures\_validate' }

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
        if ($info.preset -ne 'Windows Validation') { $problems += "built with preset '$($info.preset)', not 'Windows Validation'" }
        if (-not $info.tree_clean) { $problems += 'built from a tree with uncommitted changes' }
        if ($info.commit -ne $head) { $problems += "built from commit $($info.commit), but this repository is at $head" }
    }
    if ($treeNow.Count -gt 0) { $problems += "this working tree has $($treeNow.Count) uncommitted change(s)" }
    $exeIdentity = [ordered]@{ executable = (Split-Path -Leaf $bin); sha256 = $exeHash; commit = $(if ($info) { $info.commit } else { 'unknown' }); repository_head = $head; verified = ($problems.Count -eq 0); problems = $problems }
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

# name, user args, expected exit code, expected verdict
$runs = @(
    @('stability',           @('--rv_stability'),             0, 'PASS'),
    @('mouse',               @('--rv_mouse'),                 0, 'PASS'),
    @('legal',               @('--rv_legal'),                 0, 'PASS'),
    @('selftest-pass',       @('--rv_selftest=pass'),         0, 'PASS'),
    @('selftest-fail',       @('--rv_selftest=fail'),         1, 'FAIL'),
    @('selftest-env',        @('--rv_selftest=env'),          2, 'INVALID'),
    @('selftest-incomplete', @('--rv_selftest=incomplete'),   3, 'INCOMPLETE')
)
if ($Set -in 'full', 'regression') {
    $runs += ,@('slowframes', @('--rv_slowframes'), 0, 'PASS')
    $runs += ,@('m4mission', @('--m4mission'), 0, 'PASS')
}
if ($Set -eq 'regression') {
    $base = (Join-Path $root 'validation/baseline/substation_9b').Replace([char]92, [char]47)
    $fp = @('--rv_fingerprint', "--baseline=$base/fingerprint.txt")
    $gold = @('--rv_golden', "--golden=$base/golden")
    if ($Level -eq 'baked') {
        # Four poses in the three large halls differ from the stored references
        # because of how the renderer hands out shadow-map slots, not because
        # the level differs (docs/REPORT_M52_STAGE1.md). They are reported, not
        # judged, against the stored set; the cross-mode runs below judge every
        # pose, baked against procedural, with equal shadow slots.
        $gold += '--golden_known=g05_passage_to_hall,g06_hall_deep,g09_pump_from_gallery,g13_switchgear_from_gallery'
        $xref = ((Join-Path $Out 'golden-cross-procedural') -replace [regex]::Escape([string][char]92), '/') + '/reference'
        $runs += ,@('golden-cross-procedural', @('--level=procedural', '--rv_golden', '--golden_shadows=uniform', "--write_golden=$xref"), 0, 'NO_CHECKS')
        $runs += ,@('golden-cross-baked-1', @('--rv_golden', '--golden_shadows=uniform', "--golden=$xref"), 0, 'PASS')
        $runs += ,@('golden-cross-baked-2', @('--rv_golden', '--golden_shadows=uniform', "--golden=$xref"), 0, 'PASS')
    }
    $runs += ,@('fingerprint-comparer', @('--rv_fingerprint_selftest'), 0, 'PASS')
    $runs += ,@('component-state', @('--rv_state', "--baseline=$base/component_state.txt"), 0, 'PASS')
    $runs += ,@('fingerprint-1', $fp, 0, 'PASS')
    $runs += ,@('fingerprint-2', $fp, 0, 'PASS')
    $runs += ,@('golden-1', $gold, 0, 'PASS')
    $runs += ,@('golden-2', $gold, 0, 'PASS')
    foreach ($k in 'prop_shift', 'mesh_hide', 'light_dim', 'collider_shift') {
        $runs += ,@("detect-fingerprint-$k", ($fp + "--perturb=$k"), 1, 'FAIL')
    }
    foreach ($k in 'prop_shift', 'mesh_hide', 'light_dim') {
        $runs += ,@("detect-golden-$k", ($gold + "--perturb=$k"), 1, 'FAIL')
    }
    $runs += ,@('navigation', @('--m4nav'), 0, 'PASS')
    $runs += ,@('checkpoint', @('--m4cp'), 0, 'PASS')
    $runs += ,@('checkpoint-ammo', @('--rv_ammocp'), 0, 'PASS')
    $runs += ,@('checkpoint-extraction', @('--rv_cpx'), 0, 'PASS')
    $runs += ,@('doors', @('--rv_doors', "--baseline=$base/doors_audit.txt"), 0, 'PASS')
    $runs += ,@('crawlway', @('--rv_crawl'), 0, 'PASS')
}

if ($RecordBaseline) {
    # Replaces the stored references with what the current build produces.
    # Only for an intended, reviewed change to the level; see validation/README.md.
    $base = (Join-Path $root 'validation/baseline/substation_9b').Replace([char]92, [char]47)
    $runs = @(
        @('record-fingerprint', @('--rv_fingerprint', "--write_baseline=$base/fingerprint.txt"), 0, 'NO_CHECKS'),
        @('record-golden',      @('--rv_golden', "--write_golden=$base/golden"),                0, 'NO_CHECKS'),
        @('record-doors',       @('--rv_doors', "--write_baseline=$base/doors_audit.txt"),      0, 'NO_CHECKS'),
        @('record-state',       @('--rv_state', "--write_baseline=$base/component_state.txt"),  0, 'NO_CHECKS')
    )
}

$rows = @()
$bad = 0
foreach ($r in $runs) {
    $name, $uargs, $wantCode, $wantVerdict = $r
    $dir = Join-Path $Out $name
    if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
    New-Item -ItemType Directory -Force $dir | Out-Null
    $shots = ($dir -replace '\\', '/')
    if ($Level -eq 'baked') {
        if (-not ($uargs | Where-Object { $_ -like '--level=*' })) { $uargs = @('--level=baked') + $uargs }
        if ($uargs -contains '--rv_fingerprint') { $uargs += '--fp_structural=census:Level|Node3D:52' }
    }
    $argv = $pre + @('--') + @('--autotest') + $uargs + @("--shots=$shots")
    # Start-Process joins arguments with spaces and does not quote them.
    $argv = $argv | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }
    $p = Start-Process -FilePath $bin -ArgumentList $argv -PassThru `
        -RedirectStandardOutput (Join-Path $dir 'stdout.txt') -RedirectStandardError (Join-Path $dir 'stderr.txt')
    $null = $p.Handle   # Windows PowerShell 5.1 loses ExitCode unless the handle is read first
    if (-not $p.WaitForExit($TimeoutSec * 1000)) {
        # Hung or far too slow: kill it. It is INCOMPLETE, whatever it wrote.
        Stop-Process -Id $p.Id -Force
        $p.WaitForExit()
        $code = 3
    } else {
        $code = $p.ExitCode
    }
    $verdict = 'MISSING'
    $reason = 'no result.json was written'
    $env = ''
    $resFile = Join-Path $dir 'result.json'
    if (Test-Path $resFile) {
        $res = Get-Content $resFile -Raw | ConvertFrom-Json
        $verdict = $res.verdict
        $reason = $res.reason
        if ($res.environment.degraded) { $env = 'degraded' } else { $env = 'healthy' }
    }
    $ok = ($code -eq $wantCode) -and ($verdict -eq $wantVerdict)
    if (-not $ok) { $bad++ }
    $rows += [pscustomobject]@{
        Run = $name; Exit = $code; Verdict = $verdict; Expected = "$wantCode $wantVerdict"
        Machine = $env; Result = $(if ($ok) { 'as expected' } else { 'UNEXPECTED' }); Reason = $reason
    }
}
$rows | Format-Table -AutoSize -Wrap | Out-String -Width 220 | Write-Host
$rows | ConvertTo-Json | Set-Content (Join-Path $Out 'summary.json')
if ($Exe) { $exeIdentity | ConvertTo-Json | Set-Content (Join-Path $Out 'executable.json') }
if ($bad -gt 0) {
    Write-Host "VALIDATION SET '$Set' (level: $Level): $bad of $($runs.Count) run(s) did not end as expected."
    # A machine problem is reported as such, never as a pass.
    $appFail = @($rows | Where-Object { $_.Result -eq 'UNEXPECTED' -and $_.Verdict -ne 'INVALID' }).Count
    if ($appFail -eq 0) { exit 2 }
    exit 1
}
Write-Host "VALIDATION SET '$Set' (level: $Level): all $($runs.Count) runs ended as expected."
exit 0
