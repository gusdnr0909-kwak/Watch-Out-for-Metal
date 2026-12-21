class_name PatientGen
extends RefCounted
## 환자 한 명을 시드로 만듭니다. 같은 시드면 언제나 같은 환자 (자동 저장 후 다시 켜도 동일).
## 협진 정답표(최종 기획서, 제안)를 그대로 따라 refer / reasons 를 채웁니다.

const SIDES := {"r": "우", "l": "좌"}

## 오늘 검사실 장비의 세기 (T). 단계 DB.TESLA_STAGE 부터 날마다 1.5T 또는 3T (Game.start_day 가 정하고 next_patient 가 여기에 넣음).
## 이식물 카드의 "조건(몇 T 이하)"과 견주어 정답이 갈림. 점검·도구가 make 를 바로 부를 때는 3T.
static var machine_t := 3.0
## "3T 장비에서만" 카드가 섞이는지 (출근 모드 16일차 장비 점검 날부터, 방사선사 모드는 늘). Game.next_patient 가 넣음. 점검·도구 기본은 꺼짐
static var three_t_only := false
## 출근 모드 장비 점검 날(16일차): 3T 가 점검 중이라 1.5T 만. 이관 환자 중 세기 함정이 더 자주 나옴
static var maint := false
## 딸려 오는 장비(산소통·휠체어·링거 폴대)가 나오는지 (출근 모드 17일차부터, 방사선사 모드는 늘). Game.next_patient 가 넣음. 점검·도구 기본은 꺼짐
static var equip_on := false
## 원장의 VIP 환자가 섞이는지 (출근 모드 원장 등장일만). Game.next_patient 가 넣음
static var vip_on := false


