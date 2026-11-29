param([string]$Guns='single,burst,scatter,heavy,amplifier,rewinder,deadbolt',
 [string]$Plans='mixed,focus,no_copy',[string]$Seeds='394886,43',
 [ValidatePattern('^[a-z0-9_]+$')][string]$Label='main',[ValidateRange(1,4)][int]$Parallel=4)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$root=Join-Path $repo "qa_runtime/ammo_growth_common_rules_20261123/$Label"
New-Item -ItemType Directory -Force -Path $root | Out-Null
$queue=[System.Collections.Queue]::new();$results=@();$running=@{}
foreach($gun in $Guns.Split(',')){foreach($plan in $Plans.Split(',')){foreach($seed in $Seeds.Split(',')){
 if($gun -notin @('single','burst','scatter','heavy','amplifier','rewinder','deadbolt') -or $plan -notin @('mixed','focus','no_copy') -or $seed -notmatch '^[0-9]+$'){throw 'Invalid audit input.'}
 $name="${gun}_${plan}_$seed"
 if(Test-Path -LiteralPath "$root/$name/result.json"){$d=Get-Content "$root/$name/result.json" -Raw -Encoding utf8 | ConvertFrom-Json;$results+=@{run=$name;completed=$d.completed;failures=$d.failures.Count;reused=$true};continue}
 if(Test-Path -LiteralPath "$root/$name/out.log"){throw "Inspect incomplete run first: $name"}
 $queue.Enqueue(@{name=$name;gun=$gun;plan=$plan;seed=$seed})
}}}
while($queue.Count -gt 0 -or $running.Count -gt 0){
 while($queue.Count -gt 0 -and $running.Count -lt $Parallel){
  $job=$queue.Dequeue();$n=$job.name
  $args=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+$PSScriptRoot+'/run_common_rules_audit.ps1"'),'-Gun',$job.gun,'-Plan',$job.plan,'-Seed',$job.seed,'-Label',$Label)
  $p=Start-Process -FilePath 'powershell' -ArgumentList $args -WindowStyle Hidden -PassThru -RedirectStandardOutput "$root/${n}_wrapper.log" -RedirectStandardError "$root/${n}_wrapper_err.log"
  $null=$p.Handle;$running[$n]=$p
 }
 Start-Sleep -Seconds 2
 foreach($n in @($running.Keys)){
  if(-not $running[$n].HasExited){continue}
  if(Test-Path -LiteralPath "$root/$n/result.json"){
   $d=Get-Content "$root/$n/result.json" -Raw -Encoding utf8 | ConvertFrom-Json
   $results+=@{run=$n;completed=$d.completed;battles=$d.battles.Count;points=$d.point_candidates.Count;failures=$d.failures.Count}
  }else{$results+=@{run=$n;failures=1;reason='No result; inspect source/engine logs.'}}
  Write-Output "$n ended";$running.Remove($n)
 }
}
$results | ConvertTo-Json -Depth 5 | Set-Content "$root/batch_summary.json" -Encoding utf8
$results | ForEach-Object {[PSCustomObject]$_} | Format-Table -AutoSize
if(@($results | Where-Object {$_.failures -gt 0}).Count -gt 0){throw 'Some audits failed functional checks.'}
