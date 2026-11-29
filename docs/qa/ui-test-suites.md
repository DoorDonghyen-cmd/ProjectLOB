# UI 검사 목록 — 현재 검사와 은퇴한 검사

**탄환 파츠풍 — 2026-11-22:** ammo_parts_style_ui를 공통 실행 목록에 추가했다. 현행 모든 변형이 실제19계열 그림을 가지는지,38PNG의 알파/경계/팔레트/Godot 임포트 픽셀 일치, 현재 그림 영역 안에 그려지는지 확인한다. 실행 전 대표 카드, 실제 원정3크기의 같은 모델/경계와 공개 빼내기·사격·재장전, 상점2크기도 비교한다. 빼내기는 ‘한 장 감소’를 고정하지 않고 현행 Model의 같은 명령 결과와 비교한다. [로그·같은 크기 전후·한계](reports/ammo_parts_style_2026-11-22/README.md)

**승인 인쇄 파츠 카드 본편 — 2026-11-21:** part_card_print_release_ui(174)를 공용 실행 목록에 등록했다. 같은 파츠/모델에서 표면만 바꿔 보상3크기·작업대2크기 경계/입력 결과를 비교하고, 직접 Button 글자/최소 크기/입력 통과를 검사한다. part_card_editor_scene(17)은 별도 실행기로 실행 전 장면/5슬롯 샘플 등급/텍스처를 확인한다. 카드 겉면 등급명·막대 제거와 상세 ‘일반 · 총열’에 맞춰 등급/슬롯 검사의 의도한 문구 기대만 갱신했다. 최초 기대 실패와 최종 통과를 분리했다. [실제 화면·로그·한계](reports/part_cards_release_2026-11-21/README.md)

**파츠 총기풍 후속 — 2026-11-21:** parts_weapon_style_rules(471)와 parts_weapon_style_ui(120)를 공통 목록에 등록했다. 후자는 직전 실물 원화/새 총기풍 원화를 캐시에 번갈아 넣어 같은 프레임·모델·정보에서 보상3크기/실제 상점 작업대2크기 경계를 비교한다. 작업대는 공개 파츠 버튼으로 열고 총기와5슬롯이 모두 있는지도 검사한다. 본편 ROOT는 새 가족이며 part_design_rules의 예상 카드 크기도 공용 CARD_SIZE를 읽는다. 이전104PNG/총기7종 보존 해시와 실행 소스 변경 범위는 보고서 manifest로 확인한다. [현행 증거](reports/parts_weapon_style_2026-11-21/README.md)

**파츠 전면 외형 — 2026-11-21:** part_design_rules(471)는52종/104그림의 등록·격자/알파/잘림·독립 그림과 렌더 후 모델 불변을 검사한다. part_design_pilot(102)은 보존한 실제 보스 승리 fixture에서 후보 그림만 세 개씩 나누어1280×800/1170×540/844×390의 같은 카드 경계·동일 공개 입력 후 모델과 드로를 비교한다. part_grades_v3_ui의 일반 무테 기대는 등급0 강철 표찰로 갱신했으며 장착/★ 규칙은 유지한다. 두 검사 공통 목록 등록. reward_live_runner는 옛 BaseCampaign의 첫 구역 정예·0~4 경로를 가정해 지도6에서 실패하고, 새 그림을 끈 원형에서도 같은52행 오류를 재현했다. 현행 기본 목록에서 은퇴, 현재 보상은 reward_flow_production_ui·part_grades_v3_ui·part_design_pilot로 확인한다. 옛 실패를 통과 수에 포함하지 않는다. [전후·전체 원화·증거와 범위](reports/parts_redesign_2026-11-21/README.md)

**새3구역 상점 이어하기 — 2026-11-20:** faction_shop_restore(18)는 실제 획득한 데드볼트43의 묶음 진열 저장을 고정 fixture로 검사한다. 가격/덱/재고, 구매 후·퇴장 후 복원, 중복 구매와 잘못된 상품 거절을 확인한다. faction_shop_restore_ui(28)는1280×800·844×390에서 실제 타이틀 이어하기·묶음 터치 구매·화면 재생성 후 이어하기를 확인한다. 둘 다 공통 목록에 등록, source는 tests/fixtures/faction_patrol_shop.json. 후반 여정 비교는 별도 tools/run_faction_campaign.ps1이다. [재현·원본·한계](reports/faction_campaign_2026-11-20/README.md)

