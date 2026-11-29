param([string]$SourceLabel='verified',[string]$Label='replay_followup')
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$project=(Get-ChildItem -LiteralPath $repo -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot')} | Select-Object -First 1).FullName
$dir=Join-Path $repo "qa_runtime/build_identity_20261125/$Label"
if(Test-Path -LiteralPath "$dir/result.json"){throw "Preserve prior result: $dir"}
New-Item -ItemType Directory -Force -Path "$dir/Roaming","$dir/Local" | Out-Null
$env:APPDATA="$dir/Roaming";$env:LOCALAPPDATA="$dir/Local";$env:QA_OUTPUT_DIR=$dir
$env:QA_IDENTITY_RESULTS=Join-Path $repo "qa_runtime/build_identity_20261125/$SourceLabel"
Copy-Item -LiteralPath (Join-Path $project 'tests/build_identity_followup.gd') -Destination "$dir/policy.gd.txt"
$p=Start-Process -FilePath 'D:/ProjectLoB/.tmp/godot-4.7/Godot_v4.7-stable_win64_console.exe' -ArgumentList @('--headless','--path',('"'+$project+'"'),'--script','res://tests/build_identity_followup.gd') -WindowStyle Hidden -PassThru -RedirectStandardOutput "$dir/stdout.log" -RedirectStandardError "$dir/stderr.log"
$null=$p.Handle;$deadline=[DateTime]::UtcNow.AddMinutes(3)
while(-not $p.WaitForExit(500)){
 $err=Get-Content -Raw -LiteralPath "$dir/stderr.log"
 if($err -match 'SCRIPT ERROR|Parse Error|ERROR:' -or [DateTime]::UtcNow -gt $deadline){Stop-Process -Id $p.Id;throw "Followup stopped: $err"}
}
$out=Get-Content -Raw -LiteralPath "$dir/stdout.log";$err=Get-Content -Raw -LiteralPath "$dir/stderr.log"
Write-Output $out
if($p.ExitCode -ne 0 -or $err -match 'SCRIPT ERROR|ERROR:' -or $out -notmatch 'COMPLETE .*failures=0'){throw 'Followup functional check failed'}
