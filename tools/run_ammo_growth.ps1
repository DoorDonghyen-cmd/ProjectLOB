param([ValidateSet('import','rules','ui','compare')][string]$Stage='rules')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$qa=Join-Path $repo "qa_runtime/ammo_growth_20261122/$Stage"
New-Item -ItemType Directory -Force -Path $qa,"$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming"; $env:LOCALAPPDATA="$qa/Local"; $env:QA_OUTPUT_DIR=$qa
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot') } | Select-Object -First 1).FullName
$arguments=@('--path',('"'+$project+'"'))
if($Stage -eq 'import'){$arguments+=@('--editor','--headless','--import','--quit')}
elseif($Stage -eq 'rules'){$arguments+=@('--headless','--script','res://tests/ammo_growth_rules.gd')}
elseif($Stage -eq 'compare'){$arguments+=@('--headless','--script','res://tests/ammo_growth_compare.gd')}
else{$arguments+=@('--script','res://tests/ammo_growth_ui.gd','--rendering-method','gl_compatibility','--resolution','1170x540','--position','-2000,-2000')}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(8)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qa/err.log";throw 'Ammo growth QA stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw; $err=Get-Content "$qa/err.log" -Raw
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 8)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or ($Stage -ne 'import' -and $out -notmatch 'failures=0')){Write-Output $err;throw 'Ammo growth QA failed.'}
