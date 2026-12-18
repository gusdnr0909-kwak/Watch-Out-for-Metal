extends Control
## 설정 창 (2026-12-11 사용자: 볼륨 세분화 · 음소거 · 창/전체화면 · 키 안내).
## 타이틀 화면과 근무 중 일시 정지 창에서 엽니다. 값은 Game.profile 에 저장되고 바로 적용됩니다.

signal closed
signal font_changed
signal look_changed           # 색약 모드가 바뀜: 이미 만든 화면의 색을 다시 칠해야 함
signal operator_on            # 운영자 모드가 방금 켜짐: 운영자용 버튼을 보여 줘야 함
signal records_reset          # 기록 초기화를 함: 타이틀을 다시 그려야 함
signal lang_changed           # 언어를 바꿈 (본문 번역이 들어오면 화면을 다시 그릴 때 씀)

## 기록 초기화 버튼을 누를 수 있는지. 근무 중(일시 정지)에는 막아 둠: 하던 판이 엉키지 않게 타이틀에서만
var allow_reset := true
var allow_lang := true        # 언어 바꾸기를 받을지 (근무 중 일시 정지 창에서는 끔: 화면을 통째로 다시 그려야 해서 타이틀에서만)
var op_taps := 0              # "소리 · 화면" 버튼을 이어서 누른 횟수 (2026-12-13 사용자: 다섯 번이면 운영자 모드)
var op_note: Label

var ok_btn: Button

var body: Control
var tab_btns: Array = []
var tab := 0
## 탭 이름과 버튼 너비. 언어 탭은 한국어를 모르는 사람도 찾을 수 있게 영어를 같이 적음 (2026-12-18)
const TABS := [["소리 · 화면", 122], ["보기 편하게", 122], ["키 안내", 104], ["언어 · Language", 160]]
const TAB_LANG := 3
var lang_btns: Array = []     # 언어 탭: 언어마다 버튼 하나 (국기 + 그 나라말 이름)
var lang_names: Array = []    # 버튼 안의 언어 이름 글자


