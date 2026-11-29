"""Copy a self-contained Godot QA project so concurrent balance edits cannot mix A/B runs."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import shutil
import re

repo = Path(__file__).resolve().parents[1]
source = next(p for p in repo.iterdir() if p.is_dir() and (p / 'project.godot').is_file())
parser = argparse.ArgumentParser()
parser.add_argument('--study', default='ammo_growth_investment_20261122')
options = parser.parse_args()
if not re.fullmatch(r'ammo_growth_[a-z0-9_]+', options.study):
    raise SystemExit('Study name must stay inside qa_runtime/ammo_growth_*.')
destination = repo / 'qa_runtime' / options.study / 'frozen_project'
if destination.exists():
    raise SystemExit(f'Preserve the existing snapshot; refusing to overwrite: {destination}')
destination.mkdir(parents=True)
skip = {'assets', '.godot', '.git', 'android', 'node_modules'}
for folder, dirs, files in os.walk(source):
    # redesign/build is authored runtime UI, not an export output directory.
    dirs[:] = [d for d in dirs if d not in skip and not (Path(folder) == source and d in {'build', 'builds'})]
    relative = Path(folder).relative_to(source)
    (destination / relative).mkdir(parents=True, exist_ok=True)
    for name in files:
        if name == 'export_credentials.cfg' or name.startswith('.env'):
            continue
        shutil.copy2(Path(folder) / name, destination / relative / name)
shutil.copytree(source / 'assets', destination / 'assets')
cache = destination / '.godot'
cache.mkdir()
(cache / '.gdignore').touch()
for name in ['uid_cache.bin', 'global_script_class_cache.cfg', 'extension_list.cfg']:
    if (source / '.godot' / name).is_file():
        shutil.copy2(source / '.godot' / name, cache / name)
shutil.copytree(source / '.godot/imported', cache / 'imported')
hashes = {str(p.relative_to(destination)).replace('\\', '/'): hashlib.sha256(p.read_bytes()).hexdigest()
          for p in (destination / 'redesign').rglob('*') if p.suffix in ('.gd', '.tscn')}
(destination / 'snapshot_manifest.json').write_text(json.dumps({
    'source': str(source), 'files': hashes,
    'note': 'Independent copies, no junctions; no export credentials or player saves.'
}, ensure_ascii=False, indent=2), encoding='utf-8')
print(f'Frozen {len(hashes)} runtime sources at {destination}')
