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
var l_combo: Label              # 이어지는 콤보 (2명 연속부터 보임)
var juice: Control              # 손맛 연출 층: 반짝이·가장자리 빛·화면 흔들림 (juice.gd)
var deaf_last := ""             # 119번이 마지막으로 한 엉뚱한 대답
var slime: Control              # 118번: 누를 때마다 화면에 튀어 붙는 점액 (slime_splat.gd)
var _combo_shown := 0
var save_icon: Label
var dents: Control            # 도구 자리 자국 (tool_dents.gd)
var desk_glasses: Control     # 안경 치트: 돋보기 아래 책상 위에 놓인 AI 글라스 (desk_glasses.gd)
var skip_btn: Button
var zip_say_ms := -100000
var toasts: VBoxContainer
var hud_row: HBoxContainer
var pause_layer: Control
var manual_layer: Control
var mag: Control   # 돋보기 도구 (트레이에서 끌어 씀)
var towel: Control  # 찬 물수건 (2026-12-19 사용자, cold_towel.gd): 끌어다 문신에 대면 닦임
var xmon: Control  # 엑스레이 열람 모니터 (2026-12-14 사용자, xray_monitor.gd): 돋보기 바로 아래 책상 위. 누르면 켜지며 크게 올라옴
var phone: TextureRect     # 장비회사 콜: 사용자가 준 스마트폰(통화 중) 그림이 아래에서 올라옴
var phone_ring := -1.0     # 신호가 가는 동안(초). 이 동안 폰이 진동
var phone_tw: Tween
var phone_bubble: Label   # 장비회사 직원 말: 폰 바로 위 말풍선 (2026-12-10 사용자)
# 쓸데없는 전화 (2026-12-12 사용자): 출근 모드 22~24일. 폰을 눌러 끊을 때까지 촬영 버튼이 잠김.
var junk_times: Array = []   # 남은 근무 시간이 이 값 아래로 내려가면 전화가 옴 (큰 값부터)
var junk_on := false
var junk_caller := {}
var junk_t := 0.0
var junk_beep := 0.0
var junk_nag := false
# 보드판 포스트잇 (2026-12-14 사용자): 출근 모드 15~18일. 출근 때나 촬영을 마친 뒤에만 붙음 (이관 뒤에는 안 붙음)
var notes: Array = []           # 쪽지 3장 (한 번에 색 다른 2~3장이 붙음)
var note_times: Array = []      # 남은 근무 시간이 이 값 아래로 내려간 뒤 촬영을 마치면 붙음 (큰 값부터)
var note_at_start := false      # 오늘 첫 쪽지가 출근 때 이미 붙어 있는지
var rush_on := false            # 마감 1분 전 곡으로 바뀌었는지
var boss_bubble: Label    # 마지막 주: 원장이 지나가며 한마디 (2026-12-11 사용자)
var boss: TextureRect     # 원장 그림 (2026-12-12 사용자 승인: 보관해 둔 원장 그림 사용). 왼쪽 아래로 들어와 말하고 돌아서 나감
var boss_tw: Tween
var boss_walk := false    # 걷는 동안 위아래로 살짝 흔들림
# 원장의 VIP 환자·갑질 쪽지 (2026-12-20 사용자: 출근 모드 원장 등장일 25·26일차)
var vip_l: Label                  # VIP 환자가 있는 동안 무대 왼쪽 위에 뜨는 금빛 표
var boss_note_times: Array = []   # 남은 근무 시간이 이 값 아래로 내려간 뒤 들어오는 환자에게 쪽지가 붙음 (큰 값부터)
var boss_note_id := ""            # 지금 환자에게 붙은 쪽지의 지시 ("" = 없음)
var boss_note_i := -1             # 그 쪽지가 붙은 notes 칸
const BOSS_FRONT := preload("res://assets/credits/director_front.png")
const BOSS_BACK := preload("res://assets/credits/director_back.png")
const BOSS_Y := 404.0     # 정수리 높이. 허리 아래는 화면 밖 (환자보다 앞에 선 느낌으로 크게)
const BOSS_X := -36.0
var settings_layer: Control
const PHONE_TEX := preload("res://assets/tools/phone_call.png")

var p := {}
var basket := 0
var last_pop := Vector2(-1, -1)      # 방금 물건이 떨어져 나온 자리 (109번 털 뭉치용)
var busy := true
var running := false
var paused := false
var time_left := 0.0
var save_flash := 0.0
var glasses_on := false
var t := 0.0
var idle_t := 0.0     # 환자가 기다린 시간: 오래 아무것도 안 하면 한마디 (대사용)
const IDLE_SEC := 25.0
# 기다리다 지친 환자 (2026-12-18 사용자: 출근 모드 17일차부터 한 명을 30초 넘게 붙잡으면 화내며 나감 + 징계)
var wait_t := 0.0          # 이 환자가 걸어 들어온 뒤 흐른 시간 (일시 정지 중엔 멈춤)
var wait_on := false       # 지금 세는 중 (걸어 들어온 뒤 ~ 촬영·이관·퇴장 전)
var wait_warned := false
var wait_l: Label          # 20초부터 환자 머리 위에 뜨는 남은 초
var maint_tape: Control    # 장비 점검 날 경고 테이프


