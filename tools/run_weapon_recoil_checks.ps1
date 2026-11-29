param([switch]$Before)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$stage=if($Before){'before'}else{'after'}
$qaPath=Join-Path $repo "qa_runtime/recoil_20261120/$stage"
New-Item -ItemType Directory -Force -Path $qaPath,"$qaPath/Roaming","$qaPath/Local" | Out-Null
$env:APPDATA="$qaPath/Roaming"; $env:LOCALAPPDATA="$qaPath/Local"; $env:QA_OUTPUT_DIR=$qaPath
$env:QA_RECOIL_BEFORE=if($Before){'1'}else{'0'}
$arguments=@('--path',('"'+$repo+'/새-게임-프로젝트"'),'--script','res://tests/weapon_recoil_ui.gd','--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')
$process=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput "$qaPath/out.log" -RedirectStandardError "$qaPath/err.log"
$null=$process.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(10)
while(-not $process.WaitForExit(1000)){
  if((Get-Content "$qaPath/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){
    Stop-Process -Id $process.Id -ErrorAction SilentlyContinue
    Get-Content "$qaPath/err.log"
    throw 'Recoil check stopped.'
  }
}
$out=Get-Content "$qaPath/out.log" -Raw
$err=Get-Content "$qaPath/err.log" -Raw
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 10)
if($process.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){
  Write-Output $err
  throw 'Recoil check failed.'
}
