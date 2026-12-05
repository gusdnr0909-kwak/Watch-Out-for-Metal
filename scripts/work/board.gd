extends Control
## 근무 화면 오른쪽: 책상 보드판 위 지류 차트. 차트 글자에는 볼드·색상 강조가 없습니다 (확정).
## 안경을 꼈을 때만 중요한 정보가 흐르는 청록 볼드로 바뀝니다.

signal scan_pressed
signal refer_pressed

var p: Dictionary = {}
var stage := 0
var tab := "chart"
var glasses := false
var tabs_box: HBoxContainer
var sheet: Panel
var text: RichTextLabel
var scan_btn: Button
var refer_btn: Button
var basket_label: Label
var lens_hint: Label
var tray_rect := Rect2()   # 도구 트레이 자리 (보드 좌표)
var t := 0.0
var flow := UI.FlowEffect.new()
var tab_buttons := {}
var stamp: Label


func _ready() -> void:
	var desk := ColorRect.new()
	desk.color = UI.DESK
	UI.full(desk)
	add_child(desk)
	for i in 12:
		var grain := ColorRect.new()
		grain.color = Color(0, 0, 0, 0.04)
		grain.position = Vector2(0, 30 + i * 56)
		grain.size = Vector2(size.x if size.x > 0 else 640, 2)
		grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desk.add_child(grain)
	var clip := UI.panel(self, Rect2(24, 16, 540, 540), UI.BOARD, UI.INK, 4)
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clamp_r := UI.panel(self, Rect2(214, 8, 160, 26), Color("#9aa3ad"), UI.INK, 2)
	clamp_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs_box = UI.hbox(self, 4)
	tabs_box.position = Vector2(40, 40)
	sheet = UI.panel(self, Rect2(38, 76, 512, 466), UI.PAPER, UI.INK, 2)
	text = RichTextLabel.new()
	text.bbcode_enabled = true
	text.scroll_active = true
	text.position = Vector2(18, 14)
	text.size = Vector2(478, 440)
	text.add_theme_font_size_override("normal_font_size", 18)
	text.add_theme_font_size_override("bold_font_size", 18)
	text.add_theme_font_override("normal_font", UI.font())
	text.add_theme_font_override("bold_font", UI.bold())
	text.add_theme_color_override("default_color", UI.INK)
	text.add_theme_constant_override("line_separation", 6)
	text.install_effect(flow)
	sheet.add_child(text)
	stamp = UI.label(sheet, "", 30, Color(0.85, 0.27, 0.23, 0.0), UI.bold())
	stamp.position = Vector2(290, 360)
	stamp.rotation = -0.2
	# 촬영·협진 버튼은 보드판 바로 아래 (2026-12-05 사용자)
	scan_btn = UI.button(self, "촬영", "primary", 26)
	UI.place(scan_btn, Vector2(24, 568), Vector2(264, 58))
	scan_btn.pressed.connect(func(): scan_pressed.emit())
	refer_btn = UI.button(self, "협진", "danger", 26)
	UI.place(refer_btn, Vector2(300, 568), Vector2(264, 58))
	refer_btn.pressed.connect(func(): refer_pressed.emit())
	var hint := UI.label(self, "협진 = 영상의학과로 판단 넘기기", 13, UI.MUTED, UI.small())
	hint.position = Vector2(300, 634)
	# 보드판 오른쪽: 보관함과 도구 트레이
	var col_x := 588.0
	var col_w := size.x - col_x - 20.0
	var tools := UI.vbox(self, 6)
	tools.position = Vector2(col_x, 140)   # 위쪽은 안경집 애니메이션 자리
	tools.size = Vector2(col_w, 10)
	basket_label = UI.label(tools, "보관함 0", 18, UI.INK)
	lens_hint = UI.label(tools, "", 15, UI.MUTED)
	tray_rect = Rect2(col_x, 236, col_w, 116)
	var tray := Control.new()
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray.position = tray_rect.position
	tray.size = tray_rect.size
	tray.draw.connect(func(): _draw_tray_placeholder(tray))
	add_child(tray)