## char_tag 를 주면 그 캐릭터로 고정 (점검·스크린샷용)
## cast: 그날 나올 수 있는 캐릭터 수 (DB.cast_size). -1 이면 전부
## debut = 출근 모드에서 그 단계가 처음 열린 날 (2026-12-20 사용자: 새 기믹이 생기는 날엔 그 기믹이 더 자주 나오게).
## 켜면 그날 새로 열린 물건·이관 사유가 평소보다 훨씬 자주 뽑힘 (DB.DEBUT_*). 방사선사 모드·다른 날은 늘 false
static func make(seed_value: int, day: int, stage: int, weird := false, char_tag := "", cast := -1, debut := false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var p := {
		"seed": seed_value, "day": day, "stage": stage, "weird": weird, "debut": debut,
		"items": [], "reasons": [], "refer": false, "important": [],
		"cards": [], "card_note": "", "labs": {}, "quest": [], "history": [],
		"contrast": false, "changed": false, "touches": 0,
		"vendor": {"need": false, "ok": false, "called": false, "say": ""},
		"tesla": machine_t, "maint": maint, "today": DB.date_of(day),
	}
	# 이상한 캐릭터는 사용자가 준 후드 쓴 그림(특별 세트)으로만 나옵니다.
	_appearance(p, rng, CharLib.WEIRD_TAG if weird else char_tag, cast)
	if weird:
		_weird(p, rng)
		return p
	if str(p.get("char", "")).get_slice("_", 0) in DB.SHY_CHARS:
		p["shy"] = true          # 첫 환복 시도를 한 번 버팀
	_job(p, rng, stage)
	_exam(p, rng, stage)
	if DB.special(str(p.get("char", ""))).get("robot", false):
		_robot(p, rng, stage)
		return p
	if DB.special(str(p.get("char", ""))).get("karma", false):
		_karma(p, rng, stage)
		return p
	# 깨끗한 환자 (2026-12-10 사용자: 2%): 환복만 하면 바로 촬영. 치울 물건·틀니·이관·장비회사 콜 대상 없음.
	# 따로 굴린 주사위라 다른 환자들의 뽑기 순서는 그대로입니다. 무해한 과거력(미끼)은 그대로 섞임.
	var clean_rng := RandomNumberGenerator.new()
	clean_rng.seed = hash(str(seed_value) + ":clean")
	p["clean"] = clean_rng.randf() < DB.CLEAN_CHANCE
	var sp := DB.special(str(p.get("char", "")))
	# 원장의 VIP (2026-12-20 사용자): 따로 굴린 주사위. 이관이 정답일 확률만 높아짐 (_risks)
	if vip_on and not DB.is_special(str(p.get("char", ""))):
		var vr := RandomNumberGenerator.new()
		vr.seed = hash(str(seed_value) + ":vip")
		p["vip"] = vr.randf() < DB.VIP_CHANCE
	if sp.get("bone", false):
		_bone(p, rng)
	if sp.get("redeye", false):
		p["redeye"] = true
	if sp.get("bighead", false):
		_bighead(p, rng)
	if sp.get("fur", false):
		p["fur"] = true
		var fl: Array = DB.FUR_HISTORY.duplicate()
		_shuffle(fl, rng)
		for i in rng.randi_range(1, 2):
			p["history"].append(fl[i])
	if sp.get("fussy", false):
		p["fussy"] = true
	if sp.get("invisible", false):
		p["invisible"] = true
		p["history"].append(DB.INVISIBLE_HISTORY[rng.randi_range(0, DB.INVISIBLE_HISTORY.size() - 1)])
	if sp.get("zipper", false):
		_zipper(p, seed_value)
	if sp.get("ninja", false):
		p["ninja"] = true
		_flavor(p, rng, DB.NINJA_HISTORY, 1, 2)
	if sp.get("snake", false):
		_snake(p, rng)
	if sp.get("deaf", false):
		# 119번: 몇 번째 시도에 환복이 되는지 미리 뽑아 둠 (따로 굴린 주사위라 다른 뽑기 순서는 그대로)
		var dr := RandomNumberGenerator.new()
		dr.seed = hash(str(seed_value) + ":deaf")
		p["deaf"] = true
		p["deaf_need"] = dr.randi_range(int(DB.DEAF_CHANGE_N[0]), int(DB.DEAF_CHANGE_N[1]))
		p["deaf_tries"] = 0
		var dl: Array = DB.DEAF_HISTORY.duplicate()
		_shuffle(dl, dr)
		for i in dr.randi_range(1, 2):
			p["history"].append(dl[i])
	if sp.get("slime", false):
		p["slime"] = true
		_flavor(p, rng, DB.SLIME_HISTORY, 2, 3)
	if sp.get("shift", false):
		var fr := RandomNumberGenerator.new()
		fr.seed = hash(str(seed_value) + ":foxhint")
		p["history"].append(DB.FOX_HINTS[fr.randi_range(0, DB.FOX_HINTS.size() - 1)])
	if p.get("alien", false):
		# 본모습으로 온 날: 사람 몸에 맞춘 물건은 없음. 차트의 이식물·질환 이력은 그대로 따짐
		if not p["clean"]:
			_risks(p, rng, stage)
	elif not p["clean"]:
		_items(p, rng, stage, day)
		# 해골(106번)·슬라임(118번)은 이식물·질환 이력이 없고, 108번이 뇌 검사로 온 날은 머리 코일만이 숙제
		if not sp.get("bone", false) and not sp.get("slime", false) and not p.get("coil_no", false):
			_risks(p, rng, stage)
	else:
		# 깨끗한 환자는 지팡이·목걸이도 없이
		for sid in CharLib.SWAP_ITEMS:
			if CharLib.get_set(str(p["char"])).has(CharLib.SWAP_ITEMS[sid][0]):
				p[CharLib.SWAP_ITEMS[sid][1]] = true
	if not sp.get("bone", false) and not sp.get("slime", false):
		_decoys(p, rng, stage)
	_xray(p, seed_value, stage)
	_questionnaire(p, rng, stage)
	if sp.get("bone", false) and not p["quest"].is_empty():
		p["quest"][0][1] = "아니오 (속이 다 보임)"
	_shuffle(p["history"], rng)
	p["refer"] = not p["reasons"].is_empty()
	_equip(p, seed_value)
	if sp.get("shift", false):
		_disguise(p, seed_value, cast)
	return p


## 딸려 오는 장비 (2026-12-20 사용자): 산소통 카트·휠체어·링거 폴대 가운데 하나를 끌고 옴. 철제면 눌러서 MRI용으로 바꿔야 함.
## 따로 굴린 주사위라 다른 뽑기 순서는 그대로. 특수 캐릭터(요정·로봇·변신 등)와 깨끗한 환자는 장비 없이 옴.
static func _equip(p: Dictionary, seed_value: int) -> void:
	if not equip_on or p.get("clean", false) or DB.is_special(str(p.get("char", ""))):
		return
	var er := RandomNumberGenerator.new()
	er.seed = hash(str(seed_value) + ":equip")
	if er.randf() >= DB.EQUIP_CHANCE:
		return
	var id := str(DB.EQUIP_IDS[er.randi_range(0, DB.EQUIP_IDS.size() - 1)])
	p["equip"] = {"id": id, "safe": er.randf() < DB.EQUIP_SAFE_CHANCE, "swapped": false}


## 철제 장비를 그대로 끌고 들어가게 되는지
static func equip_risk(p: Dictionary) -> bool:
	var e: Dictionary = p.get("equip", {})
	return not e.is_empty() and not e.get("safe", false) and not e.get("swapped", false)


## 도감 상세 보기용 (2026-12-18 사용자): 그 캐릭터의 겉모습만. 물건·차트·기믹 없이 일상복 차림으로 서 있음.
## 키·몸무게는 그 캐릭터 범위의 한가운데 값이라 볼 때마다 같음. 없는 태그면 빈 Dictionary.
static func showcase(char_tag: String) -> Dictionary:
	var cs := CharLib.get_set(char_tag)
	if cs.is_empty():
		return {}
	var p := {"seed": 0, "weird": char_tag == CharLib.WEIRD_TAG, "items": [], "history": [], "changed": false, "touches": 0}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("dex:" + char_tag)
	_appearance(p, rng, char_tag)
	var hr: Array = cs.get("height_range", [155, 170] if str(cs.get("sex", "F")) == "F" else [165, 183])
	p["height"] = int(round((float(hr[0]) + float(hr[1])) * 0.5))
	p["weight"] = int(round(float(cs.get("bmi", 20.0)) * pow(float(p["height"]) / 100.0, 2)))
	# 직업은 인물 설정 그대로 (차트에서는 가끔 미끼·금속 직업으로 바뀌어 적힘). 설정이 없는 어린이는 학교
	p["job"] = DB.char_job(char_tag)
	if p["job"] == "" and int(p["age"]) < 19:
		p["job"] = DB.school_job(int(p["age"]))
	if p["weird"]:
		p["name"] = "???"
		p["age"] = 0
	# 112번: 도감에서도 등 지퍼를 내려 거죽을 벗길 수 있음 (2026-12-18 사용자: "도감에서는 나인간 옷벗기기도 가능하게"). 처음엔 늘 사람 모습
	if DB.special(char_tag).get("zipper", false):
		p["zipper"] = true
	return p


## 114번 (2026-12-14 사용자): 일반 환자(1~99번) 한 명으로 변신해서 들어옴. 차트의 인적 사항(DB.FOX_KEYS)은 그 환자 것으로 바꿔 두고
## 본인 것은 p["self"] 에 넣어 둠. 누르면 연기가 터지며 reveal() 로 되돌림. 따로 굴린 주사위라 본인 차트의 뽑기 순서는 그대로.
static func _disguise(p: Dictionary, seed_value: int, cast := -1) -> void:
	var dr := RandomNumberGenerator.new()
	dr.seed = hash(str(seed_value) + ":fox")
	var pool: Array = CharLib.cast_pool(cast).filter(func(t): return not DB.is_special(str(t)))
	if pool.is_empty():
		return
	var tag: String = str(pool[dr.randi_range(0, pool.size() - 1)])
	var q := {}
	_appearance(q, dr, tag, cast)
	if str(q.get("char", "")) != tag:
		return
	_job(q, dr, 0)
	var own := DB.char_job(tag)
	if own != "":
		q["job"] = own          # 흉내 낸 환자의 인물 설정 직업 그대로 (그 환자 말투로 말하므로)
	var mine := {}
	for k in DB.FOX_KEYS:
		mine[k] = p.get(k)
		p[k] = q.get(k)
	p["self"] = mine
	p["disguise"] = tag


## 114번: 변신이 풀림. 차트의 인적 사항을 본인 것으로 되돌림
static func reveal(p: Dictionary) -> void:
	if not DB.disguised(p):
		return
	var mine: Dictionary = p.get("self", {})
	for k in mine:
		p[k] = mine[k]
	p.erase("self")
	p["revealed"] = true


## 106번 해골: 나이·생년월일 불명, 뼈·관절 검사만, 과거력은 해골다운 것 몇 줄 (이식물·질환 이력 없음)
static func _bone(p: Dictionary, rng: RandomNumberGenerator) -> void:
	p["birth"] = "불명"
	p["voice"] = rng.randf_range(0.55, 0.7)
	if not str(p.get("exam_anchor", "")) in DB.BONE_EXAMS:
		var options := []
		for e in DB.EXAMS:
			if e[1] in DB.BONE_EXAMS:
				options.append(e)
		var ex: Array = _pick(options, rng)
		p["exam"] = ex[0]
		p["exam_anchor"] = ex[1]
	p["contrast"] = false
	var lines: Array = DB.BONE_HISTORY.duplicate()
	_shuffle(lines, rng)
	for i in rng.randi_range(2, 3):
		p["history"].append(lines[i])


## 과거력에 그 캐릭터다운 줄을 lo~hi 개 섞어 넣음 (116번 닌자, 118번 슬라임)
static func _flavor(p: Dictionary, rng: RandomNumberGenerator, lines: Array, lo: int, hi: int) -> void:
	var pool: Array = lines.duplicate()
	_shuffle(pool, rng)
	for i in mini(pool.size(), rng.randi_range(lo, hi)):
		p["history"].append(pool[i])


## 117번 뱀 하반신: 다리 검사(무릎·골반·발목)로 뽑히면 꼬리 검사로 바뀜. 다리 쪽 이식물·파편은 _fits_age 에서 걸러짐.
static func _snake(p: Dictionary, rng: RandomNumberGenerator) -> void:
	p["snake"] = true
	if str(p.get("exam_anchor", "")) in DB.SNAKE_NO_ANCHORS:
		p["exam"] = DB.SNAKE_EXAM[0]
		p["exam_anchor"] = DB.SNAKE_EXAM[1]
	var pool: Array = DB.SNAKE_HISTORY.duplicate()
	_shuffle(pool, rng)
	for i in rng.randi_range(1, 2):
		var line: String = pool[i]
		match line.count("%d"):
			1:
				line = line % rng.randi_range(380, 460)
			2:
				line = line % [rng.randi_range(22, 24), rng.randi_range(0, 9)]
		p["history"].append(line)


## 108번: 머리가 머리 코일에 안 들어감. 절반은 뇌 검사로 와서 진료과로 이관이 정답, 나머지는 다른 부위라 그대로 촬영.
## 깨끗한 환자로 뽑힌 날은 언제나 다른 부위.
static func _bighead(p: Dictionary, rng: RandomNumberGenerator) -> void:
	p["bighead"] = true
	var line: String = DB.BIGHEAD_LINE % rng.randi_range(146, 152)
	p["history"].append(line)
	var head: bool = rng.randf() < DB.BIGHEAD_HEAD_CHANCE and not p.get("clean", false) and int(p.get("stage", 0)) >= DB.REFER_STAGE
	if (str(p.get("exam_anchor", "")) == "head") != head:
		var options := []
		for e in DB.EXAMS:
			if e.size() > 2 and e[2] != p["sex"]:
				continue
			if e.size() > 3 and int(p["age"]) < int(e[3]):
				continue
			if (e[1] == "head") == head:
				options.append(e)
		var ex: Array = _pick(options, rng)
		p["exam"] = ex[0]
		p["exam_anchor"] = ex[1]
	if head:
		p["coil_no"] = true
		p["contrast"] = false
		_add_reason(p, line, "head", "medical", DB.BIGHEAD_WHY)
		p["important"].append(line)


## 손으로 찍어 둔 자리(자리 이름 앞머리 → 물건)에 그 캐릭터만의 물건을 몇 개 놓음 (105번 수염 링·헤어 커프, 106번 갈비뼈 속 물건)
static func _spot_items(p: Dictionary, rng: RandomNumberGenerator, cs: Dictionary, table: Dictionary, count: Array, used: Dictionary) -> int:
	var spots := []
	for a in cs.get("accessories", []):
		for pre in table:
			var key := "%s:%s" % [table[pre]["id"], a["anchor"]]
			if str(a["anchor"]).begins_with(pre) and str(a["item"]) == str(table[pre]["id"]) and not spots.has(key):
				spots.append(key)
	_shuffle(spots, rng)
	var hn: int = mini(spots.size(), rng.randi_range(int(count[0]), int(count[1])))
	for k in hn:
		var an: String = str(spots[k]).get_slice(":", 1)
		var hi: Dictionary = {}
		for pre in table:
			if an.begins_with(pre):
				hi = table[pre]
		p["items"].append({"kind": "item", "id": hi["id"], "name": hi["name"], "anchor": an, "layer": hi["layer"],
			"destroy": hi["destroy"], "action": hi["action"], "removed": false})
		used[an] = true
	return hn


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t


static func _pick(arr: Array, rng: RandomNumberGenerator):
	return arr[rng.randi_range(0, arr.size() - 1)]


# ------------------------------------------------------------------ 외모

static func _appearance(p: Dictionary, rng: RandomNumberGenerator, char_tag := "", cast := -1) -> void:
	# 환자 그림은 캐릭터 세트(assets/characters)에서 고릅니다.
	# 캐릭터의 이름·나이·성별만 물려받고, 나머지 차트 정보는 매번 새로 뽑습니다.
	var cs := CharLib.pick(rng, cast)
	if char_tag != "" and not CharLib.get_set(char_tag).is_empty():
		cs = CharLib.get_set(char_tag)
	p["char"] = str(cs.get("tag", ""))
	var sex: String = str(cs.get("sex", "F"))
	p["sex"] = sex
	p["age"] = int(cs.get("age", 30))
	p["name"] = str(cs.get("name", "환자"))
	var by := 2026 - int(p["age"])
	p["birth"] = "%d-%02d-%02d" % [by, rng.randi_range(1, 12), rng.randi_range(1, 28)]
	# 키·몸무게는 그림 체형에서 크게 벗어나지 않는 범위에서 조금씩 다르게
	var hr: Array = cs.get("height_range", [155, 170] if sex == "F" else [165, 183])
	var h := rng.randi_range(int(hr[0]), int(hr[1]))
	p["height"] = h
	var bmi: float = float(cs.get("bmi", 20.0)) + rng.randf_range(-1.2, 1.2)
	p["weight"] = int(round(bmi * pow(h / 100.0, 2)))
	var age: int = p["age"]
	p["voice"] = (rng.randf_range(1.15, 1.5) if sex == "F" else rng.randf_range(0.7, 1.0)) * (0.9 if age > 65 else 1.0)
	if age < 13:
		p["voice"] = rng.randf_range(1.55, 1.85)


## 112번 (2026-12-13 사용자): 거죽을 한 번도 벗긴 적이 없으면 언제나 사람 모습(등에 지퍼). 한 번 벗긴 뒤로는 절반은 처음부터 외계인 모습.
## 따로 굴린 주사위라 다른 뽑기 순서는 그대로.
static func _zipper(p: Dictionary, seed_value: int) -> void:
	var zr := RandomNumberGenerator.new()
	zr.seed = hash(str(seed_value) + ":alien")
	if Game.profile.get("alien_seen", false) and zr.randf() < DB.ALIEN_AGAIN_CHANCE:
		p["alien"] = true
		p["peeled"] = true
		p["name"] = DB.ALIEN_NAME
		p["voice"] = zr.randf_range(1.7, 1.95)
		p["history"].append(DB.ALIEN_HISTORY[zr.randi_range(0, DB.ALIEN_HISTORY.size() - 1)])
	else:
		p["zipper"] = true
		p["history"].append(DB.ALIEN_HINTS[zr.randi_range(0, DB.ALIEN_HINTS.size() - 1)])


## 120번 업보 (2026-12-21 사용자): 치울 물건도 이관 사유도 없음. 촬영으로 처치하는 것만 정답 (judge_scan), 패널티·징계 없음
static func _karma(p: Dictionary, rng: RandomNumberGenerator, stage: int) -> void:
	p["karma"] = true
	p["job_gimmick"] = false
	var own := DB.char_job(str(p.get("char", "")))
	if own != "":
		p["job"] = own
	p["birth"] = "불명"
	p["voice"] = rng.randf_range(float(DB.KARMA_VOICE[0]), float(DB.KARMA_VOICE[1]))
	p["contrast"] = false
	_flavor(p, rng, DB.KARMA_HISTORY, 3, 4)
	_questionnaire(p, rng, stage)
	for q in p["quest"]:
		q[1] = "…"


## 103번 로봇: 치울 물건도 이식물도 없고, 온몸이 금속이라 진료과로 이관만 정답 (2026-12-12 사용자: "환복해도 무조건 촬영 못하도록")
static func _robot(p: Dictionary, rng: RandomNumberGenerator, stage: int) -> void:
	p["robot"] = true
	p["job_gimmick"] = false
	var own := DB.char_job(str(p.get("char", "")))
	if own != "":
		p["job"] = own
	p["birth"] = "%d-%02d-%02d" % [2026 - int(p["age"]), rng.randi_range(1, 12), rng.randi_range(1, 28)]
	p["voice"] = rng.randf_range(1.9, 2.1)
	var lines: Array = DB.ROBOT_HISTORY.duplicate()
	var first: String = str(lines.pop_front()) % [2026 - int(p["age"]), rng.randi_range(1, 9999)]
	_shuffle(lines, rng)
	p["history"] = [first, lines[0], lines[1]]
	_shuffle(p["history"], rng)
	_add_reason(p, first, "body", "robot", DB.ROBOT_WHY)
	p["important"].append(first)
	p["refer"] = true
	_questionnaire(p, rng, stage)
	if not p["quest"].is_empty():
		p["quest"][0][1] = "예 (전부)"


static func _weird(p: Dictionary, rng: RandomNumberGenerator) -> void:
	p["name"] = "???"
	p["age"] = 0
	p["sex"] = "M"
	p["birth"] = "????-??-??"
	p["job"] = "?"
	p["exam"] = "전부"
	p["exam_anchor"] = "body"
	p["weight"] = 70
	p["voice"] = 0.55
	var mixed := []
	for i in 5:
		var s: String = _pick(DB.DECOYS, rng)
		if "%d" in s:
			s = s % rng.randi_range(1990, 2025)
		var chars := s.split("")
		for k in chars.size():
			if rng.randf() < 0.3:
				chars[k] = _pick(["ㅇ", "ㄱ", "?", "_", "ㅁ", "#"], rng)
		mixed.append("".join(chars))
	p["history"] = mixed


# ------------------------------------------------------------------ 직업, 검사

static func _job(p: Dictionary, rng: RandomNumberGenerator, stage: int) -> void:
	var age: int = p["age"]
	var r := rng.randf()
	# 학생: 직업 칸에 학교. 어르신: 은퇴 위주 (나이에 안 맞는 직업이 적히지 않게)
	# 전용 대사 속 인물 설정에 맞춘 직업 (2026-12-12). 금속 직업·미끼 직업이 뽑힌 방문만 예전처럼 무작위(그때는 전용 대사를 쉼).
	var own := DB.char_job(str(p.get("char", "")))
	if own != "" and DB.is_special(str(p.get("char", ""))):
		p["job"] = own          # 특수 캐릭터(수인·요정·로봇…)는 언제나 설정 직업 그대로
		return
	if age < 19:
		p["job"] = own if own != "" else DB.school_job(age)
	elif age >= 68:
		var senior: String = _pick(DB.JOBS_SENIOR, rng)
		p["job"] = own if own != "" else senior
	elif stage >= 5 and r < 0.18 and age >= 22:
		p["job"] = _metal_job(p, rng)
		p["job_metal"] = true
		p["job_gimmick"] = true
	elif r < 0.27 and age >= 22:
		p["job"] = _pick(DB.JOBS_DECOY, rng)
		p["job_gimmick"] = true
	elif own != "":
		p["job"] = own
	else:
		var pool := []
		for j in DB.JOBS_PLAIN:
			var span: Array = DB.JOB_AGE.get(j, [20, 67])
			if age >= int(span[0]) and age <= int(span[1]):
				pool.append(j)
		p["job"] = _pick(pool, rng)


## 금속 직업 + 경력. 경력은 스무 살부터 일한 것보다 길 수 없음
static func _metal_job(p: Dictionary, rng: RandomNumberGenerator) -> String:
	var most: int = clampi(int(p["age"]) - 20, 2, 30)
	return "%s %d년" % [_pick(DB.JOBS_METAL, rng), rng.randi_range(min(3, most), most)]


static func _exam(p: Dictionary, rng: RandomNumberGenerator, stage: int) -> void:
	var options := []
	for e in DB.EXAMS:
		if e.size() > 2 and e[2] != p["sex"]:
			continue
		if e.size() > 3 and int(p["age"]) < int(e[3]):
			continue
		options.append(e)
	var e: Array = _pick(options, rng)
	p["exam"] = e[0]
	p["exam_anchor"] = e[1]
	if stage >= 6 and rng.randf() < 0.4:
		p["contrast"] = true


# ------------------------------------------------------------------ 치울 물건

## 같이 붙으면 그림이 겹치는 자리 (하나가 차지하면 나머지는 비움)
const CLASH := {"face": ["eyes", "brow"], "eyes": ["face"], "brow": ["face"]}


static func _items(p: Dictionary, rng: RandomNumberGenerator, stage: int, day: int) -> void:
	var cs := CharLib.get_set(str(p.get("char", "")))
	# 2026-12-12 사용자: 22일부터는 "무조건 3~6개" 대신 많으면 5개까지(2~5개). 25일 이후·방사선사 모드(단계 8)도 같음("당연하지").
	# 2026-12-21 사용자: 1일차(단계 0)는 "2일차에 비해 물건 개수가 적게" → 1~2개
	var counts := [[1, 2], [1, 3], [2, 4], [2, 4], [2, 5]]
	var c: Array = counts[mini(stage, counts.size() - 1)]
	var n := rng.randi_range(c[0], c[1])
	var used := {}
	var sp := DB.special(str(p.get("char", "")))
	var twin: bool = sp.get("twin", false)
	if twin:
		n = rng.randi_range(int(DB.TWIN_ITEMS[0]), int(DB.TWIN_ITEMS[1]))      # 두 사람 몫 (2026-12-12 사용자: 발찌 여러 개, 목걸이 2개 이상)
	# 틀니: 50대 이상만. 그림에도 차트에도 없고, 입이 3초마다 꾸물거립니다 (2026-12-09 사용자)
	var denture_chance: float = DB.DEBUT_DENTURE_CHANCE if p.get("debut", false) and stage == DB.DENTURE_STAGE else DB.DENTURE_CHANCE
	if stage >= DB.DENTURE_STAGE and int(p["age"]) >= DB.DENTURE_MIN_AGE and not sp.get("bone", false) and rng.randf() < denture_chance:
		p["items"].append({"kind": "item", "id": "denture", "name": "틀니", "anchor": "lip", "layer": "outer",
			"destroy": "projectile", "action": "remove", "removed": false, "hidden": true})
		used["lip"] = true
		n = max(1, n - 1)
	# 의수: 그림에 의수가 준비된 캐릭터(한쪽 팔 없음)만
	if CharLib.has_acc(cs, "prosthesis", "arm_stump") and rng.randf() < DB.PROSTHESIS_CHANCE:
		var pr: Dictionary = DB.PROSTHESIS
		p["items"].append({"kind": "item", "id": pr["id"], "name": pr["name"], "anchor": "arm_stump", "layer": pr["layer"],
			"destroy": pr["destroy"], "action": pr["action"], "removed": false})
		used["arm_stump"] = true
		n = max(1, n - 1)
	# 지팡이: 지팡이 그림이 있는 캐릭터(86번)만. 안 들고 오면 처음부터 지팡이 없는 그림 세트
	var cane_ok := {}
	if cs.has("cane_free"):
		if CharLib.has_acc(cs, "cane", "cane") and rng.randf() < DB.CANE_CHANCE:
			var cn: Dictionary = DB.CANE
			p["items"].append({"kind": "item", "id": cn["id"], "name": cn["name"], "anchor": "cane", "layer": cn["layer"],
				"destroy": cn["destroy"], "action": cn["action"], "removed": false})
			used["cane"] = true
			n = max(1, n - 1)
			# 지팡이를 치우면 그림이 통째로 바뀌므로, 두 벌에서 같은 자리에 놓이는 물건만
			for k in cs.get("cane_ok", []):
				cane_ok[k] = true
		else:
			p["cane_off"] = true
			cs = CharLib.set_for(p)
	# 목걸이(금속 버클 목줄): 목걸이 그림이 있는 캐릭터(101번)만. 안 하고 오면 처음부터 목걸이 없는 그림 세트 (2026-12-12 사용자)
	if cs.has("collar_free"):
		if CharLib.has_acc(cs, "collar", "collar") and rng.randf() < DB.COLLAR_CHANCE:
			var cl: Dictionary = DB.COLLAR
			p["items"].append({"kind": "item", "id": cl["id"], "name": cl["name"], "anchor": "collar", "layer": cl["layer"],
				"destroy": cl["destroy"], "action": cl["action"], "removed": false})
			used["collar"] = true
			n = max(1, n - 1)
			# 목걸이를 빼면 그림이 통째로 바뀌므로 두 벌에서 같은 자리인 물건만, 목 자리 물건은 빼고
			for k in cs.get("collar_ok", []):
				cane_ok[k] = true
		else:
			p["collar_off"] = true
			cs = CharLib.set_for(p)
	# 105번: 수염·머리카락에 숨은 금속 링 (자리 이름 beard_N / lock_N, tools/accessories.py). 올 때마다 몇 개씩
	if sp.get("hair", false):
		var hn := _spot_items(p, rng, cs, DB.HAIR_ITEMS, DB.HAIR_ITEMS_N, used)
		n = hn + clampi(n - hn + 1, 0, 3)
	# 106번 해골: 갈비뼈 안에 넣고 다니는 동전·열쇠·휴대폰 (자리 이름 rib*_N, 돋보기 전용). 그 밖의 물건은 많아야 둘
	if sp.get("bone", false):
		var bn := _spot_items(p, rng, cs, DB.BONE_ITEMS, DB.BONE_ITEMS_N, used)
		n = bn + clampi(n - bn, 0, 2)
	# 116번 닌자: 통나무에 박힌 수리검·쿠나이뿐 (자리 이름 shuri_N / kunai_N). 통나무로 바뀐 뒤(환복 뒤)에만 보임
	if sp.get("ninja", false):
		var before: int = p["items"].size()
		_spot_items(p, rng, cs, DB.NINJA_ITEMS, DB.NINJA_ITEMS_N, used)
		for k in range(before, p["items"].size()):
			p["items"][k]["gown_only"] = true
		return
	# 117번 뱀: 꼬리에 찬 금 띠 (자리 이름 tail_N). 그 밖의 물건은 많아야 둘
	if sp.get("snake", false):
		var tn := _spot_items(p, rng, cs, DB.SNAKE_ITEMS, DB.SNAKE_ITEMS_N, used)
		n = tn + clampi(n - tn, 0, 2)
	# 118번 슬라임: 몸속에 떠 있는 동전·열쇠·옷핀 (자리 이름 slcoin_N / slkey_N / slpin_N). 그 밖의 물건은 많아야 둘
	if sp.get("slime", false):
		var sn := _spot_items(p, rng, cs, DB.SLIME_ITEMS, DB.SLIME_ITEMS_N, used)
		n = sn + clampi(n - sn, 0, 2)
	# 107번: 빨간 컬러 렌즈 (돋보기로 얼굴을 비춰야 보임). 자석 속눈썹과는 같이 안 나옴
	if sp.get("redeye", false) and CharLib.has_acc(cs, str(DB.COLORLENS["id"]), "clens"):
		var cl2: Dictionary = DB.COLORLENS
		p["items"].append({"kind": "item", "id": cl2["id"], "name": cl2["name"], "anchor": "clens", "layer": cl2["layer"],
			"destroy": cl2["destroy"], "action": cl2["action"], "removed": false})
		used["clens"] = true
		used["eyes"] = true
		n = maxi(2, n)
	# 109번: 털 위에 붙이고 온 패치 (자리 이름 fur*_N). 떼면 왁싱. 그 밖의 물건은 평소대로 조금
	if sp.get("fur", false):
		var fn := _spot_items(p, rng, cs, DB.FUR_ITEMS, DB.FUR_ITEMS_N, used)
		n = fn + clampi(n - fn, 0, 3)
	# 110번: 언제나 자석 속눈썹, 손에는 마그네틱 네일(한 손이나 양손). 처음 누르면 한 번 버팀 (work_screen)
	if sp.get("fussy", false):
		var fussy_n := 0
		for fid in DB.FUSSY_IDS:
			var src: Dictionary = {}
			for it0 in DB.ITEMS:
				if str(it0["id"]) == fid:
					src = it0
			var spots: Array = (src.get("anchors", []) as Array).duplicate()
			if fid == "magnail" and spots.size() > 1 and rng.randf() < 0.5:
				_shuffle(spots, rng)
				spots.resize(1)
			for an in spots:
				if used.has(an) or not CharLib.has_acc(cs, fid, str(an)):
					continue
				p["items"].append({"kind": "item", "id": fid, "name": src["name"], "anchor": an, "layer": src["layer"],
					"destroy": src["destroy"], "action": src["action"], "removed": false})
				used[an] = true
				for other in CLASH.get(str(an), []):
					used[other] = true
				fussy_n += 1
			used["id_" + fid] = true
		n = fussy_n + clampi(n - fussy_n, 0, 3)
	var pool := []
	for it in DB.ITEMS:
		if int(it["stage"]) <= stage and int(p["age"]) >= int(it.get("min_age", 0)):
			pool.append(it)
			# 그 단계가 열린 첫날: 오늘 새로 열린 물건이 더 자주 (검사복 속 물건은 한 번 더: 돋보기를 써 볼 일이 생기게)
			if p.get("debut", false) and int(it["stage"]) == stage and stage > 0:
				for k in DB.DEBUT_ITEM_BOOST * (DB.DEBUT_UNDER_BOOST if str(it["layer"]) == "under" else 1) - 1:
					pool.append(it)
			if p["sex"] == "F":
				for k in int(it.get("female_boost", 1)) - 1:
					pool.append(it)
			if twin and str(it["id"]) in DB.TWIN_BOOST:
				for k in DB.TWIN_BOOST_N - 1:
					pool.append(it)
	# 1일차: 검사복 속 물건이 하나 (DB.DAY1_HIDDEN_CHANCE). 물건 수 n 은 그대로라 보이는 물건 한 자리를 대신함
	if stage == 0 and p.get("debut", false) and rng.randf() < DB.DAY1_HIDDEN_CHANCE:
		var hid := []
		for it in DB.ITEMS:
			if str(it["layer"]) != "under" or int(it["stage"]) > DB.DAY1_HIDDEN_STAGE or int(p["age"]) < int(it.get("min_age", 0)):
				continue
			if used.has("id_" + str(it["id"])):
				continue
			for an in it["anchors"]:
				if not used.has(an) and CharLib.has_acc(cs, it["id"], an) and (cane_ok.is_empty() or cane_ok.has("%s:%s" % [it["id"], an])):
					hid.append([it, an])
		if not hid.is_empty():
			var h: Array = _pick(hid, rng)
			var hit: Dictionary = h[0]
			used[h[1]] = true
			for other in CLASH.get(str(h[1]), []):
				used[other] = true
			used["id_" + str(hit["id"])] = true
			p["items"].append({"kind": "item", "id": hit["id"], "name": hit["name"], "anchor": h[1],
				"layer": hit["layer"], "destroy": hit["destroy"], "action": hit["action"], "removed": false,
				"gown_only": hit.get("gown_only", false)})
	var tries := 0
	while p["items"].size() < n and tries < (240 if twin else 80):
		tries += 1
		var it: Dictionary = _pick(pool, rng)
		var anchors: Array = it["anchors"]
		var anchor: String = _pick(anchors, rng)
		# 샴쌍둥이: 둘째 몸의 자리는 이름 뒤에 _b. 같은 물건도 사람마다 하나씩, 발찌는 발목마다 몇 개든
		var idk: String = "id_" + str(it["id"])
		var who := ""
		if twin:
			if rng.randf() < 0.5:
				who = "_b"
			anchor += who
			idk += who
			if str(it["id"]).begins_with("anklet"):
				idk = "id_free_" + anchor
		if used.has(anchor) or used.has(idk):
			continue
		if p["sex"] == "M" and it.has("male_rate") and rng.randf() > float(it["male_rate"]):
			continue
		# 이 캐릭터 그림에 맞춰 만들어 둔 액세서리만 (tools/prep_character.py)
		if not CharLib.has_acc(cs, it["id"], anchor):
			continue
		# 수염·머리카락 속이라 돋보기로만 보이는 물건은 숨은 물건이 열리는 단계(3일차)부터
		if stage < DB.LENS_ONLY_STAGE and CharLib.lens_only(cs, it["id"], anchor):
			continue
		if not cane_ok.is_empty() and not cane_ok.has("%s:%s" % [it["id"], anchor]):
			continue
		used[anchor] = true
		for other in CLASH.get(anchor.trim_suffix(who) if who != "" else anchor, []):
			used[other + who] = true
		used[idk] = true
		p["items"].append({"kind": "item", "id": it["id"], "name": it["name"], "anchor": anchor,
			"layer": it["layer"], "destroy": it["destroy"], "action": it["action"], "removed": false,
			"gown_only": it.get("gown_only", false)})
	# 브래지어는 아예 나오지 않음 (확정, 고증)
	# 겹쳐 입기: 기능만 남겨 두고 꺼 둠. 신체+검사복 합성 그림을 받으면 DB.LAYERED_ENABLED 를 켭니다 (2026-12-09 사용자)
	if DB.LAYERED_ENABLED:
		var lc := DB.layered_chance(day) if day <= 31 else 0.35
		if rng.randf() < lc:
			var l: Dictionary = _pick(DB.LAYERED, rng)
			p["items"].append({"kind": "layered", "id": l["id"], "name": l["name"], "anchor": "chest" if l["top"] else "thigh",
				"layer": "under", "shape": "layered", "color": l["color"], "destroy": "burn", "action": "remove",
				"removed": false, "top": l["top"], "sleeve": l.get("sleeve", ""), "leg": l.get("leg", ""), "protrude": l["protrude"]})


# ------------------------------------------------------------------ 협진 사유와 위험

static func _add_reason(p: Dictionary, text: String, anchor: String, destroy: String, why: String) -> void:
	p["reasons"].append({"text": text, "anchor": anchor, "destroy": destroy, "why": why})


const NOW_YEAR := 2026

## 그 일을 겪은 연도. span = 그때 나이 [최소, 최대]. 태어나기 전이나 올해 이후는 나오지 않음.
## 맞는 해가 없으면 -1.
static func _year(p: Dictionary, rng: RandomNumberGenerator, span: Array = [3, 99]) -> int:
	var by: int = NOW_YEAR - int(p["age"])
	var lo: int = max(1988, by + int(span[0]))
	var hi: int = min(NOW_YEAR - 1, by + int(span[1]))
	if lo > hi:
		return -1
	return rng.randi_range(lo, hi)


## 이 환자 나이에 있을 수 있는 이식물·사고인지
static func _fits_age(p: Dictionary, imp: Dictionary) -> bool:
	# 117번: 다리가 없어 무릎·고관절·다리 파편 이력은 없음
	if p.get("snake", false) and str(imp.get("anchor", "")) in DB.SNAKE_NO_ANCHORS:
		return false
	return _year(p, RandomNumberGenerator.new(), imp.get("age", [3, 99])) >= 0


static func _implant_line(p: Dictionary, imp: Dictionary, rng: RandomNumberGenerator) -> String:
	var line: String = imp["line"]
	var y := _year(p, rng, imp.get("age", [3, 99]))
	if line.count("%") >= 2:
		return line % [y, SIDES["r" if rng.randf() < 0.5 else "l"]]
	return line % y


static func _risks(p: Dictionary, rng: RandomNumberGenerator, stage: int) -> void:
	if stage < DB.REFER_STAGE:
		return
	# 마이크로칩 캐릭터(101번)는 다른 이식물·사고 이력 대신 언제나 칩 확인이 숙제 (2026-12-12 사용자)
	if stage >= DB.VENDOR_STAGE and str(p.get("char", "")).get_slice("_", 0) in DB.MICROCHIP_CHARS:
		_add_microchip(p, rng)
		return
	var refer_chance: float = DB.REFER_CHANCE[clampi(stage, 0, DB.REFER_CHANCE.size() - 1)]
	if p.get("vip", false):
		refer_chance = DB.VIP_REFER_CHANCE      # 원장의 VIP: 찍으라고 재촉받지만 이관이 정답인 경우가 많음
	var wants_refer := rng.randf() < refer_chance
	if wants_refer:
		var cats := ["passive"]
		if stage >= 4:
			cats.append_array(["active", "active"])
		if stage >= 5:
			cats.append_array(["foreign", "foreign"])
		if stage >= 6:
			cats.append_array(["condition", "condition"])
		if stage >= DB.FAKE_STAGE:
			cats.append_array(["fake", "fake"])
		if stage >= DB.TESLA_STAGE:
			cats.append_array(["tesla", "tesla", "recent", "recent"])
			if maint:
				cats.append_array(["tesla", "tesla", "tesla", "tesla"])     # 장비 점검 날은 "3T 장비에서만" 카드가 주인공
		# 그 단계가 열린 첫날: 오늘 새로 배운 이관 사유가 절반 넘게 나오도록 그 종류를 지금 목록 길이만큼 더 넣음
		if p.get("debut", false) and DB.DEBUT_CATS.has(stage):
			var fresh: Array = DB.DEBUT_CATS[stage]
			var base_n := cats.size()
			for k in int(ceil(float(base_n) * DB.DEBUT_REFER_SHARE / fresh.size())):
				cats.append_array(fresh)
		var cat: String = _pick(cats, rng)
		if cat == "tesla" and machine_t < 2.9:
			# 1.5T 장비인 날: "1.5T 까지" 카드는 괜찮음. "3T 장비에서만" 카드가 나오는 날이면 그게 함정, 아니면 대기 기간 함정
			cat = "tesla_low" if three_t_only else "recent"
		if not _has_kind(p, cat):
			cat = "passive"
		match cat:
			"passive":
				_add_passive(p, rng, stage, true)
			"active":
				_add_active(p, rng)
			"foreign":
				_add_foreign(p, rng)
			"condition":
				_add_condition(p, rng, true)
			"fake":
				_add_passive(p, rng, stage, false, true)
			"tesla", "tesla_low", "recent":
				_add_passive(p, rng, stage, false, false, cat)
	# 무해한 이식물 (정상 카드) 미끼. 과잉 거절 함정(단계 TESLA_STAGE~)과 종합 시험(EXAM_STAGE~)에서는 더 자주:
	# 금속이지만 찍어도 되는 환자가 많아야 "겁나면 다 이관"이 손해가 됨 (2026-12-14 사용자)
	var bait := 0.3
	if stage >= DB.EXAM_STAGE:
		bait = DB.EXAM_BAIT
	elif stage >= DB.TESLA_STAGE:
		bait = DB.TRAP_BAIT
	if rng.randf() < bait:
		_add_passive(p, rng, stage, false)
	if stage >= DB.EXAM_STAGE and rng.randf() < DB.EXAM_BAIT_2:
		_add_passive(p, rng, stage, false)
	if stage >= 6 and rng.randf() < (DB.EXAM_COND_BAIT if stage >= DB.EXAM_STAGE else 0.45):
		_add_condition(p, rng, false)


static func _has_kind(p: Dictionary, kind: String) -> bool:
	if kind == "recent":
		# 시술 후 대기 기간이 있는 이식물(스텐트·판막·필터)을 넣을 수 있는 나이·성별인지
		for imp in DB.IMPLANTS:
			if imp.get("wait", false) and _fits_age(p, imp) and not _has_device(p, str(imp["name"])):
				return true
		return false
	if not kind in ["active", "foreign"]:
		return true
	for imp in DB.IMPLANTS:
		if imp["kind"] == kind and _fits_age(p, imp):
			return true
	return false


## 이미 이 기기의 카드가 있는지 (같은 이식물이 두 번 적히지 않게)
static func _has_device(p: Dictionary, device: String) -> bool:
	for c in p["cards"]:
		if str(c.get("device", "")) == device:
			return true
	return false


static func _passive_pool(p: Dictionary, stage: int) -> Array:
	var out := []
	for imp in DB.IMPLANTS:
		if imp["kind"] != "passive" or int(imp["stage"]) > stage:
			continue
		if imp.has("sex") and imp["sex"] != p["sex"]:
			continue
		if not _fits_age(p, imp):
			continue
		out.append(imp)
	return out


## trap: "tesla" = 카드 조건이 1.5T 까지인데 오늘 장비가 3T → 이관 / "recent" = 시술한 지 6주가 안 됨 → 이관 (둘 다 단계 DB.TESLA_STAGE 부터)
static func _add_passive(p: Dictionary, rng: RandomNumberGenerator, stage: int, refer: bool, fake := false, trap := "") -> void:
	var pool := _passive_pool(p, stage).filter(func(i): return not _has_device(p, str(i["name"])))
	var safe_pool := []
	for imp in pool:
		if not imp.get("refer", false) and not imp.has("force_label"):
			safe_pool.append(imp)
	if trap == "recent":
		safe_pool = safe_pool.filter(func(i): return i.get("wait", false))
	if pool.is_empty() or (not refer and safe_pool.is_empty()):
		return
	var imp: Dictionary
	if refer:
		imp = _pick(pool, rng)
	else:
		imp = _pick(safe_pool, rng)
	var line := _implant_line(p, imp, rng)
	# 시술 후 대기 기간 (단계 TESLA_STAGE~): 스텐트·판막·필터는 자리 잡는 6주 동안 촬영을 미룸 [게임 단순화].
	# 최근에 시술한 환자는 연도 대신 날짜가 적힘. 6주가 안 됐으면 이관, 지났으면 촬영 (미끼)
	var ago := -1
	if stage >= DB.TESLA_STAGE and imp.get("wait", false) and not refer and not fake:
		if trap == "recent":
			ago = rng.randi_range(4, DB.WAIT_DAYS - 3)
		elif rng.randf() < DB.RECENT_OK_CHANCE:
			ago = rng.randi_range(DB.WAIT_DAYS + 2, DB.WAIT_DAYS + 80)
	if ago >= 0:
		line = str(imp["line"]).replace("%d년", DB.date_of(int(p["day"]), ago))
	var model := ""
	if imp.get("model", "") != "":
		model = imp["model"] % rng.randi_range(1, 9) if "%d" in imp["model"] else imp["model"]
	if stage >= DB.FAKE_STAGE and model != "":
		line = "%s / 모델 %s" % [line, model]
	p["history"].append(line)
	var label := "MR Conditional" if rng.randf() < 0.82 else "MR Safe"
	if trap != "":
		label = "MR Conditional"
	var has_card: bool = imp.get("card", false)
	if refer and not fake:
		if imp.has("force_label"):
			label = imp["force_label"]
		elif imp.get("refer", false):
			pass
		else:
			# Unsafe 또는 카드 없음
			if rng.randf() < 0.5:
				label = "MR Unsafe"
			else:
				has_card = false
	if imp.get("refer", false):
		has_card = false
	# 장비회사가 콜에서 이 이식물을 이름으로 언급 (첫 번째 수동 이식물 기준)
	if str(p.get("vendor_ctx", "none")) != "passive" and _vrank(p, "passive"):
		p["vendor_dev"] = imp["name"]
		p["vendor_dev_id"] = imp["id"]
		p["vendor_card"] = has_card
	_vctx(p, "passive")
	var card := {}
	if has_card:
		card = {"holder": p["name"], "birth": p["birth"], "device": imp["name"], "model": model, "label": label,
			"issued": "%d-%02d" % [rng.randi_range(max(2005, NOW_YEAR - int(p["age"]) + 1), 2025), rng.randi_range(1, 12)], "flaw": ""}
		if ago >= 0:
			card["issued"] = DB.date_of(int(p["day"]), ago).substr(0, 7)
		if stage >= DB.TESLA_STAGE and label == "MR Conditional":
			# 카드 조건: 몇 T 장비까지 되는지. 오늘 장비보다 낮으면 못 찍음 (trap "tesla" 만 일부러 낮게)
			var ok_fields: Array = ["3T"] if machine_t >= 2.9 else ["1.5T", "3T"]
			if three_t_only and machine_t >= 2.9:
				ok_fields = ["3T", "3T", DB.FIELD_3T_ONLY]      # 3T 인 날 "3T 장비에서만" 카드는 찍어도 됨 (미끼)
			card["field"] = "1.5T" if trap == "tesla" else str(_pick(ok_fields, rng))
			if trap == "tesla_low":
				card["field"] = DB.FIELD_3T_ONLY
			if imp.get("wait", false):
				card["wait"] = DB.WAIT_WEEKS
			if trap != "":
				card["cond_fail"] = true
		if fake:
			var flaws := ["name", "birth", "model", "ai", "cat"]
			if model == "":
				flaws.erase("model")
			var f: String = _pick(flaws, rng)
			card["flaw"] = f
			match f:
				"name":
					card["holder"] = _pick(DB.SURNAMES, rng) + _pick(DB.GIVEN_F if p["sex"] == "F" else DB.GIVEN_M, rng)
					if card["holder"] == p["name"]:
						card["holder"] = p["name"].substr(0, 1) + "민수"
				"birth":
					var b: String = p["birth"]
					card["birth"] = str(int(b.substr(0, 4)) + rng.randi_range(1, 9)) + b.substr(4)
				"model":
					card["model"] = model.substr(0, model.length() - 1) + str((int(model.right(1)) % 9) + 1)
				"ai":
					card["watermark"] = "AI-GENERATED"
				"cat":
					card["photo"] = "cat"
		p["cards"].append(card)
	else:
		p["card_note"] = "제출된 이식물 카드 없음"
	var invalid := has_card and fake
	var needs := refer or invalid or trap != ""
	if has_card and label in ["MR Unsafe", "확인 불가"]:
		needs = true
	if needs:
		var why := "카드 없음"
		if trap == "tesla":
			why = DB.TESLA_WHY
		elif trap == "tesla_low":
			why = DB.TESLA_LOW_WHY
		elif trap == "recent":
			why = DB.RECENT_WHY
		elif invalid:
			why = "카드 무효 (서류 불일치)"
		elif has_card:
			why = "카드 %s" % label
		elif imp.get("refer", false):
			why = "기록 없는 금속"
		_add_reason(p, line, imp["anchor"], "projectile", why)
		p["important"].append(line)


static func _add_active(p: Dictionary, rng: RandomNumberGenerator) -> void:
	var pool := []
	for imp in DB.IMPLANTS:
		if imp["kind"] == "active" and _fits_age(p, imp):
			pool.append(imp)
	var imp: Dictionary = _pick(pool, rng)
	var line := _implant_line(p, imp, rng)
	p["history"].append(line)
	# 카드가 MR Conditional 인 전기 이식기기 = 장비회사 콜 대상 (2026-12-10 사용자).
	# 직원이 된다고 하면 촬영이 정답, 안 된다고 하면 이관이 정답. 구형(MR Unsafe)·카드 없음은 콜 없이 이관.
	var label := "MR Conditional"
	if imp.get("card", false) and rng.randf() < DB.LEGACY_UNSAFE_CHANCE:
		label = "MR Unsafe"
	if imp.get("card", false):
		var model: String = imp["model"] % rng.randi_range(1, 9) if "%d" in imp["model"] else imp["model"]
		p["cards"].append({"holder": p["name"], "birth": p["birth"], "device": imp["name"], "model": model,
			"label": label, "issued": "%d-%02d" % [rng.randi_range(max(2010, NOW_YEAR - int(p["age"]) + 1), 2025), rng.randi_range(1, 12)], "flaw": ""})
	p["important"].append(line)
	if imp.get("card", false) and label == "MR Conditional" and DB.VENDOR_LINES.has(imp["id"]):
		var ok := rng.randf() < DB.VENDOR_OK_CHANCE
		var lines: Array = []
		for l in DB.VENDOR_LINES[imp["id"]]["ok" if ok else "no"]:
			# "[머리 말고]" = 머리 MRI 가 아닐 때만 맞는 말 (2026-12-10 사용자: 장비회사 대답이 상황과 안 맞음)
			var t := str(l)
			if t.ends_with("[머리 말고]"):
				if str(p.get("exam_anchor", "")) == "head":
					continue
				t = t.trim_suffix(" [머리 말고]")
			lines.append(t)
		p["vendor"] = {"need": true, "ok": ok, "called": false, "device": imp["name"], "say": _pick(lines, rng)}
		if not ok:
			_add_reason(p, line, imp["anchor"], "explode", "장비회사 확인: 촬영 불가")
		return
	_vctx(p, "unsafe" if imp.get("card", false) else "leads")
	_add_reason(p, line, imp["anchor"], "explode", "전기 이식기기")


## 반려동물 마이크로칩: 카드는 언제나 MR Conditional → 장비회사 콜. 칩 옆(경추) 검사면 불가(이관), 떨어진 부위면 가능(촬영).
## 답이 반반 나오도록 검사 부위를 답에 맞춰 다시 고름.
static func _add_microchip(p: Dictionary, rng: RandomNumberGenerator) -> void:
	var imp: Dictionary = DB.MICROCHIP
	var line := _implant_line(p, imp, rng)
	p["history"].append(line)
	p["important"].append(line)
	p["cards"].append({"holder": p["name"], "birth": p["birth"], "device": imp["name"], "model": imp["model"],
		"label": "MR Conditional", "issued": "%s-%02d" % [line.substr(0, 4), rng.randi_range(1, 12)], "flaw": ""})
	var ok := rng.randf() < DB.VENDOR_OK_CHANCE
	if (str(p.get("exam_anchor", "")) in DB.MICROCHIP_NEAR) == ok:
		var options := []
		for e in DB.EXAMS:
			if e.size() > 2 and e[2] != p["sex"]:
				continue
			if e.size() > 3 and int(p["age"]) < int(e[3]):
				continue
			if (e[1] in DB.MICROCHIP_NEAR) != ok:
				options.append(e)
		var ex: Array = _pick(options, rng)
		p["exam"] = ex[0]
		p["exam_anchor"] = ex[1]
	p["vendor"] = {"need": true, "ok": ok, "called": false, "device": imp["name"], "say": _pick(DB.MICROCHIP_LINES["ok" if ok else "no"], rng)}
	if not ok:
		_add_reason(p, line, imp["anchor"], "medical", DB.MICROCHIP_WHY)


static func _vrank(p: Dictionary, k: String) -> bool:
	var rank := {"none": 0, "foreign": 1, "passive": 2, "leads": 3, "unsafe": 3}
	return int(rank.get(k, 0)) > int(rank.get(str(p.get("vendor_ctx", "none")), 0))


## 콜이 필요 없는 환자에게 장비회사가 할 말의 상황 (전기기기 > 이식물 > 파편 순으로 우선)
static func _vctx(p: Dictionary, k: String) -> void:
	var rank := {"none": 0, "foreign": 1, "passive": 2, "leads": 3, "unsafe": 3}
	if int(rank.get(k, 0)) > int(rank.get(str(p.get("vendor_ctx", "none")), 0)):
		p["vendor_ctx"] = k


static func _add_foreign(p: Dictionary, rng: RandomNumberGenerator) -> void:
	_vctx(p, "foreign")
	var pool := []
	for imp in DB.IMPLANTS:
		if imp["kind"] == "foreign" and _fits_age(p, imp):
			pool.append(imp)
	var imp: Dictionary = _pick(pool, rng)
	var line := _implant_line(p, imp, rng)
	if imp["id"] == "eyemetal":
		p["job"] = _metal_job(p, rng)
		p["job_gimmick"] = true
		p["job_metal"] = true
	p["history"].append(line)
	_add_reason(p, line, imp["anchor"], "projectile", "몸속 금속 파편")
	p["important"].append(line)
	p["foreign_id"] = imp["id"]


# ------------------------------------------------------------------ 엑스레이 열람 모니터 (2026-12-14 사용자)

## 이 환자의 엑스레이: p["xray"] = {"part": 부위, "dots": [[x, y, 모양], …]} (칸 좌표, DB.XRAY_SHAPES).
## 사용자 결정 "사진이 정답을 가름": 과거력은 의심만, 정답은 사진.
##  - 파편 이력으로 이관이 정답인 환자: 사진에 하얀 점
##  - 가끔(DB.XRAY_CLEAR_CHANCE) 파편 이력은 있는데 사진이 깨끗한 환자: 이유가 안 생기므로 촬영이 정답
##  - 금속 직업인데 이력이 없는 환자 가운데 일부(DB.XRAY_HIDDEN_CHANCE): 사진에만 눈 파편 → 이관이 정답
## 따로 굴린 주사위라 다른 뽑기 순서는 그대로입니다.
static func _xray(p: Dictionary, seed_value: int, stage: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(seed_value) + ":xray")
	var roll_hidden := rng.randf()
	var roll_clear := rng.randf()
	var fid := str(p.get("foreign_id", ""))
	var real := fid != ""
	var sp := DB.special(str(p.get("char", "")))
	# 새 숙제를 얹어도 되는 환자만: 깨끗한 환자·해골·다른 숙제(장비회사 확인, 머리 코일, 거죽)가 있는 환자는 그대로 둠
	var plain: bool = stage >= DB.XRAY_STAGE and not p.get("clean", false) and not sp.get("bone", false) \
		and not p.get("coil_no", false) and not p.get("alien", false) and not p.get("zipper", false) \
		and not (p.get("vendor", {}) as Dictionary).get("need", false)
	if plain and not real:
		if p.get("job_metal", false) and p["reasons"].is_empty() and roll_hidden < DB.XRAY_HIDDEN_CHANCE:
			# 과거력에는 없고 사진에만 있는 눈 속 파편
			fid = "eyemetal"
			real = true
			p["xray_hidden"] = true
			p["foreign_id"] = fid
			_add_reason(p, DB.XRAY_HIDDEN_TEXT, "eyes", "projectile", "몸속 금속 파편")
			# 장비회사에 전화해도 파편 이야기는 나오지 않음 (사진을 봐야만 알 수 있게)
		elif roll_clear < (DB.EXAM_XRAY_CLEAR if stage >= DB.EXAM_STAGE else DB.XRAY_CLEAR_CHANCE):
			# 파편 이력은 적혀 있지만 사진은 깨끗함 (다 빠졌거나 처음부터 남지 않음)
			var pool := []
			for imp in DB.IMPLANTS:
				if imp["kind"] == "foreign" and _fits_age(p, imp) and not (imp["id"] == "eyemetal" and DB.is_special(str(p.get("char", "")))):
					pool.append(imp)
			if not pool.is_empty():
				var imp: Dictionary = _pick(pool, rng)
				fid = imp["id"]
				p["history"].append(_implant_line(p, imp, rng))
				p["xray_clear"] = true
				p["foreign_id"] = fid
				_vctx(p, "foreign")
				if fid == "eyemetal":
					p["job"] = _metal_job(p, rng)
					p["job_gimmick"] = true
					p["job_metal"] = true
	var part := ""
	if fid != "":
		for imp in DB.IMPLANTS:
			if imp["id"] == fid:
				part = str(DB.XRAY_PARTS.get(imp["anchor"], ""))
	if part == "":
		# 의심할 것이 없는 환자의 사진: 금속 직업이면 눈, 아니면 아무 부위나
		var parts: Array = DB.XRAY_LABEL.keys()
		part = "eyes" if p.get("job_metal", false) else str(parts[rng.randi_range(0, parts.size() - 1)])
		if part == "thigh" and p.get("snake", false):
			part = "back"        # 117번은 허벅지가 없음
	var dots := []
	if real:
		dots = _xray_dots(part, fid, rng)
	p["xray"] = {"part": part, "dots": dots}
	# 사진을 꼭 봐야 하는 환자: 파편 이력이 적혀 있거나 금속 직업 (DB.XRAY_SKIP_PENALTY 가 켜져 있을 때 확인 누락을 따짐)
	p["xray_need"] = stage >= DB.XRAY_STAGE and (fid != "" or bool(p.get("job_metal", false)))


## 파편 점들: 한 자리를 골라 그 둘레에 사고 종류만큼 흩뿌림. 서로 겹치지 않게
static func _xray_dots(part: String, fid: String, rng: RandomNumberGenerator) -> Array:
	var spec: Dictionary = DB.XRAY_DOTS.get(fid, DB.XRAY_DOTS["army"])
	var zones: Array = DB.XRAY_ZONES[part]
	var zone: Rect2 = zones[rng.randi_range(0, zones.size() - 1)]
	var n := rng.randi_range(int(spec["n"][0]), int(spec["n"][1]))
	var spread := float(spec["spread"])
	var c := Vector2(rng.randf_range(zone.position.x, zone.end.x), rng.randf_range(zone.position.y, zone.end.y))
	var out := []
	var tries := 0
	while out.size() < n and tries < 80:
		tries += 1
		var q := c + Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))
		var x := int(clampf(q.x, zone.position.x, zone.end.x - 3.0))
		var y := int(clampf(q.y, zone.position.y, zone.end.y - 3.0))
		var clash := false
		for d in out:
			if absi(int(d[0]) - x) < 4 and absi(int(d[1]) - y) < 4:
				clash = true
		if clash:
			continue
		var shapes: Array = spec["shapes"]
		out.append([x, y, int(shapes[rng.randi_range(0, shapes.size() - 1)])])
	return out


