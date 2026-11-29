param([string]$SavePath='', [switch]$Frozen)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
if(-not $SavePath){$SavePath=Join-Path $repo 'docs/qa/reports/ammo_growth_journey_2026-11-22/fixtures/pressure_burn_victory.json'}
if(-not (Test-Path -LiteralPath $SavePath)){throw 'The earned reproduction save is missing.'}
$project=if($Frozen){Join-Path $repo 'qa_runtime/ammo_growth_journey_20261122/frozen_project'}else{(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName}
$name=if($Frozen){'frozen'}else{'live'}
$qa=Join-Path $repo "qa_runtime/ammo_growth_journey_20261122/burn_fix/$name"
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming"; $env:LOCALAPPDATA="$qa/Local"; $env:QA_SAVE_PROBE=(Resolve-Path -LiteralPath $SavePath).Path
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList @('--headless','--path',('"'+$project+'"'),'--script','res://tests/projectile_burn_save_rules.gd') -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle
if(-not $p.WaitForExit(30000)){Stop-Process -Id $p.Id;throw 'Pressure burn save regression timed out.'}
$out=Get-Content -LiteralPath "$qa/out.log" -Raw -Encoding utf8
$err=Get-Content -LiteralPath "$qa/err.log" -Raw -Encoding utf8
Write-Output $out
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'checks=22 failures=0'){Write-Output $err;throw 'Pressure burn save regression failed.'}
