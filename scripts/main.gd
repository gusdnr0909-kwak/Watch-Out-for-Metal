extends Node
## 금속을 조심해! (가제) - 게임 흐름과 화면(UI)

const DAY_LENGTH := 120.0
const PENALTY_LIMIT := 100
const SEVERITY := {"projectile": 3, "device": 2, "heat": 1}
const PENALTY := {"projectile": 30, "device": 25, "heat": 12}
const KIND_TEXT := {"projectile": "투사체 사고", "device": "기기 오작동 사고", "heat": "발열·화상 사고"}
const WRONG_REFUSE_PENALTY := 6
const QUOTA_MISS_PENALTY := 10
const SAVE_PATH := "user://save.cfg"

var font: FontFile
var font_bold: FontFile
var font_small: FontFile
var rng := RandomNumberGenerator.new()
var room  # scan_room.gd

var ui_root: Control
var desk: Control
var hud: Control
var hud_day: Label
var hud_time: Label
var hud_pass: Label
var hud_pen: Label
var hud_dirt: Label
var pen_bar: ProgressBar
var npc_view  # npc_view.gd
var chart: RichTextLabel
var tray_label: Label
var btn_scan: Button
var btn_refuse: Button
var toast: Label
var toast_tween: Tween
var dim: ColorRect
var overlay: Panel
var overlay_text: RichTextLabel
var overlay_btn: Button
var overlay_action: Callable
var scan_caption: Label

var day := 0
var penalty := 0
var score := 0
var time_left := 0.0
var day_running := false
var busy := false
var npc: Dictionary = {}
var passed_today := 0
var refused_ok_today := 0
var accidents_today := 0
var mistakes_today: Array = []
var best_days := 0
var shots_dir := ""


func _ready() -> void:
	rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
	font = _load_font("res://assets/fonts/Galmuri11.ttf")
	font_bold = _load_font("res://assets/fonts/Galmuri11-Bold.ttf")
	font_small = _load_font("res://assets/fonts/Galmuri9.ttf")
	room = preload("res://scripts/scan_room.gd").new()
	room.label_font = font
	add_child(room)
	_build_ui()
	_load_best()
	_show_title()
	if shots_dir != "":
		_autotest()


func _load_font(path: String) -> FontFile:
	var f: FontFile = load(path)
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return f


# ================================================================== UI

func _sb(bg: Color, border: Color, w := 4, margin := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(w)
	s.set_content_margin_all(margin)
	return s


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 22
	t.set_stylebox("normal", "Button", _sb(Color("#2b3a55"), Color("#0b0f18")))
	t.set_stylebox("hover", "Button", _sb(Color("#3d5a80"), Color("#0b0f18")))
	t.set_stylebox("pressed", "Button", _sb(Color("#1d2a3f"), Color("#0b0f18")))
	t.set_stylebox("disabled", "Button", _sb(Color("#3a3d46"), Color("#0b0f18")))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color("#f4f1e4"))
	t.set_color("font_hover_color", "Button", Color("#ffffff"))
	t.set_color("font_disabled_color", "Button", Color("#8a8d96"))
	t.set_color("font_color", "Label", Color("#e8e6d9"))
	t.set_stylebox("panel", "Panel", _sb(Color("#1b2436"), Color("#0b0f18")))
	t.set_stylebox("background", "ProgressBar", _sb(Color("#0e1422"), Color("#0b0f18"), 2, 0))
	t.set_stylebox("fill", "ProgressBar", _sb(Color("#e85d5d"), Color("#e85d5d"), 0, 0))
	return t


func _panel(parent: Control, rect: Rect2, bg: Color, border: Color) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.add_theme_stylebox_override("panel", _sb(bg, border))
	parent.add_child(p)
	return p


