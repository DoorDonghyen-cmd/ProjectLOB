param([ValidateSet('single','burst','scatter','heavy','amplifier','rewinder','deadbolt')][string]$Gun='amplifier',
 [ValidateSet('mixed','focus','no_copy')][string]$Plan='focus',
 [ValidatePattern('^[0-9]+$')][string]$Seed='394886',
 [ValidatePattern('^[a-z0-9_]+$')][string]$Label='main')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$study=Join-Path $repo 'qa_runtime/ammo_growth_common_rules_20261123'
$project=Join-Path $study 'frozen_project'
if(-not (Test-Path -LiteralPath "$study/qa_overlay.json")){throw 'Prepare the independent QA intervention snapshot first.'}
$qa=Join-Path $study "$Label/${Gun}_${Plan}_$Seed"
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve prior run: $qa"}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_GUN=$Gun;$env:QA_SEED=$Seed;$env:QA_ACQUISITION=$Plan;$env:QA_WORKSHOP_RESERVE='12';$env:QA_COMPARE_NO_TOOLS='0'
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tscn'} | ForEach-Object {$hashes[$_.FullName.Substring($project.Length+1).Replace('\','/')]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
$hashes | ConvertTo-Json -Depth 3 | Set-Content "$qa/source_hashes.json" -Encoding utf8
Copy-Item -LiteralPath "$project/tests/common_rules_audit.gd" -Destination "$qa/policy.gd.txt"
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList @('--headless','--path',('"'+$project+'"'),'--script','res://tests/common_rules_audit.gd') -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(15)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qa/err.log";throw 'Common-rule audit stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw -Encoding utf8;$err=Get-Content "$qa/err.log" -Raw -Encoding utf8
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 4)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Common-rule functional check failed; preserve loss separately.'}