func _init() -> void:
	UI.full(self)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.14, 0.16, 0.65)
	UI.full(dim)
	add_child(dim)
	var box := UI.panel(self, Rect2(340, 70, 600, 580))
	var title := UI.label(box, "설정", 28, UI.INK, UI.bold())
	title.position = Vector2(32, 20)
	var tabs := UI.hbox(box, 8)
	tabs.position = Vector2(32, 70)
	for i in TABS.size():
		var tb := UI.button(tabs, TABS[i][0], "plain", 17)
		tb.custom_minimum_size = Vector2(TABS[i][1], 40)
		var idx: int = i
		tb.pressed.connect(func(): _tab_pressed(idx))
		tab_btns.append(tb)
	# 번역한 탭 이름이 길어 창 밖으로 나가면: 정해 둔 최소 폭을 풀고, 그래도 넘치면 글씨를 줄임
	# (아직 화면에 붙기 전이라 버튼 크기를 물어볼 수 없어 글자 폭으로 직접 잼)
	if Lang.cur() != Lang.DEFAULT:
		var fs := 17
		var need := func(n: int) -> float:
			var w := 8.0 * (TABS.size() - 1)
			for t in TABS:
				w += UI.font().get_string_size(Lang.t(str(t[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, n).x + 26.0
			return w
		if need.call(fs) > 536.0 or tabs.get_combined_minimum_size().x > 536.0:
			while fs > 11 and need.call(fs) > 536.0:
				fs -= 1
			for tb in tab_btns:
				(tb as Button).custom_minimum_size.x = 0.0
				(tb as Button).add_theme_font_size_override("font_size", fs)
	body = Control.new()
	body.position = Vector2(32, 128)
	body.size = Vector2(536, 370)
	box.add_child(body)
	ok_btn = UI.button(box, "닫기", "primary", 20)
	UI.place(ok_btn, Vector2(440, 512), Vector2(128, 46))
	ok_btn.pressed.connect(func(): closed.emit())


func open(start_tab := 0) -> void:
	op_taps = 0
	_show_tab(start_tab)


## 탭 버튼을 누름. "소리 · 화면"을 이어서 DB.OPERATOR_TAPS 번 누르면 운영자 모드가 켜짐 (다른 탭을 누르면 처음부터).
## 운영자 모드는 저장하지 않아서 게임을 켤 때마다 꺼진 채로 시작함.
func _tab_pressed(i: int) -> void:
	if i == 0:
		op_taps += 1
	else:
		op_taps = 0
	var turned_on := false
	if i == 0 and op_taps >= DB.OPERATOR_TAPS and not Game.operator:
		Game.operator = true
		turned_on = true
	_show_tab(i)
	if turned_on:
		Sfx.play("badge", 1.0, -4.0)
		operator_on.emit()


func _mark(btns: Array, cur: int) -> void:
	for i in btns.size():
		var on: bool = i == cur
		var b: Button = btns[i]
		b.add_theme_stylebox_override("normal", UI.box(UI.TEAL if on else UI.PAPER, UI.INK, 2, 0 if on else 3))
		b.add_theme_stylebox_override("hover", UI.box(UI.TEAL if on else UI.PAPER.lightened(0.25), UI.INK, 2, 0 if on else 3))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, Color.WHITE if on else UI.INK)


func _show_tab(i: int) -> void:
	tab = i
	_mark(tab_btns, i)
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	if i == 0:
		_sound_tab()
	elif i == 1:
		_access_tab()
	elif i == TAB_LANG:
		_lang_tab()
	else:
		_keys_tab()


func _sound_tab() -> void:
	var pf: Dictionary = Game.profile
	var y := 0.0
	var rows := [["전체 소리", "volume", 0.8], ["배경음", "vol_bgm", 0.7], ["효과음", "vol_sfx", 1.0]]
	for r in rows:
		var key: String = r[1]
		var l := UI.label(body, r[0], 19)
		l.position = Vector2(0, y + 2)
		var pct := UI.label(body, "", 17, UI.MUTED)
		pct.position = Vector2(470, y + 3)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = float(pf.get(key, r[2]))
		sl.position = Vector2(130, y + 2)
		sl.size = Vector2(320, 28)
		sl.focus_mode = Control.FOCUS_NONE
		body.add_child(sl)
		pct.text = "%d%%" % int(round(sl.value * 100.0))
		sl.value_changed.connect(func(v: float):
			Game.profile[key] = v
			pct.text = "%d%%" % int(round(v * 100.0))
			Sfx.apply_volumes())
		sl.drag_ended.connect(func(_changed: bool):
			Game.save_profile()
			if key != "vol_bgm":
				Sfx.play("coin_up"))
		y += 46.0
	# 음소거: 볼륨 값은 그대로 두고 전체를 끔
	var ml := UI.label(body, "음소거", 19)
	ml.position = Vector2(0, y + 8)
	var mute_btns: Array = []
	for i in 2:
		var mb := UI.button(body, ["소리 켬", "음소거"][i], "plain", 17)
		UI.place(mb, Vector2(130 + i * 122, y), Vector2(112, 40))
		mute_btns.append(mb)
		var on: bool = i == 1
		mb.pressed.connect(func():
			Game.profile["mute"] = on
			Game.save_profile()
			Sfx.apply_volumes()
			_mark(mute_btns, 1 if on else 0))
	_mark(mute_btns, 1 if bool(pf.get("mute", false)) else 0)
	y += 62.0
	var sep := ColorRect.new()
	sep.color = Color(UI.INK, 0.14)
	sep.position = Vector2(0, y - 10)
	sep.size = Vector2(536, 2)
	body.add_child(sep)
	# 화면: 창 / 전체 화면
	var wl := UI.label(body, "화면", 19)
	wl.position = Vector2(0, y + 8)
	var win_btns: Array = []
	for i in 2:
		var wb := UI.button(body, ["창", "전체 화면"][i], "plain", 17)
		UI.place(wb, Vector2(130 + i * 122, y), Vector2(112, 40))
		win_btns.append(wb)
		var fs: bool = i == 1
		wb.pressed.connect(func():
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)
			Game.profile["fullscreen"] = fs
			Game.save_profile()
			_mark(win_btns, 1 if fs else 0))
	_mark(win_btns, 1 if bool(pf.get("fullscreen", false)) else 0)
	y += 62.0
	_sep(y - 10.0)
	# 기록 초기화 (2026-12-13 사용자). 한 번 더 물어보고 지움
	var rl := UI.label(body, "기록", 19)
	rl.position = Vector2(0, y + 8)
	var rb := UI.button(body, "기록 초기화", "danger", 17)
	UI.place(rb, Vector2(130, y), Vector2(140, 40))
	rb.disabled = not allow_reset
	rb.pressed.connect(_ask_reset)
	_note("출근 저장 · 엔딩 기록 · 도감 · 랭킹을 지웁니다. 소리·화면 설정은 그대로 둡니다." if allow_reset
		else "근무 중에는 지울 수 없습니다. 타이틀 화면의 설정에서 해 주세요.", y + 46.0)
	if Game.operator:
		op_note = UI.label(body, "운영자 모드 켜짐 (게임을 끄면 꺼집니다)", 14, UI.TEAL_D, UI.bold())
		op_note.position = Vector2(0, 348)


## 기록 초기화 확인 창: 실수로 누르지 않게 무엇이 지워지는지 보여 주고 한 번 더 물음
func _ask_reset() -> void:
	var layer := ColorRect.new()
	layer.color = Color(0.1, 0.14, 0.16, 0.6)
	UI.full(layer)
	add_child(layer)
	var box := UI.panel(layer, Rect2(380, 220, 520, 270))
	var t := UI.label(box, "기록을 모두 지울까요?", 22, UI.INK, UI.bold())
	t.position = Vector2(30, 24)
	var l := UI.label(box, "지워지는 것: 출근 모드 저장(이어하기), 엔딩 기록, 도감과 칭호, 이 컴퓨터의 랭킹, 히든 요소 해금.\n남는 것: 소리 · 화면 · 보기 편하게 설정.\n\n지운 기록은 되돌릴 수 없습니다.", 17)
	l.position = Vector2(30, 66)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(460, 0)
	l.size = Vector2(460, 120)
	var ok := UI.button(box, "지우기", "danger", 20)
	UI.place(ok, Vector2(250, 200), Vector2(110, 46))
	ok.pressed.connect(func():
		Game.reset_records()
		Sfx.play("coin_down")
		layer.queue_free()
		records_reset.emit())
	var no := UI.button(box, "취소", "plain", 20)
	UI.place(no, Vector2(380, 200), Vector2(110, 46))
	no.pressed.connect(func(): layer.queue_free())


## 보기 편하게 (2026-12-13 사용자: 색약 모드 · 글씨 크기 · 화면 흔들림 끄기)
func _access_tab() -> void:
	var pf: Dictionary = Game.profile
	var y := 0.0
	# 글씨 크기 4단계: 차트(보드판 서류)·말풍선·알림·매뉴얼 글씨
	var fl := UI.label(body, "글씨 크기", 19)
	fl.position = Vector2(0, y + 8)
	var fs_btns: Array = []
	for i in 4:
		var fb := UI.button(body, ["작게", "보통", "크게", "아주 크게"][i], "plain", [13, 15, 17, 19][i])
		UI.place(fb, Vector2(130 + i * 102, y), Vector2(96, 40))
		fs_btns.append(fb)
		var idx: int = i
		fb.pressed.connect(func():
			Game.profile["font_size"] = idx
			Game.save_profile()
			_mark(fs_btns, idx)
			font_changed.emit())
	_mark(fs_btns, clampi(int(pf.get("font_size", 1)), 0, 3))
	_note("차트·말풍선·알림·매뉴얼 글씨에 적용됩니다.", y + 46.0)
	y += 96.0
	_sep(y - 14.0)
	# 색약 모드: 좋은 일·나쁜 일 색을 파랑·주황으로 바꾸고, 색 말고 기호로도 알려 줌
	var cl := UI.label(body, "색약 모드", 19)
	cl.position = Vector2(0, y + 8)
	var cb_btns: Array = []
	for i in 2:
		var cbb := UI.button(body, ["끔", "켬"][i], "plain", 17)
		UI.place(cbb, Vector2(130 + i * 102, y), Vector2(96, 40))
		cb_btns.append(cbb)
		var on: bool = i == 1
		cbb.pressed.connect(func():
			if bool(Game.profile.get("cb", false)) == on:
				return
			Game.profile["cb"] = on
			Game.save_profile()
			UI.apply_palette(on)
			var root := get_tree().current_scene if is_inside_tree() else null
			if root is Control:
				(root as Control).theme = UI.theme()
			UI.restyle(ok_btn, "primary")
			look_changed.emit()
			_show_tab(1))
	_mark(cb_btns, 1 if bool(pf.get("cb", false)) else 0)
	# 지금 쓰는 색 한 쌍을 미리 보여 줌
	for i in 2:
		var good: bool = i == 0
		var sw := UI.label(body, UI.mark(good) + Lang.t(["좋은 일", "나쁜 일"][i]), 15, Color.WHITE, UI.bold())
		sw.add_theme_stylebox_override("normal", UI.box(UI.TEAL_D if good else UI.RED_D, UI.INK, 2))
		# 기호(○ ✕)가 붙어도 상자 크기는 그대로 (2026-12-18 사용자): 크기 고정, 글자는 가운데
		sw.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sw.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sw.custom_minimum_size = Vector2(98, 34)
		sw.size = Vector2(98, 34)
		sw.position = Vector2(350 + i * 106, y + 3)
	_note("좋은 일은 파랑, 나쁜 일은 주황으로 바꾸고 알림 앞에 ○ ✕ 기호를 붙입니다.", y + 46.0)
	y += 112.0
	_sep(y - 14.0)
	# 화면 흔들림: 끄면 폭발·촬영 때 화면이 흔들리거나 번쩍이지 않음
	var sl := UI.label(body, "화면 흔들림", 19)
	sl.position = Vector2(0, y + 8)
	var sh_btns: Array = []
	for i in 2:
		var shb := UI.button(body, ["켬", "끔"][i], "plain", 17)
		UI.place(shb, Vector2(130 + i * 102, y), Vector2(96, 40))
		sh_btns.append(shb)
		var on2: bool = i == 0
		shb.pressed.connect(func():
			Game.profile["shake"] = on2
			Game.save_profile()
			_mark(sh_btns, 0 if on2 else 1))
	_mark(sh_btns, 0 if bool(pf.get("shake", true)) else 1)
	_note("끄면 폭발하거나 촬영할 때 화면이 흔들리거나 번쩍이지 않습니다. 소리와 반짝이는 그대로입니다.", y + 46.0)


func _note(text: String, y: float) -> void:
	var n := UI.label(body, text, 14, UI.MUTED, UI.small())
	n.position = Vector2(130, y)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size = Vector2(404, 0)
	n.size = Vector2(404, 0)


func _sep(y: float) -> void:
	var sep := ColorRect.new()
	sep.color = Color(UI.INK, 0.14)
	sep.position = Vector2(0, y)
	sep.size = Vector2(536, 2)
	body.add_child(sep)


func _keys_tab() -> void:
	var y := 0.0
	for r in DB.KEY_GUIDE:
		var k := UI.label(body, r[0], 17, UI.INK, UI.bold())
		k.position = Vector2(0, y)
		var v := UI.label(body, r[1], 16, UI.INK)
		v.position = Vector2(220, y + 1)
		UI.fit_label(k, 210.0, 11)
		UI.fit_label(v, 316.0, 10)
		var line := ColorRect.new()
		line.color = Color(UI.INK, 0.1)
		line.position = Vector2(0, y + 34)
		line.size = Vector2(536, 1)
		body.add_child(line)
		y += 44.0


## 언어 (2026-12-18 사용자): 국기 버튼과 언어 이름이 나란히 있는 목록.
## 이름은 게임 언어와 상관없이 늘 그 나라말 · 그 나라 글꼴로 적음 (영어판에서도 한국어는 "한국어").
const LANG_COLS := 2
const LANG_CELL := Vector2(264, 42)
const LANG_STEP := Vector2(272, 44)
const LANG_NAME_W := 188.0
func _lang_tab() -> void:
	lang_btns = []
	lang_names = []
	var rows: Array = Lang.list()
	for i in rows.size():
		var e: Dictionary = rows[i]
		var code := str(e["locale"])
		var b := UI.button(body, "", "plain", 17)
		UI.place(b, Vector2((i % LANG_COLS) * LANG_STEP.x, (i / LANG_COLS) * LANG_STEP.y), LANG_CELL)
		b.set_meta("locale", code)
		var fl := TextureRect.new()
		fl.texture = Lang.flag(e)
		fl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fl.stretch_mode = TextureRect.STRETCH_KEEP
		fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(fl, Vector2(8, 3), Vector2(48, 32))
		b.add_child(fl)
		# 이름이 칸보다 길면 (예: Español (Latinoamérica)) 들어갈 때까지 글씨를 줄임
		var f := Lang.font_for(code)
		var fsz := 18
		while fsz > 12 and f.get_string_size(str(e["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, Lang.size_for(code, fsz)).x > LANG_NAME_W:
			fsz -= 1
		var nm := UI.label(b, str(e["label"]), Lang.size_for(code, fsz), UI.INK, f)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED      # 언어 이름은 늘 그 나라말 그대로
		nm.set_meta("own_lang", true)
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		nm.clip_text = true
		UI.place(nm, Vector2(66, 1), Vector2(LANG_NAME_W + 4.0, 36))
		lang_btns.append(b)
		lang_names.append(nm)
		b.disabled = not allow_lang
		b.pressed.connect(func(): _pick_lang(code))
	_mark_lang()
	_lang_note()


## 언어를 고르면 바로 화면에 적용함. 이미 그려진 화면은 글꼴이 옛것이라, 타이틀이 lang_changed 를 받아 화면을 새로 그림
func _pick_lang(code: String) -> void:
	if Lang.current() == code or not allow_lang:
		return
	Lang.set_current(code)
	Lang.apply()
	_mark_lang()
	_lang_note()
	lang_changed.emit()


func _mark_lang() -> void:
	var cur := Lang.index_of(Lang.current())
	_mark(lang_btns, cur)
	for i in lang_names.size():
		(lang_names[i] as Label).add_theme_color_override("font_color", Color.WHITE if i == cur else UI.INK)


## 목록 아래 한 줄: 근무 중에는 못 바꾼다는 안내, 또는 번역 파일이 없는 언어를 골랐을 때의 안내
func _lang_note() -> void:
	var old := body.get_node_or_null("LangNote")
	if old:
		body.remove_child(old)
		old.queue_free()
	var text := ""
	if not allow_lang:
		text = "언어는 타이틀 화면의 설정에서 바꿀 수 있습니다."
	elif not Lang.translated(Lang.current()):
		text = "번역 준비 중 · Translation in progress (지금은 한국어로 나옵니다)"
	if text == "":
		return
	var n := UI.label(body, text, 13, UI.MUTED, UI.small())
	n.name = "LangNote"
	n.position = Vector2(0, 354)
