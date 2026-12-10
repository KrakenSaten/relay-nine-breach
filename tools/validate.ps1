<#
.SYNOPSIS
  Runs the targeted validation set and fails if any run does not end as expected.

.DESCRIPTION
  Each run is judged on BOTH its process exit code and the verdict in its
  result.json (see scripts/test/validation.gd):
      0 PASS / NO_CHECKS    1 FAIL (application)    2 INVALID (machine)    3 INCOMPLETE
  A run that leaves no result.json, or leaves it INCOMPLETE, is never a pass.

  The harness self-tests are expected to end 1, 2 and 3: they prove that the
  harness can report failure at all.

.PARAMETER Set
  quick   stability, mouse, licence notices, harness self-tests           (about 2 minutes)
  full    quick + forced slow-frame combat + the scripted M4 mission   (about 6 minutes)

.PARAMETER Exe
  Run an exported validation build instead of the editor binary.

.EXAMPLE
  pwsh tools/validate.ps1 -Set full
#>
param(
    [ValidateSet('quick', 'full')] [string]$Set = 'quick',
    [string]$Exe = '',
    [string]$Out = '',
    [int]$TimeoutSec = 600
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Out) { $Out = Join-Path $root 'captures\_validate' }

if ($Exe) {
    $bin = (Resolve-Path $Exe).Path
    $pre = @()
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
if ($Set -eq 'full') {
    $runs += ,@('slowframes', @('--rv_slowframes'), 0, 'PASS')
    $runs += ,@('m4mission', @('--m4mission'), 0, 'PASS')
}

$rows = @()
$bad = 0
foreach ($r in $runs) {
    $name, $uargs, $wantCode, $wantVerdict = $r
    $dir = Join-Path $Out $name
    if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
    New-Item -ItemType Directory -Force $dir | Out-Null
    $shots = ($dir -replace '\\', '/')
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
if ($bad -gt 0) {
    Write-Host "VALIDATION SET '$Set': $bad of $($runs.Count) run(s) did not end as expected."
    # A machine problem is reported as such, never as a pass.
    $appFail = @($rows | Where-Object { $_.Result -eq 'UNEXPECTED' -and $_.Verdict -ne 'INVALID' }).Count
    if ($appFail -eq 0) { exit 2 }
    exit 1
}
Write-Host "VALIDATION SET '$Set': all $($runs.Count) runs ended as expected."
exit 0
