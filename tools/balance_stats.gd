extends SceneTree
## 밸런스 시뮬용 환자 표본 뽑기: godot --headless -s tools/balance_stats.gd -- <출력.json> [하루 표본 수]
## 지금 코드의 PatientGen 으로 근무일마다(출근 모드) 그리고 방사선사 모드 환자를 만들어,
## 환자 한 명을 [겉 물건 수, 돋보기가 필요한 물건 수, 틀니(0/1), 이관 대상(0/1), 장비회사 확인 필요(0/1), 촬영 가능 답(0/1), 특수(이름)] 로 적습니다.
## 이 표본을 tools/balance_sim.py 가 읽어 엔딩 분포를 계산합니다.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path: String = args[0] if args.size() > 0 else "user://balance_stats.json"
	var n: int = int(args[1]) if args.size() > 1 else 600
	var out := {"career": {}, "radio": [], "meta": {}}
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261213
	for day in range(1, 32):
		if DB.is_weekend(day):
			continue
		var cast := DB.cast_size(day, false)
		var pool: Array = CharLib.cast_pool(cast)
		var rows := []
		for i in n:
			var tag := str(pool[rng.randi_range(0, pool.size() - 1)])
			rows.append(_row(PatientGen.make(rng.randi(), day, DB.stage_of(day), false, tag, cast)))
		out["career"][str(day)] = rows
	# 방사선사 모드: 일반 99명은 한 바퀴에 한 번, 특수 캐릭터는 바퀴마다 DB.SPECIAL_RATE 확률
	var all: Array = CharLib.cast_pool(DB.cast_size(31, true))
	var weighted := []
	for t in all:
		for k in (1 if DB.is_special(str(t)) else 3):
			weighted.append(t)
	for i in n * 6:
		var tag2 := str(weighted[rng.randi_range(0, weighted.size() - 1)])
		out["radio"].append(_row(PatientGen.make(rng.randi(), 31, 8, false, tag2, all.size())))
	out["meta"] = {
		"stage_days": DB.STAGE_DAYS, "round": DB.ROUND_STEPS, "rent": [DB.RENT_1, DB.RENT_10, DB.RENT_30],
		"end": [DB.END_LUXURY, DB.END_PROMO, DB.END_DECENT], "end_home": DB.END_HOME, "pen_cap": DB.END_PEN_CAP, "trainee": DB.TRAINEE_DAYS, "bribe": DB.BRIBE_COST,
		"combo": [DB.COMBO_MARKS, DB.COMBO_STREAK_FROM, DB.COMBO_BONUS_RATE], "cap_mult": DB.DAY_CAP_MULT,
		"cast": DB.CAST_BY_WORKDAY, "refer_stage": DB.REFER_STAGE, "vendor_stage": DB.VENDOR_STAGE,
		"edu": [DB.EDU_FEE, DB.EDU_EVERY], "vendor_call_sec": DB.VENDOR_CALL_SEC,
	}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("balance stats -> ", out_path, "  per day ", n)
	quit()


func _row(p: Dictionary) -> Array:
	var cs := CharLib.get_set(str(p.get("char", "")))
	var outer := 0
	var under := 0
	var dent := 0
	for it in p["items"]:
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
	return [outer, under, dent, 1 if p["refer"] else 0, 1 if v.get("need", false) else 0, 1 if v.get("ok", false) else 0, kind]
