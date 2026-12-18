extends Control
## 근무 화면 오른쪽: 책상 보드판 위 지류 차트. 차트 글자에는 볼드·색상 강조가 없습니다 (확정).
## 안경을 꼈을 때만 중요한 정보가 흐르는 청록 볼드로 바뀝니다.

signal scan_pressed
signal refer_pressed

var p: Dictionary = {}
var stage := 0
var tab := "chart"
var glasses := false
var btn_fx: Control
var glow_btns: Array[Button] = []
var tabs_box: HBoxContainer
var sheet: Panel
var text: RichTextLabel
var scan_btn: Button
var refer_btn: Button
var vendor_btn: Button          # 장비회사 콜 (처음부터 보이고, 11일차 전에는 어둡게 잠김)
signal vendor_pressed
const DOCK_MARK := preload("res://assets/tools/magnifier_dock.png")
const DOCK_SCALE := 0.35      # magnifier.gd 의 DOCK_SCALE 과 같음
var tray_rect := Rect2()   # 도구 트레이 자리 (보드 좌표)
var t := 0.0
var flow := UI.FlowEffect.new()
var tab_buttons := {}
var tab_order: Array = []       # 지금 환자의 서류 탭 순서 (Tab / Shift+Tab 으로 넘김)
var stamp: Label
var today_l: Label              # 보드판 오른쪽 위 쪽지: 오늘 날짜와 장비 세기 (단계 DB.TESLA_STAGE 부터)
var today_sb: StyleBox
var maint_sb: StyleBox


const FONT_SIZES := [16, 18, 22, 24]      # 설정의 글씨 크기 4단계: 작게 / 보통 / 크게 / 아주 크게
## 돋보기 자리는 캐릭터 바로 옆(화면 가운데), 보드판은 오른쪽 끝 (2026-12-10 사용자: 크기는 그대로, 위치만 서로 바꾸기)
## 2026-12-10 사용자 "중앙 영역을 더 줄여줘, 버튼들이 너무 먼 느낌": 가운데 칸을 좁히고 줄어든 만큼 보드판·버튼을 넓힘
const TRAY_X := 12.0
const TRAY_W := 132.0
const BX := TRAY_X + TRAY_W + 12.0 - 20.0   # 보드판·버튼을 오른쪽으로 민 만큼
const CB_W := 760.0 - (20.0 + BX)          # 오른쪽 여백 20 은 그대로
const CLIPBOARD := Rect2(20 + BX, 24, CB_W, 540)
const SHEET := Rect2(38 + BX, 78, CB_W - 36.0, 468)

var rule := "────────────────────────────"


