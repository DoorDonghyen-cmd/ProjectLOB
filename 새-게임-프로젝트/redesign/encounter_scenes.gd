extends RefCounted
## Player-facing clues are separate from deterministic, undisclosed outcomes.
const SCENES := {
	"siphon": {"title":"문 너머의 발소리", "text":"닫힌 배급문 안쪽에서 금속이 바닥을 긁는다.
문틈에는 아직 따뜻한 찻잔과 빈 탄피가 놓여 있다.", "choices":[
		{"id":"open", "label":"문을 열어 살핀다", "hint":"긁는 소리가 문 바로 뒤에서 멎었다.", "cost":0},
		{"id":"knock", "label":"문을 두드려 신호한다", "hint":"문에 적힌 글씨: 사람이면 두 번, 기다릴 것.", "cost":0}]},
	"archive": {"title":"봉인된 유실물", "text":"배급 대상에서 지워진 주소의 물자함이다.
비상 전원은 살아 있지만, 경비 회로의 표시등도 깜박인다.", "choices":[
		{"id":"unlock", "label":"봉인을 푼다", "hint":"꺼진 함에 전력을 흘립니다.", "cost":8},
		{"id":"record", "label":"쪽지를 읽는다", "hint":"누군가 돌아올 사람의 이름을 적어 두었다.", "cost":0}]},
	"salvage": {"title":"멈춘 보급 수레", "text":"수레 아래 끼인 쇳조각 너머로 탄약함이 보인다.
통로의 순찰등은 꺼졌지만, 먼 곳에서 태엽 소리가 다가온다.", "choices":[
		{"id":"pull", "label":"수레를 끌어낸다", "hint":"바퀴가 움직일 때마다 금속성 소음이 난다.", "cost":0},
		{"id":"power", "label":"보조 모터를 가동한다", "hint":"소음 없이 수레를 움직입니다.", "cost":6}]},
	# 조우 장면 추가 (2026-11-28, 탄환 v3 `ammo_v3` 5): former 탄약고 rooms made 조우 frequent, so a v3 run
	# draws from seven scenes. 'grow' (수리소) hands one owned special a free growth step.
	"lift": {"title":"멈춘 화물 승강기", "text":"층과 층 사이에 걸린 승강기 바닥으로 배급 상자가 삐져나와 있다.
제어반에는 손으로 쓴 경고가 붙어 있다: 케이블 점검 중.", "choices":[
		{"id":"crank", "label":"손으로 감아 올린다", "hint":"감을 때마다 위층 어딘가에서 쇳소리가 울린다.", "cost":0},
		{"id":"reach", "label":"틈으로 손을 넣는다", "hint":"손이 닿는 것은 맨 위 상자 하나뿐이다.", "cost":0}]},
	"repair": {"title":"불 꺼진 수리소", "text":"의족과 총기를 함께 고치던 작은 수리소다.
주인은 고장 난 경비 인형 앞에서 공구를 쥔 채 망설이고 있다.", "choices":[
		{"id":"help", "label":"수리를 돕는다", "hint":"인형의 눈이 가끔 붉게 깜박인다.", "cost":0},
		{"id":"pay", "label":"탄 손질을 맡긴다", "hint":"아직 키우지 않은 탄부터 1장이 성장합니다.", "cost":14}]},
	"memorial": {"title":"이름이 적힌 벽", "text":"배급 명단에서 지워진 이름들이 벽 한 면을 채우고 있다.
벽 아래에는 사람들이 두고 간 동전과 탄피가 쌓여 있다.", "choices":[
		{"id":"read", "label":"이름을 읽는다", "hint":"맨 아래 줄은 아직 마르지 않은 글씨다.", "cost":0},
		{"id":"take", "label":"쌓인 공물을 챙긴다", "hint":"공물 더미 옆에 낡은 경보 상자가 달려 있다.", "cost":0}]},
	"wreck": {"title":"쓰러진 순찰 기계", "text":"통로를 막고 쓰러진 순찰 기계의 탄창이 반쯤 열려 있다.
동력 표시등이 아주 느리게 깜박인다.", "choices":[
		{"id":"strip", "label":"탄창을 뜯어낸다", "hint":"탄창을 당기면 기계 전체가 함께 흔들린다.", "cost":0},
		{"id":"drain", "label":"동력 코어부터 끊는다", "hint":"코어를 끊으면 탄창도 함께 잠긴다.", "cost":0}]}
}

static func scene(kind: String) -> Dictionary:
	return SCENES.get(kind, SCENES.siphon)

