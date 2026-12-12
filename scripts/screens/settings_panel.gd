extends Control
## 설정 창 (2026-12-11 사용자: 볼륨 세분화 · 음소거 · 창/전체화면 · 키 안내).
## 타이틀 화면과 근무 중 일시 정지 창에서 엽니다. 값은 Game.profile 에 저장되고 바로 적용됩니다.

signal closed
signal font_changed

var body: Control
var tab_btns: Array = []
var tab := 0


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
	for i in 2:
		var tb := UI.button(tabs, ["소리 · 화면", "키 안내"][i], "plain", 17)
		tb.custom_minimum_size = Vector2(130, 40)
		var idx: int = i
		tb.pressed.connect(func(): _show_tab(idx))
		tab_btns.append(tb)
	body = Control.new()
	body.position = Vector2(32, 128)
	body.size = Vector2(536, 370)
	box.add_child(body)
	var ok := UI.button(box, "닫기", "primary", 20)
	UI.place(ok, Vector2(440, 512), Vector2(128, 46))
	ok.pressed.connect(func(): closed.emit())


func open() -> void:
	_show_tab(0)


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
	y += 56.0
	# 글씨 크기 3단계 (2026-12-09 사용자): 보드판 서류 글씨에 적용
	var fl := UI.label(body, "서류 글씨", 19)
	fl.position = Vector2(0, y + 8)
	var fs_btns: Array = []
	for i in 3:
		var fb := UI.button(body, ["작게", "보통", "크게"][i], "plain", [14, 17, 20][i])
		UI.place(fb, Vector2(130 + i * 122, y), Vector2(112, 40))
		fs_btns.append(fb)
		var idx: int = i
		fb.pressed.connect(func():
			Game.profile["font_size"] = idx
			Game.save_profile()
			_mark(fs_btns, idx)
			font_changed.emit())
	_mark(fs_btns, int(pf.get("font_size", 1)))


func _keys_tab() -> void:
	var y := 0.0
	for r in DB.KEY_GUIDE:
		var k := UI.label(body, r[0], 17, UI.INK, UI.bold())
		k.position = Vector2(0, y)
		var v := UI.label(body, r[1], 16, UI.INK)
		v.position = Vector2(220, y + 1)
		var line := ColorRect.new()
		line.color = Color(UI.INK, 0.1)
		line.position = Vector2(0, y + 34)
		line.size = Vector2(536, 1)
		body.add_child(line)
		y += 44.0