func _lbl(parent: Control, text: String, pos: Vector2, size := 22, color := Color("#e8e6d9")) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _rich(parent: Control, rect: Rect2, color: Color, size := 18) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.position = rect.position
	r.size = rect.size
	r.add_theme_font_override("normal_font", font_small if size < 20 else font)
	r.add_theme_font_override("bold_font", font_bold)
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", 22 if size < 20 else size)
	r.add_theme_color_override("default_color", color)
	r.add_theme_constant_override("line_separation", 4)
	parent.add_child(r)
	return r


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = _make_theme()
	layer.add_child(ui_root)

	# ---- 책상(접수/탈의실) 화면
	desk = Control.new()
	desk.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(desk)
	var bg := ColorRect.new()
	bg.color = Color("#141b2b")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	desk.add_child(bg)

	var left := _panel(desk, Rect2(20, 68, 440, 580), Color("#2a3650"), Color("#0b0f18"))
	_lbl(left, "탈의실 - 금속을 찾아서 클릭!", Vector2(14, 8), 22, Color("#ffde59"))
	npc_view = preload("res://scripts/npc_view.gd").new()
	npc_view.position = Vector2(10, 40)
	npc_view.size = Vector2(420, 530)
	left.add_child(npc_view)
	npc_view.item_clicked.connect(_on_item_clicked)

	var tray := _panel(desk, Rect2(20, 652, 440, 60), Color("#222c40"), Color("#0b0f18"))
	tray_label = _lbl(tray, "", Vector2(12, 8), 18)
	tray_label.add_theme_font_override("font", font_small)
	tray_label.size = Vector2(416, 44)
	tray_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var paper := _panel(desk, Rect2(476, 68, 784, 540), Color("#f1ead2"), Color("#8a7a55"))
	chart = _rich(paper, Rect2(20, 14, 744, 512), Color("#2a2620"), 18)

	btn_scan = Button.new()
	btn_scan.text = "촬영 시작 ▶"
	btn_scan.position = Vector2(476, 620)
	btn_scan.size = Vector2(470, 92)
	btn_scan.add_theme_font_size_override("font_size", 33)
	btn_scan.add_theme_stylebox_override("normal", _sb(Color("#2f8f5b"), Color("#0b0f18")))
	btn_scan.add_theme_stylebox_override("hover", _sb(Color("#3fae70"), Color("#0b0f18")))
	btn_scan.pressed.connect(_on_scan)
	desk.add_child(btn_scan)

	btn_refuse = Button.new()
	btn_refuse.text = "촬영 보류\n(영상의학과 협진)"
	btn_refuse.position = Vector2(958, 620)
	btn_refuse.size = Vector2(302, 92)
	btn_refuse.add_theme_stylebox_override("normal", _sb(Color("#b5523b"), Color("#0b0f18")))
	btn_refuse.add_theme_stylebox_override("hover", _sb(Color("#d0664c"), Color("#0b0f18")))
	btn_refuse.pressed.connect(_on_refuse)
	desk.add_child(btn_refuse)

	# ---- 상단 HUD (촬영 중에도 보임)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(hud)
	var bar := _panel(hud, Rect2(0, 0, 1280, 56), Color("#0e1422"), Color("#0b0f18"))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_day = _lbl(bar, "", Vector2(16, 14), 22, Color("#ffde59"))
	hud_time = _lbl(bar, "", Vector2(150, 14))
	hud_pass = _lbl(bar, "", Vector2(350, 14))
	_lbl(bar, "패널티", Vector2(640, 14), 22, Color("#ff9b8f"))
	pen_bar = ProgressBar.new()
	pen_bar.position = Vector2(728, 16)
	pen_bar.size = Vector2(220, 24)
	pen_bar.max_value = PENALTY_LIMIT
	pen_bar.show_percentage = false
	bar.add_child(pen_bar)
	hud_pen = _lbl(bar, "", Vector2(958, 14), 22, Color("#ff9b8f"))
	hud_dirt = _lbl(bar, "", Vector2(1070, 14), 22, Color("#c9b38a"))

	scan_caption = _lbl(hud, "[Space] 누르고 있으면 빨리감기", Vector2(0, 676), 22, Color("#ffffff"))
	scan_caption.size = Vector2(1280, 30)
	scan_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scan_caption.add_theme_color_override("font_outline_color", Color("#0b0f18"))
	scan_caption.add_theme_constant_override("outline_size", 8)
	scan_caption.visible = false

	toast = _lbl(hud, "", Vector2(0, 300), 44, Color("#ffffff"))
	toast.size = Vector2(1280, 60)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_override("font", font_bold)
	toast.add_theme_color_override("font_outline_color", Color("#0b0f18"))
	toast.add_theme_constant_override("outline_size", 12)
	toast.modulate.a = 0.0

	# ---- 공지/결과 창
	dim = ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(dim)
	overlay = _panel(ui_root, Rect2(190, 70, 900, 590), Color("#f1ead2"), Color("#8a7a55"))
	overlay_text = _rich(overlay, Rect2(36, 28, 828, 440), Color("#2a2620"), 22)
	overlay_btn = Button.new()
	overlay_btn.position = Vector2(300, 490)
	overlay_btn.size = Vector2(300, 70)
	overlay_btn.add_theme_font_size_override("font_size", 33)
	overlay_btn.pressed.connect(func(): overlay_action.call())
	overlay.add_child(overlay_btn)