func _ready() -> void:
	# 책상과 클립보드 판 (종이 아래에 깔리는 그림)
	var under := Control.new()
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(under)
	under.draw.connect(func(): _draw_under(under))
	add_child(under)
	tabs_box = UI.hbox(self, 3)
	tabs_box.position = Vector2(46 + BX, 46)
	sheet = Panel.new()
	sheet.position = SHEET.position
	sheet.size = SHEET.size
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("#fbfbf7")
	paper.border_color = Color("#a9b0ae")
	paper.set_border_width_all(1)
	paper.anti_aliasing = false
	sheet.add_theme_stylebox_override("panel", paper)
	add_child(sheet)
	text = RichTextLabel.new()
	text.bbcode_enabled = true
	text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED      # 차트 글은 조각마다 직접 번역함 (_chart 등)
	text.scroll_active = true
	text.position = Vector2(20, 18)
	text.size = Vector2(SHEET.size.x - 38.0, 436)
	text.add_theme_font_override("normal_font", UI.font())
	text.add_theme_font_override("bold_font", UI.bold())
	text.add_theme_color_override("default_color", UI.INK)
	text.install_effect(flow)
	sheet.add_child(text)
	# 오늘 날짜·장비 세기 쪽지: 보드판 오른쪽 위 모서리에 붙은 두 줄 쪽지 (카드 조건·시술 날짜와 견줄 때 봄). 탭 줄을 가리지 않게 그 위에
	today_l = UI.label(self, "", 15, UI.INK, UI.bold())
	today_l.add_theme_constant_override("line_spacing", 1)
	var tsb := UI.box(Color("#fff6c9"), Color("#b9a44e"), 1, 2)
	tsb.content_margin_left = 8
	tsb.content_margin_right = 8
	tsb.content_margin_top = 3
	tsb.content_margin_bottom = 3
	today_l.add_theme_stylebox_override("normal", tsb)
	today_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	today_l.visible = false
	today_sb = tsb
	# 장비 점검 날(출근 모드 16일차): 쪽지를 노랑·검정 경고 표지로 (2026-12-18 사용자 "어떤 디자인적으로도 확인될 수 있도록")
	maint_sb = UI.box(Color("#ffcf2e"), Color("#1b1b1b"), 3, 2)
	maint_sb.content_margin_left = 10
	maint_sb.content_margin_right = 10
	maint_sb.content_margin_top = 3
	maint_sb.content_margin_bottom = 3
	stamp = UI.label(sheet, "", 30, Color(0.85, 0.27, 0.23, 0.0), UI.bold())
	stamp.position = Vector2(SHEET.size.x - 222.0, 360)
	stamp.rotation = -0.2
	# 집게 (종이 위를 누르고 있음)
	var over := Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(over)
	over.draw.connect(func(): _draw_clip(over))
	add_child(over)
	# 촬영·이관 버튼은 보드판 바로 아래 (2026-12-05 사용자)
	scan_btn = UI.button(self, "촬영", "primary", 26)
	scan_btn.pressed.connect(func(): scan_pressed.emit())
	refer_btn = UI.button(self, "진료과로 이관", "danger", 26)
	refer_btn.pressed.connect(func(): refer_pressed.emit())
	vendor_btn = UI.button(self, VENDOR_TEXT, "dark", 22)
	vendor_btn.pressed.connect(func(): vendor_pressed.emit())
	_layout_buttons()
	# 단축키(1·2·3)는 키보드로만 받음. 버튼 위 숫자 표시는 뺌 (2026-12-18 사용자: 게임에 달린 숫자가 마음에 안 듦)
	for b in [scan_btn, refer_btn, vendor_btn]:
		b.focus_mode = Control.FOCUS_NONE       # Tab 은 서류 넘기기에 씀. 스페이스·엔터로 버튼이 눌리지도 않게
	# 안경: 빛나는 버튼 둘레를 도는 빛줄기 (버튼 위에 그림)
	btn_fx = Control.new()
	btn_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(btn_fx)
	btn_fx.draw.connect(_draw_btn_fx)
	add_child(btn_fx)
	# 돋보기 자리: 보드판 왼쪽 위 = 화면 가운데 (2026-12-10 사용자. 이전엔 보드판 오른쪽 맨 위)
	tray_rect = Rect2(TRAY_X, 24, TRAY_W, 130)
	apply_font()


## 옵션에서 고른 글씨 크기를 차트에 적용
const VENDOR_TEXT := "장비회사 콜"
## 버튼 순서대로의 단축키 글자 (work_screen 이 숫자 키 1·2·3 을 받음)
const HOTKEYS := ["1", "2", "3"]


## 버튼 세 개(촬영·이관·장비회사 콜)는 처음부터 보드판 아래에 나란히 (2026-12-10 사용자: 처음부터 세 개)
func _layout_buttons() -> void:
	for b in [scan_btn, refer_btn, vendor_btn]:
		b.add_theme_font_size_override("font_size", 22)
	var bw := floorf((CB_W - 20.0) / 3.0)
	for i in 3:
		UI.place([scan_btn, refer_btn, vendor_btn][i], Vector2(20 + BX + i * (bw + 10.0), 586), Vector2(bw, 58))


## 아직 쓸 수 없는 버튼은 어둡게 잠가 둠. 이유는 버튼에 쓰지 않음 (2026-12-10 사용자)
func _lock_buttons() -> void:
	refer_btn.disabled = stage < DB.REFER_STAGE
	vendor_btn.disabled = stage < DB.VENDOR_STAGE


## 통화 결과를 버튼에 남김 (다시 눌러 보지 않아도 알 수 있게)
func set_vendor_result(word: String) -> void:
	vendor_btn.text = VENDOR_TEXT if word == "" else word


## 색약 모드를 바꾼 뒤: 촬영(좋은 색)·이관(나쁜 색) 버튼을 새 색으로 다시 칠함
func apply_palette() -> void:
	UI.restyle(scan_btn, "primary")
	UI.restyle(refer_btn, "danger")
	btn_fx.queue_redraw()


