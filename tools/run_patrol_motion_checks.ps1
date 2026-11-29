param([switch]$Bake)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$qaPath=Join-Path $repo 'qa_runtime/patrol_motion_20261120/ui'
New-Item -ItemType Directory -Force -Path $qaPath,"$qaPath/Roaming","$qaPath/Local" | Out-Null
$env:APPDATA="$qaPath/Roaming"; $env:LOCALAPPDATA="$qaPath/Local"; $env:QA_OUTPUT_DIR=$qaPath
if($Bake){
  $process=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList @('--headless','--path',('"'+$repo+'/새-게임-프로젝트"'),'--script','res://../tools/bake_patrol_motion.gd') -PassThru -WindowStyle Hidden -RedirectStandardOutput "$qaPath/bake_out.log" -RedirectStandardError "$qaPath/bake_err.log"
  $null=$process.Handle
  if(-not $process.WaitForExit(60000)){Stop-Process -Id $process.Id;throw 'Bake timed out.'}
  Get-Content "$qaPath/bake_out.log"
  if($process.ExitCode -ne 0 -or (Get-Content "$qaPath/bake_err.log" -Raw) -match 'SCRIPT ERROR|ERROR:'){Get-Content "$qaPath/bake_err.log";throw 'Bake failed.'}
  return
}
$arguments=@('--path',('"'+$repo+'/새-게임-프로젝트"'),'--script','res://tests/patrol_motion_ui.gd','--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')
$process=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput "$qaPath/out.log" -RedirectStandardError "$qaPath/err.log"
$null=$process.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(10)
while(-not $process.WaitForExit(1000)){
  if((Get-Content "$qaPath/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){
    Stop-Process -Id $process.Id -ErrorAction SilentlyContinue
    Get-Content "$qaPath/err.log"
    throw 'Patrol motion check stopped.'
  }
}
$out=Get-Content "$qaPath/out.log" -Raw
$err=Get-Content "$qaPath/err.log" -Raw
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 8)
if($process.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){
  Write-Output $err
  throw 'Patrol motion check failed.'
}
