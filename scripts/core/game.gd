extends Node
## 전역 상태 (autoload "Game"). 급여, 패널티, 저장, 엔딩 판정.
## 규칙은 최종 기획서 '급여와 패널티 계산', '엔딩 11개', '저장과 강제 종료'를 따릅니다.

const CAREER_PATH := "user://career.json"
const PROFILE_PATH := "user://profile.json"
const LAST_DAY := DB.LAST_DAY

var mode := "career"          # career(출근) / radio(방사선사)
var s := {}                   # 현재 판 상태
var profile := {}
var weird_quit_detected := false
var forced_quit_note := ""
## 저장하지 않는 출근 모드 (2026-12-13 사용자, 운영자 모드): 출근 저장 파일과 진행 기록(도감·엔딩·안경)을 건드리지 않음.
## 이 판 동안 생긴 진행 기록은 메모리에만 있다가 타이틀로 돌아가면 버림. 설정(소리·글씨 등)을 바꾼 것은 평소처럼 저장.
var nosave := false
var _keep_profile := {}
const PROGRESS_KEYS := ["seen", "glasses", "opening_seen", "radio_guide_seen", "dex_chars", "dex_items", "dex_exams", "alien_seen", "tutorial_asked"]
## 간이 튜토리얼 (2026-12-14 사용자): 출근 모드를 처음 시작할 때 물어보고, 수락하면 1일차 수준 1분 플레이.
## 튜토리얼 동안의 판(s)과 프로필(도감 등)은 따로 떠 둔 값으로 되돌려, 돈·패널티·도감 어느 것도 남지 않음.
var tutorial := false
var _tut_keep := {}
## 운영자 모드 (2026-12-13 사용자): 설정 창의 "소리 · 화면" 버튼을 다섯 번 누르면 켜짐. 저장하지 않으므로 게임을 켤 때마다 꺼진 채로 시작.
## 켜져 있을 때만 하루 스킵·저장 없이 출근·"특수 캐릭터만 등장" 체크 상자가 보임.
var operator := false
## 운영자 모드 체크 상자: 방사선사 모드에 특수 캐릭터(101번~)만 나옴. 운영자 모드와 함께 꺼진 채로 시작.
var special_only := false


func _ready() -> void:
	_load_profile()


# ------------------------------------------------------------------ 프로필

func _load_profile() -> void:
	profile = {"seen": [], "glasses": false, "opening_seen": false, "volume": 0.8, "vol_bgm": 0.7, "vol_sfx": 1.0, "mute": false,
		"fullscreen": false, "stains": true, "dex_chars": {}, "dex_items": {}, "dex_exams": {},
		# 보기 편하게 (2026-12-13 사용자: 색약 모드 · 글씨 크기 · 화면 흔들림 끄기). font_size 0~3 = 작게/보통/크게/아주 크게
		"cb": false, "shake": true, "font_size": 1,
		# 언어 (2026-12-18): assets/lang/flags.json 의 locale 값. 본문 번역은 아직 없음 → Lang
		"lang": "ko"}
	var d = _read_json(PROFILE_PATH)
	if d is Dictionary:
		for k in d:
			profile[k] = d[k]
	profile["dex_chars"] = CharLib.migrate(profile.get("dex_chars", {}))     # 이름 바뀐 캐릭터 (CharLib.RENAMED)
	profile["dex_exams"] = CharLib.migrate(profile.get("dex_exams", {}))
	AudioServer.set_bus_volume_db(0, linear_to_db(max(0.001, float(profile["volume"]))))
	AudioServer.set_bus_mute(0, bool(profile.get("mute", false)))
	UI.apply_palette(bool(profile.get("cb", false)))
	Lang.apply()


## 화면 흔들림을 켜 뒀는지 (설정 > 보기 편하게). 끄면 폭발·촬영 때 화면과 카메라가 흔들리지 않음
func shake_on() -> bool:
	return bool(profile.get("shake", true))


func save_profile() -> void:
	if tutorial:
		return
	_write_json(PROFILE_PATH, _stored_profile() if nosave else profile)


## 저장하지 않는 판에서 파일에 쓸 프로필: 설정은 지금 값, 진행 기록은 이 판을 시작하기 전 값
func _stored_profile() -> Dictionary:
	var out: Dictionary = profile.duplicate(true)
	for k in PROGRESS_KEYS:
		if _keep_profile.has(k):
			out[k] = _keep_profile[k]
		else:
			out.erase(k)
	return out


## 저장하지 않는 출근 모드로 1일차부터. 출근 저장 파일은 읽지도 쓰지도 않음
func new_career_nosave() -> void:
	_begin_nosave()
	mode = "career"
	s = _blank()
	s["day"] = 1
	_pick_weird_plan()


## 저장하지 않는 판을 시작: 지금 진행 기록을 따로 떠 두고, 이 판 동안 파일에는 그 값만 씀
func _begin_nosave() -> void:
	end_nosave()
	_keep_profile = profile.duplicate(true)
	nosave = true


