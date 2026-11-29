"""Install declared intervention hooks only in the independent QA snapshot."""
from pathlib import Path
import hashlib,json

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_common_rules_20261123'
project=study/'frozen_project'
target=project/'redesign/model.gd'
manifest=study/'qa_overlay.json'
if manifest.exists():raise SystemExit('Preserve the existing intervention snapshot.')
original=target.read_text(encoding='utf-8')
patched=original
patches=[
 ('var s: Dictionary = {}','static var qa_flags: int = 0\nvar qa_arc_protected: int = 0\nvar s: Dictionary = {}'),
 ('func _engine_relay(id: String, remaining: int, overflow: int, base: int, factor: float, percent: int, pen: int, parts: Array, gate_percent: int = 100, overdrive_percent: int = 100) -> Dictionary:\n',
  'func _engine_relay(id: String, remaining: int, overflow: int, base: int, factor: float, percent: int, pen: int, parts: Array, gate_percent: int = 100, overdrive_percent: int = 100) -> Dictionary:\n\tif qa_flags & 2: return {"events": [], "damage": 0, "hits": 0}\n'),
 ('\t\t\tvar amount := mini(int(other_entity.hp), int(profile.effect))',
  '\t\t\tvar amount := mini(int(other_entity.hp), int(profile.effect))\n\t\t\tif int(other_entity.get("barrier", 0)) > 0:\n\t\t\t\tqa_arc_protected += 1\n\t\t\t\tif qa_flags & 4: amount = 0'),
]
for a,b in patches:
 if patched.count(a)!=1:raise SystemExit('Intervention anchor changed; inspect before editing.')
 patched=patched.replace(a,b,1)
# Reverse transformation proves that no unrelated resolver text was edited.
reverse=patched
for a,b in reversed(patches):reverse=reverse.replace(b,a,1)
assert reverse==original
(study/'model.original.gd.txt').write_text(original,encoding='utf-8')
target.write_text(patched,encoding='utf-8')
sha=lambda x:hashlib.sha256(x.encode()).hexdigest()
manifest.write_text(json.dumps({'scope':'QA model only, not production; flags0 leaves rules unchanged',
 'file':'redesign/model.gd','original_sha256':hashlib.sha256((study/'model.original.gd.txt').read_bytes()).hexdigest(),
 'overlay_sha256':hashlib.sha256(target.read_bytes()).hexdigest(),
 'original_normalized_sha256':sha(original),'overlay_normalized_sha256':sha(patched),
 'masks':{'1':'remove opening/third_striker on a combat copy','2':'disable engine damage transfer, keep direct factor','4':'arc cannot damage a still-shielded secondary target'},
 'notes':'Arc protected-target counter is per model; forecast copies do not affect actual counters.'},indent=2),encoding='utf-8')
print('Prepared isolated intervention hooks; original resolver preserved.')
