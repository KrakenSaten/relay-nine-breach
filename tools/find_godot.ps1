<#
.SYNOPSIS
  Returns the path of a Godot 4.7.2 (standard build) executable, or nothing.

.DESCRIPTION
  Same search order as Play_BREACH.cmd: portable ..\tools\godot, PATH, winget.
  Implemented natively because text piped out of a .cmd file loses non-ASCII
  characters in the user profile path on some consoles.

.PARAMETER Console
  Prefer the _console build (prints to the calling terminal and waits).
#>
param([switch]$Console)
$want = '4.7.2.stable'
$gui = 'Godot_v4.7.2-stable_win64.exe'
$con = 'Godot_v4.7.2-stable_win64_console.exe'
$names = if ($Console) { @($con, $gui) } else { @($gui, $con) }
$root = Split-Path -Parent $PSScriptRoot
$dirs = @(Join-Path (Split-Path -Parent $root) 'tools\godot')
$dirs += ($env:PATH -split ';' | Where-Object { $_ })
foreach ($base in @("$env:LOCALAPPDATA\Microsoft\WinGet\Packages", "$env:ProgramFiles\WinGet\Packages")) {
    if (Test-Path -LiteralPath $base) {
        $dirs += (Get-ChildItem -LiteralPath $base -Directory -Filter 'GodotEngine.GodotEngine_*' -ErrorAction SilentlyContinue | ForEach-Object FullName)
    }
}
foreach ($d in $dirs) {
    foreach ($n in ($names + 'godot.exe')) {
        $p = Join-Path $d $n
        if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { continue }
        $ver = (& $p --version 2>$null | Select-Object -First 1)
        if ("$ver".StartsWith($want)) { return $p }
    }
}
