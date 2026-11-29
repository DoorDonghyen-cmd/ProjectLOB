param([ValidateSet('before','after')][string]$Stage='after',[switch]$Candidates,[switch]$Masks)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$runtime=Join-Path $repo "qa_runtime/indoor_cohesion_20261125/$Stage"
if($Candidates){$runtime=Join-Path $repo 'qa_runtime/indoor_cohesion_20261125/candidates'}
if($Masks){$runtime=Join-Path $repo 'qa_runtime/indoor_cohesion_20261125/masks'}
$env:APPDATA=Join-Path $runtime 'Roaming';$env:LOCALAPPDATA=Join-Path $runtime 'Local'
$env:QA_OUTPUT_DIR=$runtime;$env:QA_INDOOR_STAGE=$Stage
$env:QA_INDOOR_CANDIDATES=if($Candidates){'1'}else{'0'}
$env:QA_INDOOR_MASKS=if($Masks){'1'}else{'0'}
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$arguments=@('--path',('"'+(Join-Path $repo '새-게임-프로젝트')+'"'),'--script','res://tests/indoor_cohesion_ui.gd','--rendering-method','gl_compatibility','--resolution','1920x1080','--position','-2200,-2200')
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$runtime/stdout.log" -RedirectStandardError "$runtime/stderr.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(5)
while(-not $p.WaitForExit(500)){
 $errors=Get-Content -Raw -LiteralPath "$runtime/stderr.log" -ErrorAction SilentlyContinue
 if($errors -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;throw "Indoor review stopped: $errors"}
}
$p.WaitForExit();$log=Get-Content -Raw -LiteralPath "$runtime/stdout.log";Write-Output $log
if($p.ExitCode -ne 0 -or $log -notmatch 'COMPLETE checks=\d+ failures=0'){throw "Indoor review failed: $runtime"}
