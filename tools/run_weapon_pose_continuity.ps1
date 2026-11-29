param(
    [ValidateSet('before','after')][string]$Stage='after',
    [ValidateSet('poses','live','recoil','heat','registration','comparison')][string]$Mode='poses',
    [ValidateSet('1920x1080','1280x800')][string]$Size='1920x1080'
)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$runtime=Join-Path $repo "qa_runtime/weapon_pose_continuity_20261124/${Stage}_${Mode}_$Size"
if($Mode -eq 'live') { $runtime += '_verified' }
if($Mode -eq 'recoil') { $runtime=Join-Path $repo 'qa_runtime/recoil_20261120/pose_continuity_20261124' }
if($Mode -eq 'heat') { $runtime=Join-Path $repo 'qa_runtime/muzzle_followup/pose_continuity_20261124' }
$env:APPDATA=Join-Path $runtime 'Roaming'
$env:LOCALAPPDATA=Join-Path $runtime 'Local'
$env:QA_OUTPUT_DIR=$runtime
$env:QA_POSE_SIZE=$Size
$env:QA_RECOIL_BEFORE='0'
$env:QA_POSE_COMPARE=if($Mode -eq 'comparison'){'1'}else{'0'}
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$script=if($Mode -eq 'poses'){'weapon_pose_continuity'}else{'weapon_pose_live'}
if($Mode -eq 'recoil') { $script='weapon_recoil_ui' }
if($Mode -eq 'heat') { $script='weapon_heat_ui_runner' }
if($Mode -eq 'registration') { $script='weapon_pose_registration' }
if($Mode -eq 'comparison') { $script='weapon_pose_continuity' }
$arguments=@('--path',('"'+(Join-Path $repo '새-게임-프로젝트')+'"'),'--script',"res://tests/$script.gd",'--rendering-method','gl_compatibility','--resolution',$Size,'--position','-2200,-2200')
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput "$runtime/stdout.log" -RedirectStandardError "$runtime/stderr.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(6)
while(-not $p.WaitForExit(500)) {
    $errors=Get-Content -Raw -LiteralPath "$runtime/stderr.log" -Encoding UTF8
    if($errors -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline) { Stop-Process -Id $p.Id; throw "Weapon pose QA stopped: $errors" }
}
$p.WaitForExit()
$result=Get-Content -Raw -LiteralPath "$runtime/stdout.log" -Encoding UTF8
Write-Output $result
if($p.ExitCode -ne 0 -or ($result -notmatch 'COMPLETE' -and $result -notmatch 'WEAPON RECOIL UI checks=\d+ failures=0') -or $result -match 'failures=[1-9]') { throw "Weapon pose QA failed: $runtime" }
