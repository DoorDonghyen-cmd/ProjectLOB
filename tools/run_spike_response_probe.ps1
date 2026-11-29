param([ValidateSet('prefix','run')][string]$Stage='run',
 [ValidateSet('main','alternate')][string]$Case='main',
 [ValidateSet('keep','parts','mixed','ammo')][string]$Arm='mixed',
 [ValidateSet('17','43')][string]$Shuffle='17',
 [ValidatePattern('^[a-z0-9_]+$')][string]$Label='main')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$study=Join-Path $repo 'qa_runtime/ammo_growth_spike_stock_20261123'
$project=Join-Path $study 'frozen_project'
$qa=Join-Path $study $(if($Stage -eq 'prefix'){"prefix_$Label"}else{"$Label/${Case}_${Arm}_$Shuffle"})
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve existing results: $qa"}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_JOURNEY_ROOT=Join-Path $repo 'qa_runtime/ammo_growth_journey_20261122'
$env:QA_JOURNEY_ARM=$Arm;$env:QA_JOURNEY_SHUFFLE=$Shuffle;$env:QA_JOURNEY_DRAW_MODE='stream';$env:QA_WORKSHOP_RESERVE='12'
$env:QA_SPIKE_STAGE=$Stage;$env:QA_SPIKE_CASE=$Case;$env:QA_SPIKE_ALT=Join-Path $study 'alternate.json'
$env:QA_SPIKE_INPUT=if($Stage -eq 'prefix'){Join-Path $env:QA_JOURNEY_ROOT 'states/fresh_amplifier_r1.json'}elseif($Case -eq 'main'){Join-Path $env:QA_JOURNEY_ROOT 'states/mid_amplifier_r3.json'}else{$env:QA_SPIKE_ALT}
Copy-Item -LiteralPath "$project/tests/spike_response_probe.gd" -Destination "$qa/policy.gd.txt"
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tscn'} | ForEach-Object {$hashes[$_.FullName.Substring($project.Length+1).Replace('\','/')]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
$hashes | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath "$qa/source_hashes.json" -Encoding utf8
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList @('--headless','--path',('"'+$project+'"'),'--script','res://tests/spike_response_probe.gd') -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(12)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qa/err.log";throw 'Spike probe stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw -Encoding utf8;$err=Get-Content "$qa/err.log" -Raw -Encoding utf8
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 4)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Spike probe failed functional validation.'}
