# 기상탑 전투 샘플 — 선택 캐릭터와 배경 통합

2026-10-03 · 사용자 요청: C 복장+B 방한모 캐릭터와 제작한 배경으로 샘플 전투 화면 1개. 상태: 별도 실행 샘플/실제 렌더 확인 완료. 메인 캠페인 기본 아트 교체는 하지 않았다.

최종 정리 확인: 2026-10-04 KST. 파일명은 작업을 시작한 10월 3일 시안 묶음을 유지한다.

2026-10-04 크기 피드백 반영: 주인공 표시 배율을 이전의 **0.65배(가로·세로 35% 축소)**로 조정했다. 발 앵커는 유지하고 총구 좌표는 같은 배율을 사용한다. [현재 대표 화면](tower_art_scale_2026-10-04_assets/tower_battle_1280x900.png), [현재 1008×630](tower_art_scale_2026-10-04_assets/tower_battle_1008x630.png). 전장·적·UI 크기는 유지했다. 4개 비율 및 입력/발사 검사68/0을 다시 통과했다. 아래 초기 화면은 크기 비교용으로 보존한다.

## 확인할 화면과 실행

- [대표 화면 1280×900](tower_art_sample_2026-10-03_assets/tower_battle_1280x900.png)
- [1280×800](tower_art_sample_2026-10-03_assets/tower_battle_1280x800.png), [1008×630](tower_art_sample_2026-10-03_assets/tower_battle_1008x630.png), [1440×630](tower_art_sample_2026-10-03_assets/tower_battle_1440x630.png)
- [발사 준비](tower_art_sample_2026-10-03_assets/tower_battle_ready.png), [실제 발사 후](tower_art_sample_2026-10-03_assets/tower_battle_after_fire.png)
- 실행: [PLAY_TOWER_SAMPLE.cmd](../../../tools/launchers/previews/PLAY_TOWER_SAMPLE.cmd). R로 초기 샘플 복원, 종료 버튼 또는 Esc로 종료한다. 기존 PLAY.cmd는 기존 캠페인을 실행한다.

실제 모델의 증폭 → 연발 → 철갑 3발이 미리 장전된 편집 상태에서 시작한다. 순서/탄환을 바꾸거나 장전 확정 → 발사를 누를 수 있다. 초기 예측은 A 처치, B HP16→9이며 실제 발사 후 A가 사라지고 B HP9, 접근 거리17m가 되는 것을 확인했다. 모든 수치와 카드는 기존 엔진/모델/UI가 표시한다.

## 제작 범위

사용자 선택 캐릭터 PNG 1254×1254와 배경 PNG 1672×941를 `assets/art/tower_sample_20261003/`로 바이트 그대로 복사했다. 이미지 재생성/편집은 하지 않았다. 원본 비율과 nearest 필터를 유지하며, 배경을 화면 폭에 맞춘 뒤 발판을 기준으로 세로 카메라 영역을 정한다. 캐릭터의 발 앵커와 적의 발 위치가 같은 발판에 놓인다. 좁은 세로 공간에서는 전장 높이와 인물 크기를 조정해 손패 6장과 발사 버튼을 화면 안에 남겼다.

신규 `redesign/samples/tower_battle.tscn`/`.gd`는 기존 screen.gd의 전투 입력과 레이아웃을 재사용한다. `tower_battle_view.tscn`/`.gd`는 텍스처와 배경 기준점, 캐릭터 표시를 소유하는 재사용 전장 씬이며 @tool 미리보기 데이터를 포함한다. 기본 전투에는 화면 생성과 배경/캐릭터 그리기용 작은 오버라이드 지점만 추가했다. 이 샘플에서 별도의 전체 UI 재설계나 모든 기존 런타임 레이아웃의 씬 직렬화를 수행한 것은 아니다.

샘플 런처의 APPDATA/LOCALAPPDATA는 `qa_runtime/art_sample/tower/`로 격리한다. save_enabled=false·debug_session=true로 캠페인 저장도 차단한다. 캡처 도구는 별도 숨김 창으로 실행하고 종료 후 결과를 확인한다. Godot MCP로 4.7 버전/프로젝트 확인과 샘플 씬 생성에 성공했다. 격리 저장·실제 렌더 캡처는 기존 로컬 CLI 방식으로 수행했다.

## 검증

- `powershell -File tools/tower_battle_sample.ps1 -Capture`: **68 checks / 0 failures**. 4개 해상도, 잘리지 않는 전장/손패/발사 영역, 세 적의 발판 기준점과 라벨 분리, 배경 원본 범위, 실제 적 상세 입력·확정·발사·초기화.
- `powershell -File tools/run_director_ui_checks.ps1 -Mode pixel`: **79 checks / 0 failures**. 기존 게임 아트 표시, 전투 입력/사격 연출, 네 적 밀집·생존 적 위치 유지 회귀 확인.
- 샘플 런처 CheckOnly와 변경된 기존 GDScript의 `git diff --check` 통과. 원본/실행용 자산 해시 2건 일치 확인.
- 런타임 캡처 6장을 직접 확인했다. 파싱·가져오기·스크립트 오류 없음. 격리 Windows 환경에서 기존 루트 인증서 저장소 접근 경고가 있으나 이 샘플은 네트워크를 사용하지 않았고 렌더/입력 검사는 정상 완료했다.

## 한계와 다음 제작

적은 기존 PixelLab 임시 자산 3종이다. 새 주인공/배경보다 내부 하이라이트와 픽셀 밀도가 조밀하므로 이번 화면으로 적 아트까지 확정하지 않는다. 주인공은 선택한 단일 대기 포즈이며 총을 드는 조준/재장전 프레임은 아직 없다. 발사 궤적의 시작점만 현 총구 위치에 연결했다. 캐릭터·배경은 생성 컨셉의 원본 PNG를 실시간 크기로 표시한 것으로 엄격한 논리 해상도/제한 팔레트 제작 완료를 의미하지 않는다.

실제 갤럭시의 성능·사람의 읽기 속도·새 적 디자인과 애니메이션의 완성도는 별도 검수다. APK·커밋·푸시는 하지 않았다.
