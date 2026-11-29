param([ValidateSet('rules','ui','compare','late')][string]$Stage='rules')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$qaPath=Join-Path $repo "qa_runtime/faction_counters_20261120/$Stage"
New-Item -ItemType Directory -Force -Path $qaPath,"$qaPath/Roaming","$qaPath/Local" | Out-Null
$env:APPDATA="$qaPath/Roaming";$env:LOCALAPPDATA="$qaPath/Local";$env:QA_OUTPUT_DIR=$qaPath
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath (Join-Path $repo '새-게임-프로젝트/redesign') -Filter '*.gd' -Recurse | ForEach-Object {
  $hashes[$_.FullName.Substring($repo.Length+1)]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
}
[ordered]@{stage=$Stage;utc=[DateTime]::UtcNow.ToString('o');files=$hashes} | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$qaPath/source_hashes.json" -Encoding utf8
$arguments=@('--path',('"'+$repo+'/새-게임-프로젝트"'),'--script',"res://tests/faction_combat_$Stage.gd",'--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')
if($Stage -ne 'ui'){$arguments=@('--headless')+$arguments}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qaPath/out.log" -RedirectStandardError "$qaPath/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(12)
while(-not $p.WaitForExit(1000)){
  if((Get-Content "$qaPath/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){
    Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qaPath/err.log";throw 'Faction check stopped.'
  }
}
$out=Get-Content "$qaPath/out.log" -Raw
$err=Get-Content "$qaPath/err.log" -Raw
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 12)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Faction check failed.'}
