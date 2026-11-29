param([switch]$CheckOnly)
$ErrorActionPreference='Stop'
# Ammo v3 comparison (2026-11-28, docs/direction/ammo-v3-design.md): the same fight with v3 cards and the live specials, isolated user data, no saves.
# ASCII only: Windows PowerShell 5.1 reads a BOM-less script in the system code page, so a Korean
# folder name written here would reach Godot garbled. The project folder is found by project.godot.
$repo=Split-Path -Parent $PSScriptRoot
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot') } | Select-Object -First 1).FullName
if(-not $project){throw 'The Godot project is missing.'}
$runtime=Join-Path $repo 'qa_runtime/ammo_v3_trial_20261128/interactive'
$engine='D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64.exe'
if($env:GODOT_EXE -and (Test-Path -LiteralPath $env:GODOT_EXE)){$engine=$env:GODOT_EXE}
if(-not(Test-Path -LiteralPath $engine)){throw 'Godot 4.7 executable is missing.'}
$env:APPDATA=Join-Path $runtime 'Roaming';$env:LOCALAPPDATA=Join-Path $runtime 'Local'
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$arguments=@('--path',('"{0}"' -f $project),'--rendering-method','gl_compatibility','res://redesign/samples/ammo_v3_trial/preview.tscn')
if($CheckOnly){Write-Output "Engine: $engine";Write-Output "Project: $project";Write-Output "Scene: res://redesign/samples/ammo_v3_trial/preview.tscn";Write-Output "Isolated user data: $runtime";exit 0}
Start-Process -FilePath $engine -ArgumentList $arguments -WorkingDirectory $project