**구역 대응 — 2026-11-20:** faction_combat_rules는 중장갑·파쇄·화상 대안, 방호 연결의 생존/차단, 정원 노출, 모든 구역의 예측/난수/저장과 지도 미리보기를 검사한다. faction_combat_ui는 실제 Fire·카드 조사·유효 장갑·피격/방호 해제·기본/빠르게/즉시를 두 크기로 확인한다. 둘 다 공통 목록과 tools/run_faction_combat.ps1에 등록했다. compare 단계는 별도의 실제 획득 접두부/통제 덱432비교이며 기본 UI 전체 검사에는 넣지 않는다. [재현·결과·한계](reports/faction_counters_2026-11-20/README.md)

**3구역 이동 회귀 — 2026-11-20:** patrol_motion_ui는 six_regions_rules의 entry_3 fixture를 사용한다. 네 지상형의 실제 보행 4프레임·접지·고정 체력판/타격/조사 범위·부유형·고정 보스와 공개 재장전의 모델/난수 일치를 1280×800·844×390에서 확인한다. 독립 run_patrol_motion_checks.ps1과 공통 목록에 연결했다. 먼저 tools/run_six_regions.ps1 -Stage rules로 fixture를 준비한다. [캡처·재현·범위](reports/patrol_walk_2026-11-20/README.md)

**총기 반동 회귀 — 2026-11-20:** weapon_recoil_ui는 7총기·1280×800/844×390에서 실제 그림의 부츠 픽셀 이동을 검사한다. 캐릭터가 없는 배경과의 차이를 재므로 상태값만 바뀌는 가짜 반동을 검출한다. 공개 사격의 기본/빠르게/즉시, 모델/무작위 상태 정합성, 복귀도 검사한다. run_current_ui_checks.ps1 목록과 독립 run_weapon_recoil_checks.ps1에 연결했다. -Before는 수정 전 코드에서 실패를 재현하기 위한 옵션이며 통과용 모드가 아니다.

**6구역 전용 검사(2026-11-20):** tools/run_six_regions.ps1은 새 경로/저장 fixture 생성 → 실제 HUD·지도·관문·상점·엔딩 UI 순서로 실행한다. 두 검사는 생성 저장을 공유하므로 기존 병렬 목록에 넣지 않는다. 기존 지도 2~5 해시·획득 저장 회귀는 유지한다. [증거와 검사 한계](reports/six_regions_2026-11-20/README.md)

2026-11-08 정리. 11월 UI 개편(상점 단말 11-04, 정비소 11-04, 장비 11-06, 관문 11-07, 탄약고·조우·빌드 작업실·공통 창·이야기 장면 11-08) 뒤에 **현재 화면을 검사하는 것**과 **없어진 화면을 누르던 것**을 나눴다. 이 문서는 검사 운영 기록이며 게임 결정은 `docs/direction/`을 따른다.

## 한 번에 돌리기

```powershell
tools\run_current_ui_checks.ps1                 # 전체(4개씩 병렬, 약 15분)
tools\run_current_ui_checks.ps1 -Only gate_live_ui,build_live_ui
```

- 검사마다 `qa_runtime\current_ui_checks\<시각>\<검사>\qa_runtime\<격리 폴더>`에 따로 저장한다. 플레이어 저장은 건드리지 않는다.
- 스크립트 오류 뒤 20초 동안 출력이 없으면 멈춘 것으로 보고 그 검사 프로세스만 끈다(오래된 검사는 오류 뒤 종료하지 않고 멈춘다).
- 하나라도 실패·스크립트 오류가 있으면 실패로 끝난다.
- 실제 등반 상태가 필요하다: `qa_runtime\ammo_upgrade_single_20261106\balance_final`(11-06 자동 등반, `tests/ammo_upgrade_live.gd`가 만든다). 관문·입구·전투·상점·승리 상태를 쓴다.

## 현재 검사 (2026-11-08 모두 통과)