static func choice(kind: String, id: String) -> Dictionary:
	for option in scene(kind).choices:
		if option.id == id: return option
	return {}

static func outcome(kind: String, id: String, seed_value: int, node_id: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value + node_id * 104729 + 773
	var roll := random.randf()
	match kind + ":" + id:
		"siphon:open":
			if roll < 0.5: return {"type":"combat", "bonus":18, "text":"문이 열리자 경비 인형이 몸을 일으킨다. 뒤편에 주민들의 비상 자금함이 보인다."}
			return {"type":"credits", "amount":16, "text":"소리의 주인은 의족을 수리하던 주민이었다. 길을 터 준 대가로 비상 자금을 나눠 준다. · +16Cr"}
		# "tool": also a 정비 도구 on runs that carry tools (field_tools.gd, 2026-11-18): the quiet
		# choices pay little money, so a tool makes them worth weighing against the risky ones.
		"siphon:knock": return {"type":"credits", "amount":6, "tool":true, "text":"한참 뒤, 배급문 아래로 동전과 쪽지가 밀려 나온다. “위쪽 문은 열지 마.” · +6Cr"}
		"archive:unlock":
			if roll < 0.4: return {"type":"combat", "bonus":22, "text":"봉인이 풀리자 경비 회로가 깨어났다. 잠금장치 뒤의 비상 자금은 아직 남아 있다."}
			return {"type":"ammo", "amount":10, "text":"물자함은 무사했다. 탄환과 운송비가 남아 있다. 쪽지의 주인은 끝내 돌아오지 않았다. · +10Cr"}
		"archive:record": return {"type":"lore", "tool":true, "text":"“이번 배급에는 이름이 있을 거야.” 마지막 줄만 여러 번 고쳐 썼다. 쪽지를 기록에 남겼다."}
		"salvage:pull":
			if roll < 0.5: return {"type":"combat", "bonus":18, "text":"바퀴가 긁히는 소리에 순찰 기계가 방향을 바꿨다. 수레의 주인이 뒤편에서 보수를 약속한다."}
			return {"type":"ammo", "amount":0, "text":"수레를 끌어내자 주인이 어둠 속에서 나왔다. 고맙다며 탄약함을 열어 준다."}
		"salvage:power": return {"type":"ammo", "amount":0, "text":"모터가 조용히 수레를 밀어냈다. 기다리던 주인이 탄약함을 열어 준다."}
		"lift:crank":
			if roll < 0.45: return {"type":"combat", "bonus":20, "text":"쇳소리를 따라 순찰 기계가 내려왔다. 상자 안의 운송비는 아직 그대로다."}
			return {"type":"ammo", "amount":8, "text":"상자가 무사히 내려왔다. 탄환과 운송비가 들어 있다. · +8Cr"}
		"lift:reach": return {"type":"credits", "amount":8, "tool":true, "text":"손에 걸린 것은 공구 꾸러미와 동전 몇 닢이었다. · +8Cr"}
		"repair:help":
			if roll < 0.35: return {"type":"combat", "bonus":16, "text":"전원이 들어오자 경비 인형이 주인을 밀치고 일어섰다. 주인이 수리비를 걸고 도움을 청한다."}
			return {"type":"grow", "text":"수리가 끝나자 주인이 보답으로 당신의 탄 하나를 손봐 주었다."}
		"repair:pay": return {"type":"grow", "text":"주인은 말없이 탄 하나를 정성껏 손봤다."}
		"memorial:read": return {"type":"lore", "tool":true, "text":"맨 아래 줄에는 오늘 날짜와 함께 새 이름이 적혀 있었다. 이름을 기록에 남겼다."}
		"memorial:take":
			if roll < 0.5: return {"type":"combat", "bonus":14, "text":"공물을 들어 올리자 경보가 울렸다. 경비 기계가 다가온다."}
			return {"type":"credits", "amount":20, "text":"아무도 막지 않았다. 동전은 무겁고, 벽은 조용하다. · +20Cr"}
		"wreck:strip":
			if roll < 0.4: return {"type":"combat", "bonus":18, "text":"탄창을 당기자 기계가 다시 몸을 일으켰다. 몸체 안에 쓸 만한 부품이 남아 있다."}
			return {"type":"ammo", "amount":0, "text":"기계는 끝내 움직이지 않았다. 탄창 안의 탄을 꺼냈다."}
		"wreck:drain": return {"type":"credits", "amount":12, "text":"코어를 빼내자 표시등이 꺼졌다. 탄창은 잠겼지만 코어는 값이 나간다. · +12Cr"}
	return {}
