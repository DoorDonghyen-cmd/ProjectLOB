param([switch]$CheckOnly)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
# Windows PowerShell 5.1 reads this BOM-less script in the system code page; a Korean folder name
# here reached Godot garbled and the window never opened (2026-11-27). Find it by project.godot.
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot') } | Select-Object -First 1).FullName
if(-not $project){throw 'The Godot project is missing.'}
$runtime=Join-Path $repo 'qa_runtime/magazine_pressure_20261125/interactive'
$engine='D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64.exe'
if(-not(Test-Path -LiteralPath $engine)){throw 'Godot 4.7 executable is missing.'}
$env:APPDATA=Join-Path $runtime 'Roaming';$env:LOCALAPPDATA=Join-Path $runtime 'Local'
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$arguments=@('--path',('"'+$project+'"'),'--rendering-method','gl_compatibility','res://redesign/samples/magazine_pressure/preview.tscn')
if($CheckOnly){Write-Output "Scene: res://redesign/samples/magazine_pressure/preview.tscn";Write-Output "Isolated user data: $runtime";exit 0}
# This is the interactive game window the player opens with the preview launcher.
Start-Process -FilePath $engine -ArgumentList $arguments -WorkingDirectory $repo