| 검사 | 대상 | 검사 수 |
| --- | --- | --- |
| pressure_art_rules | 발사체 실제 발사 거리·도달 시간·요격 예측/실행·저장 (11-19) | 60 |
| pressure_art_ui | 5계열 종/구역·정수 도트 배율·앞쪽 생성·비행·요격·근접/사망/복원·클릭/터치 상세·2연발 (11-19 v2) | 188 |
| `gate_live_ui` | 관문 | 123 |
| `supply_live_ui` | 탄약고 | 85 |
| `event_live_ui` | 조우 | 72 |
| `build_live_ui` | 빌드 작업실 | 105 |
| `common_windows_ui` | 설정·조작 안내·게임 규칙·기록실, 타이틀 낮은 화면 | 119 |
| `story_scenes_ui` | 출발·공급 복구·귀환, 파츠 분해 확인, 파츠 상세 | 90 |
| `equipment_live_ui` | 장비 선택(총기·복장), 잠금 조건 창과 선택 유지 | 8088 |
| `equipment_unlock_rules` | 무기 목표 판정, 복장 순서, 복구와 저장, 이전 기록 이전 | 30 |
| `equipment_dialog_ui` | 장비 화면 대화창 | 72 |
| `title_ui_runner` | 타이틀·저장 안전 | 190 |
| `preart_ux_runner` | 첫 안내·설정 저장·뒤로 가기 | 34 |
| `console_visual_runner` | 타이틀·설정 화면 모양 | 35 |
| `modal_touch_runner` | 대화창 터치·스크롤·포커스 | 66 |
| `line_world_ui` | 지도 경로·장소 출입 | 653 |
| `shop_terminal_live_runner` | 상점 단말 | 318 |
| `part_design_rules` |52종 파츠 원화/배지 등록·알파·크기·잘림·독립 그림·렌더 상태 불변 | 471 |
| `part_design_pilot` |실제 보상 컴포넌트의 같은 카드 경계/공개 입력 후 모델 비교·3크기 | 102 |
| `parts_weapon_style_rules` |현재 총기풍52종/104그림 등록·격자·알파·잘림·독립 그림·모델 불변 |471|
| `parts_weapon_style_ui` |직전 실물형과 총기풍 보상3크기/작업대2크기·같은 입력/경계/모델 |120|
| `reward_flow_production` | 본편 정산 저장: 자동 지급·옛 승리 이관·재지급 방지·첫 보급·단말기·중반 세 상품의 구매와 복원·만료 진열 이관 | 218 |
| `reward_flow_production_ui` | 본편 타이틀부터 실제 두 전투·정산·이어하기·첫 보급·첫 단말기. 중반 세 상품·새 파츠 구매, PC·모바일 크기 3종 | 235 |
| `ammo_recycle_rules` | 7총기 3회 순환·난수·소유량·예약탄·중도 승패·누적 소모·이전 저장 | 840 |
| `ammo_recycle_ui` | 고갈한 본편 전투의 타이틀 이어하기·다시 섞기 버튼·재장전·발사, 화면 크기 3종 | 120 |
| `results_live_runner` | 등반 결과 | 1211 |
| `workshop_standard_ui` | 정비소 | 2086 |
| `weapon_live_ui` | 탄창 전투 | 151 |
| `build_engine_rules` | 빌드 엔진 시험(공명기·기록기·계산 줄·제시·저장) | 25 |
| `build_engine_ui` | 전투 계산 줄 표시, 새 파츠 아이콘·기록 | 13 |
| `growth_structure_rules` | 성장 구조 v2 규칙(숙련·내장 구동·구동 성장·저장) | 50 |
| `overhaul_ui` | 관문 구동 강화·숙련 선택지, 상점 구동 정비 | 30 |
| `tag_build_rules` | 태그 시험판 규칙(태그·카드 글자·탄 상세·이름표·카드 숫자·파츠 15종·화상·복제·기록·제시·저장) | 229 |
| `tag_build_ui` | 등반 설정 구성 선택, 태그 파츠 상세, 탄창 카드 태그 글자·초록 숫자·탄 상세, 전투 빌드 창 | 74 |
| `overheat_cost_rules` | 과열 대가(강제 냉각 행동 수, 사격 예측, 옛 저장, 저장 검증) | 26 |
| `tag_float_ui` | 실제 리벳 전투의 태그 이름표·초록 카드 숫자·비워진 칸 | 20 |
| `reward_trim_ui` | 일반 전투 보상 탄 1장 빼기(규칙·맨 앞 카드·화면·저장) | 71 |
| `reward_mix_ui` | 섞인 탄 보상(주력·다른 공격탄·지원탄, 저장, 화면) | 44 |
| `mix_combo_rules` | 교차 사격 규칙(단계·실제 사격·저장) | 17 |
| `mix_combo_ui` | 실제 래칫 전투의 교차+N 표시 | 4 |
| `part_slots_ui` | 파츠 종류 표시(분류·상점·상세·빌드 창) | 111 |
| `salvage_ui` | 탄환 회수(마지막 처치·보상 카드·정예·처치 숫자·저장) | 42 |
| `part_tuning_rules` | 11-11 파츠 수정(강제 냉각 대가·잔열 노심·공명기·냉각 약실·야전 압축기 제시·약한 파츠 숫자·이름) | 29 |
| `ammo_revision_rules` | 탄환 이름·효과 정리(압축 +, 연계 낱말, 연계탄 교차 단계, 예약탄 다음 탄창·강화형 2발, 저장) | 21 |
| `launch_balance_rules` | 출시 밸런스(리와인더 되감기 사격 ×3, 다른 총·이전 저장 불변, 예측 일치, 저장) | 35 |
| `ember_pursuit_rules` | 잔불·경직·고열 파츠의 획득·곱셈·저장·무작위 예측·열압 충격파 | 36 |
| `ember_pursuit_ui` | PC 및 가로 휴대폰 크기에서 사격 예고와 실제 배율 적중 표시 | 37 |
| `part_strip_ui` | 전투 파츠 줄의 점등·위치·터치와 큰 열 게이지, 네 화면 크기 | 62 |
| `foundry_pressure_rules` | 2구역 압력공: 첫 발사 2행동 유지, 요격 뒤 다음 발사 10행동, 예전 입장 저장의 2행동, 저장 검증과 적 설명 | 52 |
| `ascension_rules` | 승천: 규칙 20개·누적·한 문장 표기, 시작 크레딧·가격·관문·공방, 조우 체력·거리·증원, 비상 보급·과열·열 한계, 재발사 검증, 정예·보스 첫 패턴, 적 상세 줄, 999 단계 저장, 총기별 기록·정산·이전, 스플린터 첫 관문 구동핵, 리벳 빼내기 고정 탄, 기본 원정 = 현행 | 72 |
| `ascension_ui` | 승천 화면: 출발 키·총기 배지, 승천 창, 원정 설정, 승천 출발 장면·지도 목표·머리줄, 전투 제목, 기록실 승천 탭, 승리·패배 결과, 정상 장갑, 첫 승리 뒤 장면, 승천 3 상점 가격, 첫 계정은 숨김(1170×540·844×390) | 36 |
| `field_tools_rules` | 정비 도구 규칙(2026-11-17): 시작 지급, 전투로 넘김·되돌림, 비상 탄창·냉각 분사기·제동 앵커 효과와 거절, 고정 탄 제외, 적 행동 없음, 보상 지급·대기·교체, 저장 검증, 이전 저장 불변 | 50 |
| `field_tools_ui` | 정비 도구 화면(2026-11-17): 실측 래칫 전투에서 상단 줄 2칸 배치·터치 크기, 쓸모없는 도구 안내, 비상 탄창 고르기, 냉각 분사기 확인, 자동 저장 복원, 보상 화면 바꾸기 창(844×390·1170×540) | 106 |
| `place_roles_rules` | 장소 역할(2026-11-19): 지도 버전 5의 모든 경로가 공방을 한 번 지남, 공방 파츠 개조·구동 성장, 상점 구동 정비 제외, 유료 추가 작업(무료 → 20 → 35 Cr, 3회), 버전 4 그대로 | 35 |
| `place_roles_ui` | 공방 화면(844×390·1170×540): 새 원정은 탄환 강화·파츠 개조 두 탭(다른 탭 숨김), 파츠 ★ 목록·구동핵 ★, 첫 작업 뒤 추가 작업 값 표시·크레딧 부족 안내·나가기 | 72 |
| `part_grades_v3_rules` | 파츠 등급 v3 시험판 1(2026-11-19): 일반·희귀·에픽 이름과 역할 표시, 에픽 1개 장착·교체, 구동핵 승리 성장 없음·★2(공방·관문), 일반 ★1, ★ 사이 단계 저장 거절, 상점 구동 정비 없음, 1구역 보스 에픽 3택 1, 묶음 A·B ★ 값, 새 원정의 모든 파츠에 ★, 에픽 6종·처형 회로, 에픽 첫 장 총기 구동핵, 관문 생산권·유료 정비 없음, 스파이크 돌파 구동핵 탄창 대가 없음, v3 공방 거절 작업, 1구역 희귀·2구역 에픽, 보상 일반탄 교체, 상점·초반 정예 에픽 없음, 이전 원정 규칙 유지 | 74 |
| `part_grades_v3_ui` | 1구역 보스 보상 화면(844×390·1170×540): 에픽 3장 표시·선택·등급 이름, 옛 '고급' 없음 · 일반·희귀·에픽 카드 비교(테두리·등급 색) · 빌드 작업실 장착 칸·보유 목록 등급 표시(844×390·1280×800) · 관문 재정비 유료 정비 없음과 안내 · 보상 화면 '일반탄과 교체' · 에픽 발견 연출·머리줄 | 44 |
| `combat_sound_cues` | 탄창 전투 효과음(2026-11-17): 실제 측정 전투에서 사격 키를 눌러 들린 소리와 시각을 확인. 음원 22개 로드·목록, 총 7종(대여 총 포함)의 고유 발사음, 평타=적중, 처치=처치(한 발에 한 번), 증폭음은 적중과 같은 순간, 처치에 강화 타격음 겹침 없음, 마지막 일격=마무리(처치·증폭 없음), 연출 '즉시'에서 전투 소리 없음, 희귀 장착 종소리. 과열 1번 뒤 강제 냉각은 냉각음(교체음 없음), 냉각 키는 냉각음 1번(교체·과열·발사음 없음), 탄창 교체는 교체음 1번 뒤 준비음 1번(냉각음 없음). 상점(실제 래칫 상점 저장): 받아들인 구매는 영수음 1번과 크레딧 차감, 같은 물건 다시·이미 팔린 물건·크레딧 부족 구매는 거절되고 무음. 소리의 질은 보지 않는다 | 119 |

