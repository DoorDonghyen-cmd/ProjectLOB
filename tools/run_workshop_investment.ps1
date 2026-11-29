param([ValidateSet('rules','growth_rules','ui')][string]$Stage='rules')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName
$qa=Join-Path $repo "qa_runtime/ammo_growth_20261122/pacing/$Stage"
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming"; $env:LOCALAPPDATA="$qa/Local"; $env:QA_OUTPUT_DIR=$qa
$script=if($Stage -eq 'rules'){'workshop_investment_rules'}elseif($Stage -eq 'growth_rules'){'ammo_growth_rules'}else{'ammo_growth_ui'}
$args=@('--path',('"'+$project+'"'),'--script',"res://tests/$script.gd")
if($Stage -eq 'ui'){$args+=@('--rendering-method','gl_compatibility','--resolution','1170x540','--position','-2000,-2000')}else{$args+='--headless'}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $args -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(4)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;Get-Content "$qa/err.log";throw 'Workshop investment QA stopped.'}
}
$out=Get-Content "$qa/out.log" -Raw -Encoding utf8; $err=Get-Content "$qa/err.log" -Raw -Encoding utf8
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 6)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Workshop investment QA failed.'}
