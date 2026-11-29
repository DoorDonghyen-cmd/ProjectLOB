param([ValidateSet('compare','journey','rules','ui','decision')][string]$Kind='compare',[ValidatePattern('^[a-z0-9_]+$')][string]$Label='pilot1',[string]$Variants='',[ValidateSet('aware','visible')][string]$Policy='aware',[string]$Shuffles='',[switch]$Live)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$study=Join-Path $repo 'qa_runtime/ammo_growth_final_command_20261123'
$project=Join-Path $study 'frozen_project'
if($Live){$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName}
$qa=Join-Path $study $Label
if(Test-Path -LiteralPath "$qa/out.log"){throw "Preserve existing evidence: $qa"}
New-Item -ItemType Directory -Force -Path "$qa/Roaming","$qa/Local" | Out-Null
$env:APPDATA="$qa/Roaming";$env:LOCALAPPDATA="$qa/Local";$env:QA_OUTPUT_DIR=$qa
$env:QA_FINAL_CASES="$study/cases.json";$env:QA_FINAL_VARIANTS=$Variants
$env:QA_FINAL_POLICY=$Policy;$env:QA_FINAL_SHUFFLES=$Shuffles
$script="res://tests/final_command_$Kind.gd"
Copy-Item -LiteralPath "$project/tests/final_command_$Kind.gd" -Destination "$qa/policy.gd.txt"
if(Test-Path -LiteralPath "$project/tests/final_command_policy.gd"){Copy-Item -LiteralPath "$project/tests/final_command_policy.gd" -Destination "$qa/policy_helper.gd.txt"}
@{kind=$Kind;policy=$Policy;variants=$Variants;shuffles=$Shuffles;live=[bool]$Live;project=$project} | ConvertTo-Json | Set-Content "$qa/parameters.json" -Encoding utf8
$hashes=[ordered]@{}
Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tscn'} | ForEach-Object {$hashes[$_.FullName.Substring($project.Length+1).Replace('\','/')]=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
$hashes | ConvertTo-Json -Depth 3 | Set-Content "$qa/source_hashes.json" -Encoding utf8
$engineArgs=@('--path',('"'+$project+'"'),'--script',$script)
if($Kind -eq 'ui'){$engineArgs+=@('--rendering-method','gl_compatibility','--resolution','1280x800','--position','-2000,-2000')}else{$engineArgs+='--headless'}
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList $engineArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput "$qa/out.log" -RedirectStandardError "$qa/err.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(15)
while(-not $p.WaitForExit(500)){
 if((Get-Content "$qa/err.log" -Raw) -match 'SCRIPT ERROR|Parse Error' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id -ErrorAction SilentlyContinue;Get-Content "$qa/err.log";throw 'Final command check stopped.'}
}
Get-Content "$qa/out.log" -Tail 4
$out=Get-Content "$qa/out.log" -Raw;$err=Get-Content "$qa/err.log" -Raw
if($p.ExitCode -ne 0 -or $err -match 'ERROR:' -or $out -notmatch 'failures=0'){Get-Content "$qa/err.log" -Tail 12;throw 'Final command check failed.'}
