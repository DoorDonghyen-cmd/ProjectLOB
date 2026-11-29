# 도트 아트 제작 기준 — 승인된 그림에서 시작하기

**Steam 후속 제작(2026-11-24):** [아트 품질](steam-art-quality.md)과 [스킬 경로](skill-integration.md)에 따라 실제 PC 화면·동작에서 비교한다. Sprite Forge는 후보·키잉/정렬/시간·내보내기의 보조 도구이며 HD/hibit·닫힌 윤곽·일괄 격자 정리를 새 화풍으로 채택한 것이 아니다. 승인 G·총기/파츠/탄환 원본과 현재 레이어 합성을 유지하고, 후보가 원본을 손상시키면 제외한다. 기술 지표와 실제 시각 검수의 결과를 따로 남긴다.

**탄환 파츠풍(2026-11-22)** — 현재 파츠 원화를 이미지 도구에 직접 참조하고 첫6종을 후속 원화의 기준으로 사용했다. 전역 연결 알파 분리·PixelOE 격자 정리 뒤 최종 RGB 색 수를 실제로 제한한다. 픽셀 처리 도구의 colors 인수만으로 출력 팔레트가 보장된다고 간주하지 않는다. 실제 Godot 임포트의 불투명 픽셀과 원본 일치도 검사한다. 현재19계열/38PNG의 크기/색 수는 해당 표시 범위의 선택이다. [제작·실제 화면·검증](../qa/reports/ammo_parts_style_2026-11-22/README.md)

**승인 인쇄 파츠 카드 연결(2026-11-21)** — 회색/청색/호박색 64×74 승인 원본에서 panel/footer만 기술적으로 잘라 본편 반복 재료 6PNG로 만들었다. 원본 재색칠·전체 카드 늘리기 없이 기존 이름 위치에 구분선을 놓는다. 기존 총기풍104파츠PNG 해시는 유지한다. 원본/연산/출력 해시와 실제 화면 검증은 [본편 적용 보고서](../qa/reports/part_cards_release_2026-11-21/README.md)에 있다.

**파츠 총기풍 후속 현행(2026-11-21)** — 사용자 요청으로 등록 총기7종과 원래 대상 파츠를 직접 이미지 입력으로 사용해52종을 다시 그렸다. 검은 외곽·금속 반짝임·잔선 대비를 낮추고 무광 철제/퇴색 도장/큰 도트 색면으로 맞췄다. 이번 파츠 카드32×20/24색·배지32×24/20색, 원래 표시 범위를 유지하는3배/배지 분리 선택이다. 다른 자산의 영구 격자 규칙이 아니다. 원본/프롬프트·폐기한 대상 반복본·PixelOE 출력 해시를 보존하고 전체52종과 실제 보상/총기 작업대를 검수했다. [현행 전후/검증/출처](../qa/reports/parts_weapon_style_2026-11-21/README.md). 아래48×32는 직전 전면 개편 이력이다.

**파츠 실물 제작(2026-11-21)** — 실제 보상/장착 화면과 승인 리벳을 이미지 입력으로 전달해 첫6종의 재질/시점을 잡고, 후속 묶음에 그 원화를 직접 참조해52종을 제작했다. 현재 파츠에 한해 카드48×32/배지32×24의 별도 내보내기·색면 묶음·알파 경계를 선택했다. 생성 아틀라스의 칸을 신뢰하지 않고 물건의 연결 영역을 분리한다. [같은 크기 카드/전체 원화/제작과 검증](../qa/reports/parts_redesign_2026-11-21/README.md). 다른 배우/배경의 해상도 규칙으로 확대하지 않으며 사용자 미감 확인은 후속이다.