func apply_font() -> void:
	var fs: int = FONT_SIZES[clamp(int(Game.profile.get("font_size", 1)), 0, FONT_SIZES.size() - 1)]
	text.add_theme_font_size_override("normal_font_size", fs)
	text.add_theme_font_size_override("bold_font_size", fs)
	text.add_theme_constant_override("line_separation", int(round(fs * 0.34)))
	# 구분선은 종이 폭에 맞춰 길이를 정함
	var w: float = UI.font().get_string_size("─", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	rule = "─".repeat(int(clamp(floor((text.size.x - 14.0) / max(1.0, w)), 8, 60)))
	refresh()


static func _rr(c: Control, r: Rect2, col: Color, k := 4.0) -> void:
	# 모서리를 도트 계단으로 깎은 네모
	c.draw_rect(Rect2(r.position.x + k, r.position.y, r.size.x - k * 2, r.size.y), col)
	c.draw_rect(Rect2(r.position.x, r.position.y + k, r.size.x, r.size.y - k * 2), col)
	c.draw_rect(Rect2(r.position.x + k * 0.5, r.position.y + k * 0.5, r.size.x - k, r.size.y - k), col)


func _draw_under(c: Control) -> void:
	var W := c.size.x
	var H := c.size.y
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261209
	# 책상: 창백한 나무 상판 (널 이음과 결)
	c.draw_rect(Rect2(0, 0, W, H), Color("#cbc3b6"))
	var plank := 0.0
	var pi := 0
	while plank < H:
		var ph := 150.0 + (pi % 3) * 22.0
		c.draw_rect(Rect2(0, plank, W, ph), Color(1, 1, 1, 0.035 * (pi % 2)))
		c.draw_rect(Rect2(0, plank, W, 2), Color(0.25, 0.2, 0.15, 0.13))
		c.draw_rect(Rect2(0, plank + 2, W, 1), Color(1, 1, 1, 0.18))
		plank += ph
		pi += 1
	for i in 230:
		var gx := rng.randf_range(-60, W)
		var gy: float = floor(rng.randf_range(0, H))
		var gl := rng.randf_range(24, 190)
		var dark := rng.randf() < 0.72
		var gcol := Color(0.3, 0.23, 0.16, rng.randf_range(0.03, 0.09)) if dark else Color(1, 1, 1, rng.randf_range(0.05, 0.12))
		c.draw_rect(Rect2(gx, gy, gl, 1 if rng.randf() < 0.7 else 2), gcol)
	# 돋보기 자리: 네모가 아니라 돋보기 모양으로 살짝 파인 자국 (2026-12-10 사용자)
	var dsz := Vector2(DOCK_MARK.get_size()) * DOCK_SCALE
	var dpos := (tray_rect.get_center() - dsz * 0.5).round()
	c.draw_texture_rect(DOCK_MARK, Rect2(dpos + Vector2(1.5, 2.0), dsz), false, Color(1, 1, 1, 0.5))       # 아래쪽 턱에 걸린 빛
	c.draw_texture_rect(DOCK_MARK, Rect2(dpos, dsz), false, Color(0.2, 0.15, 0.1, 0.34))                    # 파인 안쪽
	# 클립보드: 그림자 → 판 두께 → 판
	var cb := CLIPBOARD
	_rr(c, Rect2(cb.position + Vector2(7, 9), cb.size), Color(0.16, 0.12, 0.08, 0.14), 8.0)
	_rr(c, Rect2(cb.position + Vector2(3, 5), cb.size), Color(0.16, 0.12, 0.08, 0.2), 8.0)
	_rr(c, cb, Color("#6f563a"), 8.0)
	var top := Rect2(cb.position, cb.size - Vector2(0, 5))
	_rr(c, top, Color("#ab8c63"), 8.0)
	_rr(c, top.grow(-3), Color("#b8996f"), 6.0)
	# 하드보드의 눌린 섬유 무늬
	for i in 1500:
		var fx: float = floor(rng.randf_range(top.position.x + 6, top.end.x - 10))
		var fy: float = floor(rng.randf_range(top.position.y + 6, top.end.y - 8))
		var lightf := rng.randf() < 0.45
		var fcol := Color(1.0, 0.92, 0.78, rng.randf_range(0.05, 0.14)) if lightf else Color(0.28, 0.19, 0.1, rng.randf_range(0.05, 0.13))
		c.draw_rect(Rect2(fx, fy, rng.randi_range(1, 4), 1), fcol)
	c.draw_rect(Rect2(top.position.x + 8, top.position.y + 3, top.size.x - 16, 1), Color(1, 0.95, 0.85, 0.35))
	c.draw_rect(Rect2(top.position.x + 3, top.position.y + 8, 1, top.size.y - 16), Color(1, 0.95, 0.85, 0.22))
	# 종이 묶음: 맨 위 장 아래로 두 장이 살짝 어긋나 보임
	var sh := SHEET
	c.draw_rect(Rect2(sh.position + Vector2(4, 6), sh.size), Color(0.2, 0.14, 0.08, 0.22))
	c.draw_rect(Rect2(sh.position + Vector2(5, 3), sh.size), Color("#dcdfd9"))
	c.draw_rect(Rect2(sh.position + Vector2(-3, 2), sh.size), Color("#e9ebe6"))
	c.draw_rect(Rect2(sh.position + Vector2(-3, 2), Vector2(sh.size.x, 1)), Color("#b4bab6"))
	c.draw_rect(Rect2(sh.position + Vector2(2, 2), sh.size), Color("#f1f2ed"))


func _draw_clip(c: Control) -> void:
	# 종이에 드리운 집게 그림자
	var cx: float = CLIPBOARD.get_center().x
	c.draw_rect(Rect2(cx - 96, 48, 192, 5), Color(0.1, 0.1, 0.1, 0.13))
	# 집게 몸통 (크롬): 테두리 → 어두운 아래 → 밝은 위 → 반사
	var body := Rect2(cx - 100, 8, 200, 40)
	_rr(c, Rect2(body.position + Vector2(2, 3), body.size), Color(0.1, 0.1, 0.1, 0.25), 6.0)
	_rr(c, body, Color("#39444a"), 6.0)
	_rr(c, body.grow(-2), Color("#8c979d"), 4.0)
	_rr(c, Rect2(body.position + Vector2(2, 2), Vector2(body.size.x - 4, 24)), Color("#c9d1d5"), 4.0)
	c.draw_rect(Rect2(body.position.x + 8, body.position.y + 5, body.size.x - 16, 5), Color("#eef2f3"))
	c.draw_rect(Rect2(body.position.x + 8, body.position.y + 14, body.size.x - 16, 2), Color("#b3bcc1"))
	c.draw_rect(Rect2(body.position.x + 6, body.end.y - 9, body.size.x - 12, 2), Color("#6f7a80"))
	# 손잡이 고리
	var ring := Rect2(cx - 34, 0, 68, 20)
	_rr(c, ring, Color("#39444a"), 6.0)
	_rr(c, ring.grow(-2), Color("#aab3b8"), 4.0)
	_rr(c, Rect2(cx - 22, 6, 44, 10), Color("#39444a"), 4.0)
	_rr(c, Rect2(cx - 20, 8, 40, 8), Color("#cbc3b6"), 2.0)
	# 리벳
	for rx in [body.position.x + 22, body.end.x - 22]:
		c.draw_rect(Rect2(rx - 6, 24, 12, 12), Color("#39444a"))
		c.draw_rect(Rect2(rx - 4, 26, 8, 8), Color("#dfe5e7"))
		c.draw_rect(Rect2(rx - 1, 29, 5, 5), Color("#9aa5ab"))


func set_patient(patient: Dictionary, st: int) -> void:
	p = patient
	stage = st
	tab = "chart"
	stamp.modulate.a = 0.0
	_lock_buttons()
	set_vendor_result("")
	for c in tabs_box.get_children():
		c.queue_free()
	tab_buttons.clear()
	tab_order.clear()
	_show_today()
	_tab_button("chart", "검사 요청서")
	if stage >= 2:
		_tab_button("quest", "문진표")
	if stage >= 3:
		_tab_button("card", "이식물 카드")
	if stage >= 6:
		_tab_button("labs", "결과지")
	refresh()


func _tab_button(id: String, label: String) -> void:
	var b := UI.button(tabs_box, label, "plain", 16)
	b.custom_minimum_size = Vector2(0, 33)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		tab = id
		Sfx.play("page")
		refresh())
	tab_buttons[id] = b
	tab_order.append(id)


