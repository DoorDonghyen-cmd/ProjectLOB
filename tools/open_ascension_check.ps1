param(
    [ValidateSet('first_win','ladder7')][string]$Scene = 'first_win',
    [ValidatePattern('^\d+x\d+$')][string]$Size = '1170x540'
)
# 승천 reading check (2026-11-16): docs/qa/protocols/ascension-reading-check.md.
# Writes a fresh isolated save (qa_runtime/ascension_check_20261116/<scene>) and opens the game on it.
# The player's own save is never touched.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$project = (Get-ChildItem -LiteralPath $repo -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot') } | Select-Object -First 1).FullName
$engine = 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe'
$qa = Join-Path $repo ("qa_runtime/ascension_check_20261116/" + $Scene)
if (Test-Path -LiteralPath $qa) { Remove-Item -Recurse -Force -LiteralPath $qa }
$env:APPDATA = Join-Path $qa 'Roaming'
$env:LOCALAPPDATA = Join-Path $qa 'Local'
New-Item -ItemType Directory -Force -Path $env:APPDATA,$env:LOCALAPPDATA | Out-Null
$env:QA_CHECK_SCENE = $Scene
$env:QA_CHECK_SOURCE = Join-Path $repo 'qa_runtime/zone_pressure_20261115/asc_solver_a0/burst_43'
$setup = & $engine --headless --path $project --script res://tests/ascension_check_setup.gd 2>&1 | Out-String
if ($setup -notmatch 'ASCENSION CHECK SETUP COMPLETE') { Write-Output $setup; throw 'Ascension check setup failed.' }
Write-Output ($setup -split "`n" | Where-Object { $_ -match 'SETUP' })
Start-Process -FilePath $engine -ArgumentList @('--path', ('"{0}"' -f $project), '--resolution', $Size, '--position', '60,60')
