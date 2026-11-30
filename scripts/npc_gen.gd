class_name NpcGen
extends RefCounted
## 난수로 환자(NPC)를 만들고, 차트 문서를 씁니다.

const SURNAMES := ["김", "이", "박", "최", "정", "강", "조", "윤", "장", "임", "한", "오", "서", "신", "권", "황", "안", "송", "류", "홍"]
const SYLLABLES := ["민", "서", "준", "지", "현", "우", "도", "하", "윤", "수", "연", "재", "예", "은", "진", "호", "영", "성", "아", "린", "태", "유", "시", "주", "원"]
const EXAMS := ["뇌 MRI", "경추 MRI", "요추 MRI", "어깨 MRI", "무릎 MRI", "복부 MRI", "골반 MRI", "발목 MRI"]

const SKINS := ["#f6d7b8", "#eac09a", "#d9a47c", "#c28860", "#9c6a48", "#7a5038"]
const HAIRS := ["#1d1a22", "#3a2a20", "#6b4428", "#b07a3c", "#d8c07a", "#9a9aa4", "#c05a7a", "#4a6ad0"]
const TOPS := ["#e85d5d", "#f2a541", "#f4e285", "#5fb37a", "#4c9fd6", "#6b5bd2", "#d36bb4", "#ececec", "#3b3f4a", "#7fd1c7"]
const PANTS := ["#2f3b5c", "#46506a", "#2a2a2e", "#6b5a44", "#8a8f99", "#5c3d58"]
const SHOES := ["#f2f2f2", "#2a2a2e", "#a0522d", "#d64545", "#4a7bd0"]


static func generate(day: int, rng: RandomNumberGenerator) -> Dictionary:
	var npc := {}
	npc.name = SURNAMES[rng.randi() % SURNAMES.size()] + SYLLABLES[rng.randi() % SYLLABLES.size()] + SYLLABLES[rng.randi() % SYLLABLES.size()]
	npc.age = rng.randi_range(19, 84)
	npc.sex = "남" if rng.randf() < 0.5 else "여"
	npc.exam = EXAMS[rng.randi() % EXAMS.size()]
	npc.chart_no = "%04d-%04d" % [2026, rng.randi_range(1, 9999)]
	npc.skin = Color(SKINS[rng.randi() % SKINS.size()])
	npc.hair_color = Color(HAIRS[rng.randi() % HAIRS.size()])
	npc.hair_style = rng.randi() % 4
	npc.top_color = Color(TOPS[rng.randi() % TOPS.size()])
	npc.pants_color = Color(PANTS[rng.randi() % PANTS.size()])
	npc.shoe_color = Color(SHOES[rng.randi() % SHOES.size()])
	npc.memo = ItemsDB.MEMOS[rng.randi() % ItemsDB.MEMOS.size()]
	npc.removed = []

	# 눈에 보이는 물건
	var pool := ItemsDB.visible_pool(day)
	var lo := 1
	var hi := 2
	if day == 2:
		hi = 3
	elif day == 3:
		hi = 3
	elif day >= 4:
		lo = 2
		hi = 4 if day < 6 else 5
	var count := rng.randi_range(lo, hi)
	if rng.randf() < 0.1:
		count = 0  # 가끔은 아무것도 없는 모범 환자
	var items: Array = []
	var shuffled := pool.duplicate()
	_shuffle(shuffled, rng)
	for id in shuffled:
		if items.size() >= count:
			break
		items.append(id)
	npc.items = items
	if items.has("clothing_metal"):
		npc.top_style = 1 + rng.randi() % 2
	else:
		npc.top_style = 0

	# 몸속 금속/기기 (차트로만 확인)
	var internal: Array = []
	var p_internal := 0.0
	if day == 3:
		p_internal = 0.4
	elif day >= 4:
		p_internal = 0.5 if day < 6 else 0.6
	if rng.randf() < p_internal:
		var keys := ItemsDB.INTERNAL.keys()
		internal.append(keys[rng.randi() % keys.size()])
		if day >= 6 and rng.randf() < 0.3:
			var second = keys[rng.randi() % keys.size()]
			if not internal.has(second):
				internal.append(second)
	npc.internal = internal

	# 차트: 이력
	var history: Array = []
	var cards: Array = []
	for id in internal:
		var d: Dictionary = ItemsDB.INTERNAL[id]
		var h: String = d.history
		if h.contains("%d"):
			h = h % rng.randi_range(2004, 2025)
		history.append(h)
		if d.card != "":
			cards.append(d.card)
	if day >= 3 and rng.randf() < 0.45:
		var hh: String = ItemsDB.HARMLESS_HISTORY[rng.randi() % ItemsDB.HARMLESS_HISTORY.size()]
		history.append(hh % rng.randi_range(2000, 2025))
	_shuffle(history, rng)
	npc.history = history
	npc.cards = cards

	# 문진표: 4일차부터 환자가 깜빡하기도 함
	if internal.is_empty():
		npc.q_answer = "없음"
	elif day >= 4 and rng.randf() < 0.35:
		npc.q_answer = "없음" if rng.randf() < 0.6 else "모름"
	else:
		npc.q_answer = "있음"
	npc.claustro = "약간 있음" if npc.memo.contains("폐소") else "없음"
	return npc


static func chart_bbcode(npc: Dictionary, day: int) -> String:
	var s := ""
	s += "[b]환자 차트[/b]      [color=#8a7a55]No. %s[/color]\n" % npc.chart_no
	s += "이름: [b]%s[/b]   (%d세, %s)\n" % [npc.name, npc.age, npc.sex]
	s += "검사: [b]%s[/b]\n" % npc.exam
	if day >= 2:
		s += "\n[b]- 문진표 -[/b]\n"
		var ans: String = npc.q_answer
		var col := "#2f6b3a" if ans == "없음" else "#a03a2a"
		s += "체내 금속·의료기기: [color=%s][b]%s[/b][/color]\n" % [col, ans]
		s += "폐소공포증: %s\n" % npc.claustro
	if day >= 3:
		s += "\n[b]- 수술·시술 이력 -[/b]\n"
		if npc.history.is_empty():
			s += "특이 이력 없음\n"
		for h in npc.history:
			s += "· %s\n" % h
		if not npc.cards.is_empty():
			s += "\n[b]- 지참 서류 -[/b]\n"
			for c in npc.cards:
				s += "▣ %s\n" % c
	s += "\n[b]- 접수 메모 -[/b]\n%s\n" % npc.memo
	return s


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t
