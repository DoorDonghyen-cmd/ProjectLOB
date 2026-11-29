param([ValidatePattern('^[a-z0-9_]+$')][string]$Label='main')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$project=Join-Path $repo 'qa_runtime/ammo_growth_deadbolt_decision_20261123/frozen_project'
$qa=Join-Path $repo "qa_runtime/ammo_growth_deadbolt_decision_20261123/diagnostic/$Label"
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve previous results: $qa"}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_JOURNEY_ROOT=Join-Path $repo 'qa_runtime/ammo_growth_journey_20261122'
Copy-Item -LiteralPath "$project/tests/deadbolt_second_diagnostic.gd" -Destination "$qa/diagnostic.gd.txt"
Copy-Item -LiteralPath "$project/tests/deadbolt_decision_journey.gd" -Destination "$qa/decision.gd.txt"
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tscn'} | ForEach-Object {$hashes[$_.FullName.Substring($project.Length+1)]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
$hashes | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath "$qa/source_hashes.json" -Encoding utf8
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList @('--headless','--path',('"'+$project+'"'),'--script','res://tests/deadbolt_second_diagnostic.gd') -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(8)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;Get-Content "$qa/err.log";throw 'Deadbolt comparison stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw -Encoding utf8;$err=Get-Content "$qa/err.log" -Raw -Encoding utf8
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 5)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Deadbolt comparison failed.'}
