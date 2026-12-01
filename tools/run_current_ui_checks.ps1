param([string]$Only = '', [int]$Parallel = 4, [int]$CapSeconds = 900)
# Current UI check suites (2026-11-08). Runs every suite listed in docs/qa/ui-test-suites.md
# in its own isolated qa_runtime folder, stops a run that hangs after a script error, and
# fails if any suite reports a failure or a script error.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$project = (Get-ChildItem -LiteralPath $repo -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'project.godot') } | Select-Object -First 1).FullName
$engine = 'D:\ProjectLoB\.tmp\godot-4.7\Godot_v4.7-stable_win64_console.exe'
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$base = Join-Path $repo "qa_runtime\current_ui_checks\$stamp"
# Earned, save-valid states from the 2026-11-06 full climb (gate, entry, combat, shop, won).
$earned = Join-Path $repo 'qa_runtime\ammo_upgrade_single_20261106\balance_final'
if (-not (Test-Path -LiteralPath (Join-Path $earned 'won_single_17.json'))) { throw "Earned states missing: $earned (run tests/ammo_upgrade_live.gd first)" }
$env:QA_BUILD_DIR = $earned
$env:QA_GATE_DIR = $earned
$env:QA_GATE_PREFIX = 'gate_single_17'
$env:QA_LEGACY_GATE = Join-Path $repo 'qa_runtime\campaign_magazine_20261101\v3_single\rules\gate_single_731042_r1.json'
# name = folder the suite's isolation guard expects; '|plain' = output path without a trailing slash.
$suites = [ordered]@{
  'gate_live_ui' = 'gate_live'; 'supply_live_ui' = 'supply_live'; 'event_live_ui' = 'event_live'
  'build_live_ui' = 'build_live'; 'common_windows_ui' = 'common'; 'story_scenes_ui' = 'story_scenes'
  'equipment_live_ui' = 'equipment_live_20261106'; 'equipment_unlock_rules' = 'equipment_unlock_20261117'; 'title_ui_runner' = 'title\ui'; 'preart_ux_runner' = 'preart'
  'equipment_dialog_ui' = 'equipment_dialog_20261106'; 'console_visual_runner' = 'console_visual'; 'modal_touch_runner' = 'modal_touch\ui'
  'line_world_ui' = 'maps'; 'shop_terminal_live_runner' = 'shop_terminal_live'
  'results_live_runner' = 'results_live_20261104'; 'workshop_standard_ui' = 'ui_standard_20261104'
  'reward_flow_production' = 'reward_flow_production\rules'; 'reward_flow_production_ui' = 'reward_flow_production\ui'
  'ammo_recycle_rules' = 'ammo_recycle_20261119\rules'
  'ammo_recycle_ui' = 'ammo_recycle_20261119\ui'
  'pressure_art_rules' = 'pressure_art_20261119\rules'; 'pressure_art_ui' = 'pressure_art_20261119\ui'
  'weapon_recoil_ui' = 'recoil_20261120\ui'
  'patrol_motion_ui' = 'patrol_motion_20261120\ui'
  'faction_combat_rules' = 'faction_counters_20261120\rules'
  'faction_combat_ui' = 'faction_counters_20261120\ui'
  'faction_shop_restore' = 'faction_campaign_20261120\rules'
  'faction_shop_restore_ui' = 'faction_campaign_20261120\ui'
  'part_design_rules' = 'part_redesign_20261120\rules'
  'part_design_pilot' = 'part_redesign_20261120\pilot'
  'parts_weapon_style_rules' = 'parts_weapon_style_20261121\rules'
  'parts_weapon_style_ui' = 'parts_weapon_style_20261121\ui'
  'part_card_print_release_ui' = 'part_cards_release_20261121\ui'
  'ammo_parts_style_ui' = 'ammo_parts_style_20261122\ui'
  'ammo_growth_rules' = 'ammo_growth_20261122\rules'; 'ammo_growth_ui' = 'ammo_growth_20261122\ui'
  'weapon_live_ui' = 'weapon_live_20261106\ui|plain'; 'build_engine_rules' = 'build_engine_rules'; 'build_engine_ui' = 'build_engine_ui'; 'growth_structure_rules' = 'growth_structure_rules'; 'overhaul_ui' = 'overhaul_ui'
  'tag_build_rules' = 'tag_build_rules'; 'tag_build_ui' = 'tag_build_ui'; 'overheat_cost_rules' = 'overheat_cost_rules'; 'tag_float_ui' = 'tag_float_ui'; 'reward_trim_ui' = 'reward_trim_ui'; 'reward_mix_ui' = 'reward_mix_ui'; 'mix_combo_rules' = 'mix_combo_rules'; 'mix_combo_ui' = 'mix_combo_ui'; 'part_slots_ui' = 'part_slots_ui'; 'salvage_ui' = 'salvage_ui'; 'part_tuning_rules' = 'part_tuning_rules'; 'ammo_revision_rules' = 'ammo_revision_rules'; 'launch_balance_rules' = 'launch_balance_rules'
  'ember_pursuit_rules' = 'ember_pursuit_rules'; 'ember_pursuit_ui' = 'ember_pursuit_ui'; 'part_strip_ui' = 'part_strip_ui'; 'foundry_pressure_rules' = 'foundry_pressure_20261115'; 'ascension_rules' = 'ascension_20261115'; 'ascension_ui' = 'ascension_20261115\ui'; 'combat_sound_cues' = 'combat_sound_20261117'; 'field_tools_rules' = 'field_tools_20261117'; 'field_tools_ui' = 'field_tools_20261117\ui'; 'place_roles_rules' = 'place_roles_20261119'; 'place_roles_ui' = 'place_roles_20261119\ui'; 'part_grades_v3_rules' = 'part_grades_20261119'; 'part_grades_v3_ui' = 'part_grades_20261119\ui'
  # Steam first (2026-11-24): rebuilt workshop, PC combat keys, music buses.
  'forge_ui' = 'steam_quality_20261124\forge'; 'pc_keys_ui' = 'steam_quality_20261124\pc_keys'; 'music_mix_rules' = 'steam_quality_20261124\music_rules'; 'display_settings_ui' = 'steam_quality_20261124\display'; 'first_steps_ui' = 'steam_quality_20261124\first_steps'; 'region_banner_capture' = 'steam_quality_20261124\region_banner'; 'pc_mouse_ui' = 'steam_quality_20261124\pc_mouse'; 'pad_reach_ui' = 'steam_quality_20261124\pad_reach'; 'boss_intro_ui' = 'steam_quality_20261124\boss_intro'; 'last_moments_ui' = 'steam_quality_20261124\last_moments'; 'map_arrival_ui' = 'steam_quality_20261124\map_arrival'; 'event_clue_ui' = 'steam_quality_20261124\event_clue'; 'map_space_ui' = 'steam_quality_20261124\map_space'; 'coating_trial_ui' = 'coating_trial_20261127\ui'; 'special_hand_ui' = 'special_hand_20261127\ui'; 'ammo_v3_trial_ui' = 'ammo_v3_trial_20261128\ui'; 'v3_gate_ui' = 'ammo_v3_trial_20261128\gate'; 'v3_field_parts_ui' = 'v3_field_parts'
}
$queue = [System.Collections.Queue]::new()
foreach ($name in $(if ($Only) { $Only.Split(',') } else { @($suites.Keys) })) { $queue.Enqueue($name) }
$running = @{}
$results = @()
while ($queue.Count -gt 0 -or $running.Count -gt 0) {
  while ($queue.Count -gt 0 -and $running.Count -lt $Parallel) {
    $name = $queue.Dequeue()
    $spec = $suites[$name].Split('|')
    $rt = Join-Path $base "$name\qa_runtime\$($spec[0])"
    New-Item -ItemType Directory -Force -Path "$rt\Roaming", "$rt\Local" | Out-Null
    $env:APPDATA = "$rt\Roaming"; $env:LOCALAPPDATA = "$rt\Local"
    $env:QA_OUTPUT_DIR = $(if ($spec.Count -gt 1) { $rt } else { "$rt\" })
    $arguments = @('--path', ('"{0}"' -f $project), '--script', "res://tests/$name.gd", '--rendering-method', 'gl_compatibility', '--resolution', '1280x800', '--position', '-2000,-2000')
    $p = Start-Process -FilePath $engine -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput "$rt\stdout.log" -RedirectStandardError "$rt\stderr.log"
    $running[$name] = @{ p = $p; rt = $rt; start = Get-Date; size = -1; changed = Get-Date }
  }
  Start-Sleep -Seconds 3
  foreach ($name in @($running.Keys)) {
    $job = $running[$name]
    $state = $null
    if ($job.p.HasExited) { $state = 'done' }
    else {
      $size = (Get-Item "$($job.rt)\stdout.log").Length + (Get-Item "$($job.rt)\stderr.log").Length
      if ($size -ne $job.size) { $job.size = $size; $job.changed = Get-Date }
      $errored = Select-String -LiteralPath "$($job.rt)\stderr.log" -Pattern 'SCRIPT ERROR|Parse Error' -Quiet
      if ($errored -and ((Get-Date) - $job.changed).TotalSeconds -gt 20) { Stop-Process -Id $job.p.Id -Force; $state = 'hung after script error' }
      elseif (((Get-Date) - $job.start).TotalSeconds -gt $CapSeconds) { Stop-Process -Id $job.p.Id -Force; $state = 'timeout' }
    }
    if ($state) {
      $out = Get-Content -LiteralPath "$($job.rt)\stdout.log", "$($job.rt)\stderr.log" -Encoding UTF8
      $summary = ($out | Select-String 'checks=\d+' | Select-Object -Last 1).Line
      $fails = @($out | Select-String '^FAIL').Count
      $errors = @($out | Select-String 'SCRIPT ERROR|Parse Error').Count
      $ok = $state -eq 'done' -and $summary -match 'failures=0' -and $fails -eq 0 -and $errors -eq 0
      $results += [pscustomobject]@{ Suite = $name; Result = $(if ($ok) { 'PASS' } else { 'FAIL' }); State = $state; Summary = $summary; ScriptErrors = $errors; Folder = $job.rt }
      $running.Remove($name)
    }
  }
}
$results | Format-Table Suite, Result, State, Summary, ScriptErrors -AutoSize | Out-String -Width 220 | Write-Output
Write-Output "Artifacts: $base"
if (@($results | Where-Object Result -ne 'PASS').Count -gt 0) { throw 'Current UI checks failed.' }
