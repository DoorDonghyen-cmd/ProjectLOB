param([ValidateSet('before','after')][string]$Stage='after',[ValidateSet('main','edges','modes','roster','reuse')][string]$Mode='main')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$runtime=Join-Path $repo "qa_runtime/boss_signals_20261125/$Stage"
if($Mode -eq 'edges'){$runtime=Join-Path $repo 'qa_runtime/boss_signals_20261125/edges'}
if($Mode -eq 'modes'){$runtime=Join-Path $repo 'qa_runtime/boss_signals_20261125/modes'}
if($Mode -eq 'roster'){$runtime=Join-Path $repo 'qa_runtime/boss_signals_20261125/roster'}
if($Mode -eq 'reuse'){$runtime=Join-Path $repo 'qa_runtime/boss_signals_20261125/reuse'}
$env:APPDATA=Join-Path $runtime 'Roaming'; $env:LOCALAPPDATA=Join-Path $runtime 'Local'
$env:QA_OUTPUT_DIR=$runtime; $env:QA_BOSS_STAGE=$Stage
$env:QA_BOSS_MODES_ONLY=if($Mode -eq 'modes'){'1'}else{'0'}
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$script=if($Mode -eq 'edges'){'boss_signals_edge_ui'}else{'boss_signals_ui'}
if($Mode -eq 'roster'){$script='boss_signals_roster_ui'}
if($Mode -eq 'reuse'){$script='boss_pressure_reuse_ui'}
$argsList=@('--path',('"'+(Join-Path $repo '새-게임-프로젝트')+'"'),'--script',"res://tests/$script.gd",'--rendering-method','gl_compatibility','--resolution','1920x1080','--position','-2200,-2200')
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $argsList -WindowStyle Hidden -PassThru -RedirectStandardOutput "$runtime/stdout.log" -RedirectStandardError "$runtime/stderr.log"
$deadline=[DateTime]::UtcNow.AddMinutes(12)
while(-not $p.WaitForExit(500)) {
 $errors=Get-Content -Raw -LiteralPath "$runtime/stderr.log" -ErrorAction SilentlyContinue
 if($errors -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline) { Stop-Process -Id $p.Id; throw "Boss signals stopped: $errors" }
}
$p.WaitForExit()
$result=Get-Content -Raw -LiteralPath "$runtime/stdout.log"
Write-Output $result
if($p.ExitCode -ne 0 -or $result -notmatch 'COMPLETE checks=\d+ failures=0') { throw "Boss signals failed: $runtime" }
