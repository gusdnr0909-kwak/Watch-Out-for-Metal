extends Control
## 근무 화면. 왼쪽 캐릭터, 오른쪽 보드판, 위 근무 정보.
## 환자는 라운드 시간이 끝날 때까지 계속 들어옵니다 (확정).
## 출근 모드: ESC·매뉴얼 열면 시간 정지. 방사선사 모드: 시간 계속 흐름 (확정).

signal day_over
signal stopped(kind: String)     # jail / gameover
signal quit_to_title

const STAGE_W := 500   # 캐릭터 영역 가로 축소 (2026-12-05 사용자)
const HUD_H := 52

var stage: Control
var board: Control
var dim: Control                # 촬영 중 보드판·정보창을 덮는 그늘
var hud: Control
var l_day: Label
var l_time: Label
var l_today: Label
var l_total: Label
var l_pen: Label
var l_disc: Label
var save_icon: Label
var glasses_btn: Button
var skip_btn: Button
var glasses_anim: Control
var toasts: VBoxContainer
var pause_layer: Control
var manual_layer: Control
var mag: Control   # 돋보기 도구 (트레이에서 끌어 씀)
var phone: TextureRect     # 장비회사 콜: 사용자가 준 스마트폰(통화 중) 그림이 아래에서 올라옴
var phone_ring := -1.0     # 신호가 가는 동안(초). 이 동안 폰이 진동
var phone_tw: Tween
var phone_bubble: Label   # 장비회사 직원 말: 폰 바로 위 말풍선 (2026-12-10 사용자)
const PHONE_TEX := preload("res://assets/tools/phone_call.png")

var p := {}
var basket := 0
var busy := true
var running := false
var paused := false
var time_left := 0.0
var save_flash := 0.0
var glasses_on := false
var glasses_t := -1.0
var t := 0.0
var idle_t := 0.0     # 환자가 기다린 시간: 오래 아무것도 안 하면 한마디 (대사용)
const IDLE_SEC := 25.0
var _save_tick := 0.0


func _ready() -> void:
	UI.full(self)
	UI.wall_bg(self)
	stage = preload("res://scripts/work/character_stage.gd").new()
	stage.position = Vector2(0, 52)
	stage.size = Vector2(STAGE_W, 668)
	add_child(stage)
	stage.touched.connect(_on_touched)
	stage.scan_finished.connect(_on_scan_done)
	board = preload("res://scripts/work/board.gd").new()
	board.position = Vector2(STAGE_W, HUD_H)
	board.size = Vector2(1280 - STAGE_W, 720 - HUD_H)
	add_child(board)
	board.scan_pressed.connect(_on_scan)
	board.refer_pressed.connect(_on_refer)
	board.vendor_pressed.connect(_on_vendor)
	mag = preload("res://scripts/work/magnifier.gd").new()
	mag.tray_rect = Rect2(board.position + board.tray_rect.position, board.tray_rect.size)
	add_child(mag)
	phone = TextureRect.new()
	phone.texture = PHONE_TEX
	phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phone.size = PHONE_TEX.get_size()
	phone.pivot_offset = phone.size * 0.5
	phone.position = _phone_pos(false)
	phone.visible = false
	add_child(phone)
	phone_bubble = UI.label(null, "", 17, UI.INK)
	phone_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phone_bubble.visible = false
	add_child(phone_bubble)
	_build_hud()
	# 촬영 중에는 보드판과 정보창이 그늘져 어두워짐 (2026-12-09 사용자)
	dim = Control.new()
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(dim)
	for r in [Rect2(0, 0, 1280, HUD_H), Rect2(STAGE_W, HUD_H, 1280 - STAGE_W, 720 - HUD_H)]:
		var cr := ColorRect.new()
		cr.color = Color(0.03, 0.05, 0.07, 0.72)
		cr.position = r.position
		cr.size = r.size
		cr.mouse_filter = Control.MOUSE_FILTER_STOP
		dim.add_child(cr)
	dim.modulate.a = 0.0
	dim.visible = false
	add_child(dim)
	toasts = UI.vbox(self, 4)
	toasts.position = Vector2(100, 64)
	toasts.size = Vector2(300, 10)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_pause()