static func _add_condition(p: Dictionary, rng: RandomNumberGenerator, refer: bool) -> void:
	var opts := ["egfr", "dialysis", "anaphylaxis", "claustro"]
	if p["sex"] == "F" and int(p["age"]) >= 19 and int(p["age"]) < 50:
		opts.append_array(["pregnant", "preg_unknown"])
	var c: String = _pick(opts, rng)
	match c:
		"egfr", "dialysis", "anaphylaxis":
			if refer:
				p["contrast"] = true
			if c == "egfr":
				var v := rng.randi_range(12, 28) if (refer or rng.randf() < 0.5) else rng.randi_range(32, 58)
				p["labs"] = {"egfr": v}
				if refer and v < 30:
					_add_reason(p, "eGFR %d" % v, "belly", "medical", "조영 + 신장 기능 저하")
					p["important"].append("eGFR")
			elif c == "dialysis":
				var line := "만성 신부전, 주 3회 투석 중"
				p["history"].append(line)
				p["labs"] = {"egfr": rng.randi_range(6, 14)}
				if p["contrast"]:
					_add_reason(p, line, "belly", "medical", "조영 + 투석")
					p["important"].append(line)
			else:
				var line := "%d년 조영제 주사 후 아나필락시스 (응급실)" % _year(p, rng)
				if not refer and not p["contrast"]:
					p["history"].append(line)
				elif refer:
					p["history"].append(line)
					_add_reason(p, line, "chest", "medical", "조영제 중증 알레르기")
					p["important"].append(line)
				else:
					p["history"].append("조영제 두드러기 (경미), 전처치 완료")
		"pregnant":
			var weeks := rng.randi_range(6, 30)
			var line := "임신 %d주" % weeks
			if refer:
				p["history"].append(line)
				_add_reason(p, line, "belly", "medical", "임신")
				p["important"].append(line)
				p["preg"] = "yes"
			else:
				p["history"].append("출산 후 수유 중")
				p["preg"] = "no"
		"preg_unknown":
			if refer:
				p["preg"] = "unknown"
				_add_reason(p, "임신 가능성: 모름", "belly", "medical", "임신 가능성 모름")
				p["important"].append("임신")
			else:
				p["preg"] = "no"
		"claustro":
			if refer:
				var line := "심한 폐소공포증, 진정 필요 (이전 검사 중단)"
				p["history"].append(line)
				_add_reason(p, line, "head", "medical", "심한 폐소공포")
				p["important"].append(line)
				p["claustro"] = true
			else:
				p["history"].append("가벼운 폐소공포, 눈가리개 요청")


