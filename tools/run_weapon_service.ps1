param([ValidateSet('before','after')][string]$Stage='after',[ValidateSet('ui','rules')][string]$Mode='ui')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$runtime=Join-Path $repo "qa_runtime/weapon_service_20261124/${Stage}_$Mode"
$env:APPDATA=Join-Path $runtime 'Roaming'; $env:LOCALAPPDATA=Join-Path $runtime 'Local'
$env:QA_OUTPUT_DIR=$runtime; $env:QA_SERVICE_STAGE=$Stage
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$argsList=@('--path',('"'+(Join-Path $repo '새-게임-프로젝트')+'"'),'--script',"res://tests/weapon_service_$Mode.gd")
if($Mode -eq 'rules') { $argsList+='--headless' } else { $argsList+=@('--rendering-method','gl_compatibility','--resolution','1920x1080','--position','-2200,-2200') }
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $argsList -WindowStyle Hidden -PassThru -RedirectStandardOutput "$runtime/stdout.log" -RedirectStandardError "$runtime/stderr.log"
$deadline=[DateTime]::UtcNow.AddMinutes(6)
while(-not $p.WaitForExit(500)) {
 $errors=Get-Content -Raw -LiteralPath "$runtime/stderr.log" -ErrorAction SilentlyContinue
 if($errors -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline) { Stop-Process -Id $p.Id; throw "Weapon service stopped: $errors" }
}
$p.WaitForExit()
$result=Get-Content -Raw -LiteralPath "$runtime/stdout.log"
Write-Output $result
if($p.ExitCode -ne 0 -or $result -notmatch 'COMPLETE checks=\d+ failures=0') { throw "Weapon service failed: $runtime" }
