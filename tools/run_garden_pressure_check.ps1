param([ValidateSet('rules','ui','continuation')][string]$Kind='rules',[ValidatePattern('^[a-z0-9_]+$')][string]$Label='final_rules')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$study=Join-Path $repo 'qa_runtime/ammo_growth_garden_pressure_20261123'
$qa=Join-Path $study $Label
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve existing check: $qa"}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa;$env:QA_GARDEN_CASES="$study/cases.json"
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName
$script=if($Kind -eq 'continuation'){'res://tests/garden_pressure_continuation.gd'}else{"res://tests/garden_pressure_$Kind.gd"}
$args=@('--path',('"'+$project+'"'),'--script',$script)
if($Kind -eq 'ui'){$args+=@('--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')}else{$args+='--headless'}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $args -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$p.Id | Set-Content "$qa/process_id.txt";$deadline=[DateTime]::UtcNow.AddMinutes(10)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;Get-Content "$qa/err.log";throw 'Garden check stopped.'}
}
Get-Content "$qa/out.log" -Tail 5
$out=Get-Content "$qa/out.log" -Raw;$err=Get-Content "$qa/err.log" -Raw
if($p.ExitCode -ne 0 -or $err -match 'ERROR:' -or $out -notmatch 'failures=0'){Get-Content "$qa/err.log" -Tail 8;throw 'Garden check failed.'}