func _show_overlay(text: String, button: String, action: Callable) -> void:
	overlay_text.text = text
	overlay_btn.text = button
	overlay_action = action
	dim.visible = true
	overlay.visible = true


func _hide_overlay() -> void:
	dim.visible = false
	overlay.visible = false


func _toast(text: String, color := Color.WHITE, hold := 1.2) -> void:
	toast.text = text
	toast.add_theme_color_override("font_color", color)
	if toast_tween:
		toast_tween.kill()
	toast.modulate.a = 1.0
	toast_tween = create_tween()
	toast_tween.tween_interval(hold)
	toast_tween.tween_property(toast, "modulate:a", 0.0, 0.4)


func _update_hud() -> void:
	hud_day.text = "DAY %d" % max(day, 1)
	var t := int(ceil(time_left))
	hud_time.text = "남은 시간 %d:%02d" % [t / 60, t % 60]
	hud_time.add_theme_color_override("font_color", Color("#ff7b72") if time_left < 20 else Color("#e8e6d9"))
	hud_pass.text = "처리 %d / 목표 %d" % [passed_today + refused_ok_today, _quota()]
	pen_bar.value = penalty
	hud_pen.text = "%d/%d" % [penalty, PENALTY_LIMIT]
	hud_dirt.text = "오염도 %d%%" % room.dirt_percent()


func _update_tray() -> void:
	var names: Array = []
	for id in npc.get("removed", []):
		names.append(ItemsDB.VISIBLE[id].name)
	tray_label.text = "보관함: " + (", ".join(names) if not names.is_empty() else "(비어 있음)")


# ================================================================== 게임 흐름

func _quota() -> int:
	return 2 + max(day, 1)


func _show_title() -> void:
	hud.visible = false
	var best := ""
	if best_days > 0:
		best = "\n[center][color=#8a7a55]최고 기록: %d일 버팀[/color][/center]" % best_days
	_show_overlay(
		"[center][font_size=44][b]금속을 조심해![/b][/font_size]\n[color=#8a7a55](가제)[/color][/center]\n\n"
		+ "당신은 MRI실 신입 방사선사.\n환자 몸과 차트를 보고 [b]금속을 빼고[/b], 몸속 기기가 위험하면 [b]촬영을 보류[/b]하세요.\n"
		+ "놓친 금속은 자석이 아주 요란하게 처리해 드립니다.\n\n"
		+ "패널티가 [color=#a03a2a][b]%d점[/b][/color]이 되면 해고입니다. 며칠이나 버틸 수 있을까요?\n\n" % PENALTY_LIMIT
		+ "[font_size=18][color=#8a7a55]※ 의학 정보는 실제 MRI 안전 지침을 쉽게 풀어 쓴 교육용 단순화입니다. 몸이 박살나는 연출은 게임적 과장이며, 실제 검사는 각 기관의 프로토콜과 제품 라벨을 따릅니다.[/color][/font_size]"
		+ best,
		"출근하기", _new_game)


func _new_game() -> void:
	day = 0
	penalty = 0
	score = 0
	room.clean_all()
	_start_day()


func _start_day() -> void:
	day += 1
	time_left = DAY_LENGTH
	passed_today = 0
	refused_ok_today = 0
	accidents_today = 0
	mistakes_today = []
	npc = {}
	npc_view.set_npc({})
	chart.text = ""
	hud.visible = true
	_update_hud()
	_show_overlay(
		"[center][font_size=44][b]DAY %d[/b][/font_size][/center]\n\n%s\n\n[color=#8a7a55]오늘 목표: %d명 처리 · 근무 시간 %d초[/color]" % [day, ItemsDB.briefing(day), _quota(), int(DAY_LENGTH)],
		"근무 시작", _begin_shift)