## 번역한 탭 이름이 길어 네 장이 종이 폭을 넘으면 글씨를 줄임 (한국어에서는 아무것도 안 함)
func _fit_tabs() -> void:
	if Lang.cur() == Lang.DEFAULT or tab_buttons.is_empty():
		return
	var room := SHEET.end.x - tabs_box.position.x
	var fs := 16
	while fs > 10:
		var w := 3.0 * (tab_buttons.size() - 1)
		for id in tab_buttons:
			w += UI.font().get_string_size(Lang.t((tab_buttons[id] as Button).text), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 22.0
		if w <= room:
			break
		fs -= 1
	for id in tab_buttons:
		(tab_buttons[id] as Button).add_theme_font_size_override("font_size", fs)


## 서류 넘기기 (Tab = 다음 장, Shift+Tab = 앞 장. 끝에서 처음으로 돎)
func cycle_tab(dir: int) -> void:
	if tab_order.size() < 2:
		return
	var i := tab_order.find(tab)
	tab = str(tab_order[posmod(i + dir, tab_order.size())])
	Sfx.play("page")
	refresh()


## 오늘 날짜와 장비 세기 쪽지. 카드 조건(몇 T 까지)·시술 후 대기 기간이 열리는 단계부터 보임
func _show_today() -> void:
	today_l.visible = stage >= DB.TESLA_STAGE and not p.is_empty() and not p.get("weird", false)
	if not today_l.visible:
		return
	var t := float(p.get("tesla", 3.0))
	today_l.text = Lang.f("오늘 %s\n장비 %s", [str(p.get("today", "")), "3T" if t >= 2.9 else "1.5T"])
	var maint: bool = p.get("maint", false)
	if maint:
		today_l.text += Lang.t(" · 3T 점검 중")      # 출근 모드 16일차 장비 점검 날
	today_l.add_theme_stylebox_override("normal", maint_sb if maint else today_sb)
	today_l.size = Vector2.ZERO
	today_l.reset_size()
	today_l.position = Vector2(CLIPBOARD.end.x - 10.0 - today_l.size.x, 4.0)


## 뺀 물건 개수. 화면에 숫자로 띄우지 않음 (2026-12-06 사용자: 의미 불명 표시 정리)
func set_basket(_n: int) -> void:
	pass


func set_glasses(on: bool) -> void:
	glasses = on
	refresh()


func set_scan_enabled(on: bool, why := "") -> void:
	scan_btn.disabled = not on
	scan_btn.text = "촬영"   # 비활성 이유는 버튼에 쓰지 않음 (가이드에서 설명)


func show_stamp(word: String) -> void:
	stamp.text = word
	stamp.modulate.a = 1.0
	Sfx.play("stamp")


## 안경을 꼈을 때 중요한 줄을 강조. 판단은 한국어 원문(line)으로 하고, 화면에는 shown(번역한 글)을 씀
func _imp(line: String, shown := "") -> String:
	if shown == "":
		shown = line
	if not glasses:
		return shown
	for k in p.get("important", []):
		if k != "" and (line.find(k) >= 0 or k.find(line) >= 0):
			return "[b][flow]%s[/flow][/b]" % shown
	return shown


## 지금 언어로 바꾼 뒤 꺾쇠를 글자로 (차트에 넣을 글)
func _t(s: String) -> String:
	return _esc(Lang.t(s))


func _esc(s: String) -> String:
	return s.replace("[", "[lb]")


func refresh() -> void:
	for id in tab_buttons:
		var b: Button = tab_buttons[id]
		var on: bool = id == tab
		var sb := StyleBoxFlat.new()
		# 서류 색인 탭: 고른 장은 종이색, 나머지는 서류철 색
		sb.bg_color = Color("#fbfbf7") if on else Color("#e2d9bf")
		sb.border_color = Color("#a9b0ae") if on else Color("#a3987a")
		sb.set_border_width_all(1)
		sb.border_width_bottom = 0
		sb.corner_radius_top_left = 5
		sb.corner_radius_top_right = 5
		sb.anti_aliasing = false
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 5 if on else 7
		sb.content_margin_bottom = 5 if on else 3
		for st_name in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st_name, sb)
	_fit_tabs()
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


