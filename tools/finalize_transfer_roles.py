"""Select the measured topology-only candidate in the isolated study."""
import hashlib
import json
from pathlib import Path

repo = Path(__file__).resolve().parents[1]
study = repo / 'qa_runtime/ammo_growth_transfer_roles_20261123'
project = study / 'frozen_project'
manifest = study / 'final_candidate_patches.json'
if manifest.exists():
    raise SystemExit('Preserve the finalized evidence.')

changes = {
    'damage_engines.gd': [('static var transfer_variant_for_qa := 7',
        '# Production uses topology only. Bit 2 reproduces the rejected preparation gate in QA.\nstatic var transfer_variant_for_qa := 5')],
    'content.gd': [('\tif id == "third_striker" and preload("res://redesign/samples/opening_build/third_striker_trial.gd").upgraded(state):',
        '''\tif id == "siege_drive" and int(state.get("engine_transfer_version",0)) == 1:
		spec = spec.duplicate()
		var engines = load("res://redesign/damage_engines.gd")
		var direct := str(engines.value(state,id))
		var reach := Roles.relay_limit(state,equipped_parts(state))
		var cost := "탄창 −1칸" if PartsV3.siege_slot_cost(state) else "탄창 대가 없음(한 발씩 쏘는 총)"
		spec.value = direct + " · 뒤쪽으로 전달"
		spec.upside = direct + " · 남은 피해 75% 전달"
		spec.text = direct + " · " + cost + ".\\n넘친 피해 75%% → 같은 위치나 뒤쪽 적 최대 %d기.\\n전달에도 장갑·차폐·잔해 적용. 소수점 올림.\\n발사체 요격에서는 전달 없음. 전달로 요격하지 않습니다.\\n성장: 공방·관문에서 ★2까지." % reach
	if id == "third_striker" and preload("res://redesign/samples/opening_build/third_striker_trial.gd").upgraded(state):''')],
    'combat_log.gd': [
        ('\tif state.has("ammo_supply_version"): entry.ammo_supply_version=int(state.ammo_supply_version)',
         '\tif state.has("ammo_supply_version"): entry.ammo_supply_version=int(state.ammo_supply_version)\n\tif state.has("engine_transfer_version"): entry.engine_transfer_version=int(state.engine_transfer_version)'),
        ('"ammo_supply": state.get("ammo_supply_version",0)',
         '"ammo_supply": state.get("ammo_supply_version",0), "engine_transfer": state.get("engine_transfer_version",0)')],
}
proof = {}
for name, replacements in changes.items():
    path = project / 'redesign' / name
    original = path.read_text(encoding='utf-8')
    candidate = original
    for old, new in replacements:
        if candidate.count(old) != 1:
            raise SystemExit(f'Anchor changed: {name}: {old[:70]}')
        candidate = candidate.replace(old, new)
    backup = study / 'pre_final_sources' / name
    backup.parent.mkdir(parents=True, exist_ok=True)
    backup.write_bytes(path.read_bytes())
    path.write_text(candidate, encoding='utf-8', newline='\n')
    proof[name] = {'before': hashlib.sha256(original.encode()).hexdigest(),
                   'after': hashlib.sha256(path.read_bytes()).hexdigest(),
                   'replacements': replacements}
manifest.write_text(json.dumps(proof, ensure_ascii=False, indent=2), encoding='utf-8')
print('Selected mask 5: no preparation requirement; direct factor and 75% preserved.')
