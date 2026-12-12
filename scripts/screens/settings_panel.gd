extends Control
## 설정 창 (2026-12-11 사용자: 볼륨 세분화 · 음소거 · 창/전체화면 · 키 안내).
## 타이틀 화면과 근무 중 일시 정지 창에서 엽니다. 값은 Game.profile 에 저장되고 바로 적용됩니다.

signal closed
signal font_changed
signal look_changed           # 색약 모드가 바뀜: 이미 만든 화면의 색을 다시 칠해야 함

var ok_btn: Button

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
	for i in 3:
		var tb := UI.button(tabs, ["소리 · 화면", "보기 편하게", "키 안내"][i], "plain", 17)
		tb.custom_minimum_size = Vector2(130, 40)
		var idx: int = i
		tb.pressed.connect(func(): _show_tab(idx))
		tab_btns.append(tb)
	body = Control.new()
	body.position = Vector2(32, 128)
	body.size = Vector2(536, 370)
	box.add_child(body)
	ok_btn = UI.button(box, "닫기", "primary", 20)
	UI.place(ok_btn, Vector2(440, 512), Vector2(128, 46))
	ok_btn.pressed.connect(func(): closed.emit())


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
	elif i == 1:
		_access_tab()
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
		var sw := UI.label(body, UI.mark(good) + ["좋은 일", "나쁜 일"][i], 15, Color.WHITE, UI.bold())
		sw.add_theme_stylebox_override("normal", UI.box(UI.TEAL_D if good else UI.RED_D, UI.INK, 2))
		sw.position = Vector2(350 + i * 94, y + 4)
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
		var line := ColorRect.new()
		line.color = Color(UI.INK, 0.1)
		line.position = Vector2(0, y + 34)
		line.size = Vector2(536, 1)
		body.add_child(line)
		y += 44.0