**전투 캐릭터 화풍 기준 — 운반복 G안(2026-11-08, 사용자 승인)** — [운반복 G 실제 전투 화면](../qa/reports/hero_contour_2026-11-08/g_contour.png)을 후속 복장·전투 자세의 참조로 사용한다. 큰 색면과 일정한 도트 격자 위에서 바깥 검은 선의 대비를 낮추고, 헬멧·천·가방 등 맞닿은 재질의 어두운 색으로 경계를 정리한다. 안쪽 그림자, 손과 총의 파지, 부츠 접지의 판독성을 유지한다. 2×2 화면 픽셀과 제한 팔레트는 1280×800 조준 시안의 비교값이다. 후속 자세는 같은 장면의 몬스터 옆에서 실제 전투 크기로 검수한다. [F·G·몬스터 비교](../qa/reports/hero_contour_2026-11-08/comparison.png)에서 F는 비교용으로 보존한다. 본편의 전투 몸체와 장비 선택 배우는 [G 기반 7복장](art-assets.md)을 사용한다.

**장갑·차폐/화염 비교(2026-11-06):** [36~37번 실제 결과](../qa/reports/surface_fx_2026-11-06/README.md)에서 pixelfx 금속/차폐/횃불 후보를 비교하고, 실제 타격 피벗/좌우 방향·절제한 팔레트·화염만 있는 시트를 등록했다. 적 그림 위/피해 숫자 아래에서 실제 크기로 검수해 파편 대비와 글자에 가리는 불씨 경로를 수정했다. 시트3개/전류·불씨·파편의 고정 도형은 해당 효과의 선택이며 다른 자산에 같은 크기/도구를 강제하지 않는다.

**발사 효과 파일럿(2026-11-06):** 고정 pixelfx의 원본 pistol/shotgun을 검토하고 섬광 레시피만 중립색 시트로 구웠다. 총기별 모양·실제 총구/반동 부착·파츠 적중색을 본편에서 확인했다. [출처·재생성·실제 비교](../qa/reports/firing_fx_2026-11-06/README.md). 원본의 탄피/연기·다수 탄도를 함께 복사하지 않으며, 피벗/투명 종료/실제 발사 수/동작 축소를 검사한다. 시트 크기와 프레임 수는 해당 자산의 선택이며 다른 효과의 고정 규격이 아니다.

**리벳 대표 비교(2026-11-06):** [PixelOE8후보와 실제 본편 비교](../qa/reports/rivet_art_2026-11-06/README.md)에서 배경/몸체 전체 처리는 얼룩·계단 경계/형태 약화로 제외했다. 새 양손 리벳만 약한 RGB 정리를 채택했다. `tools/art_pixel_pilot.py`는 고정 환경의 PixelOE를 사용하며 원본 캔버스/알파를 복원한다. 이8파일의 크기/알파/원본 해시를 검증했지만 다른 투명 자산이나 프레임 일관성을 자동 보장하지 않는다. 리벳96×32/40색은 해당 이미지 비교값이며 다른 자산의 영구 규격이 아니다. 승인 몸체/배경과 구역 조명은 유지하고 새 자산마다 실제 크기로 선별한다.

**실내 배경 묘사 밀도 후속 — 2026-10-25:** 사용자가 세밀한 배경을 조금 뭉개는 방향을 요청해 상점/보급/작업대를 `service_background_grouped_20261025/`로 교체했다. 광학 블러 대신 잔선/흠집/강한 반짝임을 줄이고 큰 도트 색면으로 묶었다. 기존 원본은 원래 경로와 별도 `docs/art/source-backups/service-backgrounds-20261025/`에 보존한다. [전후·제작과 검증](../qa/reports/service_background_grouped_2026-10-25.md). 사용자 미감 확인은 후속이다.

**실내 인물 후속 — 2026-10-25:** 상점/보급/작업대는 `service_cohesion_20261025/`의 7복장21자세를 사용한다. 아래 `outfits_unified_20261025/`의 실내 원본 안내를 대체한다. 옆모습·높게 든 팔을 등 3/4 대화/작업 자세로 교정하고 배경에 맞춘 그림자·윤곽·도트 묶음을 적용했다. 전투/선택 화면 원본은 유지한다. 향후 실내 생성은 새 원화와 실제 배경을 함께 참조한다. [전후·실제 크기 검수](../qa/reports/service_cohesion_2026-10-25.md).