func _build_hud() -> void:
	hud = UI.panel(self, Rect2(0, 0, 1280, HUD_H), UI.PAPER, UI.INK, 0)
	var row := UI.hbox(hud, 16)
	row.position = Vector2(12, 12)
	l_day = UI.label(row, "", 20, UI.INK, UI.bold())
	l_time = UI.label(row, "", 20, UI.INK, UI.bold())
	l_today = UI.label(row, "", 16)
	l_total = UI.label(row, "", 16)
	l_pen = UI.label(row, "", 16, UI.MUTED)
	l_disc = UI.label(row, "", 16, UI.RED_D)
	save_icon = UI.label(hud, "▣", 18, UI.MUTED)
	save_icon.position = Vector2(1280 - 92, 13)
	var man := UI.button(hud, "?", "plain", 16)
	UI.place(man, Vector2(1280 - 70, 9), Vector2(30, 32))
	man.tooltip_text = "매뉴얼"
	man.pressed.connect(func(): _open_manual())
	var pa := UI.button(hud, "Ⅱ", "plain", 16)
	UI.place(pa, Vector2(1280 - 36, 9), Vector2(30, 32))
	pa.pressed.connect(func(): _set_paused(true))
	# 운영자 모드: 하루 스킵 (출근 모드에서만. 지금 하루를 바로 끝내고 급여명세서로)
	if DB.OPERATOR_MODE and Game.mode != "radio":
		skip_btn = UI.button(hud, "하루 스킵 ▶▶", "plain", 14)
		UI.place(skip_btn, Vector2(1280 - 92 - 124, 9), Vector2(116, 32))
		skip_btn.pressed.connect(_skip_day)
	# 안경집 (멍청이 월드 엔딩 뒤 해금: 확정)
	glasses_btn = UI.button(self, "", "dark", 14)
	UI.place(glasses_btn, Vector2(960, 11), Vector2(94, 30))
	glasses_btn.text = "안경집"
	glasses_btn.pressed.connect(_toggle_glasses)
	glasses_btn.visible = false
	glasses_anim = Control.new()
	glasses_anim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glasses_anim.position = Vector2(960, 41)
	glasses_anim.size = Vector2(94, 90)
	glasses_anim.draw.connect(_draw_glasses)
	add_child(glasses_anim)


func _draw_glasses() -> void:
	if glasses_t < 0:
		return
	# AI 글라스(사용자 디자인을 도트로 재해석)가 안경집에서 위로 올라옴 (확정)
	var k: float = clamp(glasses_t / 0.6, 0.0, 1.0)
	var y: float = 40.0 - 36.0 * (1.0 - pow(1.0 - k, 3))
	var tex := UI.glasses_tex()
	var sz := tex.get_size() * 1.5
	var pos := Vector2((glasses_anim.size.x - sz.x) * 0.5, y)
	glasses_anim.draw_texture_rect(tex, Rect2(pos, sz), false)
	# 렌즈 위로 흐르는 청록 빛
	var col := Color("#9ffff1")
	var sweep := fmod(t * 1.4, 1.6) - 0.3
	for i in 3:
		var x := pos.x + sz.x * (sweep + i * 0.03)
		if x > pos.x + 4 and x < pos.x + sz.x - 4:
			glasses_anim.draw_rect(Rect2(x, pos.y + 6, 3, sz.y - 12), Color(col, 0.55 - i * 0.15))