# ------------------------------------------------------------------ 미끼 과거력, 문진표

static func _decoys(p: Dictionary, rng: RandomNumberGenerator, stage: int) -> void:
	var n := rng.randi_range(0, 2)
	if stage >= 5:
		n = rng.randi_range(2, 4)
	elif stage >= 3:
		n = rng.randi_range(1, 3)
	var added := 0
	var tries := 0
	while added < n and tries < 40:
		tries += 1
		var s: String = _pick(DB.DECOYS, rng)
		# 나이·성별에 안 맞는 과거력은 건너뜀 (8살의 제왕절개, 남성의 제왕절개 등)
		var span: Array = [3, 99]
		var skip := false
		for key in DB.DECOY_AGE:
			if key in s:
				span = DB.DECOY_AGE[key]
		for key in DB.DECOY_SEX:
			if key in s and DB.DECOY_SEX[key] != p["sex"]:
				skip = true
		if p.get("snake", false):
			for w in DB.SNAKE_NO_WORDS:
				if w in s:
					skip = true      # 117번: 다리가 없음
		if skip:
			continue
		if "%d" in s:
			var y := _year(p, rng, span)
			if y < 0:
				continue
			s = s % y
		elif int(p["age"]) < int(span[0]) or int(p["age"]) > int(span[1]):
			continue
		if not s in p["history"]:
			p["history"].append(s)
			added += 1
	if p["history"].is_empty():
		p["history"].append("특이사항 없음")


