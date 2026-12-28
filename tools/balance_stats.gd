extends RefCounted
## 밸런스 시뮬용 환자 표본 뽑기: godot --headless -- --tool=res://tools/balance_stats.gd <출력.json> [하루 표본 수]
## (환자 생성이 Game 을 쓰게 되어 -s 로는 못 돌림. main.gd 의 --tool= 이 게임을 띄운 채 run 을 부름)
## 지금 코드의 PatientGen 으로 근무일마다(출근 모드) 그리고 방사선사 모드 환자를 만들어,
## 환자 한 명을 [겉 물건 수, 돋보기가 필요한 물건 수, 틀니(0/1), 이관 대상(0/1), 장비회사 확인 필요(0/1), 촬영 가능 답(0/1), 특수(이름),
## 겁나 보임(0/1: 카드·카드 없음 쪽지·엑스레이 확인 대상·조영 검사·장비회사 확인 가운데 하나라도),
## 엑스레이 확인 대상(0/1), 찬 물수건을 대야 하는 문신 수, 바꿔 줘야 하는 철제 장비(0/1), 검사 이름(수당 = 검사비 × 수당률, 2026-12-28)] 로 적습니다.
## 이 표본을 tools/balance_sim.py 가 읽어 엔딩 분포를 계산합니다.

func run(args: Array) -> void:
	var out_path: String = args[0] if args.size() > 0 else "user://balance_stats.json"
	var n: int = int(args[1]) if args.size() > 1 else 600
	var out := {"career": {}, "radio": [], "meta": {}}
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261213
	var keep_t: float = PatientGen.machine_t
	var keep_gen := [PatientGen.equip_on, PatientGen.vip_on]
	for day in range(1, DB.LAST_DAY + 1):
		if DB.is_weekend(day):
			continue
		var cast := DB.cast_size(day, false)
		PatientGen.equip_on = DB.equip_on("career", day)      # 딸려 오는 장비·원장 VIP 는 그날 규칙대로 (2026-12-20)
		PatientGen.vip_on = DB.stage_of(day) >= DB.BOSS_STAGE
		var pool: Array = CharLib.cast_pool(cast)
		var rows := []
		for i in n:
			var tag := str(pool[rng.randi_range(0, pool.size() - 1)])
			# 장비 세기는 게임에선 날마다 하나. 표본은 여러 판의 평균이라 환자마다 같은 확률로 섞음
			PatientGen.machine_t = 3.0 if DB.stage_of(day) < DB.TESLA_STAGE or rng.randf() < DB.TESLA_3T_CHANCE else 1.5
			rows.append(_row(PatientGen.make(rng.randi(), day, DB.stage_of(day), false, tag, cast, DB.debut_day("career", day))))
		out["career"][str(day)] = rows
	# 방사선사 모드: 일반 99명은 한 바퀴에 한 번, 특수 캐릭터는 바퀴마다 DB.SPECIAL_RATE 확률
	PatientGen.equip_on = true
	PatientGen.vip_on = false
	var all: Array = CharLib.cast_pool(DB.cast_size(1, true))
	var weighted := []
	for t in all:
		for k in (1 if DB.is_special(str(t)) else 3):
			weighted.append(t)
	for i in n * 6:
		var tag2 := str(weighted[rng.randi_range(0, weighted.size() - 1)])
		PatientGen.machine_t = 3.0 if rng.randf() < DB.TESLA_3T_CHANCE else 1.5
		out["radio"].append(_row(PatientGen.make(rng.randi(), DB.LAST_DAY, DB.MAX_STAGE, false, tag2, all.size())))
	PatientGen.machine_t = keep_t
	PatientGen.equip_on = keep_gen[0]
	PatientGen.vip_on = keep_gen[1]
	var rent_by_day := {}
	for day in range(1, DB.LAST_DAY + 1):
		rent_by_day[str(day)] = DB.rent(day)
	out["meta"] = {
		"stage_days": DB.STAGE_DAYS, "round": DB.ROUND_STEPS, "rent": [DB.RENT_FIRST, DB.RENT_MID, DB.RENT_LAST], "rent_mid_d": DB.RENT_MID_D,
		"end": [DB.END_LUXURY, DB.END_PROMO, DB.END_DECENT], "end_home": DB.END_HOME, "pen_cap": DB.END_PEN_CAP, "radio_sec": DB.RADIO_ROUND_SEC, "trainee": DB.TRAINEE_DAYS, "bribe": DB.BRIBE_COST,
		"combo": [DB.COMBO_MARKS, DB.COMBO_STREAK_FROM, DB.COMBO_BONUS_RATE], "cap_mult": DB.DAY_CAP_MULT,
		"cast": DB.CAST_BY_WORKDAY, "refer_stage": DB.REFER_STAGE, "vendor_stage": DB.VENDOR_STAGE,
		"edu": [DB.EDU_FEE, DB.EDU_EVERY], "vendor_call_sec": DB.VENDOR_CALL_SEC,
		"last_day": DB.LAST_DAY, "exam_price": DB.EXAM_PRICE, "exam_price_avg": DB.EXAM_PRICE_AVG,
		"pay_rate_bp": [DB.PAY_RATE_START_BP, DB.PAY_RATE_STEP_BP, DB.RADIO_PAY_RATE_BP], "exam_stage": DB.EXAM_STAGE, "exam_mult": DB.UNNEEDED_MULT,
		"junk_days": DB.JUNK_CALL_DAYS, "rent_by_day": rent_by_day,
		"unneeded_mult": DB.UNNEEDED_MULT, "left_extra": DB.LEFT_EXTRA_MULT,
		"impatient": [DB.IMPATIENT_FROM_DAY, DB.IMPATIENT_SEC, DB.IMPATIENT_MULT],
		"work_week": 5, "workdays": DB.WORKDAYS,
	}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("balance stats -> ", out_path, "  per day ", n)


func _row(p: Dictionary) -> Array:
	var cs := CharLib.get_set(str(p.get("char", "")))
	var outer := 0
	var under := 0
	var dent := 0
	var cool := 0
	for it in p["items"]:
		if str(it.get("action", "")) == "cool":
			cool += 1
		if it.get("hidden", false):
			dent = 1
		elif str(it.get("layer", "")) == "under" or it.get("lens_only", false) or CharLib.lens_only(cs, str(it["id"]), str(it["anchor"])):
			under += 1
		else:
			outer += 1
	var v: Dictionary = p.get("vendor", {})
	var kind := ""
	if p.get("robot", false):
		kind = "robot"
	elif p.get("coil_no", false):
		kind = "coil"
	var scary: bool = not p["cards"].is_empty() or str(p.get("card_note", "")) != "" or p.get("xray_need", false) or p.get("contrast", false) \
			or v.get("need", false) or p["refer"]
	return [outer, under, dent, 1 if p["refer"] else 0, 1 if v.get("need", false) else 0, 1 if v.get("ok", false) else 0, kind, 1 if scary else 0,
			1 if p.get("xray_need", false) else 0, cool, 1 if PatientGen.equip_risk(p) else 0, str(p.get("exam", ""))]