## 저장하지 않는 판을 끝냄 (타이틀로 돌아올 때): 이 판에서 생긴 도감·엔딩 기록을 버림
func end_nosave() -> void:
	if not nosave:
		return
	profile = _stored_profile()
	nosave = false
	_keep_profile = {}


## 기록 초기화 (2026-12-13 사용자: "설정 옵션에 기록 초기화 버튼도"): 출근 저장, 엔딩·도감·안경 같은 진행 기록, 이 컴퓨터의 랭킹을 지움.
## 소리·화면·보기 편하게 설정은 그대로 둠 (무엇을 지울지는 Claude 판단).
func reset_records() -> void:
	end_nosave()
	delete_career()
	for k in PROGRESS_KEYS:
		profile.erase(k)
	profile["seen"] = []
	profile["glasses"] = false
	profile["opening_seen"] = false
	profile["tutorial_asked"] = false
	profile["dex_chars"] = {}
	profile["dex_items"] = {}
	profile["dex_exams"] = {}
	save_profile()
	Ranking.backend.clear()


func has_seen(ending_id: String) -> bool:
	return ending_id in profile["seen"]


## 이상한 캐릭터가 "동지"가 됐는지: 멍청이 월드 엔딩(이스터에그)을 한 번이라도 봤으면 (2026-12-23 사용자)
## 그 뒤로 출근 모드에서는 후드를 벗고 반갑게 인사하고(여전히 이관만 가능), 도감도 후드 벗은 모습
func weird_friend() -> bool:
	return has_seen("dumbworld")


func mark_seen(ending_id: String) -> void:
	if not has_seen(ending_id):
		profile["seen"].append(ending_id)
	if ending_id == "dumbworld":
		profile["glasses"] = true
	save_profile()


# ------------------------------------------------------------------ 파일

## 읽기·쓰기는 SaveFile 이 맡음: 임시 파일에 쓰고 바꿔치기, 깨졌으면 백업에서 되살림 (2026-12-17 저장 파일 안전장치)
func _read_json(path: String):
	return SaveFile.read(path)


func _write_json(path: String, data) -> void:
	SaveFile.write(path, data)


## 튜토리얼 판을 시작: 지금 판과 프로필을 떠 두고, 1일차 빈 판으로 바꿈 (저장하지 않음)
func begin_tutorial() -> void:
	_tut_keep = {"s": s.duplicate(true), "profile": profile.duplicate(true), "mode": mode}
	tutorial = true
	mode = "career"
	s = _blank()
	s["day"] = 1


## 튜토리얼을 끝냄: 떠 둔 판과 프로필로 되돌림
func end_tutorial() -> void:
	if not tutorial:
		return
	s = _tut_keep["s"]
	profile = _tut_keep["profile"]
	mode = str(_tut_keep["mode"])
	tutorial = false
	_tut_keep = {}


func has_career() -> bool:
	return SaveFile.exists(CAREER_PATH)


func delete_career() -> void:
	if nosave:
		return      # 저장하지 않는 판의 엔딩이 진짜 저장을 지우면 안 됨
	SaveFile.remove(CAREER_PATH)


# ------------------------------------------------------------------ 판 시작

func new_career() -> void:
	end_nosave()
	mode = "career"
	s = _blank()
	s["day"] = 1
	_pick_weird_plan()
	save_career()


## 운영자 모드의 "특수 캐릭터만 등장" 을 켠 판은 저장하지 않는 판 (2026-12-14 사용자: 운영자 판이 도감에 남으면 안 됨).
## 도감·히든 해금(거죽 벗긴 기록 등)은 타이틀로 돌아오면 버리고, 랭킹에도 올리지 않음
func new_radio() -> void:
	end_nosave()
	if operator and special_only:
		_begin_nosave()
	mode = "radio"
	s = _blank()
	s["day"] = 1


func _blank() -> Dictionary:
	return {"day": 1, "total": 0, "penalties": 0, "discipline": 0, "unneeded": 0, "glasses_used": false,
		"weird_seen": false, "weird_day": 0, "weird_at": -1, "time_left": 0.0, "patient_index": 0,
		"day_seed": 0, "in_patient": false, "cur_seed": 0, "cur_weird": false, "log": [],
		"day_income": 0, "day_deduct": 0, "day_done": false, "patients_total": 0, "started_day": false,
		"bribes": 0, "bribe_day": 0, "day_rent": 0, "day_fee": 0, "charged_day": 0, "broke": false,
		"char_deck": [], "deck_cast": 0, "recent_chars": [], "cur_char": "",
		"seen_chars": {}, "today_chars": {}, "today_day": 0,
		# 다듬기 묶음 (2026-12-11): 콤보 · 하루 최대 인원 · 주간 요약
		"combo": 0, "day_combo_n": 0, "day_bonus": 0, "day_patients": 0,
		"week_n": 0, "week_miss": 0, "week_sum": {},
		"sched": DB.SCHEDULE_VER, "tesla": 3.0}


