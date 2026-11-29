param([switch]$CheckOnly, [switch]$OpeningBuildComparison, [switch]$EarlyPartsTrial, [switch]$MixedOpeningComparison)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$project = (Get-ChildItem -LiteralPath $repo -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot') } | Select-Object -First 1).FullName
if (-not $project) { throw 'The Godot project is missing.' }
$workspace = Split-Path -Parent (Split-Path -Parent $repo)
$godot = Join-Path $workspace '.tmp\godot-4.7\Godot_v4.7-stable_win64.exe'
if ($env:GODOT_EXE -and (Test-Path -LiteralPath $env:GODOT_EXE)) { $godot = $env:GODOT_EXE }
if (-not (Test-Path -LiteralPath $godot)) { throw 'Godot 4.7 was not found. Set GODOT_EXE or open project.godot in Godot and press F6 on redesign/main.tscn.' }
$scene = if ($MixedOpeningComparison) { 'res://redesign/samples/opening_build/preview.tscn' } elseif ($EarlyPartsTrial) { 'res://redesign/samples/opening_build/early_parts_trial.tscn' } elseif ($OpeningBuildComparison) { 'res://redesign/samples/opening_build/preview.tscn' } else { 'res://redesign/main.tscn' }
if ($CheckOnly) {
    Write-Output "Engine: $godot"
    Write-Output "Project: $project"
    Write-Output "Scene: $scene"
    exit 0
}
if ($OpeningBuildComparison -or $EarlyPartsTrial -or $MixedOpeningComparison) {
    $runtime = Join-Path $repo $(if ($MixedOpeningComparison) { 'qa_runtime/live_economy_20261118/mixed_opening/interactive' } elseif ($EarlyPartsTrial) { 'qa_runtime/early_parts_20261111/interactive' } else { 'qa_runtime/opening_build_20261108/interactive' })
    $env:APPDATA = Join-Path $runtime 'Roaming'
    $env:LOCALAPPDATA = Join-Path $runtime 'Local'
    New-Item -ItemType Directory -Force -Path $env:APPDATA, $env:LOCALAPPDATA | Out-Null
    $launchArgs = @('--path', ('"{0}"' -f $project), '--rendering-method', 'gl_compatibility', $scene)
    if ($MixedOpeningComparison) { $launchArgs += @('--', '--mixed-opening') }
    Start-Process -FilePath $godot -ArgumentList $launchArgs -WorkingDirectory $project
    exit 0
}
# This is the player's interactive window; use their normal save location.
Start-Process -FilePath $godot -ArgumentList @('--path', ('"{0}"' -f $project), '--rendering-method', 'gl_compatibility') -WorkingDirectory $project
