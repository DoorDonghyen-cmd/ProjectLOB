param([ValidateSet('engine','growth','hud','supply')][string]$Kind,[ValidatePattern('^[a-z0-9_]*$')][string]$Label='')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$project=Join-Path $repo 'qa_runtime/ammo_growth_transfer_integration_20261123/frozen_project'
$qa=switch($Kind){
 'engine'{Join-Path $repo 'qa_runtime/damage_engines/transfer_20261123'}
 'growth'{Join-Path $repo 'qa_runtime/ammo_growth_20261122/transfer_20261123'}
 'hud'{Join-Path $repo 'qa_runtime/combat_hud_20261031/transfer_20261123'}
 'supply'{Join-Path $repo 'qa_runtime/ammo_growth_transfer_roles_20261123/regression_supply'}
}
if($Label){$qa+="_$Label"}
if(Test-Path -LiteralPath "$qa/out.log"){throw 'Preserve previous regression evidence.'}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa;$env:QA_FAST_HUD='1'
$env:QA_SUPPLY_CASES=Join-Path $repo 'qa_runtime/ammo_growth_supply_identity_20261123/cases.json'
$env:QA_SUPPLY_POINTS=Join-Path $repo 'qa_runtime/ammo_growth_supply_identity_20261123/points.json'
$env:QA_SUPPLY_RESPONSE_SHOP=Join-Path $repo 'qa_runtime/ammo_growth_counter_20261122/candidate/prepare/shop.json'
$script=switch($Kind){'engine'{'damage_engines_rules_runner'} 'growth'{'ammo_growth_rules'} 'hud'{'combat_hud_ui'} 'supply'{'supply_identity_rules'}}
$engineArgs=@('--path',('"'+$project+'"'),'--script',"res://tests/$script.gd")
if($Kind -eq 'hud'){$engineArgs+=@('--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')}else{$engineArgs+='--headless'}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $engineArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(10)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qa/err.log";throw 'Transfer regression stopped.'}
}
Get-Content "$qa/out.log" -Tail 3
$out=Get-Content "$qa/out.log" -Raw;$err=Get-Content "$qa/err.log" -Raw
if($p.ExitCode -ne 0 -or $err -match 'ERROR:' -or $out -notmatch 'failures=0'){Get-Content "$qa/err.log" -Tail 10;throw 'Transfer regression failed.'}