func _pick_weird_plan() -> void:
	# DB.WEIRD_DAYS (근무일 D6~D8) 의 각 날 40%, 마지막 날까지 안 나오면 그날 반드시
	var d := 0
	for day in DB.WEIRD_DAYS:
		if day == int(DB.WEIRD_DAYS[-1]) or randf() < DB.WEIRD_DAY_CHANCE:
			d = int(day)
			break
	s["weird_day"] = d


## 저장을 불러와 이어하기. 강제 종료 처리까지 여기서 합니다.
## 돌려주는 값: "" 정상, "dumbworld" 멍청이 월드 엔딩
func load_career() -> String:
	end_nosave()
	mode = "career"
	var d = _read_json(CAREER_PATH)
	var src := SaveFile.last_source
	forced_quit_note = ""
	if not (d is Dictionary):
		new_career()
		# 저장 파일이 있었는데 백업으로도 못 살림: 말없이 1일차가 되지 않게 알려 줌 (2026-12-17)
		if src == "lost":
			forced_quit_note = "저장 파일이 손상되어 읽지 못했습니다. 1일차부터 다시 시작합니다."
		return ""
	var recovered := "저장 파일이 손상되어 직전 저장에서 되살렸습니다." if src in ["tmp", "bak"] else ""
	if int(d.get("sched", 1)) < DB.SCHEDULE_VER:
		# 옛 일정(31일, 주 6일·18일)의 저장: 날짜와 강화 단계가 서로 달라 이어 갈 수 없음 → 1일차부터 새로 (2026-12-20 주 5일·근무 20일 개편)
		new_career()
		forced_quit_note = "근무 일정이 주 5일·20일로 개편되어 1일차부터 다시 시작합니다."
		return ""
	s = _blank()
	for k in d:
		s[k] = d[k]
	# 이름 바뀐 캐릭터의 옛 태그 (CharLib.RENAMED): 만난 얼굴·덱·지금 환자
	for k in ["seen_chars", "today_chars", "char_deck", "recent_chars", "cur_char"]:
		if s.has(k):
			s[k] = CharLib.migrate(s[k])
	s["day"] = int(s["day"])
	if DB.is_weekend(int(s["day"])) and not s.get("day_done", false):
		s["day"] = DB.workday_on_or_after(int(s["day"]))
	s["patient_index"] = int(s["patient_index"])
	if s["in_patient"]:
		if s["cur_weird"]:
			return "dumbworld"
		# 강제 종료: 그 환자는 불필요 협진 처리, 다음 환자부터 (시간도 그 환자 입장 시각부터)
		var p := PatientGen.make(int(s["cur_seed"]), int(s["day"]), DB.stage_of(int(s["day"])), false, str(s.get("cur_char", "")),
			DB.cast_size(int(s["day"]), false))
		_apply("forced", p)
		forced_quit_note = "지난번 강제 종료한 환자(%s)는 불필요 이관으로 처리됐습니다." % p["name"]
	if recovered != "":
		forced_quit_note = recovered if forced_quit_note == "" else recovered + " " + forced_quit_note
	return ""


func save_career() -> void:
	if mode != "career" or nosave or tutorial:
		return
	_write_json(CAREER_PATH, s)


# ------------------------------------------------------------------ 하루

func stage() -> int:
	return DB.MAX_STAGE if mode == "radio" else DB.stage_of(int(s["day"]))


## 오늘의 수당률 (만분율. 150 = 1.5%). 방사선사 모드는 늘 3%
func pay_rate_bp() -> int:
	return DB.RADIO_PAY_RATE_BP if mode == "radio" else DB.pay_rate_bp(int(s["day"]))


## 그 환자의 수당 = 검사비 × 오늘 수당률 (2026-12-28). 차감과 콤보 보너스도 이 값의 배수.
## 환자를 넘기지 않으면 평균 검사비 기준의 한 명분
func pay_unit(p: Dictionary = {}) -> int:
	return DB.exam_pay(str(p.get("exam", "")), pay_rate_bp())


func round_seconds() -> float:
	return DB.RADIO_ROUND_SEC if mode == "radio" else DB.round_seconds(int(s["day"]))


func start_day() -> void:
	s["time_left"] = round_seconds()
	s["patient_index"] = 0
	s["day_seed"] = randi()
	s["log"] = []
	s["day_income"] = 0
	s["day_deduct"] = 0
	s["day_done"] = false
	s["in_patient"] = false
	s["started_day"] = true
	s["weird_at"] = -1
	s["day_combo_n"] = 0
	s["day_bonus"] = 0
	s["day_patients"] = 0
	if mode == "career" and not s["weird_seen"] and int(s["day"]) == int(s["weird_day"]):
		s["weird_at"] = randi_range(1, 4)
	# 오늘 검사실 장비 세기 (단계 DB.TESLA_STAGE 부터 날마다 1.5T 또는 3T, 그 전에는 따지지 않음)
	s["tesla"] = (3.0 if randf() < DB.TESLA_3T_CHANCE else 1.5) if stage() >= DB.TESLA_STAGE else 3.0
	if maint_day():
		s["tesla"] = 1.5        # 장비 점검 날: 3T 가 점검 중이라 하루 종일 1.5T (2026-12-18 사용자)
	save_career()


