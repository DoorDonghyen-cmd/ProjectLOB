param(
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Tag='baseline',
    [string]$Guns='single,burst,scatter,heavy,amplifier,rewinder,deadbolt',
    [string]$Seeds='17,43,60',
    [int]$Difficulty=0,
    [string]$Outfit='carrier',
    [int]$Parallel=4,
    [ValidateSet('careful','solver')][string]$Play='careful',
    [string]$FoundryRearm='',
    [string]$Ascension='',
    [string]$GrantDrive='',
    # 정비 도구 (2026-11-17): 'use' lets the careful play use its tools (field-tools.md §8).
    [ValidateSet('','use')][string]$Tools='',
    # Place roles (2026-11-19): map version (default 4) and the 공방 policy ('grow' = drive, then part).
    [string]$MapVersion='',
    [ValidateSet('','grow','judge')][string]$PlacePolicy='',
    # Paid extra 공방 works (2026-11-19): 'judge' = buy when the look-ahead beats leaving, 'always' = whenever valid.
    [ValidateSet('','judge','always')][string]$WorkshopExtra='',
    # 파츠 등급 v3 (2026-11-19): 'off' keeps the earlier grades and drive growth for comparison.
    [ValidateSet('','off')][string]$PartsV3='',
    # 에픽 3택 1 boss region for measurement (0 = first boss; default the 2구역 boss).
    [string]$EpicRegion=''
)
# 2026-11-15 launch master M6: careful-play climbs per gun and seed in isolated qa_runtime folders.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName
$godot='D:\ProjectLoB\.tmp\godot-4.7\Godot_v4.7-stable_win64_console.exe'
$jobs=@()
foreach ($seed in $Seeds.Split(',')) { foreach ($gun in $Guns.Split(',')) { $jobs+=,@($gun,$seed) } }
$running=@()
$results=@()
function Start-One($gun,$seed) {
    $runtime=Join-Path $repo ("qa_runtime/zone_pressure_20261115/{0}/{1}_{2}" -f $Tag,$gun,$seed)
    New-Item -ItemType Directory -Force -Path $runtime,(Join-Path $runtime 'Roaming'),(Join-Path $runtime 'Local') | Out-Null
    $psi=New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName=$godot
    $psi.Arguments=('--headless --path "{0}" --script res://tests/zone_pressure_climb.gd' -f $project)
    $psi.UseShellExecute=$false
    $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true
    $psi.EnvironmentVariables['APPDATA']=Join-Path $runtime 'Roaming'
    $psi.EnvironmentVariables['LOCALAPPDATA']=Join-Path $runtime 'Local'
    $psi.EnvironmentVariables['QA_OUTPUT_DIR']=$runtime
    $psi.EnvironmentVariables['QA_GUN']=$gun
    $psi.EnvironmentVariables['QA_SEED']=$seed
    $psi.EnvironmentVariables['QA_OUTFIT']=$Outfit
    $psi.EnvironmentVariables['QA_DIFFICULTY']=[string]$Difficulty
    if ($Play -eq 'careful') { $psi.EnvironmentVariables['QA_NAIVE']='careful' } else { $psi.EnvironmentVariables['QA_NAIVE']='' }
    $psi.EnvironmentVariables['QA_AMMO']='variety'
    $psi.EnvironmentVariables['QA_FOUNDRY_REARM']=$FoundryRearm
    $psi.EnvironmentVariables['QA_ASCENSION']=$Ascension
    $psi.EnvironmentVariables['QA_GRANT_DRIVE']=$GrantDrive
    $psi.EnvironmentVariables['QA_TOOLS']=$Tools
    $psi.EnvironmentVariables['QA_MAP_VERSION']=$MapVersion
    $psi.EnvironmentVariables['QA_PLACE_POLICY']=$PlacePolicy
    $psi.EnvironmentVariables['QA_WORKSHOP_EXTRA']=$WorkshopExtra
    $psi.EnvironmentVariables['QA_PARTS_V3']=$PartsV3
    $psi.EnvironmentVariables['QA_EPIC_REGION']=$EpicRegion
    $p=[System.Diagnostics.Process]::Start($psi)
    $out=$p.StandardOutput.ReadToEndAsync(); $err=$p.StandardError.ReadToEndAsync()
    return [pscustomobject]@{P=$p;Out=$out;Err=$err;Dir=$runtime;Name="$gun/$seed"}
}
$queue=[System.Collections.Queue]::new(); foreach ($j in $jobs) { $queue.Enqueue($j) }
while ($queue.Count -gt 0 -or $running.Count -gt 0) {
    while ($queue.Count -gt 0 -and $running.Count -lt $Parallel) { $j=$queue.Dequeue(); $running+=Start-One $j[0] $j[1] }
    Start-Sleep -Milliseconds 500
    foreach ($r in @($running)) {
        if ($r.P.HasExited) {
            [IO.File]::WriteAllText((Join-Path $r.Dir 'stdout.log'),$r.Out.Result)
            [IO.File]::WriteAllText((Join-Path $r.Dir 'stderr.log'),$r.Err.Result)
            $line=($r.Out.Result -split "`n" | Where-Object {$_ -match 'ZONE PRESSURE CLIMB COMPLETE'} | Select-Object -Last 1)
            $bad=$r.Err.Result -match 'SCRIPT ERROR|Parse Error'
            $results+=[pscustomobject]@{Run=$r.Name;Exit=$r.P.ExitCode;Result=$line;ScriptError=$bad}
            $running=@($running | Where-Object {$_ -ne $r})
        }
    }
}
$results | Format-Table -AutoSize | Out-String -Width 200
