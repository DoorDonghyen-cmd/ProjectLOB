param([ValidateSet('all','rules','ui')][string]$Stage='all')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$engine='D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe'
$suites=if($Stage -eq 'all'){@('six_regions_rules','six_regions_ui')}elseif($Stage -eq 'rules'){@('six_regions_rules')}else{@('six_regions_ui')}
foreach($suite in $suites){
  $qaPath=Join-Path $repo "qa_runtime/six_regions_20261119/$suite"
  New-Item -ItemType Directory -Force -Path $qaPath,"$qaPath/Roaming","$qaPath/Local" | Out-Null
  $env:APPDATA="$qaPath/Roaming"; $env:LOCALAPPDATA="$qaPath/Local"; $env:QA_OUTPUT_DIR=$qaPath
  $arguments=@('--path',('"'+$repo+'/새-게임-프로젝트"'),'--script',"res://tests/$suite.gd",'--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')
  $process=Start-Process -FilePath $engine -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput "$qaPath/out.log" -RedirectStandardError "$qaPath/err.log"
  $null=$process.Handle
  $deadline=[DateTime]::UtcNow.AddMinutes(12)
  while(-not $process.WaitForExit(1000)){
    if((Get-Content "$qaPath/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){
      Stop-Process -Id $process.Id -ErrorAction SilentlyContinue
      Get-Content "$qaPath/err.log"
      throw "$suite stopped."
    }
  }
  $out=Get-Content "$qaPath/out.log" -Raw
  $err=Get-Content "$qaPath/err.log" -Raw
  Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 4)
  if($process.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){
    Write-Output $err
    throw "$suite failed."
  }
}