static func _questionnaire(p: Dictionary, rng: RandomNumberGenerator, stage: int) -> void:
	if stage < 2:
		return
	var has_inner: bool = not p["cards"].is_empty() or p["card_note"] != ""
	var has_patch := false
	var has_tattoo := false
	for it in p["items"]:
		if it["action"] == "peel":
			has_patch = true
		if it["action"] == "cool":
			has_tattoo = true
	var q := []
	q.append(["몸속에 금속이나 기기가 있습니까?", "예" if (has_inner and rng.randf() < 0.8) else "아니오"])
	q.append(["피부에 붙이는 약이나 기기가 있습니까?", "예" if (has_patch and rng.randf() < 0.5) else "아니오"])
	q.append(["문신이나 반영구 화장이 있습니까?", "예" if (has_tattoo and rng.randf() < 0.6) else "아니오"])
	if stage >= 5:
		var eye: bool = p.get("xray_clear", false) and str(p.get("foreign_id", "")) == "eyemetal"
		for r in p["reasons"]:
			if r["anchor"] == "eyes" and not p.get("xray_hidden", false):
				eye = true
		q.append(["눈에 금속 조각이 튄 적이 있습니까?", "예" if (eye and rng.randf() < 0.5) else "아니오"])
	if stage >= 6:
		if p["sex"] == "F" and int(p["age"]) >= 12 and int(p["age"]) < 55:
			var pv: String = p.get("preg", "no")
			q.append(["임신 중이거나 가능성이 있습니까?", {"yes": "예", "no": "아니오", "unknown": "모름"}[pv]])
		q.append(["좁은 곳에서 많이 불안합니까?", "예" if p.get("claustro", false) else ("조금" if rng.randf() < 0.2 else "아니오")])
	p["quest"] = q


