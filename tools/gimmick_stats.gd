extends RefCounted
## 기믹 등장 비율 점검 (2026-12-20 사용자: "방사선사 모드랑 종합시험은 모든 기믹이 확률적으로 존재하게 되어 있는지,
## 그 전까지 출근 모드에서 새 기믹이 생길 때에는 새 기믹이 확률적으로 더 많이 나오는지 봐줘").
##   godot --headless -- --tool=res://tools/gimmick_stats.gd <출력.json> [하루 표본 수]
## 지금 코드의 PatientGen 으로 출근 모드 근무일마다, 그리고 방사선사 모드 환자를 만들어 기믹별로 "그 기믹이 걸린 환자 비율(%)"을 셉니다.
## 장비 세기·3T 전용 카드·딸려 오는 장비·원장 VIP 는 Game.next_patient 와 같은 규칙으로 켭니다 (저장·도감은 건드리지 않음).

## 기믹 이름 → 그 환자에게 걸렸는지
static func flags(p: Dictionary) -> Dictionary:
	var cs := CharLib.get_set(str(p.get("char", "")))
	var f := {}
	var items: Array = p["items"]
	var whys := {}
	for r in p["reasons"]:
		whys[str(r["why"])] = true
	var v: Dictionary = p.get("vendor", {})
	f["물건 0개·바로 촬영(깨끗한 환자)"] = items.is_empty() and not p["refer"] and not PatientGen.equip_risk(p) and not v.get("need", false)
	var outer := false
	var under := false
	var patch := false
	for it in items:
		var shape := ""
		for d in DB.ITEMS:
			if str(d["id"]) == str(it["id"]):
				shape = str(d.get("shape", ""))
		if str(it.get("action", "")) == "cool":
			f["큰 문신(찬 물수건)"] = true
		elif it.get("hidden", false):
			f["틀니"] = true
		elif str(it["id"]) == "prosthesis":
			f["의수"] = true
		elif str(it.get("layer", "")) == "under" or it.get("lens_only", false) or CharLib.lens_only(cs, str(it["id"]), str(it["anchor"])):
			under = true
		else:
			outer = true
		if shape == "patch" or str(it["id"]) in ["ecgpad", "cgm", "insulinpump", "motion"]:
			patch = true
	f["보이는 금속"] = outer
	f["숨은 금속(돋보기)"] = under
	f["패드·패치·센서"] = patch
	f["이식물 카드 있음"] = not (p["cards"] as Array).is_empty()
	f["이관: 카드 없음·Unsafe·확인 불가·기록 없음"] = whys.has("카드 없음") or whys.has("카드 MR Unsafe") or whys.has("카드 확인 불가") or whys.has("기록 없는 금속")
	f["전기 이식기기(장비회사 콜 또는 이관)"] = v.get("need", false) or whys.has("전기 이식기기")
	f["장비회사 콜 필요"] = v.get("need", false)
	f["엑스레이 확인 대상"] = p.get("xray_need", false)
	f["이관: 몸속 금속 파편"] = whys.has("몸속 금속 파편")
	f["엑스레이 깨끗(이력만)"] = p.get("xray_clear", false)
	f["조영 검사"] = p.get("contrast", false)
	f["이관: 조영·신장·알레르기·임신·폐소공포"] = whys.has("조영 + 신장 기능 저하") or whys.has("조영 + 투석") or whys.has("조영제 중증 알레르기") \
			or whys.has("임신") or whys.has("임신 가능성 모름") or whys.has("심한 폐소공포")
	f["이관: 위조·불일치 카드"] = whys.has("카드 무효 (서류 불일치)")
	f["이관: 1.5T 까지 카드(오늘 3T)"] = whys.has(DB.TESLA_WHY)
	f["이관: 3T 전용 카드(오늘 1.5T)"] = whys.has(DB.TESLA_LOW_WHY)
	f["이관: 시술 후 6주 안 됨"] = whys.has(DB.RECENT_WHY)
	f["과잉 거절 함정(카드 있는데 촬영 가능)"] = not (p["cards"] as Array).is_empty() and not p["refer"]
	f["딸려 온 철제 장비"] = PatientGen.equip_risk(p)
	f["딸려 온 MRI용 장비(미끼)"] = p.has("equip") and not PatientGen.equip_risk(p)
	f["원장 VIP"] = p.get("vip", false)
	f["이관이 정답"] = p["refer"]
	return f


func run(args: Array) -> void:
	var out_path: String = args[0] if args.size() > 0 else "user://gimmick_stats.json"
	var n: int = int(args[1]) if args.size() > 1 else 1500
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261220
	var keep := [PatientGen.machine_t, PatientGen.three_t_only, PatientGen.maint, PatientGen.equip_on, PatientGen.vip_on]
	var out := {"career": {}, "radio": {}, "n": n, "stage_days": DB.STAGE_DAYS}
	for day in range(1, DB.LAST_DAY + 1):
		if DB.is_weekend(day):
			continue
		var st := DB.stage_of(day)
		var cast := DB.cast_size(day, false)
		var pool: Array = CharLib.cast_pool(cast)
		PatientGen.three_t_only = DB.three_t_only_on("career", day)
		PatientGen.maint = day == DB.MAINT_DAY
		PatientGen.equip_on = DB.equip_on("career", day)
		PatientGen.vip_on = st >= DB.BOSS_STAGE
		var cnt := {}
		for i in n:
			PatientGen.machine_t = 3.0 if st < DB.TESLA_STAGE or rng.randf() < DB.TESLA_3T_CHANCE else 1.5
			if PatientGen.maint:
				PatientGen.machine_t = 1.5
			var tag := str(pool[rng.randi_range(0, pool.size() - 1)])
			_count(cnt, PatientGen.make(rng.randi(), day, st, false, tag, cast, DB.debut_day("career", day)))
		out["career"][str(day)] = _pct(cnt, n)
	# 방사선사 모드: 일반 캐릭터는 한 바퀴에 한 번, 특수 캐릭터는 DB.SPECIAL_RATE 확률
	var all: Array = CharLib.cast_pool(DB.cast_size(1, true))
	var weighted := []
	for t in all:
		for k in (1 if DB.is_special(str(t)) else 3):
			weighted.append(t)
	PatientGen.three_t_only = true
	PatientGen.maint = false
	PatientGen.equip_on = true
	PatientGen.vip_on = false
	var rc := {}
	for i in n * 4:
		PatientGen.machine_t = 3.0 if rng.randf() < DB.TESLA_3T_CHANCE else 1.5
		_count(rc, PatientGen.make(rng.randi(), DB.LAST_DAY, DB.MAX_STAGE, false, str(weighted[rng.randi_range(0, weighted.size() - 1)]), all.size()))
	out["radio"] = _pct(rc, n * 4)
	PatientGen.machine_t = keep[0]
	PatientGen.three_t_only = keep[1]
	PatientGen.maint = keep[2]
	PatientGen.equip_on = keep[3]
	PatientGen.vip_on = keep[4]
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("gimmick stats -> ", out_path, "  per day ", n)


func _count(cnt: Dictionary, p: Dictionary) -> void:
	var f := flags(p)
	for k in f:
		if f[k]:
			cnt[k] = int(cnt.get(k, 0)) + 1


func _pct(cnt: Dictionary, n: int) -> Dictionary:
	var o := {}
	for k in cnt:
		o[k] = snappedf(100.0 * int(cnt[k]) / n, 0.1)
	return o
