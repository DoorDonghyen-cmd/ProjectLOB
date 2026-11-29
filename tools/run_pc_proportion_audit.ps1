$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$runtime=Join-Path $repo 'qa_runtime/pc_proportions_20261125'
$env:APPDATA=Join-Path $runtime 'Roaming';$env:LOCALAPPDATA=Join-Path $runtime 'Local';$env:QA_OUTPUT_DIR=$runtime
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$arguments=@('--path',('"'+(Join-Path $repo '새-게임-프로젝트')+'"'),'--script','res://tests/pc_combat_proportion_audit.gd','--rendering-method','gl_compatibility','--resolution','1280x800','--position','-3200,-2200')
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$runtime/stdout.log" -RedirectStandardError "$runtime/stderr.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(5)
while(-not $p.WaitForExit(500)){
 $errors=Get-Content -Raw -LiteralPath "$runtime/stderr.log" -ErrorAction SilentlyContinue
 if($errors -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;throw "PC proportion audit stopped: $errors"}
}
$p.WaitForExit();$log=Get-Content -Raw -LiteralPath "$runtime/stdout.log";Write-Output $log
$finalErrors=Get-Content -Raw -LiteralPath "$runtime/stderr.log"
if($p.ExitCode -ne 0 -or $log -notmatch 'COMPLETE checks=\d+ failures=0' -or $finalErrors -match 'SCRIPT ERROR|(?m)^ERROR:'){throw 'PC proportion audit failed'}
