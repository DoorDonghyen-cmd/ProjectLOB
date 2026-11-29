param([ValidateSet('prepare_v1','prepare_v2','prepare_arc','rules','ui','ui_arc','forks')][string]$Stage='rules')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$root=Join-Path $repo 'qa_runtime/ammo_growth_response_20261122'
$qa=Join-Path $root $Stage
$project=if($Stage -eq 'prepare_v1'){Join-Path $repo 'qa_runtime/ammo_growth_response_v1_20261122/frozen_project'}elseif($Stage -eq 'prepare_v2'){Join-Path $repo 'qa_runtime/ammo_growth_response_v2_20261122/frozen_project'}else{(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming"; $env:LOCALAPPDATA="$qa/Local"; $env:QA_OUTPUT_DIR=$qa
$env:QA_JOURNEY_ROOT=Join-Path $repo 'qa_runtime/ammo_growth_journey_20261122'
$env:QA_RESPONSE_SHOP_V1=Join-Path $root 'prepare_v1/shop.json'
$env:QA_RESPONSE_SHOP_V2=Join-Path $root 'prepare_v2/shop.json'
$env:QA_PREP_ARC=if($Stage -eq 'prepare_arc'){'1'}else{'0'}
if($Stage -eq 'ui_arc'){$env:QA_RESPONSE_SHOP_V2=Join-Path $root 'prepare_arc/shop.json'}
$script=if($Stage.StartsWith('prepare')){'late_response_prepare'}elseif($Stage.StartsWith('ui')){'late_response_ui'}elseif($Stage -eq 'forks'){'late_response_forks'}else{'late_response_rules'}
$args=@('--path',('"'+$project+'"'),'--script',"res://tests/$script.gd")
if($Stage.StartsWith('ui')){$args+=@('--rendering-method','gl_compatibility','--resolution','1170x540','--position','-2000,-2000')}else{$args+='--headless'}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $args -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(4)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;Get-Content "$qa/err.log";throw 'Late response QA stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw -Encoding utf8; $err=Get-Content "$qa/err.log" -Raw -Encoding utf8
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 5)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Late response QA failed.'}
