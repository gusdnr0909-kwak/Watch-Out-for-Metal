extends Node
## 완주 봇 (2026-12-17 완성도 점검에서 만듦): 실제 화면 흐름 그대로 처음부터 끝까지 플레이해 보는 자동 점검.
## 오프닝 → (튜토리얼) → 브리핑·매뉴얼 → 근무 → 급여명세서 → 주말 → … → 엔딩 → 타이틀, 방사선사 모드는 게임 오버 → 랭킹 등록까지.
## 자체 점검(--selftest)은 조각을 하나씩 보고, 이 봇은 그 조각들이 이어져 끝까지 가는지를 봄. CI(.github/workflows/release.yml)가 돌림.
##
## 쓰는 법 (저장 기록을 지우고 시작하므로 꼭 따로 둔 저장 폴더에서. --wipe-saves-ok 가 없으면 아무것도 안 하고 끝남):
##   XDG_DATA_HOME=/tmp/bot godot --headless res://tests/playthrough_bot.tscn -- --wipe-saves-ok --bot=career --skill=1.0 --tutorial --expect=home
## 인자: --bot=career|radio  --skill=0.0~1.0 (환자를 제대로 처리할 확률)  --runs=N  --tutorial  --seed=N  --speed=N
##       --expect=엔딩id (그 엔딩을 못 보면 실패)
## 끝나면 "BOT ALL DONE" (종료 코드 0). 화면이 400 게임초 동안 안 바뀌면 "BOT STUCK" (1). 로그의 "SCRIPT ERROR" 도 같이 볼 것.
## 여러 개를 동시에 돌릴 땐 XDG_DATA_HOME 을 서로 다르게. headless 로그의 'Parameter "m" is null' 은 그림 장치가 없어서 나는 것이라 무시.
## 한계: 112번 지퍼 벗기기는 못 해서 이관으로 넘기고, 엑스레이는 본 것으로만 표시함.

const WorkScreen := preload("res://scripts/work/work_screen.gd")
const StoryPlayer := preload("res://scripts/story/story_player.gd")
const ManualScreen := preload("res://scripts/screens/manual_screen.gd")

var speed := 12.0
var main: Node
var bot_mode := "career"
var skill := 1.0
var runs := 1
var want_tutorial := false
var expect := ""
var wipe_ok := false
var rng := RandomNumberGenerator.new()

var t := 0.0
var next_at := 1.0
var started := false
var last_p = null
var queue: Array = []
var hold := 0.0
var sig := ""
var sig_t := 0.0
var run_no := 0
var st := {}
var seen_screens := {}
var max_day := 0
var radio_days := 0


func _ready() -> void:
	rng.seed = 12345
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bot="):
			bot_mode = a.substr(6)
		elif a.begins_with("--skill="):
			skill = float(a.substr(8))
		elif a.begins_with("--runs="):
			runs = int(a.substr(7))
		elif a.begins_with("--seed="):
			rng.seed = int(a.substr(7))
		elif a.begins_with("--speed="):
			speed = float(a.substr(8))
		elif a == "--tutorial":
			want_tutorial = true
		elif a.begins_with("--expect="):
			expect = a.substr(9)
		elif a == "--wipe-saves-ok":
			wipe_ok = true
	if not wipe_ok:
		print("BOT: 저장 기록을 지우고 시작하는 점검입니다. 따로 둔 저장 폴더에서 --wipe-saves-ok 를 붙여 실행하세요.")
		set_process(false)
		get_tree().quit(2)
		return
	seed(rng.seed)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)


func _process(delta: float) -> void:
	Engine.time_scale = speed
	t += delta
	if t < next_at:
		return
	next_at = t + 0.25
	_tick()


func _start_run() -> void:
	run_no += 1
	st = {"patients": 0, "ok": 0, "bad": 0, "bribes": 0}
	last_p = null
	queue.clear()
	max_day = 0
	radio_days = 0
	Game.reset_records()
	if bot_mode == "career":
		Game.profile["tutorial_asked"] = not want_tutorial
		main._start_career()
	else:
		main._start_radio()
	print("BOT run ", run_no, " start mode=", bot_mode, " skill=", skill)


func _buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button and (c as Button).is_visible_in_tree() and not (c as Button).disabled:
			out.append(c)
		_buttons(c, out)