2026-11-12 출시 준비에서 고친 검사: `title_ui_runner`(개발·훈련 버튼은 숨김이 기본, 글자 7번으로 켠 뒤 확인), `tag_build_ui`(비교 토글은 개발 도구를 켠 뒤), `salvage_ui`(회수는 모서리 표식, 카드가 줄 안에 다 보이는지), `equipment_live_ui`·`weapon_live_ui`·`part_tuning_rules`(바뀐 문구). 전체 35종 통과.

검사가 아닌 점검 도구(2026-11-12, [출시 준비 점검](../direction/launch-readiness.md)):

- `tests/launch_tour.gd` — 타이틀부터 엔딩까지 실제 새 등반 1회를 진행하며 화면 종류마다 한 장씩 찍는다(`QA_TOUR_SIZE` 기본 1170x540, `QA_GUN`, `QA_SEED`). 통과·실패가 없다. 사람이 그림을 본다.
- `tests/launch_text_dump.gd` — 새 등반의 탄환·파츠·총기·복장 문장을 `text_dump.txt` 한 파일로 뽑는다.
- `tests/growth_v2_climb.gd`의 `QA_NAIVE=careful` — 과열하지 않는 가장 큰 발수만 쏘고 과열 직전에 식히는 플레이.

2026-11-08에 고친 검사: `title_ui_runner`(엔딩 고정 상태를 실제 승리 상태로), `preart_ux_runner`·`console_visual_runner`·`modal_touch_runner`·`equipment_dialog_ui`·`line_world_ui`(설정 선택 버튼, 출발 장면, 탄약고 장면, 공통 창). 바뀐 줄에는 날짜와 이유를 주석으로 남겼다.

