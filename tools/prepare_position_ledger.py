"""Add damage-input provenance; this patch does not feed any damage calculation."""
from pathlib import Path
import json
import shutil

repo=Path(__file__).resolve().parents[1]
study=repo/'qa_runtime/ammo_growth_position_layers_20261123'
frozen=study/'frozen_project'
proof=study/'ledger_patch.json'
if proof.exists():raise SystemExit('Preserve the installed ledger and evidence.')
path=frozen/'redesign/model.gd'
original=path.read_text(encoding='utf-8')
patches=[
 ('\tvar part_factor: Variant = 1','\tvar part_factor: Variant = 1\n\tvar ordinal_factor: Variant = 1'),
 ('\t\tif FocusBuild.enabled(s): part_factor *= opening_factor',
  '\t\tif FocusBuild.enabled(s):\n\t\t\tpart_factor *= opening_factor\n\t\t\tordinal_factor *= opening_factor'),
 ('\t\tpart_factor *= StrikerTrial.multiplier(s)',
  '\t\tvar striker_factor: Variant = StrikerTrial.multiplier(s)\n\t\tpart_factor *= striker_factor\n\t\tordinal_factor *= striker_factor'),
 ('\t\tpart_factor = 1\n','\t\tpart_factor = 1\n\t\tordinal_factor = 1\n'),
 ('\tvar description := "%s → %s: %d피해" % [spec.name, e.name, damage]',
  '\tif GrowthV2.enabled(s):\n\t\tmath.mastery = mastery_bonus\n\t\tif FocusBuild.enabled(s): math.ordinal_factor = ordinal_factor\n\tvar description := "%s → %s: %d피해" % [spec.name, e.name, damage]')]
candidate=original
for old,new in patches:
 assert candidate.count(old)==1,old
 candidate=candidate.replace(old,new,1)
reverse=candidate
for old,new in reversed(patches):reverse=reverse.replace(new,old,1)
assert reverse==original
shutil.copy2(path,study/'model.before_ledger.gd.txt')
path.write_text(candidate,encoding='utf-8',newline='\n')
proof.write_text(json.dumps({'patches':patches,'inverse_exact':True,'scope':'math.mastery is the flat input, math.ordinal_factor is the pre-defense opening/third input. They are not attributed final damage or a trigger claim. No calculation reads ordinal_factor.'},ensure_ascii=False,indent=2),encoding='utf-8')
source=next(p for p in repo.iterdir() if (p/'project.godot').is_file())
for p in (source/'tests').glob('position_layer*.gd'):shutil.copy2(p,frozen/'tests'/p.name)
print('Added two optional receipt inputs; all damage/price/encounter rules unchanged.')