func next_patient() -> Dictionary:
	var idx: int = s["patient_index"]
	var seed_value := hash(str(s["day_seed"]) + ":" + str(idx))
	var weird: bool = (idx == int(s["weird_at"]))
	var cast := DB.cast_size(int(s["day"]), mode == "radio")
	var tag := "" if weird else draw_char(seed_value, cast)
	PatientGen.machine_t = float(s.get("tesla", 3.0))
	PatientGen.three_t_only = DB.three_t_only_on(mode, int(s["day"]))
	PatientGen.maint = maint_day()
	PatientGen.equip_on = DB.equip_on(mode, int(s["day"])) and not tutorial
	PatientGen.vip_on = boss_day() and not tutorial
	var p := PatientGen.make(seed_value, int(s["day"]), stage(), weird, tag, cast, DB.debut_day(mode, int(s["day"])) and not tutorial)
	if weird and mode == "career" and weird_friend():
		p["friend"] = true      # 들어와 서면 후드를 벗음 (work_screen._weird_greet)
	if not weird and tag != "":
		# 단골 (2026-12-11 사용자): 몇 번째 방문인지. 출근 모드는 _draw_weighted 가 이미 세어 둠
		if mode != "career":
			_count_visit(tag)
		p["revisit"] = int(s["seen_chars"].get(tag, 1)) - 1
		p["revisit_today"] = int(s["today_chars"].get(tag, 1)) > 1
		s["day_patients"] = int(s.get("day_patients", 0)) + 1
	# 114번이 다른 환자로 변신해서 온 날은 변신이 풀려야 도감에 오름 (work_screen._on_disguise)
	if not DB.disguised(p):
		if not weird:
			dex_exam(tag, str(p.get("exam", "")))
		dex_char(CharLib.WEIRD_TAG if weird else tag)
	s["cur_char"] = tag
	s["patient_index"] = idx + 1
	s["cur_seed"] = seed_value
	s["cur_weird"] = weird
	s["in_patient"] = true
	if weird:
		s["weird_seen"] = true
	save_career()   # 환자 입장마다 자동 저장 (확정)
	return p


## 방사선사 모드용 방문 횟수 세기 (단골 대사). 출근 모드는 _draw_weighted 안에서 셈
func _count_visit(tag: String) -> void:
	var day := int(s.get("day", 1))
	if int(s.get("today_day", 0)) != day:
		s["today_chars"] = {}
		s["today_day"] = day
	var seen: Dictionary = s.get("seen_chars", {})
	var today: Dictionary = s["today_chars"]
	seen[tag] = int(seen.get(tag, 0)) + 1
	today[tag] = int(today.get(tag, 0)) + 1
	s["seen_chars"] = seen


## 하루 최대 인원 (2026-12-11 사용자): 그날 등장 인원의 DB.DAY_CAP_MULT 배를 받으면 접수 마감
func day_cap() -> int:
	if mode == "radio":
		# 방사선사 모드: 일반 100명(2026-12-15 곽영욱 추가) + 특수 캐릭터 몫 1명 = 101명 기준 (특수 캐릭터가 늘어도 마감 인원은 그대로)
		return DB.DAY_CAP_MULT * (DB.CAST_ORDER.size() - DB.SPECIAL_CAST.size() + 1)
	return DB.DAY_CAP_MULT * DB.cast_size(int(s["day"]), false)


func day_cap_hit() -> bool:
	return int(s.get("day_patients", 0)) >= day_cap()


# ------------------------------------------------------------------ 도감 (프로필에 저장, 판이 바뀌어도 남음)

func dex_char(tag: String) -> void:
	if tag == "":
		return
	var d: Dictionary = profile.get("dex_chars", {})
	d[tag] = int(d.get(tag, 0)) + 1
	profile["dex_chars"] = d
	save_profile()


## 그 캐릭터가 찍으러 온 검사 부위를 셈 (2026-12-18 사용자: 도감 상세 보기의 "자주 찍은 영상"). 저장은 곧이어 부르는 dex_char 가 함
func dex_exam(tag: String, exam: String) -> void:
	if tag == "" or exam == "":
		return
	var d: Dictionary = profile.get("dex_exams", {})
	var mine: Dictionary = d.get(tag, {})
	mine[exam] = int(mine.get(exam, 0)) + 1
	d[tag] = mine
	profile["dex_exams"] = d


## 가장 자주 찍은 검사 [부위, 횟수]. 기록이 없으면 ["", 0]. 횟수가 같으면 DB.EXAMS 순서가 앞선 것
func dex_top_exam(tag: String) -> Array:
	var mine: Dictionary = profile.get("dex_exams", {}).get(tag, {})
	var best := ""
	var best_n := 0
	for e in DB.EXAMS:
		var n := int(mine.get(e[0], 0))
		if n > best_n:
			best = str(e[0])
			best_n = n
	return [best, best_n]