**2026-10-25 주인공·7복장 현행:** 사용자가 채택한 리벳/스파이크 C 표현과 후속7복장 시안을 본편에 적용했다. 기본 권총은 `hero_contours_20261025/work_pistol.png`, 나머지 대기/동작/실내는 `outfits_unified_20261025/`다. 장비 선택은 같은 전투 배우/총기 합성을 사용한다. 같은 복장의 한손/양손, 대기/조준/장전, 실내에서 고유 형태와 색면을 유지하는지 비교한다. [현재 원화와 실제 결과](../qa/reports/outfits_unified_2026-10-25.md).

복장·무기 추가 또는 외형·동작 수정은 [복장·무기 제작 파이프라인](equipment-art-pipeline.md)을 함께 읽는다. 해당 계열의 승인 이미지, 생성 프롬프트, 합성 등록, 실제 미리보기와 검증 명령을 연결한다.

2026-10-09 · 사용자가 승인한 현재 표현을 새 제작의 출발점으로 사용한다. 목표는 사용자가 같은 화풍 수정을 반복하지 않도록 **첫 전달 전에 제작자가 비교·수정하는 것**이다. 한 번의 생성 성공이나 무수정 납품을 보장하지 않는다. 세계관과 종별 디자인의 새 판단은 화풍 채택과 구별한다.

[참조 원본·역할·해시 목록](../art/style-reference/manifest.json) · [화풍 결정과 사용자 레퍼런스](pixel-style.md) · [자산 적용 상태](art-assets.md)

## 제작 전에 여는 기준 이미지

이미지 도구에는 아래에서 해당 용도의 원본을 직접 참조 입력으로 제공한다. 파일 경로를 프롬프트에 적는 것만으로 참조가 전달됐다고 간주하지 않는다. 생성 직전 도구가 받는 이미지 개수·순서·역할을 확인하고 기록한다.

| 작업 | 우선 참조 | 함께 볼 실제 화면 | 채택 범위 |
|---|---|---|---|
| 새 캐릭터·몬스터 | [주인공 v2](../../새-게임-프로젝트/assets/art/actor_cohesion_20261005/reclaimer_grouped_v2.png), [전투 배경](../../새-게임-프로젝트/assets/art/tower_sample_20261003/residential_tower.png) | [승인 주인공의 게임 내 크기](../qa/reports/hero_mass_v2_2026-10-05_assets/after_rest_1280.png) | 색면·명암·선 처리. 몬스터에 주인공 복장·인체 비례를 복제하지 않는다. |
| 후속 몬스터 | 주인공 v2, [승인 처마등](../../새-게임-프로젝트/assets/art/monster_concept_20261009/eavesback_v1.png), 전투 배경 | [생물 비교 화면](../qa/reports/residential_creatures_2026-10-09_assets/family_1008.png) | 처마등은 화풍 기준. 새 두 종과 기존 개구리는 비교 대상이며 승인 범위를 혼동하지 않는다. |
| 주인공 새 자세 | 위 주인공과 [4키포즈](../../새-게임-프로젝트/assets/art/actor_motion_20261005/reclaimer_actions_v1.png) | [실제 조준](../qa/reports/actor_motion_2026-10-05_assets/aim_1008.png) | 같은 정체·크기·큰 색면. 재생 속도/연결감은 별도 검수. |
| 새 배경 | 위 전투 배경 | 주인공을 포함한 실제 전장 | 큰 구조·깊이·차가운 공간과 작은 온기. 새 지역의 건축·구도는 별도 설계. |
| 지도 기호 | [7종 원본](../../새-게임-프로젝트/assets/art/map_chart_20261009/survey_symbols.png), [정예 원본](../../새-게임-프로젝트/assets/art/map_chart_20261009/survey_symbols_guard.png) | [채택 탐사도](../qa/reports/map_chart_adoption_2026-10-09_assets/selected_1008x630.png) | 평면 기호·굵은 형태·역할 구분. 건물 미니어처로 바꾸지 않는다. |
| 탄환·파츠·다른 UI | 해당 현행 카드/아이콘과 그 화면 | 새 작업 시작 시 현재 Godot 캡처 | 기존 탄환 카드의 채택 범위를 유지한다. 지도 기호나 캐릭터 음영을 일괄 이식하지 않는다. |