func _begin_shift() -> void:
	_hide_overlay()
	day_running = true
	_next_patient()


func _next_patient() -> void:
	npc = NpcGen.generate(day, rng)
	npc_view.set_npc(npc)
	chart.text = NpcGen.chart_bbcode(npc, day)
	_update_tray()
	_update_hud()


func _process(delta: float) -> void:
	if day_running:
		time_left -= delta / Engine.time_scale
		if time_left <= 0.0:
			time_left = 0.0
			if not busy:
				_end_day()
		_update_hud()
	if busy and room.scanning:
		Engine.time_scale = 3.0 if Input.is_key_pressed(KEY_SPACE) else 1.0


func _on_item_clicked(id: String) -> void:
	if busy or not day_running:
		return
	npc.items.erase(id)
	npc.removed.append(id)
	if id == "clothing_metal":
		npc.top_style = 3
		_toast("검사복으로 갈아입었습니다", Color("#7fd1c7"), 0.5)
	else:
		_toast("%s 제거!" % ItemsDB.VISIBLE[id].name, Color("#ffde59"), 0.5)
	npc_view.refresh()
	_update_tray()


func _find_accident() -> Dictionary:
	var worst := {}
	var worst_sev := 0
	for id in npc.items:
		var d: Dictionary = ItemsDB.VISIBLE[id]
		var s: int = SEVERITY[d.kind]
		if s > worst_sev:
			worst_sev = s
			worst = {"id": id, "name": d.name, "kind": d.kind, "origin": NpcArt.item_origin(id), "fact": d.fact, "src": d.src}
	for id in npc.internal:
		var d: Dictionary = ItemsDB.INTERNAL[id]
		if d.verdict != "refuse":
			continue
		var s: int = SEVERITY[d.kind]
		if s > worst_sev:
			worst_sev = s
			worst = {"id": id, "name": d.name, "kind": d.kind, "origin": d.origin, "fact": d.fact, "src": d.src}
	return worst


func _has_refuse_internal() -> bool:
	for id in npc.internal:
		if ItemsDB.INTERNAL[id].verdict == "refuse":
			return true
	return false


func _on_scan() -> void:
	if busy or not day_running or npc.is_empty():
		return
	busy = true
	var accident := _find_accident()
	if toast_tween:
		toast_tween.kill()
	toast.modulate.a = 0.0
	desk.visible = false
	scan_caption.visible = true
	await room.run_scan(npc, accident)
	Engine.time_scale = 1.0
	scan_caption.visible = false
	desk.visible = true
	if accident.is_empty():
		passed_today += 1
		score += 100
		_toast("통과! 깨끗한 영상입니다", Color("#7bd88f"))
	else:
		accidents_today += 1
		var p: int = PENALTY[accident.kind]
		penalty += p
		mistakes_today.append({"who": npc.name, "title": "%s: %s" % [KIND_TEXT[accident.kind], accident.name], "fact": accident.fact, "src": accident.src, "pen": p})
		_toast("사고 발생! 패널티 +%d" % p, Color("#ff7b72"), 1.6)
	busy = false
	_after_patient()


func _on_refuse() -> void:
	if busy or not day_running or npc.is_empty():
		return
	if _has_refuse_internal():
		refused_ok_today += 1
		score += 60
		_toast("좋은 판단! 협진으로 넘깁니다", Color("#7bd88f"))
	else:
		penalty += WRONG_REFUSE_PENALTY
		var why := "몸속 금속이 촬영 가능한 종류였습니다." if not npc.internal.is_empty() else "몸속에 위험한 금속이 없었습니다. 겉의 금속은 빼고 찍으면 됩니다."
		var fact := why
		if not npc.internal.is_empty():
			fact += " " + ItemsDB.INTERNAL[npc.internal[0]].fact
		mistakes_today.append({"who": npc.name, "title": "불필요한 촬영 보류", "fact": fact, "src": "", "pen": WRONG_REFUSE_PENALTY})
		_toast("괜히 보류했어요... 패널티 +%d" % WRONG_REFUSE_PENALTY, Color("#ffb347"))
	_after_patient()


func _after_patient() -> void:
	_update_hud()
	if penalty >= PENALTY_LIMIT or time_left <= 0.0:
		_end_day()
	else:
		_next_patient()