func dex_item(id: String) -> void:
	if id == "":
		return
	var d: Dictionary = profile.get("dex_items", {})
	var first := not d.has(id)
	d[id] = int(d.get(id, 0)) + 1
	profile["dex_items"] = d
	if first:
		save_profile()      # 나머지는 다음 환자 입장 때 같이 저장


## [만난 환자 수, 전체 환자 수, 찾은 금속 수, 전체 금속 수, 만난 특수 캐릭터 수, 특수 캐릭터 수] (앞의 넷은 특수 캐릭터와 그 전용 물건을 뺀 수)
func dex_counts() -> Array:
	var dc: Dictionary = profile.get("dex_chars", {})
	var di: Dictionary = profile.get("dex_items", {})
	var met := 0
	var total := 0
	var sp_met := 0
	var sp_total := 0
	for t in CharLib.tags():
		# 특수 캐릭터(101번~)는 칸은 있지만 칭호 조건 밖
		if DB.is_special(str(t)):
			sp_total += 1
			if dc.has(t):
				sp_met += 1
			continue
		total += 1
		if dc.has(t):
			met += 1
	var got := 0
	var n_items := 0
	for it in DB.dex_items():
		if str(it[0]) in DB.DEX_BONUS_ITEMS:
			continue
		n_items += 1
		if di.has(it[0]):
			got += 1
	return [met, total, got, n_items, sp_met, sp_total]


func dex_complete() -> bool:
	var c := dex_counts()
	return c[1] > 0 and c[0] >= c[1] and c[2] >= c[3]