## 차트는 조각마다 여기서 직접 번역함 (text 는 자동 번역을 끔): 줄 이름(k)은 번역하고, 값(v)은 부르는 쪽이 번역해서 넘김
func _row(k: String, v: String) -> String:
	return "%s   %s\n" % [Lang.t(k), v]


func _box(on: bool) -> String:
	return "[■]" if on else "[ ]"


func _chart() -> String:
	var o := Lang.f("MRI 검사 요청서    No. %05d", [int(p["seed"]) % 100000]) + "\n"
	o += rule + "\n"
	var sex := DB.sex_label(p)      # 101번 수인은 "수컷", 103번은 "로봇" (2026-12-12 사용자)
	if p.get("weird", false):
		sex = "?"
	# 글씨 크기가 바뀌어도 줄이 어긋나지 않게 표로 맞춤 (큰 글씨는 두 칸, 나머지는 네 칸)
	var big: bool = int(Game.profile.get("font_size", 1)) >= 2
	var nm := _esc(Lang.person(str(p["name"])))
	var cells: Array = [Lang.t("이름"), nm, Lang.t("성별/나이"), "%s / %s" % [_t(sex), _t(DB.age_label(p))],
		Lang.t("생년월일"), _t(str(p["birth"])), Lang.t("키/몸무게"), "%dcm / %dkg" % [p["height"], p["weight"]]]
	# 번역한 항목 이름이 길어 네 칸에 안 들어가면 두 칸으로 (예: 독일어 "Geburtsdatum")
	if not big and Lang.cur() != Lang.DEFAULT:
		var w := 0.0
		for col in 4:
			w += maxf(Lang.width_of(str(cells[col])), Lang.width_of(str(cells[col + 4])))
		big = w > 21.0
	o += "[table=%d]" % (2 if big else 4)
	# 긴 외국 이름은 성·이름을 두 줄로 (칸이 넓어져 오른쪽 글자가 잘리지 않게)
	if not big and Lang.width_of(nm) > 6.0 and " " in nm:
		cells[1] = nm.replace(" ", "\n")
	for cell in cells:
		o += "[cell padding=0,0,14,5]%s[/cell]" % cell
	o += "[/table]\n"
	var job := str(p.get("job", ""))
	var job_shown := _esc(Lang.t2(job, "직업"))
	o += _row("직업", _imp(_esc(job), job_shown) if not p.get("job_metal", false) else job_shown)
	var exam := "%s MRI"
	if stage >= 6:
		exam = "%s MRI (조영)" if p.get("contrast", false) else "%s MRI (비조영)"
	var exam_line := _esc(Lang.f(exam, [str(p["exam"])]))
	if glasses and p.get("contrast", false) and p.get("refer", false) and str(p["reasons"][0].get("why", "")).begins_with("조영"):
		exam_line = "[b][flow]%s[/flow][/b]" % exam_line
	o += _row("검사", exam_line)
	o += "\n%s\n" % Lang.t("과거력 / 수술력")
	for line in p["history"]:
		var shown := _t(line)
		if p.get("weird", false) and Lang.cur() != Lang.DEFAULT:
			shown = _esc(_garbled(line))
		o += " - " + _imp(_esc(line), shown) + "\n"
	if p.get("weird", false):
		o += "\n" + _row("메모", Lang.t("넌 왜 열심히만 하지?"))
	return o


