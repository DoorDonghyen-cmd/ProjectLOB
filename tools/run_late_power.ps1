param([ValidateSet('diagnostic','rules','ui','forks')][string]$Stage='diagnostic',
 [ValidatePattern('^[a-z0-9_]+$')][string]$Label='baseline', [string]$ProjectPath='', [switch]$UseLive)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$root=Join-Path $repo 'qa_runtime/ammo_growth_power_20261122'
$qa=Join-Path $root "$Stage/$Label"
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve existing results: $qa"}
$project=if($ProjectPath){(Resolve-Path -LiteralPath $ProjectPath).Path}else{Join-Path $root 'frozen_project'}
if($UseLive){
 if($Stage -notin @('rules','ui','forks') -or $ProjectPath){throw 'Live source is only for isolated rule/UI/fork checks.'}
 $project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName
}elseif(-not $project.Replace('\','/').StartsWith((Join-Path $repo 'qa_runtime').Replace('\','/')+'/')){throw 'Use the isolated QA project.'}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_JOURNEY_ROOT=Join-Path $repo 'qa_runtime/ammo_growth_journey_20261122'
$env:QA_FORK_CHANGED_RULES=if($Stage -eq 'forks'){'1'}else{'0'}
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tscn'} | ForEach-Object {$hashes[$_.FullName.Substring($project.Length+1)]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
$hashes | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath "$qa/source_hashes.json" -Encoding utf8
$script=if($Stage -eq 'rules'){'late_power_rules.gd'}elseif($Stage -eq 'ui'){'late_power_ui.gd'}elseif($Stage -eq 'forks'){'late_response_forks.gd'}else{'late_power_diagnostic.gd'}
Copy-Item -LiteralPath "$project/tests/$script" -Destination "$qa/policy.gd.txt"
$arguments=@('--path',('"'+$project+'"'),'--script',"res://tests/$script")
if($Stage -eq 'ui'){$arguments+=@('--rendering-method','gl_compatibility','--resolution','1170x540','--position','-2000,-2000')}else{$arguments+='--headless'}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(10)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;Get-Content "$qa/err.log";throw 'Late power check stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw -Encoding utf8;$err=Get-Content "$qa/err.log" -Raw -Encoding utf8
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 5)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Late power check failed.'}