## 트레이 그림은 사용자가 만들어 줄 예정이라 빈 자리만 표시 (2026-12-05 사용자 지시)
func _draw_tray_placeholder(c: Control) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r, Color(0, 0, 0, 0.06))
	var col := Color(UI.INK, 0.45)
	var step := 8.0
	var x := 0.0
	while x < r.size.x:
		c.draw_line(Vector2(x, 0), Vector2(min(x + 4, r.size.x), 0), col, 2.0)
		c.draw_line(Vector2(x, r.size.y), Vector2(min(x + 4, r.size.x), r.size.y), col, 2.0)
		x += step
	var y := 0.0
	while y < r.size.y:
		c.draw_line(Vector2(0, y), Vector2(0, min(y + 4, r.size.y)), col, 2.0)
		c.draw_line(Vector2(r.size.x, y), Vector2(r.size.x, min(y + 4, r.size.y)), col, 2.0)
		y += step
	c.draw_string(UI.small(), Vector2(2, r.size.y + 16), "트레이 (그림 자리)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)


func set_patient(patient: Dictionary, st: int) -> void:
	p = patient
	stage = st
	tab = "chart"
	stamp.modulate.a = 0.0
	for c in tabs_box.get_children():
		c.queue_free()
	tab_buttons.clear()
	_tab_button("chart", "검사 요청서")
	if stage >= 2:
		_tab_button("quest", "문진표")
	if stage >= 3:
		_tab_button("card", "이식물 카드")
	if stage >= 6:
		_tab_button("labs", "결과지")
	lens_hint.text = "돋보기는 끌어서 사용"   # 1일차부터 기본 제공 (2026-12-05 사용자)
	refresh()


func _tab_button(id: String, label: String) -> void:
	var b := UI.button(tabs_box, label, "plain", 16)
	b.custom_minimum_size = Vector2(0, 34)
	b.pressed.connect(func():
		tab = id
		Sfx.play("page")
		refresh())
	tab_buttons[id] = b


func set_basket(n: int) -> void:
	basket_label.text = "보관함 %d" % n


func set_glasses(on: bool) -> void:
	glasses = on
	refresh()


func set_scan_enabled(on: bool, why := "") -> void:
	scan_btn.disabled = not on
	scan_btn.text = "촬영" if on else why


func show_stamp(word: String) -> void:
	stamp.text = word
	stamp.modulate.a = 1.0
	Sfx.play("stamp")


func _imp(line: String) -> String:
	if not glasses:
		return line
	for k in p.get("important", []):
		if k != "" and (line.find(k) >= 0 or k.find(line) >= 0):
			return "[b][flow]%s[/flow][/b]" % line
	return line


func _esc(s: String) -> String:
	return s.replace("[", "[lb]")


func refresh() -> void:
	for id in tab_buttons:
		var b: Button = tab_buttons[id]
		b.add_theme_stylebox_override("normal", UI.box(UI.PAPER if id == tab else UI.WALL2, UI.INK, 2, 0 if id == tab else 3))
	if p.is_empty():
		text.text = ""
		return
	var out := ""
	match tab:
		"chart":
			out = _chart()
		"quest":
			out = _quest()
		"card":
			out = _cards()
		"labs":
			out = _labs()
	text.text = out


func _row(k: String, v: String) -> String:
	return "%s   %s\n" % [k, v]


func _chart() -> String:
	var o := "MRI 검사 요청서                         No. %05d\n" % (int(p["seed"]) % 100000)
	o += "────────────────────────────\n"
	var sex := "여" if p["sex"] == "F" else "남"
	if p.get("weird", false):
		sex = "?"
	o += _row("이름", "%s        성별/나이  %s / %s" % [p["name"], sex, str(p["age"]) if p["age"] else "??"])
	o += _row("생년월일", "%s     키/몸무게  %dcm / %dkg" % [p["birth"], p["height"], p["weight"]])
	o += _row("직업", _imp(_esc(p.get("job", ""))) if not p.get("job_metal", false) else _esc(p.get("job", "")))
	var exam: String = p["exam"] + " MRI"
	if stage >= 6:
		exam += " (조영)" if p.get("contrast", false) else " (비조영)"
	var exam_line := exam
	if glasses and p.get("contrast", false) and p.get("refer", false) and str(p["reasons"][0].get("why", "")).begins_with("조영"):
		exam_line = "[b][flow]%s[/flow][/b]" % exam
	o += _row("검사", exam_line)
	o += "\n과거력 / 수술력\n"
	for line in p["history"]:
		o += " - " + _imp(_esc(line)) + "\n"
	if p.get("weird", false):
		o += "\n메모   넌 왜 열심히만 하지?\n"
	return o


func _quest() -> String:
	var o := "사전 문진표 (환자 작성)\n────────────────────────────\n"
	for q in p.get("quest", []):
		var ans: String = q[1]
		var line := "%s\n     %s 예   %s 아니오" % [q[0], "[■]" if ans == "예" else "[ ]", "[■]" if ans == "아니오" else "[ ]"]
		if q[0].begins_with("임신"):
			line += "   %s 모름" % ("[■]" if ans == "모름" else "[ ]")
			if glasses and ans != "아니오":
				line = "[b][flow]%s[/flow][/b]" % line
		elif q[0].begins_with("좁은"):
			line = "%s\n     %s 예   %s 조금   %s 아니오" % [q[0], "[■]" if ans == "예" else "[ ]", "[■]" if ans == "조금" else "[ ]", "[■]" if ans == "아니오" else "[ ]"]
		o += _esc(line).replace("[lb]b]", "[b]").replace("[lb]/b]", "[/b]").replace("[lb]flow]", "[flow]").replace("[lb]/flow]", "[/flow]") + "\n\n"
	o += "서명  %s" % p["name"]
	return o


func _cards() -> String:
	var cards: Array = p.get("cards", [])
	if cards.is_empty():
		var note: String = p.get("card_note", "")
		if note == "":
			return "이식물 카드\n────────────────────────────\n해당 없음 (제출 서류 없음)"
		var o := "이식물 카드\n────────────────────────────\n" + note
		return "[b][flow]%s[/flow][/b]" % o if glasses else o
	var o := ""
	for c in cards:
		var bad: bool = c.get("flaw", "") != ""
		var lines := [
			"MR 이식물 카드                %s" % (c.get("watermark", "") if c.has("watermark") else ""),
			"────────────────────────────",
			_row("이름", c["holder"]).strip_edges(),
			_row("생년월일", c["birth"]).strip_edges(),
			_row("기기", c["device"]).strip_edges(),
			_row("모델", c["model"] if c["model"] != "" else "-").strip_edges(),
			_row("MR 등급", c["label"]).strip_edges(),
			_row("발급", c["issued"]).strip_edges(),
			_row("사진", "(고양이)" if c.get("photo", "") == "cat" else "(본인)").strip_edges(),
		]
		var block := "\n".join(lines)
		var important: bool = bad or c["label"] in ["MR Unsafe", "확인 불가"]
		for r in p.get("reasons", []):
			if str(r["why"]).begins_with("전기") and str(r["text"]).find(c["device"]) >= 0:
				important = true
		if glasses and important:
			block = "[b][flow]%s[/flow][/b]" % block
		o += block + "\n\n"
	return o


func _labs() -> String:
	var labs: Dictionary = p.get("labs", {})
	var egfr: int = labs.get("egfr", 70 + int(p["seed"]) % 45)
	var o := "혈액검사 결과지\n────────────────────────────\n"
	o += "검사일   2026-11-%02d\n\n" % (1 + int(p["seed"]) % 28)
	var line := "eGFR     %d   mL/min/1.73㎡   (참고치 60 이상)" % egfr
	if glasses and p.get("contrast", false) and egfr < 30:
		line = "[b][flow]%s[/flow][/b]" % line
	o += line + "\n"
	o += "Cr       %.2f  mg/dL      (참고치 0.5~1.2)\n" % (0.8 + (90.0 - egfr) / 60.0)
	o += "Hb       %.1f  g/dL\n" % (12.0 + float(int(p["seed"]) % 30) / 10.0)
	return o


func _process(delta: float) -> void:
	t += delta
	if glasses and p.get("refer", false):
		var k := 0.5 + 0.5 * sin(t * 5.0)
		var col := Color("#13a89e").lerp(Color("#9ffff1"), k)
		refer_btn.add_theme_stylebox_override("normal", UI.box(UI.PAPER, col, 5, 3))
		refer_btn.add_theme_stylebox_override("hover", UI.box(UI.PAPER.lightened(0.1), col, 5, 3))
	else:
		refer_btn.add_theme_stylebox_override("normal", UI.box(UI.PAPER, UI.RED, 2, 3))
		refer_btn.add_theme_stylebox_override("hover", UI.box(UI.PAPER.lightened(0.15), UI.RED, 2, 3))
