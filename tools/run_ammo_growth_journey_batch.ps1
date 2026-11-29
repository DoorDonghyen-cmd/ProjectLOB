param([string]$Cases='fresh_single_r1,fresh_amplifier_r1,fresh_deadbolt_r1,mid_deadbolt_r3,mid_single_r3,mid_amplifier_r3',
 [string]$Arms='ammo,parts,mixed,keep',[string]$Shuffles='17',
 [ValidatePattern('^[a-z0-9_]+$')][string]$Label='main',[ValidateRange(1,3)][int]$Parallel=3,
 [ValidateSet('stream','fixed')][string]$DrawMode='stream',[ValidateRange(0,50)][int]$WorkshopReserve=12,
 [string]$ProjectPath='', [switch]$LateResponses, [switch]$SelectiveResponse, [switch]$ResponsePurchases,
 [ValidateSet('original','heat','budget','both')][string]$CounterDecisions='both',
 [switch]$DeadboltDecisions,[ValidateSet('original','heat','budget','both')][string]$DecisionMode='original')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$root=Join-Path $repo "qa_runtime/ammo_growth_journey_20261122/$Label"
New-Item -ItemType Directory -Force -Path $root | Out-Null
$queue=[System.Collections.Queue]::new()
$reused=@()
foreach($case in $Cases.Split(',')){
 if($case -notmatch '^[a-z0-9_]+$'){throw 'Invalid case.'}
 foreach($arm in $Arms.Split(',')){
  if($arm -notin 'ammo','parts','mixed','keep'){throw 'Invalid arm.'}
  foreach($shuffle in $Shuffles.Split(',')){
   if($shuffle -notmatch '^[0-9]+$'){throw 'Invalid shuffle.'}
   $name="${case}_${arm}_$shuffle"
   if(Test-Path -LiteralPath "$root/$name/result.json"){
    $prior=Get-Content -LiteralPath "$root/$name/result.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    if($ResponsePurchases -and ($prior.decision_mode -ne $CounterDecisions -or $prior.decision_policy_version -ne 1)){
     throw "Existing results use different decisions: $name. Preserve them and choose a new Label."
    }
    if($DeadboltDecisions -and $prior.decision_mode -ne $DecisionMode){
     throw "Existing results use different decisions: $name. Preserve them and choose a new Label."
    }
    $reused+=@{run=$name;completed=$prior.completed;end=$prior.end.phase;credits=$prior.end.credits;battles=$prior.battles.Count;failures=$prior.failures.Count;reused=$true}
    continue
   }
   if(Test-Path -LiteralPath "$root/$name/out.log"){throw "Inspect incomplete run first: $name"}
   $queue.Enqueue(@{name=$name;case=$case;arm=$arm;shuffle=$shuffle})
  }
 }
}
$running=@{};$results=@($reused)
while($queue.Count -gt 0 -or $running.Count -gt 0){
 while($queue.Count -gt 0 -and $running.Count -lt $Parallel){
  $job=$queue.Dequeue();$n=$job.name
  $args=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+$PSScriptRoot+'/run_ammo_growth_journey.ps1"'),'-Case',$job.case,'-Arm',$job.arm,'-Shuffle',$job.shuffle,'-Label',$Label,'-DrawMode',$DrawMode,'-WorkshopReserve',[string]$WorkshopReserve)
  if($ProjectPath){$args+=@('-ProjectPath',('"'+$ProjectPath+'"'))}
  if($LateResponses){$args+='-LateResponses'}
  if($SelectiveResponse){$args+='-SelectiveResponse'}
  if($ResponsePurchases){$args+=@('-ResponsePurchases','-CounterDecisions',$CounterDecisions)}
  if($DeadboltDecisions){$args+=@('-DeadboltDecisions','-DecisionMode',$DecisionMode)}
  $p=Start-Process -FilePath 'powershell' -ArgumentList $args -WindowStyle Hidden -PassThru -RedirectStandardOutput "$root/${n}_wrapper.log" -RedirectStandardError "$root/${n}_wrapper_err.log"
  $null=$p.Handle;$running[$n]=@{process=$p;started=Get-Date}
 }
 Start-Sleep -Seconds 2
 foreach($n in @($running.Keys)){
  $job=$running[$n]
  if(-not $job.process.HasExited){continue}
  $path="$root/$n/result.json"
  if(Test-Path -LiteralPath $path){
   $data=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
   $results+=@{run=$n;completed=$data.completed;end=$data.end.phase;credits=$data.end.credits;battles=$data.battles.Count;failures=$data.failures.Count}
  }else{$results+=@{run=$n;failures=1;reason='No result; inspect wrapper and engine logs.'}}
  Write-Output "$n ended"
  $running.Remove($n)
 }
}
$results | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$root/batch_summary.json" -Encoding utf8
$results | ForEach-Object {[PSCustomObject]$_} | Format-Table -AutoSize
if(@($results | Where-Object {$_.failures -gt 0}).Count -gt 0){throw 'Some journeys failed functional validation.'}
