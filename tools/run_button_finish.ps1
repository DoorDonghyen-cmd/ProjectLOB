param([ValidateSet('before','after','states')][string]$Phase='after')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
# Reuse the real production tour's existing user:// isolation guard without overwriting its evidence.
$folder=if($Phase -eq 'states'){'states_final'}else{$Phase}
$runtime=Join-Path $repo "qa_runtime/button_finish_20261125/$folder/qa_runtime/art_finish_20261125"
if($Phase -eq 'before' -and (Test-Path -LiteralPath "$runtime/screens.json")){throw 'Preserve the pre-change captures.'}
$env:APPDATA=Join-Path $runtime 'Roaming';$env:LOCALAPPDATA=Join-Path $runtime 'Local';$env:QA_OUTPUT_DIR=$runtime
New-Item -ItemType Directory -Force -Path $runtime,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot') } | Select-Object -First 1).FullName
$script=if($Phase -eq 'states'){'button_states_review'}else{'button_finish_audit'}
$arguments=@('--path',('"'+$project+'"'),'--script',"res://tests/$script.gd",'--rendering-method','gl_compatibility','--resolution','1920x1080','--position','-3200,-2200')
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$runtime/stdout.log" -RedirectStandardError "$runtime/stderr.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(7)
while(-not $p.WaitForExit(500)){
 $errors=Get-Content -Raw -LiteralPath "$runtime/stderr.log" -ErrorAction SilentlyContinue
 if($errors -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;throw "Button review stopped: $errors"}
}
$p.WaitForExit();$log=Get-Content -Raw -LiteralPath "$runtime/stdout.log";Write-Output $log
$errors=Get-Content -Raw -LiteralPath "$runtime/stderr.log"
if($p.ExitCode -ne 0 -or $log -notmatch 'COMPLETE captures=\d+ checks=\d+ failures=0' -or $errors -match 'ERROR:'){throw 'Button capture failed'}