func _build_pause() -> void:
	pause_layer = ColorRect.new()
	(pause_layer as ColorRect).color = Color(0.1, 0.14, 0.16, 0.6)
	UI.full(pause_layer)
	pause_layer.visible = false
	add_child(pause_layer)
	var box := UI.panel(pause_layer, Rect2(440, 140, 400, 440))
	var v := UI.vbox(box, 12)
	v.position = Vector2(40, 28)
	v.size = Vector2(320, 390)
	var title := UI.label(v, "일시 정지", 26, UI.INK, UI.bold())
	title.name = "Title"
	var note := UI.label(v, "", 14, UI.MUTED, UI.small())
	note.name = "Note"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(320, 0)
	var b1 := UI.button(v, "계속", "primary", 20)
	b1.pressed.connect(func(): _set_paused(false))
	var b2 := UI.button(v, "매뉴얼", "plain", 20)
	b2.pressed.connect(func(): _open_manual())
	var vol_row := UI.hbox(v, 10)
	UI.label(vol_row, "소리", 18)
	var sl := HSlider.new()
	sl.min_value = 0
	sl.max_value = 1
	sl.step = 0.05
	sl.value = float(Game.profile.get("volume", 0.8))
	sl.custom_minimum_size = Vector2(220, 24)
	sl.value_changed.connect(func(v2):
		Game.profile["volume"] = v2
		AudioServer.set_bus_volume_db(0, linear_to_db(max(0.001, v2)))
		Game.save_profile())
	vol_row.add_child(sl)
	# 글씨 크기 3단계 (2026-12-09 사용자): 보드판 서류 글씨에 적용
	var fs_row := UI.hbox(v, 6)
	var fs_l := UI.label(fs_row, "글씨", 18)
	fs_l.custom_minimum_size = Vector2(48, 0)
	var fs_btns: Array = []
	for i in 3:
		var fb := UI.button(fs_row, ["작게", "보통", "크게"][i], "plain", [14, 17, 20][i])
		fb.custom_minimum_size = Vector2(84, 40)
		fs_btns.append(fb)
	var mark := func():
		var cur := int(Game.profile.get("font_size", 1))
		for i in 3:
			var on: bool = i == cur
			(fs_btns[i] as Button).add_theme_stylebox_override("normal", UI.box(UI.TEAL if on else UI.PAPER, UI.INK, 2, 0 if on else 3))
			(fs_btns[i] as Button).add_theme_color_override("font_color", Color.WHITE if on else UI.INK)
	for i in 3:
		var idx: int = i
		(fs_btns[i] as Button).pressed.connect(func():
			Game.profile["font_size"] = idx
			Game.save_profile()
			board.apply_font()
			mark.call()
			Sfx.play("page"))
	mark.call()
	var b3 := UI.button(v, "타이틀로", "danger", 20)
	b3.pressed.connect(func():
		_set_paused(false)
		running = false
		stage.clear()
		_set_dim(false)
		Engine.time_scale = 1.0
		quit_to_title.emit())
	manual_layer = preload("res://scripts/screens/manual_screen.gd").new()
	manual_layer.visible = false
	add_child(manual_layer)
	manual_layer.closed.connect(func():
		manual_layer.visible = false
		if not pause_layer.visible:
			paused = false)


func _set_paused(on: bool) -> void:
	pause_layer.visible = on
	paused = on
	var note: Label = pause_layer.find_child("Note", true, false)
	if Game.mode == "radio":
		note.text = "방사선사 모드는 일시 정지 중에도 시간이 흐릅니다. 타이틀로 나가면 이번 판은 끝나고 결과로 갑니다."
	else:
		note.text = "출근 모드는 일시 정지 중 시간이 멈춥니다. 진료 중에 나가면 지금 환자는 다음에 불필요 이관으로 처리됩니다."
	Sfx.play("click")


func _open_manual() -> void:
	manual_layer.open(Game.stage())
	manual_layer.visible = true
	paused = true


# ------------------------------------------------------------------ 하루 흐름

## fresh: 새 날 시작이면 true, 저장에서 이어하면 false
func begin(fresh: bool) -> void:
	if fresh:
		Game.start_day()
	time_left = float(Game.s["time_left"])
	if time_left <= 0:
		time_left = Game.round_seconds()
	_set_dim(false)
	glasses_btn.visible = bool(Game.profile.get("glasses", false)) and Game.mode == "career"   # 방사선사 모드에는 안경집 없음 (확정)
	glasses_on = false
	glasses_t = -1.0
	stage.glasses = false
	board.set_glasses(false)
	mag.dock()
	running = true
	paused = false
	pause_layer.visible = false
	_refresh_hud()
	if Game.forced_quit_note != "":
		toast(Game.forced_quit_note, UI.RED_D, 4.5)
		Game.forced_quit_note = ""
	_next()


func _next() -> void:
	stage.clear()
	_phone_down()
	if time_left <= 0:
		_end_day()
		return
	p = Game.next_patient()
	idle_t = 0.0
	save_flash = 1.0
	Sfx.play("save", 1.0, -8.0)
	stage.set_patient(p)
	board.set_patient(p, Game.stage())
	basket = 0
	board.set_basket(0)
	board.set_scan_enabled(true)   # 일상복 그대로도 촬영은 눌림: 대신 통째로 박살 (2026-12-09 사용자)
	if p.get("weird", false):
		board.set_scan_enabled(false)   # 이상한 캐릭터는 진료과로 이관만 가능 (2026-12-10 사용자)
	busy = true
	Sfx.play("steps")
	stage.walk_in(func():
		busy = false
		Sfx.voice(float(p.get("voice", 1.0)), 5)
		if p.get("weird", false):
			stage.say(DB.WEIRD_LINES[randi() % DB.WEIRD_LINES.size()], 3.0)
		else:
			stage.say(DB.line_for("enter", p), 2.0))
	_refresh_hud()


