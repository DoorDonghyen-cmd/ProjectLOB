param([ValidateSet('rules','ui')][string]$Mode='ui',[switch]$ExitProbe)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$runtime=Join-Path $repo "qa_runtime/magazine_pressure_20261125/$Mode"
if($ExitProbe){$runtime=Join-Path $repo 'qa_runtime/magazine_pressure_20261125/ui_exit'}
$env:APPDATA=Join-Path $runtime 'Roaming';$env:LOCALAPPDATA=Join-Path $runtime 'Local';$env:QA_OUTPUT_DIR=$runtime
$env:QA_PRESSURE_EXIT_PROBE=if($ExitProbe){'1'}else{'0'}
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$arguments=@('--path',('"'+(Join-Path $repo '새-게임-프로젝트')+'"'),'--script',"res://tests/magazine_pressure_$Mode.gd")
if($ExitProbe){$arguments+='--verbose'}
if($Mode -eq 'rules'){$arguments+='--headless'}else{$arguments+=@('--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2200,-2200')}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$runtime/stdout.log" -RedirectStandardError "$runtime/stderr.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(6)
while(-not $p.WaitForExit(500)){
 $errors=Get-Content -Raw -LiteralPath "$runtime/stderr.log" -ErrorAction SilentlyContinue
 if($errors -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;throw "Magazine pressure stopped: $errors"}
}
$p.WaitForExit();$log=Get-Content -Raw -LiteralPath "$runtime/stdout.log";Write-Output $log
$finalErrors=Get-Content -Raw -LiteralPath "$runtime/stderr.log" -ErrorAction SilentlyContinue
if($p.ExitCode -ne 0 -or $log -notmatch 'COMPLETE checks=\d+ failures=0' -or $finalErrors -match 'SCRIPT ERROR|(?m)^ERROR:'){throw "Magazine pressure check failed: $runtime"}
