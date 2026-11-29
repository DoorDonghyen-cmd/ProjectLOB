param([ValidateSet('prepare','run','diagnostic')][string]$Stage='run',
 [ValidatePattern('^[a-z0-9_]+$')][string]$Case='mid_deadbolt_r3',
 [ValidateSet('ammo','parts','mixed','keep')][string]$Arm='ammo',
 [ValidatePattern('^[0-9]+$')][string]$Shuffle='17',
 [ValidatePattern('^[a-z0-9_]+$')][string]$Label='main',
 [ValidateSet('stream','fixed')][string]$DrawMode='stream',
 [ValidateRange(0,50)][int]$WorkshopReserve=12,
 [switch]$CoreAware,
 [switch]$AmmoFirst,
 [switch]$LateResponses,
 [switch]$SelectiveResponse,
 [switch]$ResponsePurchases,
 [ValidateSet('original','heat','budget','both')][string]$CounterDecisions='both',
 [switch]$DeadboltDecisions,
 [ValidateSet('original','heat','budget','both')][string]$DecisionMode='original',
 [ValidatePattern('^[a-z0-9_]+$')][string]$ReferenceLabel='stream',
 [string]$ProjectPath='')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$root=Join-Path $repo 'qa_runtime/ammo_growth_journey_20261122'
$project=Join-Path $root 'frozen_project'
if($ProjectPath){
 $project=(Resolve-Path -LiteralPath $ProjectPath).Path
 $qaRoot=(Join-Path $repo 'qa_runtime').Replace('\','/')+'/'
 if(-not $project.Replace('\','/').StartsWith($qaRoot) -or (Split-Path $project -Leaf) -ne 'frozen_project'){throw 'Use an independent QA project inside this workspace.'}
}
if(-not (Test-Path -LiteralPath "$project/project.godot")){throw 'Create the independent QA project with tools/freeze_ammo_growth_study.py --study ammo_growth_journey_20261122 first.'}
$qa=Join-Path $root $(if($Stage -eq 'prepare'){"prepare_$Label"}elseif($Stage -eq 'diagnostic'){"diagnostic_$Label/${Case}_${Arm}_$Shuffle"}else{"$Label/${Case}_${Arm}_$Shuffle"})
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve existing results: $qa"}
New-Item -ItemType Directory -Force -Path $qa,"$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_JOURNEY_ROOT=$root;$env:QA_JOURNEY_STAGE=$Stage;$env:QA_JOURNEY_CASE=$Case;$env:QA_JOURNEY_ARM=$Arm;$env:QA_JOURNEY_SHUFFLE=$Shuffle;$env:QA_ORIGINAL_REPO=$repo
$env:QA_JOURNEY_DRAW_MODE=$DrawMode;$env:QA_WORKSHOP_RESERVE=[string]$WorkshopReserve
$env:QA_DIAG_FOLDER=Join-Path $root "$ReferenceLabel/${Case}_${Arm}_$Shuffle"
$env:QA_COUNTER_DECISIONS=$CounterDecisions
$env:QA_DEADBOLT_MODE=$DecisionMode
$env:QA_DEADBOLT_HEAT=if($DeadboltDecisions -and $DecisionMode -in @('heat','both')){'1'}else{'0'}
$env:QA_DEADBOLT_BUDGET=if($DeadboltDecisions -and $DecisionMode -in @('budget','both')){'1'}else{'0'}
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tscn'} | ForEach-Object {$hashes[$_.FullName.Substring($project.Length+1)]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
$hashes | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath "$qa/source_hashes.json" -Encoding utf8
$script=if($Stage -eq 'diagnostic'){'ammo_growth_journey_diagnostic.gd'}elseif($DeadboltDecisions){'deadbolt_decision_journey.gd'}elseif($ResponsePurchases){'response_purchase_journey.gd'}elseif($SelectiveResponse){'late_response_selective.gd'}elseif($LateResponses){'late_response_journey.gd'}elseif($CoreAware){'ammo_growth_journey_core.gd'}elseif($AmmoFirst){'ammo_growth_journey_ammo_first.gd'}else{'ammo_growth_journey.gd'}
Copy-Item -LiteralPath "$project/tests/$script" -Destination "$qa/policy.gd.txt"
Copy-Item -LiteralPath "$project/tests/ammo_growth_journey.gd" -Destination "$qa/policy_parent.gd.txt"
if($LateResponses -or $SelectiveResponse -or $ResponsePurchases -or $DeadboltDecisions){Copy-Item -LiteralPath "$project/tests/late_response_journey.gd" -Destination "$qa/response_policy_parent.gd.txt"}
if($ResponsePurchases -or $DeadboltDecisions){Copy-Item -LiteralPath "$project/tests/late_response_selective.gd" -Destination "$qa/selective_policy_parent.gd.txt"}
if($DeadboltDecisions){Copy-Item -LiteralPath "$project/tests/response_purchase_journey.gd" -Destination "$qa/purchase_policy_parent.gd.txt"}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList @('--headless','--path',('"'+$project+'"'),'--script',"res://tests/$script") -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(12)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qa/err.log";throw 'Cumulative journey stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw;$err=Get-Content "$qa/err.log" -Raw
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 5)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Cumulative journey validation failed.'}