func _on_touched(kind: String, index: int) -> void:
	if busy or paused or not running:
		return
	idle_t = 0.0
	match kind:
		"change":
			if not p.get("changed", false):
				stage.change_clothes()
				Sfx.play("gown")
				toast("검사복으로 환복", UI.TEAL_D)
				var who := p
				get_tree().create_timer(0.6).timeout.connect(func():
					if who == p and randf() < 0.7:
						stage.say(DB.line_for("change", p), 1.8))
		"item":
			var it: Dictionary = p["items"][index]
			if it["removed"]:
				return
			stage.remove_item(index)
			basket += 1
			board.set_basket(basket)
			var verb := "뺌"
			match it.get("action", "remove"):
				"peel":
					verb = "뗌"
					Sfx.play("remove", 0.8)
				"cool":
					verb = "찬 물수건 조치"
					Sfx.play("gown", 1.4)
				_:
					Sfx.play("remove")
			if it["kind"] == "layered":
				verb = "벗김"
			toast("%s %s" % [it["name"], verb], UI.MUTED, 1.6)
			if randf() < 0.45:
				stage.say(DB.line_for("item", p), 1.6)
		"wrong":
			var r: Dictionary = Game.wrong_touch(p)
			Sfx.voice(float(p.get("voice", 1.0)) * 1.5, 3)
			Sfx.play("buzz", 1.4, -6.0)
			if r.get("left", false):
				busy = true
				stage.say(DB.line_for("angry", p), 2.2)
				toast("%s  환자 퇴장 · 징계" % Game.won(-int(round(Game.pay_unit() * 0.5))), UI.RED_D, 2.5)
				_refresh_hud()
				stage.walk_out(true, func(): _after(r))
			else:
				stage.say(DB.line_for("wrong", p), 1.6)
				toast("%s  잘못된 터치" % Game.won(int(r["delta"])), UI.RED, 1.8)
				_refresh_hud()
		"weird":
			Sfx.play("glitch")
			stage.say(DB.WEIRD_LINES[randi() % DB.WEIRD_LINES.size()], 2.4)
			save_flash = 1.0
		"weird_change":
			# 검사복은 끝까지 거부: 붉게 반짝 + 말풍선. 진료과로 이관만 가능 (2026-12-10 사용자)
			Sfx.play("glitch")
			Sfx.play("buzz")
			stage.say(DB.WEIRD_REFUSE[randi() % DB.WEIRD_REFUSE.size()], 2.2)
			save_flash = 1.0


func _set_dim(on: bool) -> void:
	if dim == null:
		return
	dim.visible = true
	var tw := dim.create_tween()
	tw.tween_property(dim, "modulate:a", 1.0 if on else 0.0, 0.3 if on else 0.2)
	if not on:
		tw.tween_callback(func(): dim.visible = false)


func _on_scan() -> void:
	if busy or paused or not running or p.get("weird", false):
		return
	busy = true
	mag.dock()
	_set_dim(true)
	stage.start_scan(PatientGen.judge_scan(p))


## 장비회사 확인이 필요한데 콜을 안 한 환자인지
func _skipped_check() -> bool:
	var v: Dictionary = p.get("vendor", {})
	return v.get("need", false) and not v.get("called", false)


## 장비회사 콜: 통화하는 동안에도 근무 시계는 흐릅니다. 답은 버튼에 남습니다.
func _on_vendor() -> void:
	if busy or paused or not running or p.is_empty() or p.get("weird", false):
		return
	if Game.stage() < DB.VENDOR_STAGE:
		return          # 아직 잠긴 버튼
	var v: Dictionary = p.get("vendor", {})
	if v.get("called", false) or p.get("vendor_none", false):
		return
	busy = true
	board.set_vendor_result("통화 중…")
	_phone_up()
	for i in 3:
		get_tree().create_timer(0.1 + i * 0.7).timeout.connect(func(): Sfx.play("tick", 1.6, -4.0))
	get_tree().create_timer(DB.VENDOR_CALL_SEC).timeout.connect(_vendor_answer.bind(p))


