"""Apply LoB routing notes and mirror the selected skills without replacing existing packages."""
from pathlib import Path
import hashlib
import json
import shutil

repo=Path(__file__).resolve().parents[1]
qa=repo/'qa_runtime/steam_art_skills_20261124'
meta=json.loads((qa/'source_review.json').read_text(encoding='utf-8'))
original=json.loads((qa/'upstream_skill_hashes.json').read_text(encoding='utf-8'))
skills=repo/'.agents/skills'
mirror=Path('D:/ProjectLoB/.agents/skills')
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
marker='## ORVASK 적용 경로'
note='''

## ORVASK 적용 경로

LoB에서는 [현재 프로젝트](../../CURRENT_PROJECT.md)의 `docs/direction/skill-integration.md`와 해당 기능의 승인 기준을 먼저 적용한다. 외부 스킬의 해상도·HD 마감·윤곽·폴더·수치·유료 도구·승인 절차는 일반 예시이며 현행 게임 결정을 대체하지 않는다. 현재 요청과 기존 위임 범위 안에서 필요한 절차만 사용한다.

DETAIL

'''
detail={
 'generate2dsprite':'승인 운반복 G와 계열 참조를 직접 입력하고 기존 이미지 도구를 우선한다. HD/hibit/폐쇄 윤곽을 기본 채택하지 않는다. 새 자산은 실제 게임 크기로 검수하고 기존 몸/손/총 합성·등록을 보존한다.',
 'video2dsprite':'새 동작은 고정 캔버스·공유 발/총구 기준·프레임 시간과 실제 합성 경로로 검수한다. FFmpeg·영상 생성 경로는 연결 후 별도 검증한다. 파일 내보내기 성공을 실제 캐릭터 동작 품질 통과로 부르지 않는다.',
 'generate2dmedia':'현재 호스트의 이미지 생성/편집 지시와 실제 사용 가능한 도구가 우선이다. 환경 변수에 키가 있다는 사실만으로 외부 유료 생성·영상 서비스를 호출하지 않는다. 이 도입은 오프라인 도구 점검이며 생성 호출은 하지 않았다.',
 'ui-craft':'현재 승인 배치·CRT/철제 UI·Godot 배율을 기준으로 상태와 판독을 검수한다. 1080p 설계 크기·수치 기준을 맞추려고 화면을 재배치하지 않는다. 상위 설계는 기존 09-creative-director와 현행 문서로 확인한다.',
 'fx-craft':'현재 2D 전투 이벤트·game-feel·PixelFX·Windows 캡처 경로를 재사용한다. 3D/toon·합성음 배제·모든 작업의 반복 승인·고정 성능 횟수는 LoB 규칙이 아니다. 실제 발생한 결과와 FX 켬/끔의 전투 정합성·가림·시간을 검수한다.',
 'audio-design':'현재 presentation_feedback 경로를 먼저 조사한다. 버스 구성·음량 수치는 작업 시 비교할 후보이며 자동 구조 교체나 음악 조달을 뜻하지 않는다. 음악이 후순위인 현재 시각 작업을 막지 않고, 실제 청취를 기술 측정과 구분한다.',
 'godot-audio':'현재 효과음/설정/동시 재생과 실제 Godot 버전을 확인한 뒤 필요한 API만 적용한다. 새 오디오 미들웨어·음원 서비스·음악 제작은 현재 설치 요청에 포함되지 않는다.',
 'godot-export':'Steam 우선 Windows 후보와 현재 editor/템플릿을 확인한다. Android 설정과 기존 저장은 보존한다. 이번 도입은 배포 준비 문서/도구 점검이며 실제 Windows 상품 빌드 완료를 뜻하지 않는다.',
 'steam-publish':'현재 목표는 Steam 우선·2027년2월 데모이며 준비되면 정식 출시를 검토한다. 최신 공식 조건과 실제 요청 범위로 로컬 스크립트를 준비한다. 현재 스킬 설치/문서 정리 요청은 Steam 계정 로그인·업로드·공개 요청이 아니다.'}
