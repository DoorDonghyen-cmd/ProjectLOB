param([ValidateSet('faction','hud')][string]$Kind='faction',[ValidatePattern('^[a-z0-9_]+$')][string]$Label='live_faction1')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName
$qa=Join-Path $repo "qa_runtime/ammo_growth_final_command_20261123/$Label"
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve existing evidence: $qa"}
$saveRoot=if($Kind -eq 'hud'){Join-Path $repo "qa_runtime/combat_hud_20261031/final_command_20261123/$Label"}else{$qa}
New-Item -ItemType Directory -Force -Path "$saveRoot/Roaming","$saveRoot/Local",$qa | Out-Null
$env:APPDATA="$saveRoot/Roaming";$env:LOCALAPPDATA="$saveRoot/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_FAST_HUD='1';$env:QA_FACTION_CASES=Join-Path $repo 'qa_runtime/ammo_growth_faction_pressure_20261123/cases.json'
$script=if($Kind -eq 'faction'){'res://tests/faction_pressure_rules.gd'}else{'res://tests/combat_hud_ui.gd'}
Copy-Item -LiteralPath ($project+'/'+$script.Replace('res://','')) -Destination "$qa/policy.gd.txt"
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tscn'} | ForEach-Object {$hashes[$_.FullName.Substring($project.Length+1).Replace('\','/')]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
$hashes | ConvertTo-Json -Depth 3 | Set-Content "$qa/source_hashes.json" -Encoding utf8
$engineArgs=@('--path',('"'+$project+'"'),'--script',$script)
if($Kind -eq 'hud'){$engineArgs+=@('--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')}else{$engineArgs+='--headless'}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $engineArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(15)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;throw 'Final command regression stopped.'}
}
Get-Content "$qa/out.log" -Tail 4
$out=Get-Content "$qa/out.log" -Raw;$err=Get-Content "$qa/err.log" -Raw
if($p.ExitCode -ne 0 -or $err -match 'ERROR:' -or $out -notmatch 'failures=0'){Get-Content "$qa/err.log" -Tail 12;throw 'Final command regression failed.'}