## 폰 자리: 캐릭터와 보드판 사이(돋보기 아래) 가운데 칸의 아래쪽. 숨을 때는 화면 밖 아래
func _phone_pos(shown: bool) -> Vector2:
	var left := float(STAGE_W)
	var right: float = board.position.x + board.CLIPBOARD.position.x
	var x := left + (right - left - phone.size.x) * 0.5
	return Vector2(x, 720.0 - phone.size.y - 14.0 if shown else 732.0)


## 폰 위 말풍선. 폰이 올라와 있는 동안만 보임
func _phone_say(text: String, col: Color) -> void:
	phone_bubble.text = _wrap(text, 22)
	phone_bubble.add_theme_color_override("font_color", UI.INK)
	var bg := UI.box(Color.WHITE, col, 3, 2)
	bg.content_margin_left = 10
	bg.content_margin_right = 10
	bg.content_margin_top = 6
	bg.content_margin_bottom = 6
	phone_bubble.add_theme_stylebox_override("normal", bg)
	phone_bubble.size = Vector2.ZERO
	phone_bubble.reset_size()
	phone_bubble.visible = true
	_place_phone_bubble()


## 띄어쓰기 기준으로 한 줄 n 글자 안쪽에서 줄바꿈
func _wrap(text: String, n: int) -> String:
	var out := []
	var line := ""
	for word in text.split(" "):
		if line != "" and (line + " " + word).length() > n:
			out.append(line)
			line = word
		else:
			line = word if line == "" else line + " " + word
	if line != "":
		out.append(line)
	return "\n".join(out)


func _place_phone_bubble() -> void:
	if not phone_bubble.visible:
		return
	var sz := phone_bubble.size
	var x: float = phone.position.x + phone.size.x * 0.5 - sz.x * 0.5
	x = clampf(x, float(STAGE_W) - 60.0, 1276.0 - sz.x)
	phone_bubble.position = Vector2(x, phone.position.y - sz.y - 10.0)