func _end_day() -> void:
	if not day_running:
		return
	day_running = false
	npc = {}
	npc_view.set_npc({})
	chart.text = ""
	var handled := passed_today + refused_ok_today
	var s := "[center][font_size=44][b]DAY %d 결과[/b][/font_size][/center]\n\n" % day
	s += "통과 [b]%d[/b]명 · 올바른 보류 [b]%d[/b]명 · 사고 [color=#a03a2a][b]%d[/b][/color]건\n" % [passed_today, refused_ok_today, accidents_today]
	if handled < _quota() and penalty < PENALTY_LIMIT:
		penalty += QUOTA_MISS_PENALTY
		s += "목표 %d명 미달: [color=#a03a2a]패널티 +%d[/color]\n" % [_quota(), QUOTA_MISS_PENALTY]
	s += "누적 패널티: [b]%d / %d[/b]   촬영실 오염도 %d%%\n" % [penalty, PENALTY_LIMIT, room.dirt_percent()]
	if not mistakes_today.is_empty():
		s += "\n[b]- 오늘의 MRI 안전 노트 -[/b]\n[font_size=18]"
		for m in mistakes_today:
			s += "[color=#a03a2a]▶ %s (%s, +%d)[/color]\n%s" % [m.title, m.who, m.pen, m.fact]
			if m.src != "":
				s += " [color=#8a7a55](근거: %s)[/color]" % m.src
			s += "\n"
		s += "[/font_size]"
	else:
		s += "\n[color=#2f6b3a]오늘은 사고 없이 끝냈습니다. 완벽해요![/color]\n"
	_update_hud()
	if penalty >= PENALTY_LIMIT:
		var survived := day - 1
		if survived > best_days:
			best_days = survived
			_save_best()
		s += "\n[center][font_size=33][color=#a03a2a][b]해고 통지서[/b][/color][/font_size]\n[b]%d일[/b] 버텼습니다. 총점 %d점[/center]" % [survived, score]
		_show_overlay(s, "다시 출근", _new_game)
	else:
		if day > best_days:
			best_days = day
			_save_best()
		_show_overlay(s, "다음 날 ▶", _start_day)


func _load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_days = int(cfg.get_value("record", "best_days", 0))


func _save_best() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("record", "best_days", best_days)
	cfg.save(SAVE_PATH)


# ================================================================== 자동 테스트 (스크린샷)
# 실행: godot --path . -- --shots=/저장/경로

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots_dir.path_join(name + ".png"))
	print("shot ", name)


func _sleep(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _autotest() -> void:
	await _sleep(0.5)
	await _shot("01_title")
	_new_game()
	day = 2
	_start_day()  # DAY 3 브리핑
	await _sleep(0.3)
	await _shot("02_briefing")
	_begin_shift()
	npc = NpcGen.generate(3, rng)
	npc.items = ["hairpin", "earrings", "clothing_metal", "phone", "watch"]
	npc.top_style = 1
	npc.internal = ["pacemaker_cond"]
	npc.history = ["2019 심박동기 삽입술 (MR Conditional 시스템)", "2011 충수돌기(맹장) 절제술"]
	npc.cards = [ItemsDB.INTERNAL["pacemaker_cond"].card]
	npc.q_answer = "있음"
	npc_view.set_npc(npc)
	chart.text = NpcGen.chart_bbcode(npc, day)
	_update_tray()
	await _sleep(0.6)
	await _shot("03_desk")
	for id in ["earrings", "clothing_metal", "watch"]:
		_on_item_clicked(id)
	await _sleep(0.6)
	await _shot("04_desk_removed")
	# 헤어핀, 스마트폰을 놓친 채 촬영 -> 사고
	_on_scan()
	await _sleep(0.35)
	await _shot("05_pop3d")
	await _sleep(2.6)
	await _shot("06_on_table")
	await _sleep(1.15)
	await _shot("07_boom")
	await _sleep(1.0)
	await _shot("08_debris")
	while busy:
		await _sleep(0.2)
	await _sleep(0.3)
	await _shot("09_after")
	# 정상 촬영 하나
	npc.items = []
	npc.internal = []
	_on_scan()
	await _sleep(3.2)
	await _shot("10_normal_scan")
	while busy:
		await _sleep(0.2)
	time_left = 0.0
	await _sleep(0.5)
	await _shot("11_report")
	get_tree().quit()
