param([switch]$Amber)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$qaPath=Join-Path $repo $(if($Amber){'qa_runtime/part_card_grade_colors_20261121/epic_amber/capture'}else{'qa_runtime/part_card_grade_colors_20261121/capture'})
New-Item -ItemType Directory -Force -Path $qaPath,"$qaPath/Roaming","$qaPath/Local" | Out-Null
$env:APPDATA="$qaPath/Roaming"; $env:LOCALAPPDATA="$qaPath/Local"; $env:QA_OUTPUT_DIR=$qaPath
$env:QA_EPIC_AMBER=$(if($Amber){'1'}else{'0'})
$arguments=@('--path',('"'+$repo+'/새-게임-프로젝트"'),'--script','res://tests/part_card_grade_colors_capture.gd','--rendering-method','gl_compatibility','--resolution','1280x520','--position','-2000,-2000')
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qaPath/out.log" -RedirectStandardError "$qaPath/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(4)
while(-not $p.WaitForExit(1000)){
  if((Get-Content "$qaPath/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qaPath/err.log";throw 'Grade color capture stopped.'}
}
$out=Get-Content "$qaPath/out.log" -Raw;$err=Get-Content "$qaPath/err.log" -Raw
Write-Output $out
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'CAPTURE COMPLETE'){Write-Output $err;throw 'Grade color capture failed.'}