## 이상한 캐릭터의 깨진 과거력: 한국어 글자를 깨뜨려 둔 글이라 번역할 수 없음 → 다른 언어에서는 번역한 과거력 한 줄을 같은 식으로 깨뜨려 보여 줌
func _garbled(line: String) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(line)
	var s: String = Lang.t(str(DB.DECOYS[rng.randi() % DB.DECOYS.size()])).replace("%d", str(rng.randi_range(1990, 2025)))
	var out := ""
	for i in s.length():
		out += ["?", "_", "#", "x", "o"][rng.randi() % 5] if s[i] != " " and rng.randf() < 0.3 else s[i]
	return out


func _quest() -> String:
	var o := Lang.t("사전 문진표 (환자 작성)") + "\n" + rule + "\n"
	var yes := Lang.t("예")
	var no := Lang.t("아니오")
	for q in p.get("quest", []):
		var ans: String = q[1]
		var line := "%s\n     %s %s   %s %s" % [Lang.t(q[0]), _box(ans == "예"), yes, _box(ans == "아니오"), no]
		if q[0].begins_with("임신"):
			line += "   %s %s" % [_box(ans == "모름"), Lang.t("모름")]
			if glasses and ans != "아니오":
				line = "[b][flow]%s[/flow][/b]" % line
		elif q[0].begins_with("좁은"):
			line = "%s\n     %s %s   %s %s   %s %s" % [Lang.t(q[0]), _box(ans == "예"), yes, _box(ans == "조금"), Lang.t("조금"), _box(ans == "아니오"), no]
		o += _esc(line).replace("[lb]b]", "[b]").replace("[lb]/b]", "[/b]").replace("[lb]flow]", "[flow]").replace("[lb]/flow]", "[/flow]") + "\n\n"
	o += _esc(Lang.f("서명  %s", [Lang.person(str(p["name"]))]))
	return o