proof={}
for group in meta['installed']:
    owner=group['repo'].split('/')[0]
    for name in group['names']:
        root=skills/name;p=root/'SKILL.md';s=p.read_text(encoding='utf-8')
        if marker not in s:
            assert sha(p)==original[name]['upstream_files']['SKILL.md'],f'Concurrent skill edit: {name}'
            assert s.startswith('---\n')
            end=s.index('\n---',4)+4
            s=s[:end]+note.replace('DETAIL',detail[name])+s[end:].lstrip('\n')
            p.write_text(s,encoding='utf-8',newline='\n')
        shutil.copy2(repo/'tools/notices/steam-art-skills'/owner/'LICENSE',root/'LICENSE.upstream')
        proof[name]={k:original[name][k] for k in ['repo','commit','license']}
        proof[name]['upstream_skill_sha256']=original[name]['upstream_files']['SKILL.md']
        proof[name]['local_files']={f.relative_to(root).as_posix():sha(f) for f in root.rglob('*') if f.is_file() and '__pycache__' not in f.parts and f.suffix!='.pyc'}
        target=mirror/name
        if target.exists():
            for rel,h in proof[name]['local_files'].items():
                assert (target/rel).is_file() and sha(target/rel)==h,f'Existing mirror differs; preserved: {name}/{rel}'
        else:shutil.copytree(root,target,ignore=shutil.ignore_patterns('__pycache__','*.pyc'))

# Existing project roles may be edited intentionally; update the discovery copy
# only if it still equals the saved pre-task role or the new source.
for name in ['00-project-manager','08-art-resource-manager','15-gameplay-qa-lead']:
    source=skills/name/'SKILL.md';target=mirror/name/'SKILL.md'
    before=qa/'before_docs/.agents/skills'/name/'SKILL.md'
    assert target.read_bytes() in [before.read_bytes(),source.read_bytes()],f'Concurrent discovery role edit preserved: {name}'
    shutil.copy2(source,target)

lock_path=repo/'tools/art_tooling.lock.json'
lock=json.loads(lock_path.read_text(encoding='utf-8'))
lock['reviewed_on']='2026-11-24'
lock['steam_art_skills']={'installed_on':'2026-11-24','source':str(skills),'discovery_mirror':str(mirror),
 'project_override':'docs/direction/skill-integration.md','art_quality':'docs/direction/steam-art-quality.md',
 'validator_environment':'D:/ProjectLoB/.tools/steam-art-skills/venv','validator_dependency':'PyYAML==6.0.3',
 'skills':proof,'offline_smoke':'qa_runtime/steam_art_skills_20261124/smoke2/result.json',
 'doctor':'qa_runtime/steam_art_skills_20261124/doctor.json',
 'limits':['No paid media generation or provider authentication tested.','FFmpeg/ffprobe not on PATH; video conversion unverified.','Aseprite MCP not installed; existing LibreSprite retained.','FX Unix/macOS performance guard needs a Windows path before use.']}
for name,values in proof.items():lock['skill_sha256'][name]=values['local_files']['SKILL.md']
lock['project_role_sha256']={name:sha(skills/name/'SKILL.md') for name in ['00-project-manager','08-art-resource-manager','15-gameplay-qa-lead']}
lock['commands']['steam_art_check']='D:/ProjectLoB/.tools/steam-art-skills/venv/Scripts/python.exe -X utf8 tools/check_steam_art_skills.py --label <new-label>'
lock['pixellab']['status']='historical_connection_not_revalidated'
lock['pixellab']['availability_note']='The 2026-10-03 connection record is historical; availability/account readiness is not revalidated by the 2026-11-24 skill installation.'
lock_path.write_text(json.dumps(lock,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
(qa/'skill_installation.json').write_text(json.dumps(proof,ensure_ascii=False,indent=2),encoding='utf-8')
print('Configured and mirrored',len(proof),'pinned skills; existing packages and current game files preserved.')
