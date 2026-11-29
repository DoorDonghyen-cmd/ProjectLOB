param([ValidateSet('prepare','prepare_arc','rules','ui','ui_arc')][string]$Stage='rules',
 [ValidatePattern('^[a-z0-9_]+$')][string]$Label='candidate',[switch]$UseLive)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$root=Join-Path $repo 'qa_runtime/ammo_growth_counter_20261122'
$qa=Join-Path $root "$Label/$Stage"
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve prior results: $qa"}
$project=if($UseLive){(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName}else{Join-Path $repo 'qa_runtime/ammo_growth_counter_candidate_20261122/frozen_project'}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_JOURNEY_ROOT=Join-Path $repo 'qa_runtime/ammo_growth_journey_20261122'
$env:QA_RESPONSE_SHOP_V1=Join-Path $repo 'qa_runtime/ammo_growth_response_20261122/prepare_v2/shop.json'
$env:QA_RESPONSE_SHOP_V2=Join-Path $root $(if($Stage -eq 'ui_arc'){'candidate/prepare_arc/shop.json'}else{'candidate/prepare/shop.json'})
$env:QA_PREP_ARC=if($Stage -eq 'prepare_arc'){'1'}else{'0'}
$script=if($Stage.StartsWith('prepare')){'late_response_prepare.gd'}elseif($Stage.StartsWith('ui')){'late_response_ui.gd'}else{'counter_stock_rules.gd'}
Copy-Item -LiteralPath "$project/tests/$script" -Destination "$qa/test.gd.txt"
$args=@('--path',('"'+$project+'"'),'--script',"res://tests/$script")
if($Stage.StartsWith('ui')){$args+=@('--rendering-method','gl_compatibility','--resolution','1170x540','--position','-2000,-2000')}else{$args+='--headless'}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $args -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(5)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;Get-Content "$qa/err.log";throw 'Counter check stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw -Encoding utf8;$err=Get-Content "$qa/err.log" -Raw -Encoding utf8
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 5)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Counter check failed.'}