지도 첫 원본의 윗줄 두 번째 **뿔 가면은 제외된 이미지**다. 정예는 두 번째 원본의 `Rect2(488,88,356,316)`만 사용하며 나머지7종은 첫 원본을 쓴다. 참조 도구가 영역을 지정하지 못하면 두 입력의 역할과 제외 영역을 명시한다. 단순히 두 아틀라스 전체를 동일한 승인본이라고 설명하지 않는다.

역사 캡처는 화풍 비교용이다. 캡처에 남은 이전 HUD/층수/기계 적/전투 수치를 현행 기획이나 승인 대상으로 취급하지 않는다. 최신 배치는 실제 실행으로 확인한다.

## 현재 표현의 핵심

| 항목 | 맞는 결과 | 제작자가 먼저 고칠 결과 |
|---|---|---|
| 색면 | 외투·몸통·껍질처럼 큰 면이 먼저 보임 | 주름·철판·도구마다 작은 경계와 강조점이 반복됨 |
| 명암 | 큰 기본면과 묶인 그림자, 역할에 필요한 작은 강조 | 반사광·리벳·노이즈가 전체 표면에 분산됨 |
| 윤곽 | 큰 계단 형태, 겹치는 부위의 선택적 어두운 경계 | 몸 전체를 진한 검정 선이나 밝은 테두리가 감쌈 |
| 부드러운 인상 | 큰 도트 덩어리와 낮춘 내부 대비 | 블러로 번짐, 배경에 묻혀 팔다리와 상태가 사라짐 |
| 팔레트 | 주변 환경과 어울리는 탁한 색, 필요한 부위의 온기/경고 | 새 자산만 흰 반사광·고채도·강한 검정으로 튐 |
| 정보 | 자세·방향·주요 기관은 작게 봐도 구별됨 | 확대한 단독 원화에서만 멋지고 게임 크기에서는 구별되지 않음 |

정확한 색 개수나 모든 에셋의 논리 해상도를 영구 고정하지 않는다. 승인 원본은 고해상도 PNG에 큰 도트 인상을 표현한 자산이며, 고정 격자/제한 팔레트가 자동 보장된 진짜 저해상도 원본은 아니다. 파일 크기, nearest 필터, 프롬프트의 `32px` 문구만으로 동일 화풍이라고 판정하지 않는다.

## 같은 장면에서 확인할 부적합 사례

**주인공 이전 표현:** 내부 선과 강한 경계가 많아 배경보다 조밀했다. 아래 비교는 주인공의 묘사량을 보기 위한 것이며 나머지 그림 전체의 승인/거부를 뜻하지 않는다.

![이전 주인공 — 잔선과 강한 윤곽](../qa/reports/actor_cohesion_2026-10-05_assets/after_rest_1280.png)

**채택 표현:** 같은 크기에서 복장·총·두 발을 유지하고 큰 청회색 면과 녹슨 어깨색이 남는다. 새 배우 제작의 기준이다.

![승인 주인공 — 큰 색면](../qa/reports/hero_mass_v2_2026-10-05_assets/after_rest_1280.png)

**지도에서 배운 점:** [이전 시설 지도](../qa/reports/map_art_2026-10-09_assets/selected_1008x630.png)는 실제 공간·미니어처·그래프가 섞였다. [채택 탐사도](../qa/reports/map_chart_adoption_2026-10-09_assets/selected_1008x630.png)는 지도 면과 기호를 구분한다. 공간 구성 문제를 계속 도트 수나 윤곽만 바꿔 해결하지 않는다.

## 공통 제작 지시 템플릿

