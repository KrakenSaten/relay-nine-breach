<#
.SYNOPSIS
  One acceptance pass of a branch, from a fresh clone: import, build the
  validation export, and run the regression set three ways.

.DESCRIPTION
  An acceptance pass answers "does this commit, exactly as pushed, hold?".
  It therefore never runs in a working tree:

    1. clone the branch from this repository's `origin` into -WorkDir;
    2. import the project (first import; errors are counted);
    3. tools/build_release.ps1 -Preset Validation in the clone;
    4. tools/validate.ps1 -Set regression, three times:
         exe_baked          the exported build, verified against its commit
         editor_baked       the editor binary, scene-based level
         editor_procedural  the editor binary, legacy level (if the branch
                            still has tools/legacy_level)
    5. check that the clone's tree is still clean.

  Results go to <WorkDir>\captures\_acceptance\ (ignored by git): one folder
  per configuration as tools/validate.ps1 writes them, the console output of
  each step, and pass.log with one line per step.

  The pass is clean when pass.log shows exit 0 for every set, 0 import
  errors and a clean tree. It takes about 80 minutes and must have the GPU
  to itself: do not run anything else that renders.

.PARAMETER Branch
  The branch to clone. Default: the branch this repository is on. It must be
  pushed; the pass validates what is on `origin`, not what is local.

.PARAMETER WorkDir
  A folder that does not exist yet, outside this repository.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\acceptance_pass.ps1 -WorkDir D:\tmp\rnb_pass
#>
param(
    [string]$Branch = '',
    [Parameter(Mandatory = $true)] [string]$WorkDir
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Branch) { $Branch = "$(& git -C $root rev-parse --abbrev-ref HEAD)".Trim() }
if (Test-Path -LiteralPath $WorkDir) { Write-Host "-WorkDir '$WorkDir' already exists; a pass starts from a fresh clone."; exit 2 }
$url = "$(& git -C $root remote get-url origin)".Trim()
if (-not $url) { Write-Host 'This repository has no remote named origin.'; exit 2 }

& git clone --quiet --branch $Branch $url $WorkDir
if ($LASTEXITCODE -ne 0) { Write-Host "Could not clone branch '$Branch' from origin."; exit 2 }
$out = Join-Path $WorkDir 'captures\_acceptance'
New-Item -ItemType Directory -Force $out | Out-Null
$log = Join-Path $out 'pass.log'
function Note([string]$line) { Add-Content -LiteralPath $log -Value $line; Write-Host $line }

Note "branch $Branch"
Note "commit $("$(& git -C $WorkDir rev-parse HEAD)".Trim())"

$godot = & (Join-Path $WorkDir 'tools\find_godot.ps1')
if (-not $godot) { Note 'Godot 4.7.2 not found (see README).'; exit 3 }
$importLog = Join-Path $out 'import.txt'
$p = Start-Process -FilePath $godot -ArgumentList @('--headless', '--path', $WorkDir, '--import') -PassThru -Wait `
    -RedirectStandardOutput $importLog -RedirectStandardError (Join-Path $out 'import_err.txt')
$importErrors = @(Get-Content -LiteralPath $importLog, (Join-Path $out 'import_err.txt') | Where-Object { $_ -match 'ERROR' }).Count
$dirty = @(& git -C $WorkDir status --porcelain).Count
Note "import: errors=$importErrors tree=$dirty"

& powershell -ExecutionPolicy Bypass -File (Join-Path $WorkDir 'tools\build_release.ps1') -Preset Validation *> (Join-Path $out 'build_validation.txt')
Note "build validation exit=$LASTEXITCODE"
$exe = Join-Path $WorkDir 'dist_validation\Breach_validation.exe'

$validate = Join-Path $WorkDir 'tools\validate.ps1'
$bad = 0
if ($importErrors -gt 0 -or $dirty -gt 0) { $bad++ }
$sets = @(
    @('exe_baked', @('-Exe', $exe)),
    @('editor_baked', @())
)
if (Test-Path -LiteralPath (Join-Path $WorkDir 'tools\legacy_level\level_builder.gd')) { $sets += ,@('editor_procedural', @('-Level', 'procedural')) }
foreach ($s in $sets) {
    $name, $extra = $s
    & powershell -ExecutionPolicy Bypass -File $validate -Set regression -Out (Join-Path $out $name) @extra *> (Join-Path $out "$name.txt")
    Note "$name exit=$LASTEXITCODE"
    if ($LASTEXITCODE -ne 0) { $bad++ }
}
$dirty = @(& git -C $WorkDir status --porcelain).Count
Note "tree after: $dirty"
if ($dirty -gt 0) { $bad++ }
if ($bad -gt 0) { Note 'PASS NOT CLEAN'; exit 1 }
Note 'PASS CLEAN'
exit 0
