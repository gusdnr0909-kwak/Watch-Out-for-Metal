class_name PatientGen
extends RefCounted
## 환자 한 명을 시드로 만듭니다. 같은 시드면 언제나 같은 환자 (자동 저장 후 다시 켜도 동일).
## 협진 정답표(최종 기획서, 제안)를 그대로 따라 refer / reasons 를 채웁니다.

const SIDES := {"r": "우", "l": "좌"}


static func make(seed_value: int, day: int, stage: int, weird := false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var p := {
		"seed": seed_value, "day": day, "stage": stage, "weird": weird,
		"items": [], "reasons": [], "refer": false, "important": [],
		"cards": [], "card_note": "", "labs": {}, "quest": [], "history": [],
		"contrast": false, "changed": false, "touches": 0,
	}
	_appearance(p, rng)
	if weird:
		_weird(p, rng)
		return p
	_job(p, rng, stage)
	_exam(p, rng, stage)
	_items(p, rng, stage, day)
	_risks(p, rng, stage)
	_decoys(p, rng, stage)
	_questionnaire(p, rng, stage)
	_shuffle(p["history"], rng)
	p["refer"] = not p["reasons"].is_empty()
	return p


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t


static func _pick(arr: Array, rng: RandomNumberGenerator):
	return arr[rng.randi_range(0, arr.size() - 1)]


# ------------------------------------------------------------------ 외모

static func _appearance(p: Dictionary, rng: RandomNumberGenerator) -> void:
	var sex := "F" if rng.randf() < 0.5 else "M"
	p["sex"] = sex
	p["age"] = rng.randi_range(19, 86)
	p["name"] = _pick(DB.SURNAMES, rng) + _pick(DB.GIVEN_F if sex == "F" else DB.GIVEN_M, rng)
	var by := 2026 - int(p["age"])
	p["birth"] = "%d-%02d-%02d" % [by, rng.randi_range(1, 12), rng.randi_range(1, 28)]
	# 체형 0 마름 1 보통 2 통통 3 근육 4 고도비만
	var build := 1
	var r := rng.randf()
	if r < 0.25:
		build = 0
	elif r < 0.7:
		build = 1
	else:
		build = 2
	p["build"] = build
	var h := rng.randi_range(150, 172) if sex == "F" else rng.randi_range(162, 188)
	p["height"] = h
	var bmi: float = [17.8, 22.3, 29.0][build] + rng.randf_range(-1.5, 1.5)
	p["weight"] = int(round(bmi * pow(h / 100.0, 2)))
	p["skin"] = rng.randi_range(0, 4)
	var age: int = p["age"]
	p["age_band"] = 0 if age < 35 else (1 if age < 52 else (2 if age < 68 else 3))
	var styles_f := ["long", "bob", "ponytail", "bun", "short", "long", "bob"]
	var styles_m := ["short", "short", "buzz", "side", "bald", "short", "curly"]
	p["hair"] = _pick(styles_f if sex == "F" else styles_m, rng)
	if p["age_band"] < 3 and p["hair"] == "bald" and rng.randf() < 0.6:
		p["hair"] = "short"
	var hc := rng.randi_range(0, 5)
	if p["age_band"] == 3 or (p["age_band"] == 2 and rng.randf() < 0.5):
		hc = 6
	p["hair_color"] = hc
	# 수염 4종. 남성 25%, 여성 5% (확정)
	p["beard"] = rng.randi_range(1, 4) if rng.randf() < (0.25 if sex == "M" else 0.05) else 0
	p["top"] = rng.randi_range(0, 7)
	p["top_color"] = rng.randi_range(0, 9)
	p["bottom"] = rng.randi_range(0, 3)
	p["bottom_color"] = rng.randi_range(0, 9)
	_korean_look(p, sex)
	p["voice"] = (rng.randf_range(1.15, 1.5) if sex == "F" else rng.randf_range(0.7, 1.0)) * (0.9 if age > 65 else 1.0)


## 한국 병원이니 대부분 한국인 외모로 (피부·머리색·머리 모양·옷). 다른 난수로 뽑아 나머지 생성 순서는 그대로
static func _korean_look(p: Dictionary, sex: String) -> void:
	var rk := RandomNumberGenerator.new()
	rk.seed = int(p["seed"]) * 31 + 5
	var band: int = p["age_band"]
	var korean := rk.randf() < 0.88
	p["korean"] = korean
	# 옷: 새 디자인까지 고루 (8 줄무늬 9 가디건 10 패딩 11 카라티 12 맨투맨 13 등산복)
	p["top"] = rk.randi_range(0, 13)
	p["bottom"] = rk.randi_range(0, 6)
	if band >= 2 and rk.randf() < 0.35:
		p["top"] = 13
	if not korean:
		return
	p["skin"] = _pick([0, 0, 1, 1, 1, 2], rk)
	var hc: int = _pick([0, 0, 0, 1, 1], rk)
	if band == 0 and rk.randf() < 0.3:
		hc = _pick([2, 3], rk)
	if band == 3 or (band == 2 and rk.randf() < 0.5):
		hc = 6
	p["hair_color"] = hc
	if sex == "F":
		p["hair"] = _pick(["long", "bob", "ponytail", "bun", "short", "long", "bob"], rk)
		if band >= 2 and rk.randf() < 0.55:
			p["hair"] = "curly"          # 뽀글 파마
	else:
		p["hair"] = _pick(["short", "short", "side", "side", "buzz", "short"], rk)
		if band >= 2 and rk.randf() < 0.15:
			p["hair"] = "bald"


static func _weird(p: Dictionary, rng: RandomNumberGenerator) -> void:
	p["name"] = "???"
	p["age"] = 0
	p["sex"] = "M"
	p["birth"] = "????-??-??"
	p["job"] = "?"
	p["exam"] = "전부"
	p["exam_anchor"] = "body"
	p["hair"] = "side"
	p["hair_color"] = 0
	p["build"] = 1
	p["height"] = 176
	p["weight"] = 70
	p["voice"] = 0.55
	p["top"] = 4
	p["bottom"] = 1
	p["beard"] = 0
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
	var r := rng.randf()
	if stage >= 5 and r < 0.18:
		p["job"] = _pick(DB.JOBS_METAL, rng) + " %d년" % rng.randi_range(3, 30)
		p["job_metal"] = true
	elif r < 0.27:
		p["job"] = _pick(DB.JOBS_DECOY, rng)
	else:
		p["job"] = _pick(DB.JOBS_PLAIN, rng)
	if p["job"] == "군인":
		p["hair"] = "buzz" if p["sex"] == "M" else "bun"


static func _exam(p: Dictionary, rng: RandomNumberGenerator, stage: int) -> void:
	var options := []
	for e in DB.EXAMS:
		if e.size() > 2 and e[2] != p["sex"]:
			continue
		options.append(e)
	var e: Array = _pick(options, rng)
	p["exam"] = e[0]
	p["exam_anchor"] = e[1]
	if stage >= 6 and rng.randf() < 0.4:
		p["contrast"] = true


# ------------------------------------------------------------------ 치울 물건

static func _items(p: Dictionary, rng: RandomNumberGenerator, stage: int, day: int) -> void:
	var counts := [[1, 3], [1, 3], [2, 4], [2, 4], [2, 5], [2, 5], [2, 5], [3, 6], [3, 6]]
	var c: Array = counts[stage]
	var n := rng.randi_range(c[0], c[1])
	var pool := []
	for it in DB.ITEMS:
		if int(it["stage"]) <= stage:
			pool.append(it)
	var used := {}
	var tries := 0
	while p["items"].size() < n and tries < 60:
		tries += 1
		var it: Dictionary = _pick(pool, rng)
		var anchors: Array = it["anchors"]
		var anchor: String = _pick(anchors, rng)
		if used.has(anchor) or used.has("id_" + it["id"]):
			continue
		used[anchor] = true
		used["id_" + it["id"]] = true
		p["items"].append({"kind": "item", "id": it["id"], "name": it["name"], "anchor": anchor,
			"layer": it["layer"], "shape": it["shape"], "color": it["color"],
			"destroy": it["destroy"], "action": it["action"], "removed": false,
			"gown_only": it.get("gown_only", false)})
	# 브래지어는 아예 나오지 않음 (확정, 고증)
	# 겹쳐 입기
	var lc := DB.layered_chance(day) if day <= 31 else 0.35
	if rng.randf() < lc:
		var l: Dictionary = _pick(DB.LAYERED, rng)
		p["items"].append({"kind": "layered", "id": l["id"], "name": l["name"], "anchor": "chest" if l["top"] else "thigh",
			"layer": "under", "shape": "layered", "color": l["color"], "destroy": "burn", "action": "remove",
			"removed": false, "top": l["top"], "sleeve": l.get("sleeve", ""), "leg": l.get("leg", ""), "protrude": l["protrude"]})


# ------------------------------------------------------------------ 협진 사유와 위험

static func _add_reason(p: Dictionary, text: String, anchor: String, destroy: String, why: String) -> void:
	p["reasons"].append({"text": text, "anchor": anchor, "destroy": destroy, "why": why})


static func _year(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(1988, 2025)


static func _implant_line(imp: Dictionary, rng: RandomNumberGenerator) -> String:
	var line: String = imp["line"]
	var y := _year(rng)
	if line.count("%") >= 2:
		return line % [y, SIDES["r" if rng.randf() < 0.5 else "l"]]
	return line % y


static func _risks(p: Dictionary, rng: RandomNumberGenerator, stage: int) -> void:
	if stage < 3:
		return
	var refer_chance: float = [0, 0, 0, 0.2, 0.25, 0.3, 0.3, 0.3, 0.32][stage]
	var wants_refer := rng.randf() < refer_chance
	if wants_refer:
		var cats := ["passive"]
		if stage >= 4:
			cats.append_array(["active", "active"])
		if stage >= 5:
			cats.append_array(["foreign", "foreign"])
		if stage >= 6:
			cats.append_array(["condition", "condition"])
		if stage >= 8:
			cats.append_array(["fake", "fake"])
		var cat: String = _pick(cats, rng)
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
	# 무해한 이식물 (정상 카드) 미끼
	if rng.randf() < 0.3:
		_add_passive(p, rng, stage, false)
	if stage >= 6 and rng.randf() < 0.45:
		_add_condition(p, rng, false)
	if stage >= 5 and p.get("job_metal", false) and rng.randf() < 0.35 and not wants_refer:
		pass # 직업만 있고 눈 이력 없음 = 촬영 가능 (미끼)


static func _passive_pool(p: Dictionary, stage: int) -> Array:
	var out := []
	for imp in DB.IMPLANTS:
		if imp["kind"] != "passive" or int(imp["stage"]) > stage:
			continue
		if imp.has("sex") and imp["sex"] != p["sex"]:
			continue
		out.append(imp)
	return out


static func _add_passive(p: Dictionary, rng: RandomNumberGenerator, stage: int, refer: bool, fake := false) -> void:
	var pool := _passive_pool(p, stage)
	var safe_pool := []
	for imp in pool:
		if not imp.get("refer", false) and not imp.has("force_label"):
			safe_pool.append(imp)
	var imp: Dictionary
	if refer:
		imp = _pick(pool, rng)
	else:
		imp = _pick(safe_pool, rng)
	var line := _implant_line(imp, rng)
	var model := ""
	if imp.get("model", "") != "":
		model = imp["model"] % rng.randi_range(1, 9) if "%d" in imp["model"] else imp["model"]
	if stage >= 8 and model != "":
		line += " / 모델 " + model
	p["history"].append(line)
	var label := "MR Conditional" if rng.randf() < 0.82 else "MR Safe"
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
	var card := {}
	if has_card:
		card = {"holder": p["name"], "birth": p["birth"], "device": imp["name"], "model": model, "label": label,
			"issued": "%d-%02d" % [rng.randi_range(2005, 2025), rng.randi_range(1, 12)], "flaw": ""}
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
	var needs := refer or invalid
	if has_card and label in ["MR Unsafe", "확인 불가"]:
		needs = true
	if needs:
		var why := "카드 없음"
		if invalid:
			why = "카드 무효 (서류 불일치)"
		elif has_card:
			why = "카드 " + label
		elif imp.get("refer", false):
			why = "기록 없는 금속"
		_add_reason(p, line, imp["anchor"], "projectile", why)
		p["important"].append(line)


static func _add_active(p: Dictionary, rng: RandomNumberGenerator) -> void:
	var pool := []
	for imp in DB.IMPLANTS:
		if imp["kind"] == "active":
			pool.append(imp)
	var imp: Dictionary = _pick(pool, rng)
	var line := _implant_line(imp, rng)
	p["history"].append(line)
	if imp.get("card", false):
		var model: String = imp["model"] % rng.randi_range(1, 9) if "%d" in imp["model"] else imp["model"]
		p["cards"].append({"holder": p["name"], "birth": p["birth"], "device": imp["name"], "model": model,
			"label": "MR Conditional", "issued": "%d-%02d" % [rng.randi_range(2010, 2025), rng.randi_range(1, 12)], "flaw": ""})
	_add_reason(p, line, imp["anchor"], "explode", "전기 이식기기")
	p["important"].append(line)


static func _add_foreign(p: Dictionary, rng: RandomNumberGenerator) -> void:
	var pool := []
	for imp in DB.IMPLANTS:
		if imp["kind"] == "foreign":
			pool.append(imp)
	var imp: Dictionary = _pick(pool, rng)
	var line := _implant_line(imp, rng)
	if imp["id"] == "eyemetal":
		p["job"] = _pick(DB.JOBS_METAL, rng) + " %d년" % rng.randi_range(5, 30)
		p["job_metal"] = true
	p["history"].append(line)
	_add_reason(p, line, imp["anchor"], "projectile", "몸속 금속 파편")
	p["important"].append(line)


static func _add_condition(p: Dictionary, rng: RandomNumberGenerator, refer: bool) -> void:
	var opts := ["egfr", "dialysis", "anaphylaxis", "claustro"]
	if p["sex"] == "F" and int(p["age"]) < 50:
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
				var line := "%d년 조영제 주사 후 아나필락시스 (응급실)" % _year(rng)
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
	for i in n:
		var s: String = _pick(DB.DECOYS, rng)
		if "%d" in s:
			s = s % _year(rng)
		if not s in p["history"]:
			p["history"].append(s)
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
		var eye := false
		for r in p["reasons"]:
			if r["anchor"] == "eyes":
				eye = true
		q.append(["눈에 금속 조각이 튄 적이 있습니까?", "예" if (eye and rng.randf() < 0.5) else "아니오"])
	if stage >= 6:
		if p["sex"] == "F" and int(p["age"]) < 55:
			var pv: String = p.get("preg", "no")
			q.append(["임신 중이거나 가능성이 있습니까?", {"yes": "예", "no": "아니오", "unknown": "모름"}[pv]])
		q.append(["좁은 곳에서 많이 불안합니까?", "예" if p.get("claustro", false) else ("조금" if rng.randf() < 0.2 else "아니오")])
	p["quest"] = q


# ------------------------------------------------------------------ 판정

## 촬영했을 때 결과. {"ok": bool, "hits": [ {anchor, destroy, name} ], "medical": bool}
static func judge_scan(p: Dictionary) -> Dictionary:
	var hits := []
	if p.get("weird", false):
		return {"ok": true, "hits": [], "medical": false}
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
	if p["refer"]:
		out.append(p["reasons"][0]["why"])
	for it in p["items"]:
		if not it["removed"]:
			out.append(it["name"])
	return out