아래는 복사해서 쓰는 제작 기본값이다. 대괄호는 실제 작업값으로 채운다. 새 디자인의 역할·실루엣·상태는 종별 설계에서 가져오고, 이 문서에 새 몬스터 목록을 복제하지 않는다. 게임명만으로 스타일을 요청하지 않는다.

```text
PURPOSE: [asset family, gameplay role, state]. Production art for the current LoB game.
REFERENCES: Input 1 = [approved style/identity target]. Input 2 = [environment or matching family].
Input 3 = [actual game screenshot, composition/scale context only; do not copy its UI].
SUBJECT AND VIEW: [identity, unique silhouette, pose, facing, camera].
GAME-SCALE TARGET: [measured on-screen occupied width/height at target viewport; source canvas is separate].
STYLE: Broad coherent pixel clusters and quiet color masses. Group internal shadows into large shapes.
Restrained selective contours. Muted material colors that belong beside the supplied reference.
Keep the silhouette and gameplay state clear while suppressing surface detail.
The soft impression comes from larger clusters and lower local contrast, not optical blur.
EXCLUDE: dense seams, tiny bolts, repeated shiny edges, surface grain, dithering,
continuous near-black contour, glossy illustration, smooth blur, baked words or UI.
LOCKS: [what must not change; for a new creature, lock style, not the hero's costume/anatomy].
OUTPUT: [canvas, transparency, one sprite or specified atlas cells, margins, frame count].
```

추가할 용도별 지시:

- **캐릭터·몬스터:** `Use the hero reference for cluster scale, value grouping and edge treatment only. Preserve the new subject's own anatomy. Keep its main action organ readable. No ground or cast shadow baked into the transparent sprite.` 주인공 자세 작업에서는 스타일뿐 아니라 모자·복장·체형·장비도 고정한다.
- **배경:** `Layer broad architecture into foreground, middle distance and muted far distance. Keep the combat band quiet, with a continuous believable ground plane. Local warm habitation lights, no evenly distributed bright detail. No actors, labels, routes or UI.` 지도 배경은 전투 발판을 요구하지 않고 중앙 경로 영역의 대비를 낮춘다.
- **지도 기호:** `Flat chart stencil, one dominant ink color, broad negative spaces, optically matched weight. No miniature architecture, material shading, badge container, horns or fantasy crest. Follow the supplied adopted chart symbols.` 단색 원칙을 배우·배경에 강제하지 않는다.
- **상태·동작 추가:** `Preserve identity, palette, apparent volume and cluster density across frames. Mark the same ground/attachment reference. Change the gameplay pose or organ, not arbitrary decorative details.` 생성 프레임의 발/총구 원점은 실제 이미지에서 다시 측정한다.

참조가 여러 장 필요하면 해당 도구의 지원 범위에 맞춰 순서와 목적을 줄여 명확히 한다. 도구의 입력 한계를 숨기거나 이미지 대신 파일명만 전달하지 않는다. 이전 후보를 고치는 경우 유지할 것과 바꿀 것을 함께 쓴다. 부적합 예시는 기본 스타일 입력으로 섞지 않고 내부 비교에 사용한다.

## 제작·전달 절차