func _cards() -> String:
	var cards: Array = p.get("cards", [])
	if cards.is_empty():
		var note: String = p.get("card_note", "")
		if note == "":
			return Lang.t("이식물 카드") + "\n" + rule + "\n" + Lang.t("해당 없음 (제출 서류 없음)")
		var o := Lang.t("이식물 카드") + "\n" + rule + "\n" + _t(note)
		return "[b][flow]%s[/flow][/b]" % o if glasses else o
	var o := ""
	for c in cards:
		var bad: bool = c.get("flaw", "") != ""
		var lines := [
			Lang.f("MR 이식물 카드                %s", [str(c.get("watermark", ""))]),
			"" + rule + "",
			_row("이름", _esc(Lang.person(str(c["holder"])))).strip_edges(),
			_row("생년월일", _t(str(c["birth"]))).strip_edges(),
			_row("기기", _t(str(c["device"]))).strip_edges(),
			_row("모델", _t(str(c["model"])) if c["model"] != "" else "-").strip_edges(),
			_row("MR 등급", _t(str(c["label"]))).strip_edges(),
		]
		# 단계 DB.TESLA_STAGE 부터: 조건부(MR Conditional) 카드에 장비 세기 조건, 일부 이식물은 시술 후 대기 기간
		if c.has("field"):
			var cond := Lang.t("3T 장비에서만") if str(c["field"]) == DB.FIELD_3T_ONLY else Lang.f("%s 장비까지", [str(c["field"])])
			if c.has("wait"):
				cond += "  ·  " + Lang.f("시술 %d주 뒤부터", [int(c["wait"])])
			lines.append(_row("조건", cond).strip_edges())
		lines.append(_row("발급", str(c["issued"])).strip_edges())
		lines.append(_row("사진", Lang.t("(고양이)" if c.get("photo", "") == "cat" else "(본인)")).strip_edges())
		var block := "\n".join(lines)
		var important: bool = bad or c["label"] in ["MR Unsafe", "확인 불가"] or c.get("cond_fail", false)
		for r in p.get("reasons", []):
			if str(r["why"]).begins_with("전기") and str(r["text"]).find(c["device"]) >= 0:
				important = true
		if p.get("vendor", {}).get("need", false) and str(p["vendor"].get("device", "")) == str(c["device"]):
			important = true
		if glasses and important:
			block = "[b][flow]%s[/flow][/b]" % block
		o += block + "\n\n"
	return o


func _labs() -> String:
	var labs: Dictionary = p.get("labs", {})
	var egfr: int = labs.get("egfr", 70 + int(p["seed"]) % 45)
	var o := Lang.t("혈액검사 결과지") + "\n" + rule + "\n"
	o += "%s   2026-11-%02d\n\n" % [Lang.t("검사일"), 1 + int(p["seed"]) % 28]
	var line := Lang.f("eGFR     %d   mL/min/1.73㎡   (참고치 60 이상)", [egfr])
	if glasses and p.get("contrast", false) and egfr < 30:
		line = "[b][flow]%s[/flow][/b]" % line
	o += line + "\n"
	o += Lang.f("Cr       %.2f  mg/dL      (참고치 0.5~1.2)", [0.8 + (90.0 - egfr) / 60.0]) + "\n"
	o += "Hb       %.1f  g/dL\n" % (12.0 + float(int(p["seed"]) % 30) / 10.0)
	return o