func _tick() -> void:
	var cur = main.cur
	if not started:
		if cur and cur.has_meta("skip_intro"):
			(cur.get_meta("skip_intro") as Callable).call()
			return
		started = true
		_start_run()
		return
	if cur == null or not is_instance_valid(cur):
		return
	# 멈춤 감지: 같은 화면에서 아무 변화 없이 오래 있으면 실패
	var now_sig := str(cur.get_instance_id()) + ":" + str(st.get("patients", 0)) + ":" + str(Game.s.get("day", 0)) + ":" + str(queue.size())
	if now_sig == sig:
		sig_t += 0.25
		if sig_t > 400.0:
			print("BOT STUCK at screen ", cur.get_script().resource_path if cur.get_script() else cur.get_class(), " day=", Game.s.get("day"), " busy=", cur.get("busy"), " running=", cur.get("running"))
			get_tree().quit(1)
	else:
		sig = now_sig
		sig_t = 0.0
	if cur.get_script() == WorkScreen:
		seen_screens["work"] = true
		_work_tick(cur)
		return
	if cur.get_script() == StoryPlayer:
		seen_screens["story"] = true
		cur._advance()
		return
	if cur.has_meta("skip_intro"):
		(cur.get_meta("skip_intro") as Callable).call()
		return
	if cur.has_meta("advance"):
		seen_screens["weekend"] = true
		(cur.get_meta("advance") as Callable).call()
		return
	for ch in cur.get_children():
		if ch.get_script() == ManualScreen:
			seen_screens["manual"] = true
			ch.closed.emit()
			return
	var bs: Array = []
	_buttons(cur, bs)
	var by := {}
	for b in bs:
		by[(b as Button).text] = b
	# 타이틀에 돌아옴 = 한 판 끝
	for k in by:
		if str(k).begins_with("방사선사 모드"):
			_run_done()
			return
	if cur.find_child("TutorialYes", true, false):
		seen_screens["tutorial_ask"] = true
		(cur.find_child("TutorialYes" if want_tutorial else "TutorialNo", true, false) as Button).pressed.emit()
		return
	var bribe = cur.find_child("BribeButton", true, false)
	if bribe and not (bribe as Button).disabled and int(Game.s.get("discipline", 0)) >= 6:
		st["bribes"] += 1
		(bribe as Button).pressed.emit()
		return
	for name in ["근무 평가 보기", "결과 보기", "출근", "다음 날", "확인", "출근하기", "랭킹 등록", "돌아가기"]:
		if by.has(name):
			seen_screens["btn:" + name] = true
			if name in ["출근", "근무 평가 보기"]:
				print("BOT day ", Game.s.get("day"), " done  total=", Game.s.get("total"), " pen=", Game.s.get("penalties"), " disc=", Game.s.get("discipline"), " patients=", st["patients"])
			if name == "다음 날":
				radio_days += 1
				if radio_days >= 12:
					print("BOT radio: 12일 버팀, 스스로 퇴근")
					(by["타이틀로"] as Button).pressed.emit()
					return
			(by[name] as Button).pressed.emit()
			return


func _run_done() -> void:
	print("BOT run ", run_no, " finished  mode=", bot_mode, " endings_seen=", Game.profile.get("seen"), " patients=", st["patients"], " ok=", st["ok"], " bad=", st["bad"],
		" bribes=", st["bribes"], " last_total=", Game.s.get("total"), " max_day=", max_day, " screens=", seen_screens.keys())
	if run_no >= runs:
		if expect != "" and not (expect in (Game.profile.get("seen", []) as Array)):
			print("BOT FAIL: 기대한 엔딩 ", expect, " 을 보지 못함 ", Game.profile.get("seen"))
			get_tree().quit(1)
			return
		print("BOT ALL DONE")
		get_tree().quit(0)
		return
	_start_run()


func _work_tick(w: Control) -> void:
	max_day = maxi(max_day, int(Game.s.get("day", 0)))
	if not w.running or w.paused:
		return
	if w.junk_on:
		w._junk_hangup()
		return
	if w.busy:
		return
	var p: Dictionary = w.p
	if p.is_empty():
		return
	if last_p == null or not is_same(p, last_p):
		last_p = p
		st["patients"] += 1
		queue = _plan(p)
		return
	if hold > t:
		return
	if queue.is_empty():
		return
	var a: Array = queue.pop_front()
	match a[0]:
		"wait":
			hold = t + float(a[1])
		"change":
			w._on_touched("change", 0)
		"item":
			w._on_touched("item", int(a[1]))
		"wrong":
			w._on_touched("wrong", 0)
		"poof":
			if DB.disguised(p):
				w.stage._poof_start()
		"equip":
			w._on_touched("equip", -1)      # 딸려 온 철제 장비를 MRI용으로 (2026-12-20)
		"vendor":
			w._on_vendor()
		"xray":
			p["xray_seen"] = true
		"scan":
			w._on_scan()
		"refer":
			w._on_refer()


func _plan(p: Dictionary) -> Array:
	var q: Array = [["wait", 0.5]]
	var good := rng.randf() < skill
	if p.get("weird", false):
		q.append(["refer"])
		return q
	if p.get("karma", false):
		print("BOT karma (120) day ", Game.s.get("day"), " disc=", Game.s.get("discipline"))      # 촬영으로 처치하면 됨: 아래 평소 순서 그대로
	if DB.disguised(p):
		q.append(["poof"])
		q.append(["wait", 3.0])
	if rng.randf() >= skill and rng.randf() < 0.3:
		q.append(["wrong"])
		q.append(["wait", 0.6])
	if good or rng.randf() < 0.9:
		q.append(["change"])
		q.append(["wait", 0.4])
		q.append(["change"])       # 수줍은 환자는 두 번
		for k in int(p.get("deaf_need", 0)):
			q.append(["wait", 0.8])
			q.append(["change"])   # 119번: 알아들을 때까지 (3~7번째에 됨)
		q.append(["wait", 1.6])
	for i in (p["items"] as Array).size():
		if good or rng.randf() < 0.75:
			q.append(["item", i])
			q.append(["wait", 0.3])
			q.append(["item", i])   # 버티는 물건은 두 번
			q.append(["wait", 0.3])
	if PatientGen.equip_risk(p) and (good or rng.randf() < 0.75):
		q.append(["equip"])
		q.append(["wait", 0.3])
	var v: Dictionary = p.get("vendor", {})
	if Game.stage() >= DB.VENDOR_STAGE and (v.get("need", false) and (good or rng.randf() < 0.5)):
		q.append(["vendor"])
		q.append(["wait", 0.5])
	if p.get("xray_need", false) and (good or rng.randf() < 0.5):
		q.append(["xray"])
	var refer: bool = bool(p["refer"])
	if p.get("zipper", false) and not p.get("peeled", false):
		refer = true        # 지퍼 벗기기는 봇이 못 함 → 이관으로 넘김
	if not good and rng.randf() < 0.5:
		refer = not refer
	if refer and Game.stage() < DB.REFER_STAGE:
		refer = false
	q.append(["refer"] if refer else ["scan"])
	if good:
		st["ok"] += 1
	else:
		st["bad"] += 1
	return q
