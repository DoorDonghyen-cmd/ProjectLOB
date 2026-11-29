param([ValidateSet('single','amplifier','deadbolt')][string]$Gun='single',[int]$Seed=17,
  [ValidatePattern('^[a-z0-9_]*$')][string]$Label='',[string]$Source='',[switch]$OwnedTools,[switch]$RestoreCheck,[switch]$RestoreUi)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$qaPath=Join-Path $repo "qa_runtime/faction_campaign_20261120/${Gun}_$Seed"
if($RestoreCheck){$qaPath=Join-Path $repo 'qa_runtime/faction_campaign_20261120/restore_check'}
if($RestoreUi){$qaPath=Join-Path $repo 'qa_runtime/faction_campaign_20261120/restore_ui'}
if($Label){$qaPath+="_$Label"}
if(Test-Path -LiteralPath "$qaPath/summary.json"){throw 'Run already exists. Preserve it before repeating.'}
New-Item -ItemType Directory -Force -Path $qaPath,"$qaPath/Roaming","$qaPath/Local" | Out-Null
$env:APPDATA="$qaPath/Roaming";$env:LOCALAPPDATA="$qaPath/Local";$env:QA_OUTPUT_DIR=$qaPath
$env:QA_GUN=$Gun;$env:QA_SEED=[string]$Seed;$env:QA_ASSISTED='0';$env:QA_POLICY='survival';$env:QA_KIT=''
$env:QA_SOURCE_FILE=$Source;$env:QA_OWNED_TOOLS=if($OwnedTools){'1'}else{'0'}
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath (Join-Path $repo '새-게임-프로젝트/redesign') -Filter '*.gd' -Recurse | ForEach-Object {
  $hashes[$_.FullName.Substring($repo.Length+1)]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
}
[ordered]@{gun=$Gun;seed=$Seed;utc=[DateTime]::UtcNow.ToString('o');files=$hashes} | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$qaPath/source_hashes.json" -Encoding utf8
Copy-Item -LiteralPath (Join-Path $repo '새-게임-프로젝트/tests/faction_campaign_journey.gd') -Destination "$qaPath/policy.gd.txt"
$arguments=@('--headless','--path',('"'+$repo+'/새-게임-프로젝트"'),'--script','res://tests/faction_campaign_journey.gd','--rendering-method','gl_compatibility')
if($RestoreCheck){$arguments=@('--headless','--path',('"'+$repo+'/새-게임-프로젝트"'),'--script','res://tests/faction_shop_restore.gd','--rendering-method','gl_compatibility')}
if($RestoreUi){$arguments=@('--path',('"'+$repo+'/새-게임-프로젝트"'),'--script','res://tests/faction_shop_restore_ui.gd','--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qaPath/out.log" -RedirectStandardError "$qaPath/err.log"
$null=$p.Handle
$deadline=[DateTime]::UtcNow.AddMinutes(10)
while(-not $p.WaitForExit(1000)){
  if((Get-Content "$qaPath/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){
    Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qaPath/err.log";throw 'Journey stopped.'
  }
}
$out=Get-Content "$qaPath/out.log" -Raw
$err=Get-Content "$qaPath/err.log" -Raw
Write-Output ($out -split [Environment]::NewLine | Select-Object -Last 8)
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'failures=0'){Write-Output $err;throw 'Journey check failed.'}