1. **작업 범위 확인:** 사용자 최신 지시와 이 문서를 읽고 해당 계열의 승인 원본·게임 화면을 직접 연다. 새 캐릭터의 컨셉과 화풍을 구분한다.
2. **작업별 크기 기록:** 현재 Godot 화면의 점유 폭/높이, 시점, 바닥·부착 기준점, 잘리면 안 되는 기관을 기록한다. 원본 PNG 해상도와 화면 점유 크기를 혼동하지 않는다. 주인공 기존0.65 배율은 현재 주인공 기준이며 모든 몬스터에 복사하지 않는다.
3. **참조를 실제 입력:** 공통 템플릿에 역할별 지시를 더해 생성/편집한다. 입력 원본·목적·순서·전체 프롬프트를 자산 provenance에 남긴다. 유사 계열은 같은 승인 입력에서 제작한다.
4. **제작자 내부 비교:** 원본/실제 표시 크기/배경 위에서 비교한다. 지나친 잔묘사·윤곽·반짝임·공간 불일치가 있으면 먼저 고친다. 스타일 미달 후보를 완성 자산처럼 전달하지 않는다. 반복해도 개선되지 않으면 같은 프롬프트만 반복하지 말고 원인과 미완성 상태를 명시한다.
5. **게임에서 확인:** 적합 후보를 격리 실행에 넣고 기준 주인공과 함께 본다. 큰 원화의 인상만으로 본편 교체를 결정하지 않는다. 기존 승인 원본은 보존한다.
6. **결과 전달:** 통합 화면, 달라진 점, 기술 확인과 남은 체감을 짧게 전달한다. 도구가 한 번에 만들었는지보다 승인 기준에 맞는 결과인지가 완료 기준이다. 이미 위임된 디자인에서 중간 후보마다 재승인을 요구하지 않는다.

## 검수와 완료 조건

| 구분 | 확인 항목 | 증거 |
|---|---|---|
| 기술 | 파일 크기/알파·잘림·셀 경계·발/총구 기준점·실제 필터 | 자산 메타데이터, 해당 런타임 값과 필요 검사 |
| 화풍 | 기준보다 과한 잔묘사/검은 선/반사광이 없는가, 배경과 어울리는가 | 같은 화면과 표시 크기의 비교 캡처, 제작자 판단 근거 |
| 플레이 | 방향·접지·행동 예고가 읽히는가, 적4마리/공격체/명찰/UI와 충돌하지 않는가 | 실제 Godot 상태별 캡처와 관련 기능 검사 |
| 사람 체감 | 새 컨셉의 선호, 의도 이해도, 모바일 터치/움직임 체감 | 사용자 피드백이 있을 때만 확인 완료로 기록 |

캐릭터/적 변경은 기존 `tools/run_actor_cohesion_checks.ps1`, 동작 변경은 `tools/run_actor_motion_checks.ps1`, 지도 변경은 `tools/run_map_checks.ps1`를 필요한 범위에서 사용한다. 실제로 추가한 새 종·새 상태가 검사에 포함되는지도 확인한다. 모든 작업에 전체 테스트를 일률적으로 반복하지 않는다. PC 기준1280×900·1008×630·1440×630의 캡처 확인은 Galaxy 실기기 검증을 대신하지 않는다.

**새 자산의 기록 최소값:** 용도/컨셉 결정 상태, 참조 파일과 역할, 프롬프트/제작 도구, 원본과 결과 해시, 표시 크기/원점, 기술 확인, 화풍 비교, 사람 확인 여부. 이번 참조 묶음은 제작 절차의 기반이며 아직 새 자산으로 반복 수정 감소를 실증한 결과가 아니다.


## 본편 표시 기준 — 무기와 배우

원본의 픽셀 개수와 게임 화면의 픽셀 덩어리를 구분한다. 현행 총기는 `weapon_art.gd` 한 등록표를 장비 선택과 전투에서 공유하고, 전투 합성은 `weapon_actor.gd`의 공통 저해상도 레이어를 사용한다. 확대 장비 그림은128열 기준 표시다. 배우의 잔선은 `actor_art_style.gd`에서 현재 화면 기준 약1.5px로 묶고 가장 어두운 색만 제한적으로 청회색 그림자에 맞춘다. UI/문자/행동 예고에는 적용하지 않는다.

이 값은 현재 자산/축척에 대한 구현값이며 신규 자산의 영구 규격이 아니다. 원본을 흐리거나 검은 외곽선을 일률적으로 추가하지 않는다. 새 제작 시 주조장·정원·상층 대표 화면을 함께 보고 같은 실제 점유 크기에서 확인한다. `docs/art/style-reference/manifest.json`의 이번 통합 참조는 디렉터 검수 상태이며 사용자 확정으로 승격하지 않는다. [이미지·검수](../qa/reports/art_cohesion_2026-10-24.md).
