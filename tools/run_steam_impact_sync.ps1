param(
    [ValidateSet('before','after')][string]$Stage='after',
    [ValidateSet('1920x1080','1280x800')][string]$Size='1920x1080',
    [ValidateSet('capture','live','hud','reactions')][string]$Mode='capture'
)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$project=Join-Path $repo '새-게임-프로젝트'
$runtime=Join-Path $repo "qa_runtime/steam_impact_sync_20261124/${Stage}_$Size"
$script='steam_impact_sync'
if($Mode -eq 'live') { $runtime=Join-Path $repo "qa_runtime/steam_impact_sync_20261124/${Stage}_live_$Size" }
if($Mode -eq 'hud') {
    $runtime=Join-Path $repo 'qa_runtime/combat_hud_20261031/steam_sync_20261124/ui'
    $script='combat_hud_ui'
}
if($Mode -eq 'reactions') {
    $runtime=Join-Path $repo 'qa_runtime/enemy_hit_feedback_20261108/steam_sync_20261124'
    $script='surface_fx_reactions'
}
$env:APPDATA=Join-Path $runtime 'Roaming'
$env:LOCALAPPDATA=Join-Path $runtime 'Local'
$env:QA_OUTPUT_DIR=$runtime
$env:QA_IMPACT_SIZE=$Size
$env:QA_IMPACT_LIVE=if($Mode -eq 'live'){'1'}else{'0'}
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$argsList=@('--path',('"'+$project+'"'),'--script',"res://tests/$script.gd",'--rendering-method','gl_compatibility','--resolution',$Size,'--position','-2200,-2200')
if($Mode -in @('capture','live')) { $argsList+=@('--fixed-fps','60') }
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $argsList -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runtime 'stdout.log') -RedirectStandardError (Join-Path $runtime 'stderr.log')
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(5)
while(-not $p.WaitForExit(500)) {
    $errors=Get-Content -Raw -LiteralPath (Join-Path $runtime 'stderr.log') -Encoding UTF8
    if($errors -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline) { Stop-Process -Id $p.Id; throw "Impact sync stopped: $errors" }
}
$p.WaitForExit()
$result=Get-Content -Raw -LiteralPath (Join-Path $runtime 'stdout.log') -Encoding UTF8
Write-Output $result
if($p.ExitCode -ne 0 -or $result -notmatch 'COMPLETE checks=\d+ failures=0') { throw "Impact sync failed: $runtime" }
