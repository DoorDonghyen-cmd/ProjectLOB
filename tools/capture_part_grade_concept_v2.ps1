$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$qaPath=Join-Path $repo 'qa_runtime/part_grade_concept_v2_20261121/capture'
New-Item -ItemType Directory -Force -Path $qaPath,"$qaPath/Roaming","$qaPath/Local" | Out-Null
$env:APPDATA="$qaPath/Roaming"; $env:LOCALAPPDATA="$qaPath/Local"; $env:QA_OUTPUT_DIR=$qaPath
$arguments=@('--path',('"'+$repo+'/새-게임-프로젝트"'),'--script','res://tests/part_grade_concept_v2_capture.gd','--rendering-method','gl_compatibility','--resolution','1280x620','--position','-2000,-2000')
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qaPath/out.log" -RedirectStandardError "$qaPath/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(5)
while(-not $p.WaitForExit(1000)){
  if((Get-Content "$qaPath/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qaPath/err.log";throw 'Concept capture stopped.'}
}
$out=Get-Content "$qaPath/out.log" -Raw; $err=Get-Content "$qaPath/err.log" -Raw
Write-Output $out
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'COMPLETE checks=\d+ failures=0'){Write-Output $err;throw 'Concept capture failed.'}