func _process(delta: float) -> void:
	t += delta
	# 안경: 장비회사 확인이 필요한데 아직 안 했으면 콜 버튼이, 확인이 끝났으면 정답 버튼이 빛남
	var v: Dictionary = p.get("vendor", {})
	var must_call: bool = glasses and v.get("need", false) and not v.get("called", false)
	# 엑스레이를 봐야 하는데 아직 안 본 환자도 마찬가지: 모니터가 빛나는 동안 버튼은 빛나지 않음 (2026-12-14)
	if glasses and DB.XRAY_SKIP_PENALTY and p.get("xray_need", false) and not p.get("xray_seen", false) and stage >= DB.XRAY_STAGE:
		must_call = true
	var want: Array[Button] = []
	if must_call:
		want.append(vendor_btn)
	# 이상한 캐릭터도 정답은 이관뿐이라 안경을 끼면 이관 버튼이 빛남 (2026-12-10 사용자)
	if glasses and (p.get("refer", false) or p.get("weird", false)) and not must_call:
		want.append(refer_btn)
	# 장비회사가 "촬영 가능"이라고 한 뒤엔 촬영 버튼이 빛남 (2026-12-10 사용자)
	if glasses and v.get("called", false) and v.get("ok", false) and not p.get("refer", false):
		want.append(scan_btn)
	var k := 0.5 + 0.5 * sin(t * 5.0)
	var cv := Color("#13a89e").lerp(Color("#9ffff1"), k)
	var specs := [[vendor_btn, UI.INK, UI.INK], [refer_btn, UI.PAPER, UI.RED], [scan_btn, UI.TEAL, UI.INK]]
	for sp in specs:
		var b: Button = sp[0]
		var on := b in want
		var border: Color = sp[2]
		if on:
			border = Color("#9ffff1").lerp(Color.WHITE, k) if b == scan_btn else cv
		b.add_theme_stylebox_override("normal", UI.box(sp[1], border, 4 if on else 2, 3))
		b.add_theme_stylebox_override("hover", UI.box((sp[1] as Color).lightened(0.12), border, 4 if on else 2, 3))
	glow_btns = want
	if btn_fx:
		btn_fx.queue_redraw()


## 빛나는 버튼: 바깥으로 번지는 청록 빛 + 둘레를 도는 밝은 빛줄기(꼬리 있음)
func _draw_btn_fx() -> void:
	for b in glow_btns:
		if not b.visible:
			continue
		var r := Rect2(b.position, b.size)
		var pulse := 0.5 + 0.5 * sin(t * 4.0)
		for i in 4:
			var g := r.grow(2.0 + i * 2.5)
			btn_fx.draw_rect(g, Color(0.2, 0.95, 0.85, (0.42 - i * 0.09) * (0.6 + 0.4 * pulse)), false, 2.5)
		var per := 2.0 * (r.size.x + r.size.y)
		var head := fmod(t * 260.0, per)
		_comet(r, per, head, 30, 4.5, 1.0)
		_comet(r, per, fmod(head + per * 0.5, per), 16, 3.0, 0.7)   # 반대쪽에서 도는 두 번째 빛줄기


## 둘레를 따라 이어진 빛줄기: 머리는 흰빛, 꼬리로 갈수록 가늘고 청록으로
func _comet(r: Rect2, per: float, head: float, n: int, w0: float, a0: float) -> void:
	var prev := _perimeter(r, head)
	for j in range(1, n):
		var q := _perimeter(r, fposmod(head - j * 3.0, per))
		var f := float(j) / float(n)
		var col := Color("#ffffff").lerp(Color("#9ffff1"), min(1.0, f * 3.0)).lerp(Color("#13a89e"), f)
		btn_fx.draw_line(prev, q, Color(col, a0 * (1.0 - f)), max(1.0, w0 * (1.0 - f)))
		prev = q
	btn_fx.draw_circle(_perimeter(r, head), w0 * 0.75, Color(1, 1, 1, a0))


func _perimeter(r: Rect2, d: float) -> Vector2:
	var w := r.size.x
	var h := r.size.y
	if d < w:
		return r.position + Vector2(d, 0)
	d -= w
	if d < h:
		return r.position + Vector2(w, d)
	d -= h
	if d < w:
		return r.position + Vector2(w - d, h)
	d -= w
	return r.position + Vector2(0, h - d)
