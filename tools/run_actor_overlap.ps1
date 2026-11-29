param([ValidateSet('before','after')][string]$Stage='after',[ValidateSet('1920x1080','1280x800','844x390')][string]$Size='1920x1080',[ValidateSet('ui','hud','patrol')][string]$Mode='ui')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$runtime=Join-Path $repo "qa_runtime/actor_overlap_20261124/${Stage}_$Size"
$script='actor_overlap_ui'
if($Mode -eq 'hud') { $runtime=Join-Path $repo 'qa_runtime/combat_hud_20261031/actor_overlap_20261124/ui'; $script='combat_hud_ui' }
if($Mode -eq 'patrol') { $runtime=Join-Path $repo 'qa_runtime/patrol_motion_20261120/actor_overlap_20261124'; $script='patrol_motion_ui' }
$env:APPDATA=Join-Path $runtime 'Roaming'; $env:LOCALAPPDATA=Join-Path $runtime 'Local'
$env:QA_OUTPUT_DIR=$runtime; $env:QA_OVERLAP_SIZE=$Size; $env:QA_OVERLAP_STAGE=$Stage
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$argsList=@('--path',('"'+(Join-Path $repo '새-게임-프로젝트')+'"'),'--script',"res://tests/$script.gd",'--rendering-method','gl_compatibility','--resolution',$Size,'--position','-2200,-2200')
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $argsList -WindowStyle Hidden -PassThru -RedirectStandardOutput "$runtime/stdout.log" -RedirectStandardError "$runtime/stderr.log"
$null=$p.Handle; $deadline=[DateTime]::UtcNow.AddMinutes(6)
while(-not $p.WaitForExit(500)) {
    $errors=Get-Content -Raw -LiteralPath "$runtime/stderr.log" -Encoding UTF8
    if($errors -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline) { Stop-Process -Id $p.Id; throw "Overlap QA stopped: $errors" }
}
$p.WaitForExit()
$result=Get-Content -Raw -LiteralPath "$runtime/stdout.log" -Encoding UTF8
Write-Output $result
if($p.ExitCode -ne 0 -or ($result -notmatch 'COMPLETE checks=\d+ failures=0' -and $result -notmatch 'PATROL MOTION UI checks=\d+ failures=0')) { throw "Overlap QA failed: $runtime" }
