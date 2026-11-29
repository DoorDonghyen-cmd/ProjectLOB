# Steam 전환의 아트 스킬 선별

2026-11-24. 사용자가 전달한 GitHub 조사문을 원문 README·SKILL·라이선스·공개 저장소 메타데이터와 기존 LoB 도구에 대조했다. 별 수·추천도·시연 영상은 품질 보장으로 사용하지 않았다. 현재 적용 원본은 [스킬 경로](../../direction/skill-integration.md), [아트 품질](../../direction/steam-art-quality.md), [잠금 파일](../../../tools/art_tooling.lock.json)이다.

## 선별 결과

| 원문 후보 | 판단 | 이번 반영 |
|---|---|---|
| [Awesome Gamedev Agent Skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills) | 기존 Godot/UI/게임 느낌/자산 스킬 일부가 이미 설치되어 있음 | 중복 덮어쓰기 없이 `audio-design`, `godot-audio`, `godot-export`, `steam-publish` 추가. Apache-2.0 원문 보존 |
| [Agent Sprite Forge](https://github.com/0x0funky/agent-sprite-forge) | 생성뿐 아니라 정렬·프레임 시간·공유 피벗·엔진 내보내기 경로가 유용. HD 기본값과 외부 API 순서는 현행과 다름 | `generate2dsprite`, `video2dsprite`, 공통 의존 `generate2dmedia` 추가. MIT. 현재 도트풍/이미지 도구·합성 경로 우선 적용문 연결 |
| [Gamedev Agent Skills](https://github.com/twglhk/gamedev-agent-skills) | UI 상태/증거와 FX 강약/동시 재생 검수에 유용. 일부 art-craft는 실시간3D/Blender/Forward+ 전제 | `ui-craft`, `fx-craft`만 추가. MIT. 수치와 경로는 진단 예시, 승인 배치/2D 표현이 우선 |
| [Aseprite Skill](https://github.com/CeejayChen/aseprite-skill) | 이번 확인에서 저장소 LICENSE를 찾지 못함. 실제 Aseprite CLI/Lua 전제 | 원문 스킬/스크립트 설치 보류. 소스 코드를 복사하지 않음. 기존 프로젝트의 실루엣/명암/윤곽/실제 크기 검수 절차 보강 |
| [Aseprite AI Artist](https://github.com/with-pebbly/aseprite-ai-artist) | MIT. 실제 Aseprite1.3+와 Node22.6+ 및 전용 확장/MCP 연결 필요 | 글로벌 MCP 설정/확장 설치는 하지 않음. 현재 LibreSprite 경로 유지. 해당 앱 연결 뒤 별도 도구 검증 대상으로 남김 |
| [Pixel Art Fundamentals 모음](https://github.com/ProkStudio/skills) | 모음 LICENSE는 scaffolding에만 적용되고 skills/는 각 원저작권을 따름. 검토한 attribution에서 해당 항목의 원문 라이선스를 특정하지 못함 | 원문 설치 보류. 컬렉션의 MIT를 개별 스킬 라이선스로 오인하지 않음 |
| [PixelFX](https://github.com/patch-gg/pixelfx), [PixelOE](https://github.com/KohakuBlueleaf/PixelOE) | 이미 고정 버전으로 로컬 설치·게임 밖 제작 경로가 있음 | 재설치/자동 업데이트 없이 사용. 승인 그림을 일괄 처리하지 않고 실제 크기 후보 비교 |
| [Godot Skills](https://github.com/grndctrl/godot-skills) | MIT, 프로젝트 조직 검사 기능. 현행 노드/리소스/검증 경로와 중복 | 폴더 구조 개편이나 새로운 기획 원본 도입 없음 |
| [Game Balance Check](https://github.com/NVlabs/Skill2Env/blob/main/SkillHub/skills/game-balance-check/SKILL.md), [Game Studios](https://github.com/Donchitos/Claude-Code-Game-Studios) | 이번 아트 작업의 실행 도구가 아님. 기존 LoB 디렉터·밸런스·실전 모델/QA 스킬이 연결됨 | 현재 실제 모델·소유 저장 기준 유지. 대체 기대값 계산기를 도입하지 않음 |
| [Deck Builder Tutorial](https://github.com/guladam/deck_builder_tutorial) | 구현 참고자료이며 스킬은 아님 | 현재 전투/저장 시스템 교체 없음 |
| Pixel Pipeline | 첨부에 고유 저장소 URL이 없음 | 임의 동명 저장소를 찾아 설치하지 않음 |

일반 카드게임·로그라이크 스킬, 영상 트레일러와 별도 3D 제작 패키지는 이번에 일괄 설치하지 않았다. 현재 설계와 역할 스킬을 유지하며 실제 작업에서 필요한 기능이 드러날 때 검토한다.

## 고정 버전과 운영 범위

- Awesome: `c6ca6c41c839b68319ffc08430b99ab768debc32`.
- Sprite Forge: `25203d03900b46b444bdd72a75768c33d1895ad6`. doctor가 보고한 패키지 버전은0.6.0이며 README 시연의 버전 표현과 구분한다.
- twglhk: `1a6de03b29c204bb4244d023800b48285cc8394d`.
- 기존 설치를 덮지 않는 공식 skill-installer helper의 `--dest`/`--ref`로 프로젝트 로컬에 설치했다. 신규9스킬의 원문 파일 해시와 로컬 적용문 이후 해시를 따로 기록하고 발견 경로에 동기화한다.
- 루트 라이선스3종은 `tools/notices/steam-art-skills/`에 보존한다. 이는 제작 도구 라이선스이며 생성 결과의 상업 사용 권리는 선택한 생성 서비스/입력 자산에서 별도로 확인한다.
- API/영상 생성, 계정 로그인·키 저장, 전역 패키지/호스트 설정 변경, Steam 업로드는 수행하지 않았다. 도구 검사 의존성은 프로젝트용 별도 Python 환경으로 격리한다.

## 검증 근거

`qa_runtime/steam_art_skills_20261124/`에 시작 파일 해시, 원문 버전/해시, doctor 결과, 기술용 합성 프레임의 내보내기·Godot 로드, UI 대비 도구·Steam VDF 정적 검사, 변경 파일 감사 기록을 보존한다. 결과는 후속 [도입 검증 보고서](../../qa/reports/steam_art_skills_2026-11-24/README.md)에 연결한다.

doctor는 설치된3개 Forge 스킬 외 선택하지 않은2개, scipy 가속, FFmpeg와 선택적 외부 API/CLI 경로 등을 구분해 보고한다. 미디어 서비스가 실제 생성에 성공했다거나 실제 캐릭터 아트의 품질이 향상됐다는 증거로 사용하지 않는다. 새 자산 제작은 별도의 실제 화면·동작 검수가 필요하다.
