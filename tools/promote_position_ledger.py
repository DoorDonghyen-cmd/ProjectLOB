"""Only the additive math provenance is promoted; numeric probes stay isolated."""
from pathlib import Path
import hashlib
import json
import shutil

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_position_layers_20261123'
frozen=study/'frozen_project'
live=next(p for p in repo.iterdir() if (p/'project.godot').is_file())
manifest=json.loads((frozen/'snapshot_manifest.json').read_text(encoding='utf-8'))['files']
path=live/'redesign/model.gd'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
if sha(path)!=manifest['redesign/model.gd']:raise SystemExit('Concurrent Model edit preserved; explicit merge required.')
proof=json.loads((study/'ledger_patch.json').read_text(encoding='utf-8'))
candidate=(frozen/'redesign/model.gd').read_text(encoding='utf-8')
reverse=candidate
for old,new in reversed(proof['patches']):
 assert reverse.count(new)==1,new
 reverse=reverse.replace(new,old,1)
assert reverse==path.read_text(encoding='utf-8')
before=sha(path);shutil.copy2(path,study/'model.before_promotion.gd.txt')
shutil.copy2(frozen/'redesign/model.gd',path)
(study/'promotion.json').write_text(json.dumps({'file':'redesign/model.gd','before':before,'after':sha(path),
 'numeric_parameters_promoted':False,'ledger_patch_inverse_is_exact':True},indent=2),encoding='utf-8')
print('Promoted only optional mastery/ordinal math fields; all numerical probes remain outside production.')