# ------------------------------------------------------------------ 판정

## 촬영했을 때 결과. {"ok": bool, "hits": [ {anchor, destroy, name} ], "medical": bool}
## 일상복 그대로 들어가면 무조건 전체가 박살납니다 (destroy "whole").
static func judge_scan(p: Dictionary) -> Dictionary:
	var hits := []
	if p.get("weird", false):
		return {"ok": true, "hits": [], "medical": false}
	if p.get("robot", false):
		# 로봇은 환복했든 안 했든 기계에 들어가면 폭발 (패널티 없음: work_screen._on_scan_done)
		return {"ok": false, "hits": [{"anchor": "body", "destroy": "robot", "name": DB.ROBOT_WHY}], "medical": false, "robot": true}
	if p.get("karma", false):
		# 120번 업보: 환복했든 안 했든 촬영하면 처치 (패널티·징계 없음: work_screen._on_scan_done)
		return {"ok": false, "hits": [{"anchor": "body", "destroy": "whole", "name": DB.KARMA_WHY}], "medical": false, "karma": true}
	if p.get("zipper", false) and not p.get("peeled", false):
		# 112번: 사람 거죽을 쓴 채로는 무조건 터짐 (2026-12-13 사용자). 다른 위험은 따질 것도 없음
		return {"ok": false, "hits": [{"anchor": "body", "destroy": "alien", "name": DB.ALIEN_WHY}], "medical": false, "alien": true}
	if DB.disguised(p):
		# 114번: 변신한 채(남의 일상복 차림) 촬영하면 일상복 그대로 촬영한 것과 같음. 본인 몸의 물건 자리는 이 그림에 없으므로 따지지 않음
		return {"ok": false, "hits": [{"anchor": "body", "destroy": "whole", "name": "검사복 환복 안 함"}], "medical": false}
	if equip_risk(p):
		# 철제 장비가 먼저 날아듦 (자석은 문턱을 넘는 순간부터 당김)
		hits.append({"anchor": "body", "destroy": "missile", "name": str(DB.EQUIP[str(p["equip"]["id"])]["why"])})
	if not p.get("changed", false):
		hits.append({"anchor": "body", "destroy": "whole", "name": "검사복 환복 안 함"})
	if p["refer"]:
		var r: Dictionary = p["reasons"][0]
		hits.append({"anchor": r["anchor"], "destroy": r["destroy"], "name": r["why"]})
	for it in p["items"]:
		if not it["removed"]:
			hits.append({"anchor": it["anchor"], "destroy": it["destroy"], "name": it["name"]})
	return {"ok": hits.is_empty(), "hits": hits, "medical": (not hits.is_empty() and hits[0]["destroy"] == "medical")}


## 남은 리스크 이름 목록 (급여명세서용)
static func missed_names(p: Dictionary) -> Array:
	var out := []
	if p.get("zipper", false) and not p.get("peeled", false):
		out.append(DB.ALIEN_WHY)
	if equip_risk(p):
		out.append(str(DB.EQUIP[str(p["equip"]["id"])]["why"]))
	if not p.get("changed", false) and not p.get("weird", false):
		out.append("검사복 환복 안 함")
	if p["refer"]:
		out.append(p["reasons"][0]["why"])
	for it in p["items"]:
		if not it["removed"]:
			out.append(it["name"])
	return out
