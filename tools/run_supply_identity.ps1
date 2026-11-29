param([ValidateSet('rules','journey','ablation','ui')][string]$Kind='rules',[ValidatePattern('^[a-z0-9_]+$')][string]$Label='candidate1',[string]$Filter='',[ValidateSet('43','394886')][string]$Shuffle='43',[ValidateSet('baseline','factory')][string]$PointSet='baseline')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$study=Join-Path $repo 'qa_runtime/ammo_growth_supply_identity_20261123'
$project=Join-Path $study 'frozen_project'
$qa=Join-Path $study $Label
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve existing evidence: $qa"}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_SUPPLY_CASES="$study/cases.json";$env:QA_SUPPLY_POINTS="$study/points.json";$env:QA_SUPPLY_FILTER=$Filter
$env:QA_SUPPLY_SHUFFLE=$Shuffle
$env:QA_SUPPLY_RESPONSE_SHOP=Join-Path $repo 'qa_runtime/ammo_growth_counter_20261122/candidate/prepare/shop.json'
if($PointSet -eq 'factory'){$env:QA_SUPPLY_POINTS="$study/factory_points.json"}
if($Kind -eq 'ablation' -and -not (Test-Path -LiteralPath $env:QA_SUPPLY_POINTS)){throw 'Prepare the selected point set before running the resolver.'}
$script="res://tests/supply_identity_$Kind.gd"
Copy-Item -LiteralPath "$project/tests/supply_identity_$Kind.gd" -Destination "$qa/policy.gd.txt"
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tscn'} | ForEach-Object {$hashes[$_.FullName.Substring($project.Length+1).Replace('\','/')]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
$hashes | ConvertTo-Json -Depth 3 | Set-Content "$qa/source_hashes.json" -Encoding utf8
$engineArguments=@('--path',('"'+$project+'"'),'--script',$script)
if($Kind -eq 'ui'){$engineArguments+=@('--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')}else{$engineArguments+='--headless'}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $engineArguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$p.Id | Set-Content "$qa/process_id.txt";$deadline=[DateTime]::UtcNow.AddMinutes(15)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qa/err.log";throw 'Supply identity check stopped.'}
}
Get-Content "$qa/out.log" -Tail 4
$out=Get-Content "$qa/out.log" -Raw;$err=Get-Content "$qa/err.log" -Raw
if($p.ExitCode -ne 0 -or $err -match 'ERROR:' -or $out -notmatch 'failures=0'){Get-Content "$qa/err.log" -Tail 12;throw 'Supply identity check failed.'}