## 은퇴한 검사 (실행 대상에서 제외)

파일은 지우지 않았다. 각 파일 맨 위에 `RETIRED 2026-11-08` 주석으로 사유와 대체 검사를 적었다. 다른 검사가 상속하는 파일은 '기반 클래스이므로 지우지 말 것'도 적었다.

| 검사 | 왜 | 대체 |
| --- | --- | --- |
| `city_ui_runner` | 이전 장소·상점·관문·빌드 버튼으로 등반 전체를 재현 | 위 현재 검사 전체 |
| `gate_ui_runner`, `late_growth_ui_runner`, `economy_roles_ui`, `playtest_rework_ui` | 이전 관문 격자(`city_gate_*`) | `gate_live_ui` |
| `bag_growth_ui_runner`, `place_clarity_ui_runner`, `place_layout_ui_runner`, `place_revision_ui_runner`, `service_location_ui_runner`, `earned_ammo_ui_runner` | 이전 장소 틀·정비소·탄약 교체 창 | `supply_live_ui`, `event_live_ui`, `workshop_standard_ui`, `shop_terminal_live_runner` |
| `production_experience_runner`, `shop_parts_ui_runner` | 이전 상점 비교 버튼 | `shop_terminal_live_runner` |
| `core_choice_ui`, `part_grade_ui_runner`, `parts_revision_ui_runner`, `navigation_ui_runner` | 이전 빌드 작업실·준비 화면 | `build_live_ui`, `equipment_live_ui` |
| `build_synergy_ui_runner`, `heat_builds_ui_runner`, `heat_polish_ui_runner`, `interaction_flow_runner`, `progression_ui_runner` | 이전 손패 장전 전투 | `weapon_live_ui`, `reward_flow_production_ui` |
| `reward_live_runner` | 옛 BaseCampaign의 첫 구역 정예·0~4구역 순서 고정 fixture. 지도6에서 새 그림을 꺼도 같은 배열 오류. 원본/실패 로그 보존 | `reward_flow_production_ui`, `part_grades_v3_ui`, `part_design_pilot` |
| `ui_readability_ui` | 11-03 장소·전투 배치 범위 | 개편 화면별 검사 |
| `story_flow_runner` | 이전 이야기·기록실 배치 | `story_scenes_ui`, `common_windows_ui` |
| `presentation_feedback_runner` | 이전 손패 전투·상점·보상 버튼으로 효과음 신호 확인(설정 부분은 고침) | `combat_sound_cues`(전투 발사·적중·처치·마무리·증폭·파츠·희귀 장착·과열·냉각·탄창 교체·준비, 상점 구매·거절) |
| `outfits_live_runner` | 이전 손패 전투(지도 1판)의 복장별 시작 손패 | `equipment_live_ui` |
| `line_theme_capture` | `LOB_UI_DATA`가 필요한 캡처 도구 | `line_world_ui` |

