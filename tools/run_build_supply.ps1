param([string]$Label='candidate', [int[]]$Seeds=@(17,43), [string[]]$Intents=@('control'), [ValidateSet('old','new')][string]$Variant='new', [ValidateSet('mixed','control_first')][string]$Plan='mixed', [switch]$Fork)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName
$study=Join-Path $repo "qa_runtime/build_supply_20261125/$Label"
if(Test-Path -LiteralPath "$study/sources_before.json"){throw "Preserve prior evidence: $study"}
New-Item -ItemType Directory -Force -Path $study | Out-Null
$sources=@(Get-ChildItem -LiteralPath "$project/redesign" -Recurse -File | Where-Object {$_.Extension -in '.gd','.tres','.tscn'})
$before=@($sources | ForEach-Object { [pscustomobject]@{path=$_.FullName.Substring($project.Length+1).Replace('\','/');sha256=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()} })
$before | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$study/sources_before.json" -Encoding UTF8
foreach($source in $sources){
 $target=Join-Path "$study/baseline" $source.FullName.Substring($project.Length+1)
 New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
 Copy-Item -LiteralPath $source.FullName -Destination $target
}
$policyPaths=@('tests/build_supply_journey.gd','tests/final_command_policy.gd')
$parent='tests/build_supply_journey.gd'
while($parent){
 $line=Get-Content -LiteralPath (Join-Path $project $parent) -TotalCount 1
 if($line -match '^extends "res://([^"]+)"'){
  $parent=$Matches[1];$policyPaths+=$parent
 }else{$parent=$null}
}
$policyPaths=$policyPaths | Select-Object -Unique
$policies=@(foreach($relative in $policyPaths){
 $source=Join-Path $project $relative;$target=Join-Path "$study/baseline" $relative
 New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
 Copy-Item -LiteralPath $source -Destination $target
 [pscustomobject]@{path=$relative;sha256=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()}
})
$policies | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$study/policy_sources.json" -Encoding UTF8
$queue=[System.Collections.Queue]::new()
foreach($seed in $Seeds){foreach($intent in $Intents){$queue.Enqueue(@{seed=$seed;intent=$intent})}}
$jobs=@{};$results=@()
while($queue.Count -gt 0 -or $jobs.Count -gt 0){
 while($queue.Count -gt 0 -and $jobs.Count -lt 2){
  $case=$queue.Dequeue();$key="$($case.intent)_$($case.seed)";$dir=Join-Path $study "$key/qa_runtime/build_identity_20261125"
  New-Item -ItemType Directory -Force -Path "$dir/Roaming","$dir/Local" | Out-Null
  $env:APPDATA="$dir/Roaming";$env:LOCALAPPDATA="$dir/Local";$env:QA_OUTPUT_DIR=$dir
  $env:QA_BUILD_INTENT=$case.intent;$env:QA_SEED=[string]$case.seed;$env:QA_SUPPLY_VARIANT=$Variant;$env:QA_SUPPLY_SOURCE='';$env:QA_SUPPLY_PLAN=$Plan
  if($Fork){
   $prior=Join-Path $repo "qa_runtime/build_identity_20261125/verified/$key/result.json"
   $old=Get-Content -LiteralPath $prior -Raw -Encoding UTF8 | ConvertFrom-Json
   $env:QA_SUPPLY_SOURCE=($old.samples | Where-Object {$_.region -eq 3} | Select-Object -First 1).entry
   if(-not $env:QA_SUPPLY_SOURCE){throw 'Missing earned fork source'}
  }
  $p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList @('--headless','--path',('"'+$project+'"'),'--script','res://tests/build_supply_journey.gd') -WindowStyle Hidden -PassThru -RedirectStandardOutput "$dir/stdout.log" -RedirectStandardError "$dir/stderr.log"
  $null=$p.Handle;$jobs[$key]=@{process=$p;dir=$dir;start=[DateTime]::UtcNow}
 }
 Start-Sleep -Seconds 2
 foreach($key in @($jobs.Keys)){
  $job=$jobs[$key];$err=Get-Content -LiteralPath "$($job.dir)/stderr.log" -Raw
  if($err -match 'SCRIPT ERROR|Parse Error|ERROR:' -or ([DateTime]::UtcNow-$job.start).TotalMinutes -gt 8){
   if(-not $job.process.HasExited){Stop-Process -Id $job.process.Id}
   Write-Output "$key ERROR $err"
   $results+=@{case=$key;ok=$false;folder=$job.dir};$jobs.Remove($key)
  } elseif($job.process.HasExited){
   $out=Get-Content -LiteralPath "$($job.dir)/stdout.log" -Raw
   $ok=$job.process.ExitCode -eq 0 -and $out -match 'COMPLETE .*failures=0'
   Write-Output (($out -split "`n" | Select-String 'COMPLETE|FAIL').Line)
   $results+=@{case=$key;ok=$ok;folder=$job.dir};$jobs.Remove($key)
  }
 }
}
$changed=@($before | Where-Object {(Get-FileHash -LiteralPath (Join-Path $project $_.path) -Algorithm SHA256).Hash.ToLowerInvariant() -ne $_.sha256})
@{runs=$results;source_changes=$changed} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$study/runner.json" -Encoding UTF8
Write-Output "Artifacts: $study ; runtime source changes: $($changed.Count)"
if(@($results | Where-Object {-not $_.ok}).Count -gt 0 -or $changed.Count -gt 0){throw 'Build identity functional/snapshot check failed; combat losses are separate observations.'}