## 등장 캐릭터 뽑기: 섞은 카드 덱처럼 한 바퀴 다 나와야 다시 섞음 (2026-12-10 사용자: 같은 캐릭터 연속·편중 금지)
## 방사선사 모드는 전원 한 덱(일반 99명 + 그 바퀴에 뽑힌 특수 캐릭터): 다 나와야 다시 섞음, 날이 바뀌어도 덱이 이어짐 (2026-12-11 사용자)
## 새로 섞을 때도 최근에 나온 캐릭터(인원의 1/3, 최대 8명)는 새 덱의 앞쪽에 오지 않게 뒤로 보냄
func draw_char(seed_value: int, cast: int) -> String:
	var pool: Array = CharLib.cast_pool(cast)
	if pool.is_empty():
		return ""
	if mode == "career":
		var kt := _draw_karma(seed_value)
		return kt if kt != "" else _draw_weighted(seed_value, pool)
	var only: bool = operator and special_only and nosave      # 판을 시작할 때 켜져 있었던 경우만
	if only:
		# 운영자 모드 "특수 캐릭터만 등장": 덱을 특수 캐릭터로만 채움 (한 바퀴 다 나와야 다시 섞는 것은 그대로)
		var sp_pool := pool.filter(func(t): return DB.is_special(str(t)))
		if sp_pool.is_empty():
			only = false
		else:
			pool = sp_pool
	var deck: Array = s.get("char_deck", [])
	var recent: Array = s.get("recent_chars", [])
	if int(s.get("deck_cast", 0)) != pool.size():
		deck = []          # 등장 인원이 바뀌면 새 인원으로 다시 섞음
	deck = deck.filter(func(t): return pool.has(t))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if deck.is_empty():
		# 특수 캐릭터(101번~)는 한 바퀴마다 DB.SPECIAL_RATE 확률로만 덱에 들어감 (2026-12-12 사용자: 일반의 3분의 1)
		deck = pool.filter(func(t): return only or not DB.is_special(str(t)) or rng.randf() < DB.SPECIAL_RATE)
		for i in range(deck.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = deck[i]
			deck[i] = deck[j]
			deck[j] = tmp
		var gap := clampi(pool.size() / 3, 1, 8)
		var head := []
		var tail := []
		for t in deck:
			if head.size() < gap and recent.slice(maxi(0, recent.size() - gap)).has(t):
				tail.append(t)
			else:
				head.append(t)
		deck = head + tail
		# 그래도 바로 앞 환자와 같으면 한 칸 뒤로
		if deck.size() > 1 and not recent.is_empty() and deck[0] == recent[-1]:
			var first = deck.pop_front()
			deck.insert(1, first)
	var tag: String = str(deck.pop_front())
	recent.append(tag)
	if recent.size() > 12:
		recent = recent.slice(recent.size() - 12)
	s["char_deck"] = deck
	s["deck_cast"] = pool.size()
	s["recent_chars"] = recent
	return tag


## 120번 업보 (2026-12-21 사용자): 출근 모드에서 징계가 DB.KARMA_AT 번 쌓여 있는 동안만, 환자마다 DB.KARMA_CHANCE 확률로 덱을 건너뛰고 들어옴.
## "다른 캐릭터들보다 확률이 많이 높아지는 거야. 무조건 나오는 게 아니라." / "환자마다 30%로 나오고, 다시는 그 출근 모드에서는 나오지 말아야 해."
## → 한 판에 딱 한 번 (s.karma_seen, 출근 저장에 같이 들어감).
## 안 나올 때는 "" (그러면 평소 뽑기). 따로 굴린 주사위라 평소 뽑기 순서는 그대로.
func _draw_karma(seed_value: int) -> String:
	if mode != "career" or tutorial or int(s.get("discipline", 0)) != DB.KARMA_AT or s.get("karma_seen", false):
		return ""          # 한 번 나왔으면 그 출근 모드 판에서는 다시 안 나옴 (2026-12-21 사용자)
	var tag := CharLib.tag_of(str(DB.KARMA_CAST[0]))
	if tag == "":
		return ""
	var day := int(s.get("day", 1))
	var recent: Array = s.get("recent_chars", [])
	if int(s.get("today_day", 0)) != day:
		s["today_chars"] = {}
		s["today_day"] = day
	var today: Dictionary = s["today_chars"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(seed_value) + ":karma")
	if rng.randf() >= DB.KARMA_CHANCE:
		return ""
	s["karma_seen"] = true
	var seen: Dictionary = s.get("seen_chars", {})
	seen[tag] = int(seen.get(tag, 0)) + 1
	today[tag] = int(today.get(tag, 0)) + 1
	recent.append(tag)
	if recent.size() > 12:
		recent = recent.slice(recent.size() - 12)
	s["seen_chars"] = seen
	s["today_chars"] = today
	s["recent_chars"] = recent
	return tag


## 출근 모드 뽑기 (2026-12-11 사용자): 날마다 인원이 늘고, 엔딩에 가까울수록 이미 나온 얼굴은 덜 나옴.
## 연속 방지(최근 인원의 1/3, 최대 8명은 제외)와 하루 최대 2번은 그대로. 가중치는 DB.old_face_weight
func _draw_weighted(seed_value: int, pool: Array) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var day := int(s.get("day", 1))
	var recent: Array = s.get("recent_chars", [])
	var seen: Dictionary = s.get("seen_chars", {})
	if int(s.get("today_day", 0)) != day:
		s["today_chars"] = {}
		s["today_day"] = day
	var today: Dictionary = s["today_chars"]
	var gap := clampi(pool.size() / 3, 1, 8)
	var near: Array = recent.slice(maxi(0, recent.size() - gap))
	var cands: Array = pool.filter(func(t): return not near.has(t) and int(today.get(t, 0)) < DB.SAME_FACE_PER_DAY)
	if cands.is_empty():
		cands = pool.filter(func(t): return not near.has(t))
	if cands.is_empty():
		cands = pool.filter(func(t): return recent.is_empty() or t != recent[-1])
	if cands.is_empty():
		cands = pool.duplicate()
	var weights: Array[float] = []
	var total := 0.0
	for t in cands:
		var w := DB.old_face_weight(day, int(seen.get(t, 0)))
		weights.append(w)
		total += w
	var r := rng.randf() * total
	var tag: String = str(cands[-1])
	for i in cands.size():
		r -= weights[i]
		if r <= 0.0:
			tag = str(cands[i])
			break
	seen[tag] = int(seen.get(tag, 0)) + 1
	today[tag] = int(today.get(tag, 0)) + 1
	recent.append(tag)
	if recent.size() > 12:
		recent = recent.slice(recent.size() - 12)
	s["seen_chars"] = seen
	s["today_chars"] = today
	s["recent_chars"] = recent
	return tag


func set_time_left(t: float) -> void:
	s["time_left"] = t


# ------------------------------------------------------------------ 결과 처리
# kind: ok / refer_ok / unneeded / skip_check / touch / left / destroyed / forced / timeout / weird
# 돌려주는 값: {"delta": int, "stop": "" | "jail" | "gameover"}

func wrong_touch(p: Dictionary) -> Dictionary:
	p["touches"] = int(p["touches"]) + 1
	if p.get("weird", false) or p.get("karma", false):
		return {"delta": 0, "left": false, "stop": ""}      # 120번 업보: 몸을 눌러도 패널티 없음, 나가지도 않음
	if p["touches"] >= 2:
		var r := _apply("left", p)
		r["left"] = true
		return r
	var unit := pay_unit(p)
	var delta := -unit
	s["total"] += delta
	s["day_deduct"] += -delta
	s["penalties"] += 1
	s["combo"] = 0
	s["week_miss"] = int(s.get("week_miss", 0)) + 1
	p["touch_penalized"] = true
	return {"delta": delta, "left": false, "stop": ""}


## 불필요 이관 차감 배수. 2026-12-18 사용자 "불필요 이관 2배 차감은 없애고" → 종합 시험에서도 평소와 같음 (그 전: 종합 시험부터 1.8배)
func unneeded_mult() -> float:
	return DB.UNNEEDED_MULT


## 출근 모드 장비 점검 날(16일차)인지
func maint_day() -> bool:
	return mode == "career" and int(s.get("day", 0)) == DB.MAINT_DAY


## 출근 모드 원장 등장일(25·26일차)인지: 원장의 VIP 환자와 갑질 쪽지가 나옴 (2026-12-20 사용자)
func boss_day() -> bool:
	return mode == "career" and DB.stage_of(int(s.get("day", 0))) >= DB.BOSS_STAGE


## 오늘 30초 넘게 붙잡으면 환자가 나가는 날인지 (출근 모드 17일차부터)
func impatient_on() -> bool:
	return DB.impatient_on(mode, int(s.get("day", 0)))


func finish_patient(kind: String, p: Dictionary) -> Dictionary:
	return _apply(kind, p)


func _apply(kind: String, p: Dictionary) -> Dictionary:
	var unit := pay_unit(p)
	var delta := 0
	var entry := {"name": p.get("name", "?"), "kind": kind, "missed": []}
	match kind:
		"ok", "refer_ok":
			delta = unit
		"karma_kill":
			# 120번 업보를 촬영으로 처치 (2026-12-21 사용자: "촬영을 눌러서 죽여야 해. 당연히 패널티 징계 없고"). 정답이라 수당은 평소 한 명분 (Claude 판단)
			delta = unit
			entry["kind"] = "ok"
		"unneeded", "forced":
			delta = -int(round(unit * unneeded_mult()))
			s["unneeded"] += 1
		"skip_check":
			# 장비회사 확인 없이 촬영하거나 이관: 결과가 맞았더라도 기본 차감 + 패널티 (크기는 Claude 제안, 사용자 확인 전)
			delta = -unit
			s["penalties"] += 1
			entry["missed"] = [str(p.get("skip_note", "장비회사 확인 누락"))]      # 엑스레이 확인 누락이면 그 이름으로
		"left":
			# 터치 1회분(-1.0P)은 이미 빠졌고, 퇴장으로 DB.LEFT_EXTRA_MULT 추가 (2026-12-15: 0.5 → 0.3, 총 1.3P). 패널티는 환자당 1회
			delta = -int(round(unit * DB.LEFT_EXTRA_MULT))
			s["discipline"] += 1
		"impatient":
			# 30초 넘게 붙잡아 환자가 화내며 나감 (2026-12-18 사용자, 출근 모드 17일차부터): 차감 + 패널티 + 징계
			delta = -int(round(unit * DB.IMPATIENT_MULT))
			s["penalties"] += 1
			s["discipline"] += 1
			entry["missed"] = [DB.IMPATIENT_WHY]
		"destroyed":
			delta = -unit * 2
			s["penalties"] += 1
			s["discipline"] += 1
			entry["missed"] = PatientGen.missed_names(p)
		"timeout", "weird", "robot_boom":
			# robot_boom: 로봇(103번)을 촬영해 폭발. 패널티·징계 없음, 수당도 없음, 콤보는 세지도 끊지도 않음 (2026-12-12 사용자)
			delta = 0
	if kind == "karma_kill":
		kind = "ok"          # 아래 셈(환자 수·콤보)은 정상 촬영과 같음
	if kind in ["ok", "refer_ok", "unneeded", "skip_check", "destroyed", "left", "forced", "impatient"]:
		s["patients_total"] += 1
		s["week_n"] = int(s.get("week_n", 0)) + 1
	# 콤보 (2026-12-11 사용자, 12-13 강화): 실수 없이 연속 5·10·13명째와 15명째부터 매번 보너스(DB.combo_pays). 시간 종료·이상한 캐릭터는 세지도 끊지도 않음
	var bonus := 0
	if kind in ["ok", "refer_ok"] and not p.get("touch_penalized", false):
		s["combo"] = int(s.get("combo", 0)) + 1
		if DB.combo_pays(int(s["combo"])):
			bonus = int(round(unit * DB.COMBO_BONUS_RATE))
			s["total"] += bonus
			s["day_bonus"] = int(s.get("day_bonus", 0)) + bonus
			s["day_combo_n"] = int(s.get("day_combo_n", 0)) + 1
	elif kind in ["ok", "refer_ok", "unneeded", "skip_check", "destroyed", "left", "forced", "impatient"]:
		s["combo"] = 0
	if kind in ["unneeded", "skip_check", "destroyed", "left", "forced", "impatient"]:
		s["week_miss"] = int(s.get("week_miss", 0)) + 1
	s["total"] += delta
	if delta > 0:
		s["day_income"] += delta
	else:
		s["day_deduct"] += -delta
	if p.get("touch_penalized", false) and kind != "left":
		entry["touch"] = true
	entry["delta"] = delta
	if kind == "unneeded":
		# 파편 이력만 보고 돌려보냈는데 사진은 깨끗했던 환자 (2026-12-14 엑스레이 열람 모니터)
		entry["missed"] = ["불필요 이관 (엑스레이 깨끗)" if p.get("xray_clear", false) else "불필요 이관"]
	if kind != "weird":
		s["log"].append(entry)
	s["in_patient"] = false
	s["cur_weird"] = false
	var stop := ""
	if mode == "career" and int(s["discipline"]) >= 10:
		stop = "jail"
	if mode == "radio" and (int(s["discipline"]) >= 1 or int(s["unneeded"]) >= 3):
		stop = "gameover"
	save_career()
	return {"delta": delta, "stop": stop, "bonus": bonus, "combo": int(s.get("combo", 0))}


func end_day() -> void:
	s["day_done"] = true
	s["in_patient"] = false
	_charge_day()
	save_career()


## 일급을 받자마자 빠지는 돈. 하루에 한 번만 (강제 종료 뒤 다시 열어도 두 번 빠지지 않게)
## 출근 모드: 숙소 임대료 / 방사선사 모드: 5일마다 보수교육비, 내고 나서 0원 이하면 종료 (2026-12-10 사용자)
func _charge_day() -> void:
	var day := int(s["day"])
	if int(s.get("charged_day", 0)) == day:
		return
	s["charged_day"] = day
	s["day_rent"] = 0
	s["day_fee"] = 0
	if mode == "career":
		# 운영자 모드 "하루 스킵"으로 끝낸 날은 임대료를 빼지 않음 (2026-12-10 사용자)
		s["day_rent"] = 0 if int(s.get("skip_day", 0)) == day else DB.rent(day)
		s["total"] = int(s["total"]) - int(s["day_rent"])
	elif day % DB.EDU_EVERY == 0:
		s["day_fee"] = DB.EDU_FEE
		s["total"] = int(s["total"]) - DB.EDU_FEE
		s["broke"] = int(s["total"]) <= 0


## 원장 뇌물: 다음 출근 전, DB.BRIBE_COST 원에 징계 1회 삭제. 하루 횟수는 DB.BRIBE_PER_DAY (0 = 무제한)
func bribes_today() -> int:
	return int(s.get("bribe_n", 0)) if int(s.get("bribe_day", 0)) == int(s["day"]) else 0


func bribe_limit_hit() -> bool:
	return DB.BRIBE_PER_DAY > 0 and bribes_today() >= DB.BRIBE_PER_DAY


func can_bribe() -> bool:
	return mode == "career" and int(s["discipline"]) >= 1 and int(s["total"]) >= DB.BRIBE_COST and not bribe_limit_hit()


func bribe() -> bool:
	if not can_bribe():
		return false
	var n := bribes_today()
	s["total"] = int(s["total"]) - DB.BRIBE_COST
	s["discipline"] = int(s["discipline"]) - 1
	s["bribes"] = int(s.get("bribes", 0)) + 1
	s["bribe_day"] = int(s["day"])
	s["bribe_n"] = n + 1
	save_career()
	return true


## 급여명세서 뒤 [출근]을 눌렀을 때. 돌려주는 값: "" 이면 다음 날 진행, 아니면 엔딩 id
func on_clock_in() -> String:
	if mode == "radio":
		s["day"] = int(s["day"]) + 1
		return ""
	# 수습 기간(처음 3근무일)에는 마이너스여도 조기 해고하지 않음 (2026-12-13 사용자)
	if int(s["total"]) < 0 and not DB.trainee(int(s["day"])):
		return _final("early")
	s["day"] = int(s["day"]) + 1
	# 주말은 플레이 없이 지나감 (2026-12-11 사용자). 지나간 주말은 화면에 한 줄씩 보여 주고 지움
	var off := []
	while DB.is_weekend(int(s["day"])) and int(s["day"]) < LAST_DAY:
		off.append(int(s["day"]))
		s["day"] = int(s["day"]) + 1
	s["weekend"] = off
	if not off.is_empty():
		# 주말 자막에 붙는 한 줄 요약 (2026-12-11 사용자): 이번 주 환자 수와 실수 횟수
		s["week_sum"] = {"n": int(s.get("week_n", 0)), "miss": int(s.get("week_miss", 0))}
		s["week_n"] = 0
		s["week_miss"] = 0
	s["day_done"] = false
	s["started_day"] = false
	save_career()
	return ""


## 하루가 끝난 직후 (급여명세서 전). 31일차면 엔딩 id
func after_day_end() -> String:
	if mode == "radio":
		return ""
	if int(s["day"]) >= LAST_DAY:
		if int(s["total"]) < 0:
			return _final("volunteer")
		return _final(_salary_ending())
	return ""


func _salary_ending() -> String:
	var t: int = s["total"]
	var pen: int = s["penalties"]
	if t >= DB.END_HOME and pen == 0:
		return "home"
	if t >= DB.END_LUXURY:
		return "luxury"
	if t >= DB.END_PROMO and pen <= DB.END_PEN_CAP:
		return "promo"
	if t >= DB.END_DECENT and pen <= DB.END_PEN_CAP:
		return "decent"
	if t >= DB.END_DECENT:
		return "mom"
	return "fired"


## 안경을 쓴 판은 감옥 수감 외 모두 조기 해고 2 (확정)
func _final(id: String) -> String:
	if s.get("glasses_used", false) and id != "jail" and id != "dumbworld":
		return "early2"
	return id


func jail_ending() -> String:
	return "jail"


func wear_glasses() -> void:
	s["glasses_used"] = true
	save_career()


func _exit_tree() -> void:
	Lang.shutdown()


func won(n: int) -> String:
	var neg := n < 0
	var a := str(abs(n))
	var out := ""
	var c := 0
	for i in range(a.length() - 1, -1, -1):
		out = a[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if neg else "") + out + "원"