기준 실행(11-08)에서 은퇴 검사는 대부분 수십~수백 개 실패하거나 스크립트 오류로 멈췄다(예: `story_flow_runner` 1101 중 787, `navigation_ui_runner` 116, `parts_revision_ui_runner` 95). 실패 대부분은 11-08 이전부터 있었다.

## 확인하지 못한 것

- `presentation_feedback_runner`가 보던 효과음 신호(사격·명중·과열·탄창 교체·냉각·준비·상점 구매)는 `combat_sound_cues`가 현행 탄창 전투와 상점에서 다시 본다(2026-11-17). 보상 수령 소리와 화면 이동 딸깍은 아직 현행 화면에서 검사하지 않는다.
- 기초 훈련(이전 손패 전투)의 끌어서 압축·탭 장전 검사는 `modal_touch_runner`에서 `QA_LEGACY_HAND=1`일 때만 돈다. 기준 실행에서 실패했다. 기초 훈련을 유지할지 정해질 때까지 훈련 화면이 실제로 고장인지 확인하지 않았다.
- `outfits_live_runner`에서 이전 규칙 저장(지도 1판)의 열 작업복 시작 손패가 비었다. 이전 저장에만 해당하는지 확인하지 않았다.
**한 발 성장 — 2026-11-22:** `ammo_growth_rules`는 현재7총기에서 정확한 소유1발·비용/단계/상한·거절 원자성·구형 이행·저장·실제 효과/예측·재장전/재순환을 검사한다. `ammo_growth_ui`는 기존 공방의 터치·비교·취소·확정·타이틀 이어하기와 글자/경계를1280×800·1170×540·844×390·2160×1032에서 검사하며 공통 목록에 등록했다. 별도 `tools/run_ammo_growth.ps1 -Stage compare`는 실제 획득 후반 저장의 유지/탄 성장/파츠 ★를 공개 정보 정책으로 비교하며 승리/행동 감소를 전부 강제하지 않는다. [실제 화면·원본·결과·미검증](reports/ammo_growth_2026-11-22/README.md)

**한 발 성장 투자 보강 — 2026-11-22 재개:** 실제 획득8개 공방의 유지/탄1단계/탄2단계/★/★+탄을 별도 동일 코드 사본에서 비교했다. 무거운 투자 실험은 `tools/freeze_ammo_growth_study.py`와 `tools/run_ammo_growth_investment.ps1`로 분리하며 기본 UI 전체 검사에 넣지 않는다. `ammo_growth_rules`는 본편 +2 성장과 한 발 처치/비율 장갑/전이 경계를 포함해682, `ammo_growth_ui`는1410 통과. 기존 HUD11564·공방2072/72·재순환842도 통과했다. [동일 코드·실제 상태·결과·범위](reports/ammo_growth_investment_2026-11-22/README.md)