## 노랑·검정 빗금 경고 테이프 + 가운데 글자판 (장비 점검 날)
class HazardTape extends Control:
	var text := ""
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
	func _draw() -> void:
		var yel := Color("#ffcf2e")
		var blk := Color("#1b1b1b")
		draw_rect(Rect2(Vector2.ZERO, size), yel)
		var w := 18.0
		var x := -size.y
		while x < size.x + size.y:
			draw_colored_polygon(PackedVector2Array([Vector2(x, size.y), Vector2(x + w, size.y), Vector2(x + w + size.y, 0), Vector2(x + size.y, 0)]), blk)
			x += w * 2.0
		draw_rect(Rect2(0, 0, size.x, 2), blk)
		draw_rect(Rect2(0, size.y - 2, size.x, 2), blk)
		var f: Font = UI.bold()
		var fs := UI.fs(16)
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		while fs > 10 and tw > size.x - 40.0:      # 번역한 글이 길면 띠 안에 들어갈 때까지 줄임
			fs -= 1
			tw = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var plate := Rect2((size.x - tw) * 0.5 - 12.0, 3.0, tw + 24.0, size.y - 6.0)
		draw_rect(plate, yel)
		draw_rect(plate, blk, false, 2.0)
		draw_string(f, Vector2(plate.position.x + 12.0, size.y * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, blk)
var _save_tick := 0.0
var scan_clock: Label          # 촬영 중 그늘 위에 띄우는 근무 시계 (2026-12-14 사용자: 촬영 중에도 시간이 흐름)
# 간이 튜토리얼 (2026-12-14 사용자: 출근 모드 최초에 팝업 → 수락하면 1일차 수준 1분 플레이). Game.begin_tutorial() 로 격리된 판에서 돎
var tutorial := false
var coach: Label               # 화면 위 안내 띠: 지금 할 일 한 줄
var _coach_text := ""
const TUTORIAL_SEC := 60.0


func _ready() -> void:
	UI.full(self)
	UI.wall_bg(self)
	stage = preload("res://scripts/work/character_stage.gd").new()
	stage.position = Vector2(0, 52)
	stage.size = Vector2(STAGE_W, 668)
	add_child(stage)
	stage.touched.connect(_on_touched)
	stage.item_popped.connect(func(at: Vector2):
		last_pop = stage.position + at
		juice.pop(last_pop))
	stage.impact.connect(func(power: float): juice.impact(power))
	stage.cooled_fx.connect(func(at: Vector2): juice.pop(stage.position + at, 10, false))
	stage.quirk_fx.connect(func(kind: String, at: Vector2): juice.quirk(kind, stage.position + at))
	stage.scan_finished.connect(_on_scan_done)
	stage.zipper.connect(_on_zipper)
	stage.disguise.connect(_on_disguise)
	stage.ninja.connect(_on_ninja)
	stage.deaf.connect(_on_deaf)
	stage.poked.connect(_on_poked)
	stage.gore.connect(_on_gore)
	board = preload("res://scripts/work/board.gd").new()
	board.position = Vector2(STAGE_W, HUD_H)
	board.size = Vector2(1280 - STAGE_W, 720 - HUD_H)
	add_child(board)
	board.scan_pressed.connect(_on_scan)
	board.refer_pressed.connect(_on_refer)
	board.vendor_pressed.connect(_on_vendor)
	for i in 3:
		var nt: Control = preload("res://scripts/work/sticky_note.gd").new()
		board.add_child(nt)         # 보드판 맨 위 (촬영 중 그늘보다는 아래)
		notes.append(nt)
	dents = preload("res://scripts/work/tool_dents.gd").new()
	dents.size = Vector2(1280, 720)
	add_child(dents)            # 보드판 바로 위, 도구들 아래
	mag = preload("res://scripts/work/magnifier.gd").new()
	mag.tray_rect = Rect2(board.position + board.tray_rect.position, board.tray_rect.size)
	# 안경 (멍청이 월드 엔딩 뒤 해금, 확정): 안경집 없이 돋보기 바로 아래 책상 위 제자리에 놓임 (2026-12-10 사용자)
	desk_glasses = preload("res://scripts/work/desk_glasses.gd").new()
	add_child(desk_glasses)
	# 2026-12-14 사용자: 엑스레이 모니터와 자리를 바꿈 → 돋보기 아래가 모니터, 그 아래가 안경
	desk_glasses.visible = false
	desk_glasses.toggled.connect(func(on: bool):
		if on != glasses_on:
			_toggle_glasses())
	add_child(mag)
	towel = preload("res://scripts/work/cold_towel.gd").new()
	add_child(towel)
	towel.dropped.connect(_on_towel_drop)
	phone = TextureRect.new()
	phone.texture = PHONE_TEX
	phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phone.size = PHONE_TEX.get_size()
	phone.pivot_offset = phone.size * 0.5
	phone.position = _phone_pos(false)
	phone.visible = false
	phone.gui_input.connect(_on_phone_input)
	add_child(phone)
	phone_bubble = UI.label(null, "", 17, UI.INK)
	phone_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phone_bubble.visible = false
	add_child(phone_bubble)
	# 엑스레이 열람 모니터: 가운데 칸, 찬 물수건 아래 (안경은 그 아래)
	xmon = preload("res://scripts/work/xray_monitor.gd").new()
	var xsz: Vector2 = Vector2(xmon.OFF.get_size())
	# 켜면 캐릭터와 보드판 사이로: 차트 글씨는 가리지 않게 보드판 왼쪽 끝에 맞추고, 돋보기 자리 아래로 (켠 채로도 돋보기를 집을 수 있게)
	xmon.open_pos = Vector2(board.position.x + board.CLIPBOARD.position.x - 8.0 - xsz.x, mag.tray_rect.end.y + 6.0)
	add_child(xmon)
	# 책상 위에 있을 땐 폰·말풍선 아래, 켜서 올라오면 그 위로 (보이는 순서와 눌리는 순서를 같게)
	move_child(xmon, phone.get_index())
	xmon.opened.connect(func():
		move_child(xmon, boss.get_index())
		if not p.is_empty():
			p["xray_seen"] = true)       # 이 환자의 사진을 한 번은 봄
	xmon.docked.connect(func(): move_child(xmon, phone.get_index()))
	boss = TextureRect.new()
	boss.texture = BOSS_FRONT
	boss.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	boss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss.size = BOSS_FRONT.get_size()
	boss.visible = false
	add_child(boss)
	boss_bubble = UI.label(null, "", 16, Color.WHITE)
	boss_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var boss_bg := UI.box(Color("#1d2a30"), UI.INK, 2, 2)
	boss_bg.content_margin_left = 10
	boss_bg.content_margin_right = 10
	boss_bg.content_margin_top = 6
	boss_bg.content_margin_bottom = 6
	boss_bubble.add_theme_stylebox_override("normal", boss_bg)
	boss_bubble.visible = false
	add_child(boss_bubble)
	_build_hud()
	wait_l = UI.label(self, "", 30, Color.WHITE, UI.bold())
	var wsb := UI.box(UI.RED_D, UI.INK, 2, 3)
	wsb.content_margin_left = 10
	wsb.content_margin_right = 10
	wsb.content_margin_top = 2
	wsb.content_margin_bottom = 2
	wait_l.add_theme_stylebox_override("normal", wsb)
	wait_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wait_l.visible = false
	vip_l = UI.label(self, DB.VIP_TAG, 18, Color("#3a2a00"), UI.bold())
	var vsb := UI.box(Color("#f2c744"), UI.INK, 2, 3)
	vsb.content_margin_left = 10
	vsb.content_margin_right = 10
	vsb.content_margin_top = 3
	vsb.content_margin_bottom = 3
	vip_l.add_theme_stylebox_override("normal", vsb)
	vip_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vip_l.position = Vector2(12, HUD_H + 10)
	vip_l.visible = false
	# 장비 점검 날 띠 (출근 모드 16일차): 캐릭터 무대 맨 위를 가로지르는 노랑·검정 경고 테이프. 촬영 중에도 보임
	maint_tape = HazardTape.new()
	maint_tape.position = Vector2(0, HUD_H)
	maint_tape.size = Vector2(STAGE_W, 30)
	maint_tape.text = Lang.t("3T 장비 점검 중 · 오늘은 1.5T 만")
	maint_tape.visible = false
	add_child(maint_tape)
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
	# 촬영 중 시계: 어두워진 상단 바의 시계 자리에 그대로 밝게 덮어 그림 (시간이 계속 흐르는 것이 보이게)
	scan_clock = UI.label(dim, "", 20, Color.WHITE, UI.bold())
	var scb := StyleBoxFlat.new()
	scb.bg_color = Color("#11181c")
	scb.content_margin_left = 6
	scb.content_margin_right = 6
	scb.content_margin_top = 2
	scb.content_margin_bottom = 2
	scan_clock.add_theme_stylebox_override("normal", scb)
	scan_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.modulate.a = 0.0
	dim.visible = false
	add_child(dim)
	# 튜토리얼 안내 띠: 상단 바 바로 아래 가운데 (평소엔 안 보임)
	coach = UI.label(self, "", 19, Color.WHITE, UI.bold())
	var csb := UI.box(Color("#0e6f69"), UI.INK, 2, 3)
	csb.content_margin_left = 16
	csb.content_margin_right = 16
	csb.content_margin_top = 7
	csb.content_margin_bottom = 7
	coach.add_theme_stylebox_override("normal", csb)
	coach.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coach.visible = false
	# 알림(물건 뺌·급여 변화 등)은 상단 바의 빈 자리에 한 줄로. 캐릭터 머리 위 말풍선과 겹치지 않게 (2026-12-10 사용자)
	toasts = UI.vbox(self, 0)
	toasts.position = Vector2(560, 9)
	toasts.size = Vector2(10, 34)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slime = preload("res://scripts/work/slime_splat.gd").new()
	add_child(slime)
	juice = preload("res://scripts/work/juice.gd").new()
	juice.target = self
	add_child(juice)
	_build_pause()


func _build_hud() -> void:
	hud = UI.panel(self, Rect2(0, 0, 1280, HUD_H), UI.PAPER, UI.INK, 0)
	var row := UI.hbox(hud, 16)
	row.position = Vector2(12, 12)
	hud_row = row
	l_day = UI.label(row, "", 20, UI.INK, UI.bold())
	l_time = UI.label(row, "", 20, UI.INK, UI.bold())
	l_today = UI.label(row, "", 16)
	l_total = UI.label(row, "", 16)
	l_pen = UI.label(row, "", 16, UI.MUTED)
	l_disc = UI.label(row, "", 16, UI.RED_D)
	l_combo = UI.label(row, "", 16, UI.TEAL_D, UI.bold())
	l_combo.custom_minimum_size = Vector2(62, 0)       # 자리는 늘 잡아 둠: 알림이 콤보 숫자를 덮지 않게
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
	_operator_tools()


## 운영자 모드 도구. 근무 중에 설정 창에서 운영자 모드를 켜도 바로 나오게 따로 둠
func _operator_tools() -> void:
	if Game.operator and Game.mode != "radio" and skip_btn == null and hud != null:
		skip_btn = UI.button(hud, "하루 스킵 ▶▶", "plain", 14)
		UI.place(skip_btn, Vector2(1280 - 92 - 124, 9), Vector2(116, 32))
		skip_btn.pressed.connect(_skip_day)


func _build_pause() -> void:
	pause_layer = ColorRect.new()
	(pause_layer as ColorRect).color = Color(0.1, 0.14, 0.16, 0.6)
	UI.full(pause_layer)
	pause_layer.visible = false
	add_child(pause_layer)
	var box := UI.panel(pause_layer, Rect2(440, 180, 400, 350))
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
	# 소리·화면·글씨·키 안내는 설정 창으로 (2026-12-11 사용자: 볼륨 세분화·음소거·창/전체화면·키 안내)
	var bs := UI.button(v, "설정", "plain", 20)
	bs.pressed.connect(func(): _open_settings())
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
	settings_layer = preload("res://scripts/screens/settings_panel.gd").new()
	settings_layer.allow_reset = false       # 기록 초기화는 타이틀에서만 (근무 중엔 하던 판이 엉킴)
	settings_layer.allow_lang = false        # 언어도 타이틀에서만 (화면을 통째로 다시 그려야 함)
	settings_layer.operator_on.connect(_operator_tools)
	settings_layer.visible = false
	add_child(settings_layer)
	settings_layer.font_changed.connect(func(): board.apply_font())
	settings_layer.look_changed.connect(_apply_look)
	settings_layer.closed.connect(func(): settings_layer.visible = false)


func _set_paused(on: bool) -> void:
	pause_layer.visible = on
	paused = on
	var note: Label = pause_layer.find_child("Note", true, false)
	if Game.mode == "radio":
		note.text = "방사선사 모드는 일시 정지 중에도 시간이 흐릅니다. 타이틀로 나가면 이번 판은 끝나고 결과로 갑니다."
	else:
		note.text = "출근 모드는 일시 정지 중 시간이 멈춥니다. 진료 중에 나가면 지금 환자는 다음에 불필요 이관으로 처리됩니다."
	Sfx.play("click")


## 색약 모드를 바꾸면 이미 만들어 둔 버튼·글자 색을 다시 칠함
func _apply_look() -> void:
	board.apply_palette()
	l_disc.add_theme_color_override("font_color", UI.RED_D)
	l_combo.add_theme_color_override("font_color", UI.TEAL_D)
	_refresh_hud()


func _open_settings() -> void:
	settings_layer.open()
	settings_layer.visible = true


func _open_manual() -> void:
	# 오늘 새로 열린 쪽이 있으면(강화일) 근무 중에 펼쳐도 NEW 표시
	var day := int(Game.s["day"])
	var fresh_stage := Game.stage() if Game.mode == "career" and day in DB.STAGE_DAYS else -1
	manual_layer.open(Game.stage(), fresh_stage)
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
	desk_glasses.visible = bool(Game.profile.get("glasses", false)) and Game.mode == "career"   # 방사선사 모드에는 안경 없음 (확정)
	glasses_on = false
	desk_glasses.set_worn(false, false)
	stage.glasses = false
	board.set_glasses(false)
	mag.dock()
	mag.visible = Game.stage() >= DB.MAGNIFIER_STAGE
	xmon.set_locked(Game.stage() < DB.XRAY_STAGE)
	towel.set_locked(Game.stage() < DB.TOWEL_STAGE)
	stage.towel_tool = towel.visible
	_layout_tools()
	xmon.glasses = false
	xmon.set_patient({})
	running = true
	paused = false
	pause_layer.visible = false
	maint_tape.visible = Game.maint_day() and not tutorial
	_refresh_hud()
	rush_on = false
	Sfx.music(Sfx.work_track(int(Game.s["day"]), Game.mode == "radio"))
	Sfx.duck(false)
	_plan_junk_calls()
	_plan_notes(fresh)
	_plan_boss_notes()
	if note_at_start:
		note_at_start = false
		_stick_notes(false)         # 출근해 보니 이미 붙어 있음
	if Game.forced_quit_note != "":
		toast(Game.forced_quit_note, UI.RED_D, 4.5)
		Game.forced_quit_note = ""
	_next()


## 간이 튜토리얼 시작 (Game.begin_tutorial() 뒤에 부름): 1일차 수준 환자를 TUTORIAL_SEC 초 동안. 돈·기록은 남지 않음
func begin_tutorial() -> void:
	tutorial = true
	Game.start_day()
	Game.set_time_left(TUTORIAL_SEC)
	begin(false)


## 튜토리얼 안내 띠: 지금 환자의 상태를 보고 할 일을 한 줄로
func _coach_update() -> void:
	if not tutorial:
		return
	var text := ""
	if not running:
		text = ""
	elif stage.scan.active:
		text = "촬영 중에도 근무 시간은 흐릅니다"
	elif p.is_empty() or busy:
		text = "환자가 들어옵니다"
	elif not p.get("changed", false):
		text = "① 무조건 환복 먼저!  환자를 빠르게 두 번 누르면 검사복으로 갈아입힙니다"
	else:
		var left := 0
		for it in p["items"]:
			if not it["removed"]:
				left += 1
		if left > 0:
			text = "② 금속 찾기:  A/D 나 옆으로 끌어 돌려 보고, 금속을 눌러 빼세요  (남은 금속 %d개)" % left
		else:
			text = "③ 다 뺐으면 보드판 아래 [촬영]  (키보드 1)"
	if text == _coach_text:
		return
	_coach_text = text
	coach.visible = text != ""
	if text == "":
		return
	coach.text = text
	coach.size = Vector2.ZERO
	coach.reset_size()
	coach.position = Vector2((1280.0 - coach.size.x) * 0.5, HUD_H + 6.0).round()
	coach.pivot_offset = coach.size * 0.5
	coach.scale = Vector2(1.06, 1.06)
	coach.create_tween().tween_property(coach, "scale", Vector2.ONE, 0.18)


func _next() -> void:
	stage.clear()
	vip_l.visible = false
	if not junk_on:
		_phone_down()
	if time_left <= 0:
		_end_day(1.4, "튜토리얼 끝!" if tutorial else "근무 종료!")
		return
	if Game.day_cap_hit():
		_end_day(1.4, "오늘 접수 마감!")      # 하루 최대 인원 (2026-12-11 사용자)
		return
	p = Game.next_patient()
	Sfx.hush(p.get("karma", false))      # 120번 업보가 와 있는 동안은 음악만 꺼짐 (2026-12-21 사용자)
	idle_t = 0.0
	wait_t = 0.0
	wait_on = false
	wait_warned = false
	save_flash = 1.0
	Sfx.play("save", 1.0, -8.0)
	stage.set_patient(p)
	xmon.set_patient(p)
	# 귀여운 버릇: 몇몇 캐릭터만, 올 때마다가 아니라 가끔 (2026-12-13 사용자)
	var qk := DB.quirk_of(str(p.get("char", "")))
	stage.set_quirk(qk if qk != "" and randf() < DB.QUIRK_CHANCE else "")
	board.set_patient(p, Game.stage())
	basket = 0
	board.set_basket(0)
	board.set_scan_enabled(true)   # 일상복 그대로도 촬영은 눌림: 대신 통째로 박살 (2026-12-09 사용자)
	if p.get("weird", false):
		board.set_scan_enabled(false)   # 이상한 캐릭터는 진료과로 이관만 가능 (2026-12-10 사용자)
	if junk_on:
		board.set_scan_enabled(false)   # 전화가 울리는 동안은 촬영 잠김
	vip_l.visible = p.get("vip", false)
	_boss_note_enter()
	busy = true
	if not stage.fairy:
		Sfx.play("steps")       # 요정(102번)은 날아 들어와서 발소리가 없음
	stage.walk_in(func():
		busy = false
		wait_on = Game.impatient_on() and not tutorial and not p.get("weird", false) and not p.get("karma", false)      # 업보는 기다리다 나가지 않음
		Sfx.voice(float(p.get("voice", 1.0)), 5)
		if p.get("friend", false):
			_weird_greet()
		elif p.get("weird", false):
			stage.say(DB.WEIRD_LINES[randi() % DB.WEIRD_LINES.size()], 3.0)
		else:
			stage.say(_enter_line(), 2.0)
		_boss_pass())
	_refresh_hud()


## 멍청이 월드 엔딩을 본 뒤의 이상한 캐릭터 (2026-12-23 사용자): 서자마자 후드를 벗고, 벗은 얼굴로 "동지"에게 인사
func _weird_greet() -> void:
	var me := p
	await get_tree().create_timer(0.35).timeout
	if p != me or not running:
		return
	Sfx.play("change_gown", 1.0, -6.0)
	stage.unhood()
	await get_tree().create_timer(0.5).timeout
	if p != me:
		return
	Sfx.voice(float(p.get("voice", 1.0)), 5)
	stage.say(DB.WEIRD_FRIEND_GREET[randi() % DB.WEIRD_FRIEND_GREET.size()], 3.0)


## 들어오며 하는 말. 두 번째 방문부터는 단골 대사가 섞임 (2026-12-11 사용자, 비율은 Claude 판단)
func _enter_line() -> String:
	if DB.disguised(p):
		# 114번이 변신해서 온 날: 흉내 낸 환자의 말투. 가끔 본래 말버릇이 샘
		if randf() < DB.FOX_SLIP_CHANCE:
			return DB.FOX_SLIP_LINES[randi() % DB.FOX_SLIP_LINES.size()]
		return DB.line_for("enter", p)
	if p.get("alien", false):
		return DB.ALIEN_ENTER_LINES[randi() % DB.ALIEN_ENTER_LINES.size()]      # 112번이 본모습으로 온 날
	if int(p.get("revisit", 0)) > 0 and not p.get("karma", false):
		var today: bool = p.get("revisit_today", false)
		if randf() < (0.85 if today else 0.45):
			var rl := DB.line_for("revisit_today" if today else "revisit", p)
			if rl != "":
				return rl
	return DB.line_for("enter", p)


## 마지막 주 (근무일 D20부터): 환자 몇 명마다 원장이 지나가며 한마디
func _boss_pass() -> void:
	if Game.mode != "career" or p.get("weird", false):
		return
	var day := int(Game.s["day"])
	if DB.workdays_until(day) < DB.FINAL_WEEK_D:
		return
	if p.get("vip", false):
		# 원장의 VIP: 따라 들어와 서류 볼 것 없이 찍으라고 재촉 (2026-12-20 사용자)
		boss_say(str(DB.VIP_LINES[randi() % DB.VIP_LINES.size()]))
		Game.dex_char("ex_director")
		return
	if boss.visible:
		return          # 방금 환자 결과에 한마디 하는 중
	if int(Game.s["patient_index"]) % DB.DIRECTOR_EVERY != 1:
		return
	var pool: Array = DB.DIRECTOR_LINES.duplicate()
	if day >= Game.LAST_DAY:
		pool += DB.DIRECTOR_LAST_LINES
	boss_say(str(pool[randi() % pool.size()]))
	Game.dex_char("ex_director")      # 도감 예외 캐릭터 2번 원장


func boss_say(text: String) -> void:
	if boss_tw:
		boss_tw.kill()
	boss_bubble.add_theme_font_size_override("font_size", mini(UI.fs(16), 19))
	boss_bubble.text = Lang.t("원장") + "\n" + Lang.wrap(Lang.t(text), 10)
	boss_bubble.size = Vector2.ZERO
	boss_bubble.reset_size()
	boss_bubble.position = Vector2(12.0, BOSS_Y - boss_bubble.size.y - 8.0)
	boss_bubble.modulate.a = 0.0
	boss_bubble.visible = true
	boss.texture = BOSS_FRONT
	boss.position = Vector2(-boss.size.x - 10.0, BOSS_Y)
	boss.modulate.a = 1.0
	boss.visible = true
	boss_walk = true
	Sfx.play("steps", 0.6, -5.0)
	boss_tw = create_tween()
	boss_tw.tween_property(boss, "position:x", BOSS_X, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	boss_tw.tween_callback(func():
		boss_walk = false
		Sfx.voice(0.75, 4))
	boss_tw.tween_property(boss_bubble, "modulate:a", 1.0, 0.15)
	boss_tw.tween_interval(2.8)
	boss_tw.tween_property(boss_bubble, "modulate:a", 0.0, 0.25)
	boss_tw.tween_callback(func():
		boss_bubble.visible = false
		boss.texture = BOSS_BACK       # 돌아서 나감
		boss_walk = true
		Sfx.play("steps", 0.6, -7.0))
	boss_tw.tween_property(boss, "position:x", -boss.size.x - 10.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	boss_tw.tween_callback(func():
		boss_walk = false
		boss.visible = false)


## 원장 쪽지가 붙을 때를 정함 (출근 모드 원장 등장일만): 하루 1장은 꼭, 많으면 DB.BOSS_NOTE_MAX 장. 환자가 들어올 때 한 장씩
func _plan_boss_notes() -> void:
	boss_note_times.clear()
	boss_note_id = ""
	boss_note_i = -1
	if not Game.boss_day() or tutorial or time_left < 40.0:
		return
	var at := time_left * randf_range(0.7, 0.92)
	boss_note_times.append(at)
	for i in DB.BOSS_NOTE_MAX - 1:
		if randf() > DB.BOSS_NOTE_MORE:
			break
		at -= randf_range(55.0, 100.0)
		if at < 25.0:
			break
		boss_note_times.append(at)


## 환자가 들어올 때: 붙일 때가 됐으면 붉은 원장 쪽지 한 장. 지시는 환자 사정과 상관없이 고름 (쪽지가 정답을 알려 주지 않게)
func _boss_note_enter() -> void:
	boss_note_id = ""
	boss_note_i = -1
	if boss_note_times.is_empty() or p.get("weird", false) or time_left > float(boss_note_times[0]) or _notes_on():
		return
	boss_note_times.pop_front()
	var pick: Dictionary = DB.BOSS_NOTES[randi() % DB.BOSS_NOTES.size()]
	boss_note_id = str(pick["id"])
	boss_note_i = 0
	var sh: Rect2 = board.SHEET
	var sz: Vector2 = notes[0].SIZE
	var at := Vector2(randf_range(sh.position.x + 30.0, sh.end.x - sz.x - 30.0), randf_range(sh.position.y + 40.0, sh.position.y + sh.size.y * 0.5 - 20.0)).round()
	notes[0].stick(str(pick["text"]), at, randf_range(0.06, 0.2) * (1.0 if randf() < 0.5 else -1.0), Color(DB.BOSS_NOTE_COLOR), true, 0.25)
	Sfx.play("page", 0.7, -5.0)


## 환자 한 명이 끝났을 때: 원장 쪽지·VIP 에 대한 원장의 한마디 (돈·패널티는 이미 평소 규칙대로 끝남)
func _boss_react(kind: String) -> void:
	var line := ""
	if boss_note_id != "":
		var res := DB.boss_note_result(boss_note_id, kind, p)
		if res == "deny":
			line = str(DB.BOSS_NOTE_DENY_LINES[randi() % DB.BOSS_NOTE_DENY_LINES.size()])
		elif res == "defy":
			line = str(DB.BOSS_NOTE_DEFY_LINES[randi() % DB.BOSS_NOTE_DEFY_LINES.size()])
		if boss_note_i >= 0 and notes[boss_note_i].on:
			notes[boss_note_i].peel()      # 안 뗀 쪽지는 환자와 함께 치움
		boss_note_id = ""
		boss_note_i = -1
	if p.get("vip", false):
		var pool: Array = []
		match kind:
			"refer_ok":
				pool = DB.VIP_REFER_OK_LINES
			"destroyed":
				pool = DB.VIP_BOOM_LINES
			"ok":
				pool = DB.VIP_SCAN_OK_LINES
			"unneeded":
				pool = DB.VIP_WASTE_LINES
		if not pool.is_empty():
			line = str(pool[randi() % pool.size()])      # VIP 결과가 쪽지보다 먼저
	vip_l.visible = false
	if line != "" and running:
		boss_say(line)


## 촬영이 시작되거나 하루가 끝나면 원장은 바로 비켜남
func _boss_leave() -> void:
	if not boss.visible:
		return
	if boss_tw:
		boss_tw.kill()
	boss_bubble.visible = false
	boss_walk = false
	boss_tw = create_tween()
	boss_tw.tween_property(boss, "modulate:a", 0.0, 0.2)
	boss_tw.tween_callback(func(): boss.visible = false)


## 콤보 보너스 알림 (촬영 완료·이관 알림 조금 뒤에)
## 손맛 (2026-12-13 사용자): 콤보가 이어지면(2명 연속부터) 화면 가장자리가 반짝이고 한 음씩 올라감
func _combo_toast(r: Dictionary) -> void:
	var bonus := int(r.get("bonus", 0))
	var n := int(r.get("combo", 0))
	if bonus <= 0:
		if n >= 2:
			juice.combo(n, false)
			get_tree().create_timer(0.14).timeout.connect(func(): Sfx.combo_step(DB.combo_step(n)))
		return
	var praise := str(DB.COMBO_LINES[randi() % DB.COMBO_LINES.size()])
	get_tree().create_timer(0.9).timeout.connect(func():
		toast("+%s  %d명 연속 %s 콤보 보너스" % [Game.won(bonus), n, praise], UI.TEAL_D, 2.4)
		# 15명째부터는 매번 보너스: 이어질수록 소리가 반음씩 올라감 (최대 7반음)
		var up := clampi(n - DB.COMBO_STREAK_FROM, 0, 7)
		Sfx.play("badge", pow(2.0, up / 12.0), -3.0)
		Sfx.play("sparkle", 1.0, -4.0)
		juice.combo(n, true)
		_refresh_hud())


func _on_touched(kind: String, index: int) -> void:
	if busy or paused or not running:
		return
	idle_t = 0.0
	match kind:
		"change":
			if not p.get("changed", false):
				if p.get("shy", false) and not p.get("shy_done", false):
					p["shy_done"] = true
					stage.say(DB.SHY_LINE, 2.0)
					Sfx.play("buzz", 1.4, -10.0)
					return
				# 119번: 3~7번째 시도에야 알아들음. 그 전에는 붉게 움찔거리며 엉뚱한 대답 (이 시도 자체는 패널티 없음)
				if p.get("deaf", false) and int(p.get("deaf_tries", 0)) + 1 < int(p.get("deaf_need", 1)):
					p["deaf_tries"] = int(p.get("deaf_tries", 0)) + 1
					_deaf_say(DB.DEAF_CHANGE_LINES)
					return
				stage.change_clothes()
				if p.get("ninja", false):
					return      # 116번: 환복 대신 통나무와 바꿔치기. 소리·말은 _on_ninja 가 맡음
				Sfx.play("change_gown")
				toast("검사복으로 환복", UI.TEAL_D)
				var who := p
				get_tree().create_timer(0.6).timeout.connect(func():
					if who == p and (randf() < 0.7 or p.get("deaf", false)):
						stage.say(DB.line_for("change", p), 1.8))
		"item":
			var it: Dictionary = p["items"][index]
			if it["removed"]:
				return
			# 110번: 공들인 치장(자석 속눈썹·마그네틱 네일)은 처음 한 번은 못 뗀다고 버팀. 물건은 그대로, 패널티 없음
			var fid := str(it.get("id", ""))
			var fussy: bool = p.get("fussy", false) and fid in DB.FUSSY_IDS
			if fussy and not (p.get("fussed", {}) as Dictionary).has(fid):
				if not p.has("fussed"):
					p["fussed"] = {}
				p["fussed"][fid] = true
				var fl: Array = DB.FUSSY_LINES[fid]
				stage.say(fl[randi() % fl.size()], 2.2)
				Sfx.voice(float(p.get("voice", 1.0)) * 1.2, 4)
				Sfx.play("tick", 0.8, -6.0)
				return
			var wax: bool = p.get("fur", false) and str(it.get("action", "")) == "peel" and stage.leaves_mark(index)
			last_pop = Vector2(-1, -1)
			if str(it.get("action", "")) == "cool":
				stage.cool_item(index)      # 문신은 떼지 않고 그대로, 닦여서 반질반질 (2026-12-19 사용자)
			else:
				stage.remove_item(index)
			Game.dex_item(str(it.get("id", "")))
			basket += 1
			board.set_basket(basket)
			var verb := "%s 뺌"
			match it.get("action", "remove"):
				"peel":
					verb = "%s 뗌"
				"cool":
					verb = "%s 찬 물수건 조치"
			Sfx.item_sound(it)       # 물건 모양마다 다른 소리: 사슬은 짤랑, 반지는 띵, 패치는 찌익
			# 돋보기로 검사복 속에 숨은 금속을 찾아 뺐을 때는 맑은 두 음이 한 번 더 (2026-12-13 사용자 제공 '금속 발견음')
			if stage.lens_on and str(it.get("layer", "")) != "outer" and str(it.get("action", "remove")) == "remove":
				Sfx.play("metal_found", 1.0, -2.0)
			if it["kind"] == "layered":
				verb = "%s 벗김"
			toast(Lang.f(verb, [str(it["name"])]), UI.MUTED, 1.6)
			var cool: bool = it.get("action", "remove") == "cool"
			if str(it.get("id", "")) == str(DB.COLORLENS["id"]):
				stage.say(DB.REDEYE_AFTER_LINES[randi() % DB.REDEYE_AFTER_LINES.size()], 2.2)
			elif wax:
				# 109번: 털 위 패치를 떼면 왁싱. 비명 + 털 뭉치 (패널티는 없음)
				stage.say(DB.WAX_LINES[randi() % DB.WAX_LINES.size()], 2.0)
				Sfx.voice(float(p.get("voice", 1.0)) * 1.6, 3)
				if last_pop.x >= 0.0:
					juice.tufts(last_pop)
				juice.jolt(0.22)
			elif fussy and not (p["fussed"] as Dictionary).has("gave"):
				p["fussed"]["gave"] = true
				stage.say(DB.FUSSY_GIVE_LINES[randi() % DB.FUSSY_GIVE_LINES.size()], 2.0)
			elif randf() < (0.7 if cool else 0.45):
				stage.say(DB.line_for("cool" if cool else "item", p), 1.6)
		"equip":
			# 딸려 온 장비 (2026-12-20 사용자): 철제면 MRI용으로 바꿔 줌. 이미 MRI용이면 아무 일 없음 (패널티 없음)
			var eq: Dictionary = p.get("equip", {})
			if eq.is_empty():
				return
			if eq.get("safe", false) or eq.get("swapped", false):
				Sfx.play("tick", 1.3, -6.0)
				toast(DB.EQUIP_SAFE_NOTE, UI.MUTED, 1.4)
				return
			stage.swap_equip()
			Sfx.play("change_gown", 1.25, -3.0)
			Sfx.play("sparkle", 1.1, -5.0)
			toast(str(DB.EQUIP[str(eq["id"])]["swap"]), UI.TEAL_D, 1.8)
			var who2 := p
			get_tree().create_timer(0.35).timeout.connect(func():
				if who2 == p and running and randf() < 0.7:
					var el: Array = DB.EQUIP_SWAP_LINES[str(eq["id"])]
					stage.say(str(el[randi() % el.size()]), 1.8))
		"towel_hint":
			# 문신을 손으로 누름: 패널티 없이 찬 물수건을 쓰라고 알려 줌 (2026-12-19)
			Sfx.play("tick", 1.2, -4.0)
			toast("찬 물수건을 끌어다 문신에 대세요", UI.MUTED, 1.8)
			towel.nudge()
		"cooled":
			Sfx.play("tick", 1.4, -8.0)      # 이미 닦은 문신: 아무 일 없음
		"wrong":
			if p.get("karma", false):
				# 120번 업보: 몸을 눌러도 패널티 없음. 낮은 목소리로 무서운 말만
				Game.wrong_touch(p)
				Sfx.voice(float(p.get("voice", 1.0)), 3)
				Sfx.play("thud", 0.7, -8.0)
				juice.jolt(0.2)
				stage.say(DB.line_for("angry" if int(p.get("touches", 0)) >= 3 else "wrong", p), 2.0)
				return
			var r: Dictionary = Game.wrong_touch(p)
			Sfx.voice(float(p.get("voice", 1.0)) * 1.5, 3)
			Sfx.play("buzz", 1.4, -6.0)
			juice.jolt(0.34)
			if r.get("left", false):
				busy = true
				wait_on = false
				stage.say(DB.line_for("angry", p), 2.2)
				toast("%s  환자 퇴장 · 징계" % Game.won(-int(round(Game.pay_unit() * 0.5))), UI.RED_D, 2.5)
				_boss_react("left")
				_refresh_hud()
				stage.walk_out(true, func(): _after(r))
			else:
				stage.say(DB.line_for("wrong", p), 1.6)
				toast("%s  잘못된 터치" % Game.won(int(r["delta"])), UI.RED, 1.8)
				_refresh_hud()
		"bits":
			# 로봇(103번): 환복 뒤에는 어디를 눌러도 나사만 (패널티 없음, 무대가 조각을 그림)
			if randf() < 0.3:
				stage.say(DB.ROBOT_TOUCH_LINES[randi() % DB.ROBOT_TOUCH_LINES.size()], 1.4)
		"weird":
			if p.get("friend", false):
				Sfx.voice(float(p.get("voice", 1.0)), 4)
				stage.say(DB.WEIRD_FRIEND_TALK[randi() % DB.WEIRD_FRIEND_TALK.size()], 2.4)
			else:
				Sfx.play("glitch")
				stage.say(DB.WEIRD_LINES[randi() % DB.WEIRD_LINES.size()], 2.4)
			save_flash = 1.0
		"weird_change":
			# 검사복은 끝까지 거부: 붉게 반짝 + 말풍선. 진료과로 이관만 가능 (2026-12-10 사용자). 동지가 된 뒤에도 똑같이 거부 (2026-12-23)
			Sfx.play("glitch")
			Sfx.play("buzz")
			var refuse: Array = DB.WEIRD_FRIEND_REFUSE if p.get("friend", false) else DB.WEIRD_REFUSE
			stage.say(str(refuse[randi() % refuse.size()]), 2.2)
			save_flash = 1.0


## 116번 닌자 (2026-12-21): 환복시키면 연기와 함께 통나무와 바꿔치기(log), 이관·퇴장으로 나갈 때는 닌자가 돌아옴(back / 화나서 나가면 back_angry)
func _on_ninja(kind: String) -> void:
	if not running:
		return
	idle_t = 0.0
	Sfx.play("poof", 1.0, -1.0)
	Sfx.play("boing", 0.7, -6.0)
	juice.jolt(0.24)
	var who := p
	match kind:
		"log":
			toast("변신술! 검사복은 통나무가 입었습니다", UI.TEAL_D, 2.2)
			get_tree().create_timer(0.38).timeout.connect(func():
				if who == p and running:
					stage.say(DB.NINJA_POOF_LINES[randi() % DB.NINJA_POOF_LINES.size()], 2.4))
		"back":
			get_tree().create_timer(0.3).timeout.connect(func():
				if who == p:
					stage.say(DB.NINJA_BACK_LINES[randi() % DB.NINJA_BACK_LINES.size()], 2.0))


## 119번 (2026-12-21 사용자): 못 알아들음. 붉게 움찔거리며 엉뚱하게 알아들은 말을 함 (같은 말이 연달아 안 나오게)
func _deaf_say(lines: Array) -> void:
	var line := str(lines[randi() % lines.size()])
	if line == deaf_last:
		line = str(lines[(lines.find(line) + 1) % lines.size()])
	deaf_last = line
	stage.refuse(float(DB.DEAF_REFUSE_SEC))
	stage.say(line, 2.0)
	Sfx.voice(float(p.get("voice", 1.0)), 4)
	Sfx.play("buzz", 1.4, -10.0)


func _on_deaf(kind: String) -> void:
	if not running:
		return
	idle_t = 0.0
	if kind == "turn":
		_deaf_say(DB.DEAF_TURN_LINES)


## 118번 슬라임 (2026-12-21 사용자): 몸을 누를 때마다 화면에 점액이 튐. 판정·패널티는 평소대로 (_on_touched)
func _on_poked(at: Vector2) -> void:
	if not running:
		return
	slime.splat(stage.position + at)
	Sfx.play("squish", randf_range(0.85, 1.2), -2.0)


## 120번 업보를 처치 (2026-12-21 사용자: "피 사방으로 터지게끔"): 검사실에서 터진 피가 화면에도 튀어 붙어 흘러내림
func _on_gore(power: float) -> void:
	var n := int(round(randi_range(int(DB.KARMA_SPLAT_N[0]), int(DB.KARMA_SPLAT_N[1])) * power))
	slime.splat(stage.position + stage.size * Vector2(0.5, 0.45), n, DB.KARMA_BLOOD)


## 114번 변신 (2026-12-14 사용자): 변신한 몸을 누르면 연기가 펑 터지고, 일상복 차림의 본모습이 "사실 나였어, 자기" 하며 나옴. 패널티 없음.
func _on_disguise(kind: String) -> void:
	if not running:
		return
	idle_t = 0.0
	match kind:
		"poof":
			Sfx.play("poof", 1.0, -1.0)
			Sfx.play("boing", 0.7, -6.0)
			juice.jolt(0.24)
		"revealed":
			# 차트의 인적 사항이 본인 것으로 바뀌었으니 보드판을 다시 그리고, 이제야 도감에 올림
			board.refresh()
			Game.dex_exam(str(p.get("char", "")), str(p.get("exam", "")))
			Game.dex_char(str(p.get("char", "")))
			Sfx.play("sparkle", 1.15, -4.0)
			toast("변신이 풀렸습니다", UI.TEAL_D, 2.2)
			var who := p
			get_tree().create_timer(0.38).timeout.connect(func():
				if who == p and running:
					stage.say(DB.FOX_REVEAL_LINES[randi() % DB.FOX_REVEAL_LINES.size()], 2.6)
					Sfx.voice(float(p.get("voice", 1.0)), 5))


## 112번 등의 지퍼 (2026-12-13 사용자). 지퍼 근처를 누른 것은 패널티가 아님.
func _on_zipper(kind: String) -> void:
	if paused or not running:
		return
	idle_t = 0.0
	match kind:
		"touch":
			Sfx.play("tick", 0.7, -8.0)
			if Time.get_ticks_msec() - zip_say_ms > 2600:
				zip_say_ms = Time.get_ticks_msec()
				stage.say(DB.ZIP_TOUCH_LINES[randi() % DB.ZIP_TOUCH_LINES.size()], 1.8)
				Sfx.voice(float(p.get("voice", 1.0)) * 1.2, 3)
		"pull":
			if Time.get_ticks_msec() - zip_say_ms > 2600:
				zip_say_ms = Time.get_ticks_msec()
				stage.say(DB.ZIP_TOUCH_LINES[randi() % DB.ZIP_TOUCH_LINES.size()], 1.6)
		"open":
			Sfx.play("change_gown", 0.8)
			Sfx.voice(float(p.get("voice", 1.0)) * 1.5, 4)
			juice.jolt(0.3)
		"revealed":
			# 외계인으로 바뀜: 이름은 읽을 수 없는 글자로, 한 번 벗긴 기록은 프로필에 남김(다음부터 절반은 본모습으로 옴)
			p["name"] = DB.ALIEN_NAME
			p["voice"] = 1.85
			board.refresh()
			Game.profile["alien_seen"] = true
			Game.save_profile()
			Sfx.play("glitch", 1.3, -6.0)
			Sfx.play("sparkle", 0.8, -3.0)
			toast("거죽이 벗겨졌습니다", UI.TEAL_D, 2.2)
			var who := p
			get_tree().create_timer(0.7).timeout.connect(func():
				if who == p and running:
					stage.say(DB.ALIEN_REVEAL_LINES[randi() % DB.ALIEN_REVEAL_LINES.size()], 2.4)
					Sfx.voice(1.85, 5))


func _set_dim(on: bool) -> void:
	if dim == null:
		return
	dim.visible = true
	var tw := dim.create_tween()
	tw.tween_property(dim, "modulate:a", 1.0 if on else 0.0, 0.3 if on else 0.2)
	if not on:
		tw.tween_callback(func(): dim.visible = false)


func _on_scan() -> void:
	if busy or paused or not running or p.get("weird", false) or junk_on or stage.peel_t >= 0.0 or stage.poof_t >= 0.0:
		return
	busy = true
	wait_on = false
	mag.dock()
	_set_dim(true)
	_boss_leave()
	Sfx.duck(true)
	stage.start_scan(PatientGen.judge_scan(p))


## 확인을 건너뛴 환자인지: 장비회사 콜이 필요한데 안 했거나, (켜져 있으면) 엑스레이를 봐야 하는데 안 봄
func _skipped_check() -> bool:
	p.erase("skip_note")
	var v: Dictionary = p.get("vendor", {})
	if v.get("need", false) and not v.get("called", false):
		return true
	if DB.XRAY_SKIP_PENALTY and p.get("xray_need", false) and not p.get("xray_seen", false):
		p["skip_note"] = DB.XRAY_SKIP_NOTE
		return true
	return false


## 확인 누락 알림에 쓸 말: "장비회사 확인" 또는 "엑스레이 확인"
func _skip_word() -> String:
	return "엑스레이 확인" if p.has("skip_note") else "장비회사 확인"


## 장비회사 콜: 통화하는 동안에도 근무 시계는 흐릅니다. 답은 버튼에 남습니다.
func _on_vendor() -> void:
	if busy or paused or not running or p.is_empty() or p.get("weird", false):
		return
	if Game.stage() < DB.VENDOR_STAGE:
		return          # 아직 잠긴 버튼
	var v: Dictionary = p.get("vendor", {})
	if v.get("called", false) or p.get("vendor_none", false) or junk_on:
		return
	busy = true
	board.set_vendor_result("통화 중…")
	_phone_up()
	for i in 2:
		get_tree().create_timer(0.1 + i * 1.15).timeout.connect(func(): Sfx.play("phone_bell"))      # 거는 동안 신호음 두 번
	get_tree().create_timer(DB.VENDOR_CALL_SEC).timeout.connect(_vendor_answer.bind(p))


## 포스트잇이 붙을 때를 정함: 쓸데없는 전화와 같은 확률 (하루 1번은 꼭, 50%씩 더, 최대 DB.NOTE_MAX 번). 한 번에 색 다른 2~3장
## fresh: 새 날 시작일 때만 출근 때 붙어 있을 수 있음 (이어하기는 촬영 뒤에만)
func _plan_notes(fresh: bool) -> void:
	note_times.clear()
	note_at_start = false
	for nt in notes:
		nt.clear()
	if Game.mode != "career" or not DB.note_day(int(Game.s["day"])) or time_left < 40.0:
		return
	var n := 1
	while n < DB.NOTE_MAX and randf() < DB.NOTE_MORE:
		n += 1
	if fresh and randf() < DB.NOTE_AT_START:
		note_at_start = true
		n -= 1
	var at := time_left * randf_range(0.6, 0.9)      # 촬영 뒤 첫 쪽지: 근무 시간의 10~40%가 지난 뒤
	for i in n:
		if at < 15.0:
			break
		note_times.append(at)
		at -= randf_range(35.0, 70.0)


func _notes_on() -> bool:
	for nt in notes:
		if nt.on:
			return true
	return false


## 촬영을 마치고 돌아왔을 때: 붙일 때가 됐고 보드판에 쪽지가 하나도 없으면 한 무더기
func _note_after_scan() -> void:
	if note_times.is_empty() or _notes_on() or time_left <= 0.0 or not running:
		return
	if time_left <= float(note_times[0]):
		note_times.pop_front()
		_stick_notes(true)


## 차트 글씨 칸 안 여기저기에 색 다른 2~3장, 저마다 다른 각도로 (서로 너무 겹치지 않게 자리를 몇 번 골라 봄)
func _stick_notes(animate: bool) -> void:
	var sh: Rect2 = board.SHEET
	var sz: Vector2 = notes[0].SIZE
	var n := randi_range(2, 3)
	var cols: Array = notes[0].COLORS.duplicate()
	cols.shuffle()
	var texts: Array = DB.NOTE_TEXTS.duplicate()
	texts.shuffle()
	var spots: Array = []
	var tilt := 1.0 if randf() < 0.5 else -1.0
	for i in n:
		var best := Vector2.ZERO
		var best_d := -1.0
		for k in 24:
			var at := Vector2(randf_range(sh.position.x + 16.0, sh.end.x - sz.x - 16.0),
				randf_range(sh.position.y + 30.0, sh.end.y - sz.y - 30.0)).round()
			var d := 9999.0
			for o in spots:
				d = minf(d, at.distance_to(o))
			if d > best_d:
				best_d = d
				best = at
			if d > sz.x * 0.85:
				break
		spots.append(best)
		var rot := randf_range(0.08, 0.38) * tilt       # 장마다 기울기 방향을 번갈아
		tilt = -tilt
		notes[i].stick(str(texts[i]), best, rot, cols[i], animate, 0.09 * i)
	Sfx.play("page", 0.8, -6.0)


## 쓸데없는 전화가 올 시각을 정함: 하루 한 번은 꼭, 그 뒤로는 확률로 더 (최대 DB.JUNK_CALL_MAX 번)
func _plan_junk_calls() -> void:
	junk_times.clear()
	junk_on = false
	if Game.mode != "career" or not DB.junk_call_day(int(Game.s["day"])) or time_left < 40.0:
		return
	var at := time_left * randf_range(0.55, 0.85)     # 첫 전화: 남은 근무 시간의 15~45%가 지났을 때
	junk_times.append(at)
	for i in DB.JUNK_CALL_MAX - 1:
		if randf() > DB.JUNK_CALL_MORE:
			break
		at -= randf_range(40.0, 75.0)
		if at < 20.0:
			break
		junk_times.append(at)


func _junk_ring() -> void:
	junk_on = true
	junk_t = 0.0
	junk_beep = 0.0
	junk_nag = false
	junk_caller = DB.junk_caller()
	if phone_tw:
		phone_tw.kill()
	phone.visible = true
	phone.rotation = 0.0
	phone.modulate = Color.WHITE
	phone.position = _phone_pos(false)
	phone.mouse_filter = Control.MOUSE_FILTER_STOP
	phone_ring = 0.0
	phone_bubble.visible = false
	var who := str(junk_caller["who"])
	phone_tw = phone.create_tween()
	phone_tw.tween_property(phone, "position", _phone_pos(true), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	phone_tw.tween_callback(func(): _phone_say("전화: %s" % who, UI.RED_D))
	board.set_scan_enabled(false)
	Sfx.loop("phone_loop", true)      # 끊을 때까지 벨과 진동 (2026-12-13 사용자 제공 효과음)


func _on_phone_input(event: InputEvent) -> void:
	if not junk_on or paused:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_junk_hangup()


## 폰을 눌러 끊음. 곽소년이면 문자가 하나 옴.
func _junk_hangup() -> void:
	junk_on = false
	phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phone_ring = -1.0
	phone.rotation = 0.0
	Sfx.loop("phone_loop", false)
	Sfx.play("click")
	board.set_scan_enabled(not p.get("weird", false))
	var after := str(junk_caller.get("after", ""))
	if str(junk_caller.get("who", "")) == DB.JUNK_LOVER:
		Game.dex_char("ex_sonyeon")   # 도감 예외 캐릭터 3번 곽소년
	if after != "":
		_phone_say(Lang.t(str(junk_caller["who"])) + ": " + Lang.t(after), UI.TEAL_D)
		Sfx.play("phone_buzz")      # 문자가 온 진동
		_phone_down(2.8)
	else:
		phone_bubble.visible = false
		_phone_down(0.15)


## 폰 자리: 캐릭터와 보드판 사이(돋보기 아래) 가운데 칸의 아래쪽. 숨을 때는 화면 밖 아래
## 찬 물수건을 놓음 (근무 화면 좌표). 닦지 않은 문신 위면 닦고, 아니면 아무 일 없이 제자리로 (패널티 없음)
func _on_towel_drop(at: Vector2) -> void:
	if busy or paused or not running or p.is_empty():
		return
	var local := at - stage.position
	var idx: int = stage.towel_hit(local)
	if idx >= 0:
		_on_touched("item", idx)
	elif Rect2(Vector2.ZERO, stage.size).has_point(local):
		toast("문신 위에 놓아야 닦여요", UI.MUTED, 1.4)


## 가운데 칸 도구 자리: 위에서부터 돋보기(트레이) → 찬 물수건 → 엑스레이 모니터 (2026-12-23 사용자), 그날 나오는 것만.
## 안경은 늘 맨 아래, 전화기가 올라오는 자리 바로 위 (2026-12-19 사용자 "도구 탭에서 안경을 항상 맨 아래 (전화기 위)").
## 2026-12-26 사용자 "왜이렇게 다닥 다닥 붙어 있어" → 남는 세로 자리를 도구 사이에 고르게 나눔 (TOOL_GAP_MIN ~ TOOL_GAP_MAX)
const TOOL_GAP_MIN := 12.0
const TOOL_GAP_MAX := 30.0

func _layout_tools() -> void:
	var tray: Rect2 = mag.tray_rect
	var cx: float = tray.get_center().x
	var phone_top: float = _phone_pos(true).y
	var glasses_top: float = phone_top - 8.0 - desk_glasses.size.y
	desk_glasses.position = Vector2(cx - desk_glasses.size.x * 0.5, glasses_top).round()
	var tsz: Vector2 = Vector2(towel.GRID) * towel.DOCK_CELL
	var xsz: Vector2 = Vector2(xmon.OFF.get_size()) * xmon.DOCK_SCALE
	var top: float = mag.dock_rect().end.y if mag.visible else tray.position.y
	var bottom: float = glasses_top if desk_glasses.visible else phone_top - 8.0
	var used := 0.0
	var gaps := 0
	for item in [[towel.visible, tsz.y], [xmon.visible, xsz.y]]:
		if item[0]:
			used += item[1]
			gaps += 1
	if desk_glasses.visible and gaps > 0:
		gaps += 1          # 맨 아래 도구와 안경 사이도 같은 간격
	var gap := TOOL_GAP_MAX
	if gaps > 0:
		gap = clampf((bottom - top - used) / float(gaps), TOOL_GAP_MIN, TOOL_GAP_MAX)
	var y: float = top + gap if mag.visible else top
	towel.dock_pos = Vector2(cx - tsz.x * 0.5, y).round()
	towel.dock(true)
	if towel.visible:
		y += tsz.y + gap
	xmon.dock_pos = Vector2(cx - xsz.x * 0.5, y).round()
	xmon._place()
	# 셋 다 같은 실루엣 자리 자국 (2026-12-23 사용자)
	dents.set_mark("magnifier", mag.dock_mask(), mag.dock_rect().position, mag.visible)
	dents.set_mark("towel", towel.dock_mask(), towel.dock_pos, towel.visible)
	dents.set_mark("xray", xmon.dock_mask(), xmon.dock_pos, xmon.visible)


func _phone_pos(shown: bool) -> Vector2:
	var left := float(STAGE_W)
	var right: float = board.position.x + board.CLIPBOARD.position.x
	var x := left + (right - left - phone.size.x) * 0.5
	return Vector2(x, 720.0 - phone.size.y - 14.0 if shown else 732.0)


## 폰 위 말풍선. 폰이 올라와 있는 동안만 보임
func _phone_say(text: String, col: Color) -> void:
	var vendor := text.begins_with("장비회사")
	text = Lang.t(text)
	if UI.cb and col in [UI.TEAL, UI.TEAL_D, UI.RED, UI.RED_D] and vendor:
		text = UI.mark(col in [UI.TEAL, UI.TEAL_D]) + text        # 색약 모드: 가능·불가를 기호로도
	phone_bubble.text = Lang.wrap(text, 22)
	phone_bubble.add_theme_font_size_override("font_size", mini(UI.fs(17), 20))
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
		_phone_say("장비회사: %s" % str(v.get("say", "")), UI.TEAL_D if ok else UI.RED_D)
		_phone_down(4.5)
		Sfx.play("page")
	else:
		p["vendor_none"] = true
		board.set_vendor_result("콜: 해당 없음")
		if p.get("bighead", false):
			board.set_vendor_result("콜: 머리 코일 불가" if p.get("coil_no", false) else "콜: 코일 문제없음")
		_phone_say("장비회사: %s" % DB.vendor_none_line(p), UI.MUTED)
		_phone_down(3.0)
		Sfx.play("buzz", 1.2, -8.0)


func _on_scan_done(judge: Dictionary) -> void:
	var kind := "ok" if judge["ok"] else "destroyed"
	if kind == "ok" and _skipped_check():
		kind = "skip_check"
	if p.get("weird", false):
		kind = "weird"
	if judge.get("robot", false):
		kind = "robot_boom"     # 로봇 폭발: 패널티·징계 없음, 게임도 계속 (2026-12-12 사용자)
	if judge.get("karma", false):
		kind = "karma_kill"     # 120번 업보 처치: 정답. 패널티·징계 없음 (2026-12-21 사용자)
	var r: Dictionary = Game.finish_patient(kind, p)
	if kind == "robot_boom":
		toast("로봇 폭발 · 패널티 없음", UI.MUTED, 2.6)
	elif kind == "karma_kill":
		toast("+%s  …조용해졌다" % Game.won(int(r["delta"])), UI.RED_D, 2.6)
	elif kind == "destroyed":
		var what := "신체 파괴"
		if not judge["hits"].is_empty() and judge["hits"][0]["destroy"] == "missile":
			what = "철제 장비가 자석으로 날아듦"
		elif not judge["hits"].is_empty() and judge["hits"][0]["destroy"] == "whole":
			what = "일상복 그대로 촬영 · 전신 파괴"
		elif judge.get("alien", false):
			what = "정체 모를 보랏빛 폭발"
		elif judge.get("medical", false):
			what = "의료 사고"
			if str(judge["hits"][0]["name"]) == DB.MICROCHIP_WHY:
				what = "칩 옆 영상 판독 불가"
			elif str(judge["hits"][0]["name"]) == DB.BIGHEAD_WHY:
				what = "머리가 코일에 끼임"
		toast("%s  %s · 징계" % [Game.won(int(r["delta"])), what], UI.RED_D, 3.0)
	elif kind == "ok":
		toast("+%s  촬영 완료" % Game.won(int(r["delta"])), UI.TEAL_D, 2.0)
		Sfx.play("coin_up")
	elif kind == "skip_check":
		toast("%s  %s 없이 촬영" % [Game.won(int(r["delta"])), _skip_word()], UI.RED, 2.6)
		Sfx.play("coin_down")
	stage.clear()
	_note_after_scan()          # 검사실에 다녀온 사이 누가 붙여 둠 (그늘이 걷히면 이미 있음)
	_set_dim(false)
	Sfx.duck(false)
	_combo_toast(r)
	_boss_react(kind)
	_after(r)


func _on_refer() -> void:
	if busy or paused or not running or stage.peel_t >= 0.0 or stage.poof_t >= 0.0:
		return
	if Game.stage() < DB.REFER_STAGE:
		return          # 아직 잠긴 버튼
	busy = true
	wait_on = false
	var kind := "refer_ok" if p["refer"] else "unneeded"
	if _skipped_check():
		kind = "skip_check"
	if p.get("weird", false):
		kind = "weird"
	var r: Dictionary = Game.finish_patient(kind, p)
	board.show_stamp("진료과로 이관")
	if not p.get("weird", false):
		stage.say(DB.line_for("refer", p), 1.6)
	elif p.get("friend", false):
		stage.say(DB.WEIRD_FRIEND_BYE[randi() % DB.WEIRD_FRIEND_BYE.size()], 1.8)
	if kind == "refer_ok":
		toast("+%s  진료과로 이관" % Game.won(int(r["delta"])), UI.TEAL_D, 2.0)
		Sfx.play("coin_up")
	elif kind == "unneeded":
		toast("%s  불필요 이관" % Game.won(int(r["delta"])), UI.RED, 2.2)
		Sfx.play("coin_down")
	elif kind == "skip_check":
		toast("%s  %s 없이 이관" % [Game.won(int(r["delta"])), _skip_word()], UI.RED, 2.6)
		Sfx.play("coin_down")
	_refresh_hud()
	_combo_toast(r)
	_boss_react(kind)
	stage.walk_out(false, func(): _after(r))


func _after(r: Dictionary) -> void:
	_refresh_hud()
	if r.get("stop", "") != "":
		running = false
		Sfx.hush(false)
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
	Game.s["skip_day"] = int(Game.s["day"])   # 스킵한 날은 임대료 없음 (2026-12-10 사용자)
	_end_day(0.5)


func _end_day(wait: float = 1.4, note := "근무 종료!") -> void:
	junk_on = false
	junk_times.clear()
	note_times.clear()
	boss_note_times.clear()
	boss_note_id = ""
	vip_l.visible = false
	phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phone_down()
	running = false
	busy = true
	wait_on = false
	if skip_btn:
		skip_btn.disabled = true
	if Game.s.get("in_patient", false) and not p.is_empty():
		Game.finish_patient("timeout", p)
	stage.clear()
	Sfx.stop_loops()
	Sfx.hush(false)
	Sfx.play("alarm", 1.2, -4.0)
	toast(note, UI.INK, 2.0)
	_boss_leave()
	Sfx.duck(false)
	Game.set_time_left(0.0)
	get_tree().create_timer(wait).timeout.connect(func(): day_over.emit())


func _toggle_glasses() -> void:
	glasses_on = not glasses_on
	if glasses_on:
		Game.wear_glasses()
		Sfx.play("glasses")
	else:
		Sfx.play("click")
	desk_glasses.set_worn(glasses_on)
	xmon.glasses = glasses_on
	stage.glasses = glasses_on
	stage.overlay.queue_redraw()
	board.set_glasses(glasses_on)


# ------------------------------------------------------------------ 표시

func toast(text: String, col: Color, sec := 2.0) -> void:
	# 한 번에 하나만: 새 알림이 오면 앞의 것은 바로 치움
	for c in toasts.get_children():
		toasts.remove_child(c)
		c.queue_free()
	var left := hud_row.position.x + hud_row.get_combined_minimum_size().x + 28.0
	var right := (skip_btn.position.x if skip_btn else 1280.0 - 100.0) - 12.0
	var fs := mini(UI.fs(17), 21)
	# 색약 모드: 좋은 알림·나쁜 알림을 색 말고 기호로도 구별
	text = Lang.t(text)
	if UI.cb and col in [UI.TEAL, UI.TEAL_D]:
		text = UI.mark(true) + text
	elif UI.cb and col in [UI.RED, UI.RED_D]:
		text = UI.mark(false) + text
	var l := UI.label(null, text, fs, col, UI.bold())
	var bg := UI.box(Color(UI.PAPER, 0.96), col, 2, 2)
	bg.content_margin_left = 10
	bg.content_margin_right = 10
	l.add_theme_stylebox_override("normal", bg)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	# 먼저 붙여야 실제 글꼴로 폭을 잼. 긴 알림 뒤의 짧은 알림이 늘어나지 않게 상자 폭도 매번 처음으로
	toasts.size = Vector2(10, 34)
	toasts.add_child(l)
	while fs > 12 and l.get_combined_minimum_size().x > right - left:
		fs -= 1
		l.add_theme_font_size_override("font_size", fs)
	toasts.position = Vector2(left, (HUD_H - l.get_combined_minimum_size().y) * 0.5)
	if l.get_combined_minimum_size().x > right - left:
		# 번역한 상단 글이 길어 알림이 들어갈 틈이 없으면: 상단 바 바로 아래 가운데에 제 크기로 띄움
		fs = mini(UI.fs(17), 21)
		l.add_theme_font_size_override("font_size", fs)
		while fs > 11 and l.get_combined_minimum_size().x > 1240.0:
			fs -= 1
			l.add_theme_font_size_override("font_size", fs)
		toasts.position = Vector2(floorf((1280.0 - l.get_combined_minimum_size().x) * 0.5), HUD_H + 6.0)
	l.modulate.a = 0.0
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.1)
	tw.tween_interval(sec)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)


func _refresh_hud() -> void:
	var s: Dictionary = Game.s
	l_day.text = ("%d일차(%s)" % [int(s["day"]), DB.weekday(int(s["day"]))]) if Game.mode == "career" else ("방사선사 %d일" % int(s["day"]))
	if tutorial:
		l_day.text = "튜토리얼"
	elif Game.nosave:
		l_day.text = "%s 비저장" % Lang.t(l_day.text)
	if Game.maint_day() and not tutorial:
		l_day.text = "%s 3T 점검" % Lang.t(l_day.text)
	var sec := int(ceil(max(0.0, time_left)))
	l_time.text = "%d:%02d" % [sec / 60, sec % 60]
	scan_clock.text = l_time.text
	scan_clock.size = Vector2.ZERO
	scan_clock.position = l_time.global_position - global_position - Vector2(6, 2)
	scan_clock.add_theme_color_override("font_color", Color("#ff8a80") if sec <= 30 else Color.WHITE)
	l_time.add_theme_color_override("font_color", UI.RED if sec <= 30 else UI.INK)
	if UI.cb and sec <= 30:
		l_time.text += " !"          # 색약 모드: 마감 임박을 색 말고 느낌표로도
	var cmb := int(s.get("combo", 0))
	l_combo.text = ("콤보 %d" % cmb) if cmb >= 2 else ""
	if cmb != _combo_shown:
		if cmb > _combo_shown and cmb >= 2:
			# 숫자가 오를 때 한 번 통 튐
			l_combo.pivot_offset = l_combo.size * 0.5
			l_combo.scale = Vector2(1.5, 1.5)
			l_combo.create_tween().tween_property(l_combo, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_combo_shown = cmb
	_roll_to("today", int(s["day_income"]) + int(s.get("day_bonus", 0)))
	_roll_to("total", int(s["total"]))
	_money_text()
	l_pen.text = "패널티 %d" % int(s["penalties"])
	if Game.mode == "career":
		l_disc.text = "징계 %d/10" % int(s["discipline"])
	else:
		l_disc.text = "징계 %d/1 · 불필요 %d/3" % [int(s["discipline"]), int(s["unneeded"])]


## 상단 돈 숫자 (2026-12-28 다듬기): 값이 바뀌면 바로 바뀌지 않고 또르륵 굴러가며, 오르는 동안은 청록·내리는 동안은 빨강.
## 보여 주는 숫자만 따라가는 것이고 실제 값(Game.s)과 판정에는 관계없음. 화면을 처음 열 때는 굴리지 않음.
const MONEY_ROLL_SEC := 0.5
var _money := {}        # "today"/"total" -> {"from": 시작 값, "to": 목표 값, "k": 0~1 진행}

func _roll_to(key: String, target: int) -> void:
	if not _money.has(key):
		_money[key] = {"from": target, "to": target, "k": 1.0}
	elif int(_money[key]["to"]) != target:
		_money[key] = {"from": _money_shown(key), "to": target, "k": 0.0}


func _money_shown(key: String) -> int:
	var m: Dictionary = _money[key]
	var k: float = m["k"]
	if k >= 1.0:
		return int(m["to"])
	var e := 1.0 - pow(1.0 - k, 3.0)
	# 100원 단위로 굴림 (끝자리까지 다 바뀌면 숫자가 어지러움)
	return int(round(lerpf(float(m["from"]), float(m["to"]), e) / 100.0)) * 100


func _money_text() -> void:
	if _money.is_empty():
		return
	l_today.text = "오늘 +%s" % Game.won(_money_shown("today")).trim_suffix("원")
	l_total.text = "누계 %s" % Game.won(_money_shown("total"))
	for pair in [["today", l_today], ["total", l_total]]:
		var m: Dictionary = _money[pair[0]]
		var col := UI.INK
		if float(m["k"]) < 1.0:
			col = UI.TEAL_D if int(m["to"]) > int(m["from"]) else UI.RED_D
		(pair[1] as Label).add_theme_color_override("font_color", col)


func _tick_money(delta: float) -> void:
	var moving := false
	for key in _money:
		var m: Dictionary = _money[key]
		if float(m["k"]) < 1.0:
			m["k"] = minf(1.0, float(m["k"]) + delta / maxf(0.01, Engine.time_scale) / MONEY_ROLL_SEC)
			moving = true
	if moving:
		_money_text()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not running:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE:
			if settings_layer.visible:
				settings_layer.closed.emit()
			elif manual_layer.visible:
				manual_layer.closed.emit()
			else:
				_set_paused(not pause_layer.visible)
			get_viewport().set_input_as_handled()
			return
		if paused or busy or stage.scan.active:
			return
		match k.keycode:
			# 버튼 단축키 (2026-12-14 사용자): 1 촬영 · 2 진료과로 이관 · 3 장비회사 콜. 잠긴 버튼은 키로도 안 눌림
			KEY_1, KEY_KP_1:
				if not board.scan_btn.disabled:
					_on_scan()
			KEY_2, KEY_KP_2:
				if not board.refer_btn.disabled:
					_on_refer()
			KEY_3, KEY_KP_3:
				if not board.vendor_btn.disabled:
					_on_vendor()
			KEY_A, KEY_LEFT:
				stage.rotate_step(-1)
			KEY_D, KEY_RIGHT:
				stage.rotate_step(1)
			KEY_Q:
				stage.zoom_out()
			KEY_E:
				stage.zoom_in(stage.size * 0.5)


## Tab / Shift+Tab: 보드판 서류 넘기기 (2026-12-14 사용자). 화면의 버튼 초점 이동보다 먼저 받아야 해서 _input 에서 처리
func _input(event: InputEvent) -> void:
	if not visible or not running or paused or pause_layer.visible or manual_layer.visible or settings_layer.visible:
		return
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		if not event.echo and not stage.scan.active and not p.is_empty():
			board.cycle_tab(-1 if (event as InputEventKey).shift_pressed else 1)


func _process(delta: float) -> void:
	t += delta
	_tick_money(delta)
	_sync_lens()
	_coach_update()
	# 107번: 감고 있던 눈이 돋보기 속에서는 뜨여 있음. 처음 마주친 순간 한마디
	if running and not busy and p.get("redeye", false) and not p.get("eye_met", false) and stage.lens_over("clens"):
		p["eye_met"] = true
		stage.say(DB.REDEYE_SEEN_LINES[randi() % DB.REDEYE_SEEN_LINES.size()], 2.2)
		Sfx.play("glitch", 0.7, -8.0)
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
	if boss.visible:
		boss.position.y = BOSS_Y + (absf(sin(t * 13.0)) * 6.0 if boss_walk else 0.0)
	if phone_ring >= 0.0:
		# 신호음에 맞춰 부르르 (0.1·0.8·1.5초에 한 번씩 0.35초)
		phone_ring += delta
		var ph := fmod(phone_ring - 0.1, 0.7)
		var buzz := phone_ring > 0.1 and ph < 0.35
		phone.rotation = sin(phone_ring * 70.0) * 0.045 if buzz else 0.0
	if not running:
		xmon.usable = false
		towel.usable = false
		return
	# 근무 시간이 1분 남으면 배경음이 '마감 1분 전' 으로 바뀜 (2026-12-13 사용자 제공 곡)
	if not rush_on and time_left <= Sfx.RUSH_SEC:
		rush_on = true
		Sfx.music("rush")
	if junk_on and paused:
		Sfx.loop("phone_loop", false)
	if junk_on and not paused:
		junk_t += delta
		Sfx.loop("phone_loop", true)      # 일시 정지 뒤에 다시 울리게
		if not junk_nag and junk_t > 3.5 and not busy and not p.is_empty() and not p.get("weird", false):
			junk_nag = true
			stage.say(str(DB.JUNK_NAG_LINES[randi() % DB.JUNK_NAG_LINES.size()]), 1.8)
	elif not junk_times.is_empty() and time_left <= float(junk_times[0]) and not paused and not busy and not phone.visible \
			and not stage.scan.active and not p.is_empty():
		junk_times.pop_front()
		_junk_ring()
	stage.enabled = not paused and not busy
	for nt in notes:
		nt.enabled = not paused and not stage.scan.active
	# 엑스레이 모니터: 환자가 있는 동안 언제든 (걸어 들어오는 중·통화 중에도). 촬영이 시작되면 꺼짐
	xmon.usable = not paused and not stage.scan.active and not p.is_empty() and bool(Game.s.get("in_patient", false))
	towel.usable = not paused and not busy and not stage.scan.active and not p.is_empty() and bool(Game.s.get("in_patient", false))
	if not paused and not busy and not stage.scan.active and not p.is_empty() and not p.get("weird", false):
		idle_t += delta
		if idle_t > IDLE_SEC:
			idle_t = 0.0
			stage.say(DB.line_for("idle", p), 1.8)
	_tick_wait(delta)
	stage.frozen = paused and Game.mode != "radio"     # 출근 모드는 일시 정지 중 촬영 연출도 멈춤
	if not paused and not busy and not stage.scan.active:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			stage.pan(delta * 0.9)
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			stage.pan(-delta * 0.9)
	# 촬영 중에도 근무 시계는 흐름 (2026-12-14 사용자. 그 전에는 검사실에 있는 동안 멈췄음)
	var clock_runs: bool = not paused or Game.mode == "radio"
	if clock_runs:
		time_left -= delta
		_save_tick += delta
		if _save_tick > 1.0:
			_save_tick = 0.0
			Game.set_time_left(max(0.0, time_left))
			_refresh_hud()
		if time_left <= 0 and not busy:
			_end_day(1.4, "튜토리얼 끝!" if tutorial else "근무 종료!")
		elif time_left <= 0 and busy and not stage.scan.active:
			# 걸어 나가는 중이면 그 환자가 끝난 뒤 _next 에서 하루를 마칩니다
			pass


## 기다리다 지친 환자: 걸어 들어온 뒤 DB.IMPATIENT_SEC 가 지나면 화내며 나감 (장비회사 통화 중이면 통화가 끝나자마자)
func _tick_wait(delta: float) -> void:
	if not wait_on or p.is_empty():
		wait_l.visible = false
		return
	var radio := Game.mode == "radio"
	if not paused or radio:
		wait_t += delta          # 방사선사 모드는 일시 정지 중에도 흐름 (근무 시계와 같음)
	var left := DB.IMPATIENT_SEC - wait_t
	if wait_t >= DB.IMPATIENT_WARN_SEC:
		if not wait_warned:
			wait_warned = true
			var kid := DB.age_group(int(p.get("age", 30))) == "kid"
			var wl: Array = DB.IMPATIENT_WARN_LINES_CHILD if kid else DB.IMPATIENT_WARN_LINES
			stage.say(str(wl[randi() % wl.size()]), 1.8)
			Sfx.voice(float(p.get("voice", 1.0)) * 1.1, 3)
			Sfx.play("tick", 1.0, -6.0)
		wait_l.visible = true
		wait_l.text = "%d" % ceili(maxf(left, 0.0))
		wait_l.reset_size()
		# 말풍선은 머리 바로 위라 남은 초는 머리 오른쪽 옆에
		var hp: Vector2 = stage.position + stage.head_screen() + Vector2(64.0, -wait_l.size.y * 0.5)
		hp.x = clampf(hp.x, 8.0, stage.size.x - wait_l.size.x - 8.0)
		hp.y = clampf(hp.y, stage.position.y + 8.0, stage.position.y + stage.size.y - 60.0)
		wait_l.position = hp.round()
		var pulse := 1.0 + 0.12 * absf(sin(t * (9.0 if left < 5.0 else 5.0)))
		wait_l.pivot_offset = wait_l.size * 0.5
		wait_l.scale = Vector2(pulse, pulse)
	else:
		wait_l.visible = false
	if left <= 0.0 and not busy and (not paused or radio) and running and not stage.scan.active:
		_impatient_leave()


func _impatient_leave() -> void:
	wait_on = false
	wait_l.visible = false
	busy = true
	mag.dock()
	var r: Dictionary = Game.finish_patient("impatient", p)
	var kid := DB.age_group(int(p.get("age", 30))) == "kid"
	var ll: Array = DB.IMPATIENT_LEAVE_LINES_CHILD if kid else DB.IMPATIENT_LEAVE_LINES
	stage.say(str(ll[randi() % ll.size()]), 2.2)
	Sfx.voice(float(p.get("voice", 1.0)) * 1.5, 4)
	Sfx.play("buzz", 1.0, -4.0)
	Sfx.play("coin_down")
	juice.jolt(0.34)
	toast("%s  너무 오래 기다려 환자 퇴장 · 징계" % Game.won(int(r["delta"])), UI.RED_D, 2.6)
	_boss_react("impatient")
	_refresh_hud()
	stage.walk_out(true, func(): _after(r))


## 돋보기 위치를 캐릭터 무대의 렌즈로 전달 (렌즈 중심이 무대 위에 있을 때만 검사복 속이 보임)
func _sync_lens() -> void:
	var want: bool = not mag.docked and mag.visible
	var lp: Vector2 = mag.lens_center() - stage.position
	want = want and Rect2(Vector2.ZERO, stage.size).grow(40.0).has_point(lp)
	if want != stage.lens_on or (want and lp != stage.lens_pos):
		stage.lens_on = want
		stage.lens_pos = lp
		stage._update_lens()


## 근무 화면을 나갈 때(일시 정지 창의 나가기 등)는 업보 때문에 꺼 둔 음악을 되돌려 둠
func _exit_tree() -> void:
	Sfx.hush(false)
