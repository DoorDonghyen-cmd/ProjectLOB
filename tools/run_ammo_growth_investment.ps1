param([ValidateSet('prepare','compare')][string]$Stage='compare',
 [ValidatePattern('^[a-z0-9_]+$')][string]$Label='baseline',
 [ValidatePattern('^[a-z0-9_]*$')][string]$Case='',
 [ValidateSet('current','legacy1','damage2','impact2','focus','opportunity')][string]$Profile='current',
 [switch]$Snapshot)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$root=Join-Path $repo 'qa_runtime/ammo_growth_investment_20261122'
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName
if($Snapshot){$project=Join-Path $root 'frozen_project';$root=Join-Path $root 'frozen_study'}
$qa=Join-Path $root $(if($Stage -eq 'prepare'){"prepare_$Label"}elseif($Case){"$Label/$Case"}else{$Label})
if(Test-Path -LiteralPath "$qa/out.log"){throw "Existing study output: $qa. Use a new label or preserve first."}
New-Item -ItemType Directory -Force -Path $qa,"$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_STUDY_ROOT=$root;$env:QA_STUDY_STAGE=$Stage;$env:QA_STUDY_CASE=$Case
$env:QA_GROWTH_CANDIDATE=$Profile
$env:QA_ORIGINAL_REPO=$repo
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tscn'} | ForEach-Object {$hashes[$_.FullName.Substring($repo.Length+1)]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
$hashes | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath "$qa/source_hashes.json" -Encoding utf8
Copy-Item -LiteralPath "$project/tests/ammo_growth_investment.gd" -Destination "$qa/study.gd.txt"
$arguments=@('--headless','--path',('"'+$project+'"'),'--script','res://tests/ammo_growth_investment.gd')
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(12)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qa/err.log";throw 'Investment study stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw;$err=Get-Content "$qa/err.log" -Raw
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 8)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Investment study failed.'}
