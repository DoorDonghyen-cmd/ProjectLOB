param([ValidateSet('import','ui','scenes')][string]$Stage='ui')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$qaPath=Join-Path $repo "qa_runtime/part_cards_release_20261121/$Stage"
New-Item -ItemType Directory -Force -Path $qaPath,"$qaPath/Roaming","$qaPath/Local" | Out-Null
$env:APPDATA="$qaPath/Roaming"; $env:LOCALAPPDATA="$qaPath/Local"; $env:QA_OUTPUT_DIR=$qaPath
$arguments=@('--path',('"'+$repo+'/새-게임-프로젝트"'))
if($Stage -eq 'import'){$arguments+=@('--editor','--headless','--import')}
else{$script=if($Stage -eq 'scenes'){'res://tests/part_card_editor_scene.gd'}else{'res://tests/part_card_print_release_ui.gd'};$arguments+=@('--script',$script,'--rendering-method','gl_compatibility','--resolution','1170x540','--position','-2000,-2000')}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qaPath/out.log" -RedirectStandardError "$qaPath/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(8)
while(-not $p.WaitForExit(1000)){
  if((Get-Content "$qaPath/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qaPath/err.log";throw 'Part card release check stopped.'}
}
$out=Get-Content "$qaPath/out.log" -Raw;$err=Get-Content "$qaPath/err.log" -Raw
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 5)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or ($Stage -ne 'import' -and $out -notmatch 'failures=0')){Write-Output $err;throw 'Part card release check failed.'}