func _phone_up() -> void:
	if phone_tw:
		phone_tw.kill()
	phone.visible = true
	phone.rotation = 0.0
	phone.modulate = Color.WHITE
	phone.position = _phone_pos(false)
	phone_ring = 0.0
	phone_tw = phone.create_tween()
	phone_tw.tween_property(phone, "position", _phone_pos(true), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	phone_bubble.visible = false
	phone_tw.tween_callback(func(): _phone_say("뚜르르…", UI.MUTED))


func _phone_down(after := 0.0) -> void:
	phone_ring = -1.0
	if phone == null or not phone.visible:
		return
	if after <= 0.0:
		phone_bubble.visible = false
	if phone_tw:
		phone_tw.kill()
	phone.rotation = 0.0
	phone_tw = phone.create_tween()
	phone_tw.tween_interval(after)
	phone_tw.tween_callback(func(): phone_bubble.visible = false)
	phone_tw.tween_property(phone, "position", _phone_pos(false), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	phone_tw.tween_callback(func(): phone.visible = false)


func _vendor_answer(who: Dictionary) -> void:
	if who != p or not running:
		return          # 통화 중에 근무가 끝났거나 환자가 바뀜
	busy = false
	phone_ring = -1.0
	phone.rotation = 0.0
	var v: Dictionary = p.get("vendor", {})
	if v.get("need", false):
		v["called"] = true
		var ok: bool = v.get("ok", false)
		board.set_vendor_result("콜: 촬영 가능" if ok else "콜: 촬영 불가")
		_phone_say("장비회사: " + str(v.get("say", "")), UI.TEAL_D if ok else UI.RED_D)
		_phone_down(4.5)
		Sfx.play("page")
	else:
		p["vendor_none"] = true
		board.set_vendor_result("콜: 해당 없음")
		var pool: Array = DB.VENDOR_NONE_LINES.get(str(p.get("vendor_ctx", "none")), DB.VENDOR_NONE_LINES["none"])
		_phone_say("장비회사: " + str(pool[randi() % pool.size()]), UI.MUTED)
		_phone_down(3.0)
		Sfx.play("buzz", 1.2, -8.0)


func _on_scan_done(judge: Dictionary) -> void:
	var kind := "ok" if judge["ok"] else "destroyed"
	if kind == "ok" and _skipped_check():
		kind = "skip_check"
	if p.get("weird", false):
		kind = "weird"
	var r: Dictionary = Game.finish_patient(kind, p)
	if kind == "destroyed":
		var what := "신체 파괴"
		if not judge["hits"].is_empty() and judge["hits"][0]["destroy"] == "whole":
			what = "일상복 그대로 촬영 · 전신 파괴"
		elif judge.get("medical", false):
			what = "의료 사고"
		toast("%s  %s · 징계" % [Game.won(int(r["delta"])), what], UI.RED_D, 3.0)
	elif kind == "ok":
		toast("+%s  촬영 완료" % Game.won(int(r["delta"])), UI.TEAL_D, 2.0)
		Sfx.play("coin_up")
	elif kind == "skip_check":
		toast("%s  장비회사 확인 없이 촬영" % Game.won(int(r["delta"])), UI.RED, 2.6)
		Sfx.play("coin_down")
	stage.clear()
	_set_dim(false)
	_after(r)


func _on_refer() -> void:
	if busy or paused or not running:
		return
	if Game.stage() < DB.REFER_STAGE:
		return          # 아직 잠긴 버튼
	busy = true
	var kind := "refer_ok" if p["refer"] else "unneeded"
	if _skipped_check():
		kind = "skip_check"
	if p.get("weird", false):
		kind = "weird"
	var r: Dictionary = Game.finish_patient(kind, p)
	board.show_stamp("진료과로 이관")
	if not p.get("weird", false):
		stage.say(DB.line_for("refer", p), 1.6)
	if kind == "refer_ok":
		toast("+%s  진료과로 이관" % Game.won(int(r["delta"])), UI.TEAL_D, 2.0)
		Sfx.play("coin_up")
	elif kind == "unneeded":
		toast("%s  불필요 이관" % Game.won(int(r["delta"])), UI.RED, 2.2)
		Sfx.play("coin_down")
	elif kind == "skip_check":
		toast("%s  장비회사 확인 없이 이관" % Game.won(int(r["delta"])), UI.RED, 2.6)
		Sfx.play("coin_down")
	_refresh_hud()
	stage.walk_out(false, func(): _after(r))


func _after(r: Dictionary) -> void:
	_refresh_hud()
	if r.get("stop", "") != "":
		running = false
		var why: String = r["stop"]
		get_tree().create_timer(0.8).timeout.connect(func(): stopped.emit(why))
		return
	_next()


## 운영자 모드: 남은 시간과 상관없이 오늘 근무를 바로 끝냅니다 (보던 환자는 시간 종료와 똑같이 처리)
func _skip_day() -> void:
	if not running:
		return
	if paused:
		_set_paused(false)
	mag.dock()
	_set_dim(false)
	_end_day(0.5)


func _end_day(wait: float = 1.4) -> void:
	_phone_down()
	running = false
	busy = true
	if skip_btn:
		skip_btn.disabled = true
	if Game.s.get("in_patient", false) and not p.is_empty():
		Game.finish_patient("timeout", p)
	stage.clear()
	Sfx.play("alarm", 1.2, -4.0)
	toast("근무 종료!", UI.INK, 2.0)
	Game.set_time_left(0.0)
	get_tree().create_timer(wait).timeout.connect(func(): day_over.emit())


func _toggle_glasses() -> void:
	glasses_on = not glasses_on
	if glasses_on:
		Game.wear_glasses()
		glasses_t = 0.0
		Sfx.play("glasses")
	else:
		glasses_t = -1.0
		Sfx.play("click")
	stage.glasses = glasses_on
	stage.overlay.queue_redraw()
	board.set_glasses(glasses_on)
	glasses_anim.queue_redraw()


# ------------------------------------------------------------------ 표시

func toast(text: String, col: Color, sec := 2.0) -> void:
	var l := UI.label(null, text, 18, col, UI.bold())
	var bg := UI.box(Color(UI.PAPER, 0.92), col, 2, 2)
	l.add_theme_stylebox_override("normal", bg)
	toasts.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(sec)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)
	while toasts.get_child_count() > 5:
		toasts.get_child(0).queue_free()
		toasts.remove_child(toasts.get_child(0))


func _refresh_hud() -> void:
	var s: Dictionary = Game.s
	l_day.text = ("%d일차" % int(s["day"])) if Game.mode == "career" else ("방사선사 %d일" % int(s["day"]))
	var sec := int(ceil(max(0.0, time_left)))
	l_time.text = "%d:%02d" % [sec / 60, sec % 60]
	l_time.add_theme_color_override("font_color", UI.RED if sec <= 30 else UI.INK)
	l_today.text = "오늘 +%s" % Game.won(int(s["day_income"])).trim_suffix("원")
	l_total.text = "누계 %s" % Game.won(int(s["total"]))
	l_pen.text = "패널티 %d" % int(s["penalties"])
	if Game.mode == "career":
		l_disc.text = "징계 %d/10" % int(s["discipline"])
	else:
		l_disc.text = "징계 %d/1 · 불필요 %d/3" % [int(s["discipline"]), int(s["unneeded"])]


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not running:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE:
			if manual_layer.visible:
				manual_layer.closed.emit()
			else:
				_set_paused(not pause_layer.visible)
			get_viewport().set_input_as_handled()
			return
		if paused or busy or stage.scan.active:
			return
		match k.keycode:
			KEY_A, KEY_LEFT:
				stage.rotate_step(-1)
			KEY_D, KEY_RIGHT:
				stage.rotate_step(1)
			KEY_Q:
				stage.zoom_out()
			KEY_E:
				stage.zoom_in(stage.size * 0.5)


func _process(delta: float) -> void:
	t += delta
	_sync_lens()
	if glasses_t >= 0:
		glasses_t += delta
		glasses_anim.queue_redraw()
	if save_flash > 0:
		save_flash -= delta
		if p.get("weird", false):
			save_icon.text = ["▣", "▦", "?", "▤", "#"][int(t * 12) % 5]
			save_icon.add_theme_color_override("font_color", Color("#b04ad9") if int(t * 9) % 2 == 0 else UI.MUTED)
			save_flash = 1.0
		else:
			save_icon.text = "▣"
			save_icon.add_theme_color_override("font_color", UI.TEAL_D if save_flash > 0 else UI.MUTED)
	if phone.visible:
		_place_phone_bubble()
	if phone_ring >= 0.0:
		# 신호음에 맞춰 부르르 (0.1·0.8·1.5초에 한 번씩 0.35초)
		phone_ring += delta
		var ph := fmod(phone_ring - 0.1, 0.7)
		var buzz := phone_ring > 0.1 and ph < 0.35
		phone.rotation = sin(phone_ring * 70.0) * 0.045 if buzz else 0.0
	if not running:
		return
	stage.enabled = not paused and not busy
	if not paused and not busy and not stage.scan.active and not p.is_empty() and not p.get("weird", false):
		idle_t += delta
		if idle_t > IDLE_SEC:
			idle_t = 0.0
			stage.say(DB.line_for("idle", p), 1.8)
	stage.frozen = paused and Game.mode != "radio"     # 출근 모드는 일시 정지 중 촬영 연출도 멈춤
	if not paused and not busy and not stage.scan.active:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			stage.pan(delta * 0.9)
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			stage.pan(-delta * 0.9)
	var clock_runs: bool = not stage.scan.active and (not paused or Game.mode == "radio")
	if clock_runs:
		time_left -= delta
		_save_tick += delta
		if _save_tick > 1.0:
			_save_tick = 0.0
			Game.set_time_left(max(0.0, time_left))
			_refresh_hud()
		if time_left <= 0 and not busy:
			_end_day()
		elif time_left <= 0 and busy and not stage.scan.active:
			# 걸어 나가는 중이면 그 환자가 끝난 뒤 _next 에서 하루를 마칩니다
			pass


## 돋보기 위치를 캐릭터 무대의 렌즈로 전달 (렌즈 중심이 무대 위에 있을 때만 검사복 속이 보임)
func _sync_lens() -> void:
	var want: bool = not mag.docked and mag.visible
	var lp: Vector2 = mag.lens_center() - stage.position
	want = want and Rect2(Vector2.ZERO, stage.size).grow(40.0).has_point(lp)
	if want != stage.lens_on or (want and lp != stage.lens_pos):
		stage.lens_on = want
		stage.lens_pos = lp
		stage._update_lens()
