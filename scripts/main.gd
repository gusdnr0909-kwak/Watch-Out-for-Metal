extends Control
## 화면 관리자: 타이틀 → 모드 → (오프닝) → 브리핑 → 근무 → 급여명세서 → … → 엔딩 → 크레딧.
## 실행 인자: --shots=폴더 (자동 스크린샷), --selftest (자동 점검 후 종료)

const WorkScreen := preload("res://scripts/work/work_screen.gd")
const StoryPlayer := preload("res://scripts/story/story_player.gd")
const ManualScreen := preload("res://scripts/screens/manual_screen.gd")

var cur: Control = null
var shots_dir := ""


func _ready() -> void:
	theme = UI.theme()
	UI.full(self)
	get_window().min_size = Vector2i(960, 540)
	if bool(Game.profile.get("fullscreen", false)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
		elif a.begins_with("--men="):
			_men.call_deferred(a.substr(6))
			return
		elif a.begins_with("--gallery="):
			_gallery.call_deferred(a.substr(10))
			return
		elif a == "--selftest":
			_selftest.call_deferred()
			return
	if shots_dir != "":
		_shots.call_deferred()
		return
	_title()


func _show(c: Control) -> Control:
	if cur:
		cur.queue_free()
	Engine.time_scale = 1.0
	cur = c
	add_child(c)
	UI.full(c)
	return c


func _screen() -> Control:
	var c := Control.new()
	_show(c)
	UI.wall_bg(c)
	return c


# ------------------------------------------------------------------ 타이틀

func _title() -> void:
	var c := _screen()
	var logo := TextureRect.new()
	logo.texture = UI.wordmark()
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	UI.place(logo, Vector2(260, 40), Vector2(760, 257))
	c.add_child(logo)
	var kr := UI.label(c, "금속을 조심해!", 26, UI.INK, UI.bold())
	kr.position = Vector2(560, 300)
	var v := UI.vbox(c, 12)
	v.position = Vector2(470, 352)
	v.custom_minimum_size = Vector2(340, 0)
	var career_txt := "출근 모드"
	if Game.has_career():
		var d = Game._read_json(Game.CAREER_PATH)
		if d is Dictionary:
			career_txt = "출근 모드  ·  %d일차 이어하기" % int(d.get("day", 1))
	var b1 := UI.button(v, career_txt, "primary", 22)
	b1.custom_minimum_size = Vector2(340, 54)
	b1.pressed.connect(_start_career)
	var b2 := UI.button(v, "방사선사 모드", "plain", 22)
	b2.custom_minimum_size = Vector2(340, 54)
	b2.pressed.connect(_start_radio)
	var b3 := UI.button(v, "랭킹", "plain", 20)
	b3.custom_minimum_size = Vector2(340, 46)
	b3.pressed.connect(_ranking)
	var row := UI.hbox(v, 10)
	var b4 := UI.button(row, "엔딩 기록", "plain", 16)
	b4.custom_minimum_size = Vector2(110, 38)
	b4.pressed.connect(_album)
	var b5 := UI.button(row, "전체 화면", "plain", 16)
	b5.custom_minimum_size = Vector2(110, 38)
	b5.pressed.connect(func():
		var fs := DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)
		Game.profile["fullscreen"] = fs
		Game.save_profile())
	var b6 := UI.button(row, "종료", "danger", 16)
	b6.custom_minimum_size = Vector2(100, 38)
	b6.pressed.connect(func(): get_tree().quit())
	if Game.has_career():
		var nb := UI.button(c, "출근 모드 처음부터", "plain", 13)
		UI.place(nb, Vector2(1080, 640), Vector2(180, 30))
		nb.pressed.connect(func(): _confirm("저장된 출근 기록을 지우고 1일차부터 시작할까요?", func():
			Game.delete_career()
			_start_career()))
	var disc := UI.label(c, DB.DISCLAIMER, 13, UI.MUTED, UI.small())
	disc.position = Vector2(140, 664)
	disc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	disc.custom_minimum_size = Vector2(1000, 0)
	disc.size = Vector2(1000, 40)
	disc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ver := UI.label(c, "v" + Ranking.VERSION, 12, UI.MUTED, UI.small())
	ver.position = Vector2(16, 696)


func _confirm(text: String, yes: Callable) -> void:
	var layer := ColorRect.new()
	layer.color = Color(0.1, 0.14, 0.16, 0.6)
	UI.full(layer)
	cur.add_child(layer)
	var box := UI.panel(layer, Rect2(390, 250, 500, 200))
	var l := UI.label(box, text, 20)
	l.position = Vector2(30, 30)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(440, 0)
	l.size = Vector2(440, 70)
	var ok := UI.button(box, "예", "danger", 20)
	UI.place(ok, Vector2(250, 130), Vector2(100, 46))
	ok.pressed.connect(func():
		layer.queue_free()
		yes.call())
	var no := UI.button(box, "아니요", "plain", 20)
	UI.place(no, Vector2(370, 130), Vector2(100, 46))
	no.pressed.connect(func(): layer.queue_free())


# ------------------------------------------------------------------ 출근 모드

func _start_career() -> void:
	if Game.has_career():
		var r := Game.load_career()
		if r == "dumbworld":
			_ending("dumbworld")
			return
		_resume()
		return
	Game.new_career()
	if Game.has_seen("__opening") or bool(Game.profile.get("opening_seen", false)):
		_story(DB.OPENING, "", true, func(): _begin_day())
	else:
		_story(DB.OPENING, "", false, func():
			Game.profile["opening_seen"] = true
			Game.save_profile()
			_begin_day())


func _resume() -> void:
	var s: Dictionary = Game.s
	if s.get("day_done", false):
		_payslip()
	elif s.get("started_day", false) and float(s.get("time_left", 0.0)) > 0.0:
		_work(false)
	else:
		_begin_day()


func _begin_day() -> void:
	var day := int(Game.s["day"])
	if Game.mode == "career" and DB.BRIEFINGS.has(day):
		_briefing(day)
	else:
		_work(true)


func _briefing(day: int) -> void:
	var b: Dictionary = DB.BRIEFINGS[day]
	var c := _screen()
	var box := UI.panel(c, Rect2(160, 60, 960, 600))
	var d := UI.label(box, "%d일차 아침 브리핑" % day, 16, UI.MUTED, UI.small())
	d.position = Vector2(40, 30)
	var t := UI.label(box, b["title"], 34, UI.INK, UI.bold())
	t.position = Vector2(40, 54)
	var who := UI.label(box, b["who"], 18, UI.TEAL_D, UI.bold())
	who.position = Vector2(40, 118)
	var line := UI.label(box, "\"%s\"" % b["line"], 20)
	line.position = Vector2(40, 150)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(880, 0)
	line.size = Vector2(880, 90)
	var v := UI.vbox(box, 10)
	v.position = Vector2(56, 260)
	for pnt in b["points"]:
		var pl := UI.label(v, "·  " + pnt, 19)
		pl.custom_minimum_size = Vector2(840, 0)
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Sfx.voice(0.9, 8)
	var ok := UI.button(box, "확인", "primary", 22)
	UI.place(ok, Vector2(780, 520), Vector2(140, 52))
	ok.pressed.connect(func():
		var st := DB.stage_of(day)
		var has_new := false
		for page in DB.MANUAL:
			if int(page["stage"]) == st:
				has_new = true
		if has_new:
			var m := ManualScreen.new()
			c.add_child(m)
			m.open(st, st)
			m.closed.connect(func(): _work(true))
		else:
			_work(true))


func _work(fresh: bool) -> void:
	var w: Control = WorkScreen.new()
	_show(w)
	w.day_over.connect(_on_day_over)
	w.stopped.connect(func(kind):
		if kind == "jail":
			_ending("jail")
		else:
			_result(kind))
	w.quit_to_title.connect(func():
		if Game.mode == "radio":
			_result("quit")
		else:
			_title())
	w.begin(fresh)


func _on_day_over() -> void:
	Game.end_day()
	_payslip()


func _payslip() -> void:
	var s: Dictionary = Game.s
	var c := _screen()
	var box := UI.panel(c, Rect2(300, 30, 680, 660), Color.WHITE)
	var t := UI.label(box, "급여명세서" if Game.mode == "career" else "일일 결산", 30, UI.INK, UI.bold())
	t.position = Vector2(40, 26)
	var d := UI.label(box, "%d일차   ·   %s" % [int(s["day"]), "출근 모드" if Game.mode == "career" else "방사선사 모드"], 16, UI.MUTED, UI.small())
	d.position = Vector2(42, 72)
	var rows := [
		["오늘 수당", "+" + Game.won(int(s["day_income"]))],
		["오늘 차감", "-" + Game.won(int(s["day_deduct"]))],
		["오늘 합계", Game.won(int(s["day_income"]) - int(s["day_deduct"]))],
		["누적 소득", Game.won(int(s["total"]))],
		["패널티", "%d회" % int(s["penalties"])],
		["징계", ("%d / 10" % int(s["discipline"])) if Game.mode == "career" else ("%d / 1" % int(s["discipline"]))],
	]
	if Game.mode == "radio":
		rows.append(["불필요 협진", "%d / 3" % int(s["unneeded"])])
	var y := 110
	for r in rows:
		var k := UI.label(box, r[0], 19, UI.MUTED)
		k.position = Vector2(48, y)
		var v := UI.label(box, r[1], 19, UI.INK, UI.bold())
		v.position = Vector2(300, y)
		y += 32
	if Game.mode == "career":
		# 출근 모드만 놓친 리스크 표시 (확정)
		var h := UI.label(box, "오늘 놓친 것", 18, UI.RED_D, UI.bold())
		h.position = Vector2(48, y + 12)
		var sc := ScrollContainer.new()
		sc.position = Vector2(48, y + 44)
		sc.size = Vector2(590, 560 - y - 70)
		box.add_child(sc)
		var list := UI.vbox(sc, 4)
		var any := false
		for e in s["log"]:
			var missed: Array = e.get("missed", [])
			if missed.is_empty() and not e.get("touch", false) and e["kind"] != "left":
				continue
			any = true
			var parts := missed.duplicate()
			if e.get("touch", false):
				parts.append("잘못된 터치")
			if e["kind"] == "left":
				parts.append("환자 퇴장")
			var l := UI.label(list, "%s  ·  %s  (%s)" % [e["name"], ", ".join(parts), Game.won(int(e["delta"]))], 16)
			l.custom_minimum_size = Vector2(570, 0)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not any:
			UI.label(list, "없음. 깔끔한 하루였습니다.", 16, UI.TEAL_D)
	Sfx.play("stamp")
	var ending := Game.after_day_end() if Game.mode == "career" else ""
	var btn_txt := "출근" if ending == "" else "근무 평가 보기"
	if Game.mode == "radio":
		btn_txt = "다음 날"
	var ok := UI.button(box, btn_txt, "primary", 22)
	UI.place(ok, Vector2(480, 590), Vector2(160, 50))
	ok.pressed.connect(func():
		if ending != "":
			_ending(ending)
			return
		var e2 := Game.on_clock_in()
		if e2 != "":
			_ending(e2)
		elif Game.mode == "radio":
			_work(true)
		else:
			_begin_day())
	var home := UI.button(box, "타이틀로", "plain", 16)
	UI.place(home, Vector2(40, 598), Vector2(120, 40))
	home.pressed.connect(func():
		if Game.mode == "radio":
			_result("quit")
		else:
			_title())


# ------------------------------------------------------------------ 방사선사 모드

func _start_radio() -> void:
	Game.new_radio()
	_work(true)


func _result(why: String) -> void:
	var s: Dictionary = Game.s
	var c := _screen()
	var box := UI.panel(c, Rect2(340, 90, 600, 540), Color.WHITE)
	var t := UI.label(box, "근무 종료", 32, UI.INK, UI.bold())
	t.position = Vector2(40, 30)
	var reason := "스스로 퇴근했습니다."
	if why == "gameover":
		reason = "징계 1회 또는 불필요 협진 3회로 근무가 끝났습니다."
	var r := UI.label(box, reason, 17, UI.RED_D if why == "gameover" else UI.MUTED)
	r.position = Vector2(42, 82)
	var big := UI.label(box, Game.won(int(s["total"])), 44, UI.TEAL_D, UI.bold())
	big.position = Vector2(40, 130)
	var info := UI.label(box, "총 소득   ·   %d일 근무   ·   패널티 %d회" % [int(s["day"]), int(s["penalties"])], 17, UI.MUTED)
	info.position = Vector2(42, 196)
	var nl := UI.label(box, "랭킹에 올릴 이름", 17)
	nl.position = Vector2(42, 262)
	var name_edit := LineEdit.new()
	name_edit.max_length = 12
	name_edit.placeholder_text = "방사선사"
	UI.place(name_edit, Vector2(40, 294), Vector2(360, 46))
	box.add_child(name_edit)
	var sub := UI.button(box, "랭킹 등록", "primary", 20)
	UI.place(sub, Vector2(416, 294), Vector2(140, 46))
	sub.pressed.connect(func():
		var nm := name_edit.text.strip_edges()
		if nm == "":
			nm = "방사선사"
		sub.disabled = true
		Ranking.submit(nm, int(s["total"]), int(s["penalties"]), int(s["day"]), func(_ok): _ranking()))
	var home := UI.button(box, "등록 안 하고 타이틀로", "plain", 16)
	UI.place(home, Vector2(40, 460), Vector2(240, 42))
	home.pressed.connect(_title)
	Sfx.play("coin_down" if why == "gameover" else "badge")


func _ranking() -> void:
	var c := _screen()
	var box := UI.panel(c, Rect2(240, 40, 800, 640), Color.WHITE)
	var t := UI.label(box, "랭킹", 32, UI.INK, UI.bold())
	t.position = Vector2(40, 26)
	var sub := UI.label(box, "방사선사 모드 총 소득 기준  ·  %s  ·  온라인 랭킹은 준비 중" % Ranking.backend.label(), 15, UI.MUTED, UI.small())
	sub.position = Vector2(42, 74)
	var v := UI.vbox(box, 6)
	v.position = Vector2(40, 110)
	Ranking.fetch_top(15, func(entries):
		if entries.is_empty():
			UI.label(v, "아직 기록이 없습니다. 방사선사 모드에서 첫 기록을 남겨 보세요.", 18, UI.MUTED)
		for i in entries.size():
			var e: Dictionary = entries[i]
			var row := UI.hbox(v, 0)
			var rk := UI.label(row, "%2d" % (i + 1), 20, UI.TEAL_D if i < 3 else UI.INK, UI.bold())
			rk.custom_minimum_size = Vector2(50, 0)
			var nm := UI.label(row, str(e.get("name", "?")), 20)
			nm.custom_minimum_size = Vector2(260, 0)
			var tot := UI.label(row, Game.won(int(e.get("total", 0))), 20, UI.INK, UI.bold())
			tot.custom_minimum_size = Vector2(220, 0)
			UI.label(row, "패널티 %d · %d일" % [int(e.get("penalties", 0)), int(e.get("days", 0))], 16, UI.MUTED))
	var back := UI.button(box, "돌아가기", "plain", 18)
	UI.place(back, Vector2(620, 580), Vector2(140, 44))
	back.pressed.connect(_title)


# ------------------------------------------------------------------ 스토리, 엔딩

func _story(cuts: Array, title: String, can_skip: bool, then: Callable, glasses := false) -> void:
	var sp: Control = StoryPlayer.new()
	_show(sp)
	sp.finished.connect(then)
	sp.play(cuts, title, can_skip, glasses)


func _ending(id: String) -> void:
	var e: Dictionary = DB.ENDINGS[id]
	var seen := Game.has_seen(id)
	var glasses := id in ["early2", "glasses_on"]
	_story(e["cuts"], "엔딩 · " + e["title"], seen, func():
		Game.mark_seen(id)
		if Game.mode == "career":
			Game.delete_career()
		_credits(id), glasses)


func _credits(id: String) -> void:
	var c := _screen()
	var box := UI.panel(c, Rect2(290, 50, 700, 620), Color.WHITE)
	var t := UI.label(box, DB.ENDINGS[id]["title"], 28, UI.INK, UI.bold())
	t.position = Vector2(40, 30)
	var n := UI.label(box, "엔딩 %d / %d 달성" % [Game.profile["seen"].size(), DB.ENDING_ORDER.size()], 16, UI.TEAL_D)
	n.position = Vector2(42, 76)
	var v := UI.vbox(box, 4)
	v.position = Vector2(42, 120)
	for line in DB.CREDITS:
		UI.label(v, line, 17, UI.INK if line != "" else UI.MUTED)
	var disc := UI.label(box, DB.DISCLAIMER, 14, UI.MUTED, UI.small())
	disc.position = Vector2(42, 470)
	disc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	disc.custom_minimum_size = Vector2(616, 0)
	disc.size = Vector2(616, 60)
	if id == "dumbworld":
		var g := UI.label(box, "새로 열림: 출근 모드 화면 오른쪽 위 안경집", 17, Color("#13a89e"), UI.bold())
		g.position = Vector2(42, 430)
	var ok := UI.button(box, "타이틀로", "primary", 20)
	UI.place(ok, Vector2(520, 556), Vector2(140, 46))
	ok.pressed.connect(_title)


func _album() -> void:
	var c := _screen()
	var box := UI.panel(c, Rect2(240, 40, 800, 640), Color.WHITE)
	var t := UI.label(box, "엔딩 기록", 30, UI.INK, UI.bold())
	t.position = Vector2(40, 26)
	var v := UI.vbox(box, 8)
	v.position = Vector2(40, 90)
	for id in DB.ENDING_ORDER:
		var seen := Game.has_seen(id)
		var b := UI.button(v, ("▶  " + DB.ENDINGS[id]["title"]) if seen else "???", "plain", 18)
		b.custom_minimum_size = Vector2(720, 40)
		b.disabled = not seen
		var eid: String = id
		b.pressed.connect(func(): _story(DB.ENDINGS[eid]["cuts"], "엔딩 · " + DB.ENDINGS[eid]["title"], true, _album, eid == "early2"))
	var back := UI.button(box, "돌아가기", "plain", 18)
	UI.place(back, Vector2(620, 580), Vector2(140, 44))
	back.pressed.connect(_title)


# ------------------------------------------------------------------ 자동 점검과 스크린샷

func _selftest() -> void:
	var ok := true
	for day in [1, 7, 13, 27, 31]:
		for i in 30:
			var p := PatientGen.make(day * 777 + i, day, DB.stage_of(day))
			var b := VoxelBody.new(p)
			if b.body_cells().is_empty():
				ok = false
	for id in DB.ENDING_ORDER:
		if not DB.ENDINGS.has(id):
			ok = false
	print("SELFTEST ", "OK" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


## 개발용: 남자 체형 5종 (평상복 앞/뒤, 검사복, 맨몸)
func _men(path: String) -> void:
	# 성별마다 체형 3종: 열 = 남 마름/보통/통통, 여 마름/보통/통통. 행 = 평상복, 검사복, 돋보기 속, 뒤
	var tiles: Array[Image] = []
	var rows := 4
	var skins := [0, 1, 2, 1, 0, 1]
	var hairs := ["short", "side", "buzz", "long", "bob", "curly"]
	for row in rows:
		for c in 6:
			var p := PatientGen.make(500 + c * 37, 9, DB.stage_of(9), false)
			p["sex"] = "M" if c < 3 else "F"
			p["build"] = c % 3
			p["height"] = [176, 174, 175, 163, 162, 160][c]
			p["skin"] = skins[c]
			p["hair"] = hairs[c]
			p["beard"] = [0, 0, 1, 0, 0, 0][c]
			p["age_band"] = [0, 1, 1, 0, 1, 2][c]
			p["items"] = []
			p["korean"] = true
			p["hair_color"] = [0, 1, 0, 1, 0, 6][c]
			p["top"] = [10, 13, 12, 9, 11, 8][c]
			p["bottom"] = [4, 5, 6, 6, 3, 0][c]
			p["changed"] = row in [1, 2]
			var body := VoxelBody.new(p)
			var art := PatientArt.new(body, 6)
			tiles.append(art.render(row == 3, row == 2, {}))
	var tw := tiles[0].get_width()
	var th := tiles[0].get_height()
	var out := Image.create(tw * 6, th * rows, false, Image.FORMAT_RGBA8)
	out.fill(Color("#d3dee0"))
	for i in tiles.size():
		var t := tiles[i]
		out.blend_rect(t, Rect2i(0, 0, t.get_width(), t.get_height()), Vector2i((i % 6) * tw, (i / 6) * th))
	out.resize(out.get_width() * 2, out.get_height() * 2, Image.INTERPOLATE_NEAREST)
	out.save_png(path)
	print("men ", path)
	get_tree().quit()


## 개발용: 환자 그림 여러 장을 한 장에 모아 저장 (앞/뒤, 평상복/검사복)
func _gallery(path: String) -> void:
	var seeds := [11, 23, 37, 41, 58, 64, 72, 85, 91, 103, 117, 122, 139, 147, 158, 166]
	var tiles: Array[Image] = []
	for i in seeds.size():
		var day: int = [3, 9, 15, 27][i % 4]
		var p := PatientGen.make(seeds[i] * 131, day, DB.stage_of(day), i == 15)
		if i % 2 == 1:
			p["changed"] = true
		var st := preload("res://scripts/work/character_stage.gd").new()
		add_child(st)
		st.size = Vector2(640, 668)
		st.set_patient(p)
		for v in (["front", "back"] if i < 4 else ["front"]):
			var V: Dictionary = st.views[v]
			var img: Image = st.art.render(v == "back", false, V["boxes_n"])
			tiles.append(img)
		st.queue_free()
	var tw := tiles[0].get_width()
	var th := tiles[0].get_height()
	var cols := 10
	var out := Image.create(tw * cols, th * 2, false, Image.FORMAT_RGBA8)
	out.fill(Color("#d3dee0"))
	for i in tiles.size():
		var t := tiles[i]
		out.blend_rect(t, Rect2i(0, 0, t.get_width(), t.get_height()), Vector2i((i % cols) * tw, (i / cols) * th))
	out.resize(out.get_width() * 2, out.get_height() * 2, Image.INTERPOLATE_NEAREST)
	out.save_png(path)
	print("gallery ", path)
	get_tree().quit()


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(name + ".png"))
	print("shot ", name)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(shots_dir)
	_title()
	await _wait(0.6)
	await _snap("01_title")
	# 출근 모드 7일차
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 7
	var w: Control = WorkScreen.new()
	_show(w)
	w.begin(true)
	await _wait(2.6)
	await _snap("02_work_street")
	w.stage.spinning = true
	w.stage.yaw = 0.95
	await _wait(0.2)
	await _snap("02b_spin")
	w.stage._end_spin()
	await _wait(0.8)
	w.stage.change_clothes()
	w.board.set_scan_enabled(true)
	w.stage.rotate_step(1)
	await _wait(0.6)
	await _snap("03_work_gown")
	w.stage.zoom_in(w.stage.size * Vector2(0.5, 0.35))
	await _wait(0.8)
	w.stage.lens_on = true
	w.stage.lens_pos = w.stage.size * Vector2(0.5, 0.5)
	w.stage._update_lens()
	await _wait(0.3)
	await _snap("04_zoom_lens")
	w.stage.lens_on = false
	w.stage._update_lens()
	w.board.tab = "card"
	w.board.refresh()
	Game.profile["glasses"] = true
	w._toggle_glasses()
	await _wait(1.0)
	await _snap("05_glasses")
	w._toggle_glasses()
	# 검사실 파괴
	var p: Dictionary = w.p
	p["changed"] = true
	if p["items"].is_empty():
		p["items"].append({"kind": "item", "id": "watch", "name": "손목시계", "anchor": "wrist_r", "layer": "outer", "shape": "watch", "color": "#c9ced3", "destroy": "projectile", "action": "remove", "removed": false})
	w.busy = true
	w.scan.run(p)
	await _wait(0.9)
	await _snap("06a_scan_start")
	await _wait(2.3)
	await _snap("06_scan_destroy")
	await _wait(3.0)
	# 이상한 캐릭터
	var wp := PatientGen.make(99, 12, DB.stage_of(12), true)
	w.stage.set_patient(wp)
	w.board.set_patient(wp, DB.stage_of(12))
	await _wait(0.6)
	await _snap("07_weird")
	# 급여명세서
	Game.s["log"] = [{"name": "김민수", "kind": "destroyed", "missed": ["손목시계"], "delta": -18000}]
	Game.s["day_income"] = 54000
	Game.s["day_deduct"] = 18000
	_payslip()
	await _wait(0.5)
	await _snap("08_payslip")
	_story(DB.OPENING, "", true, func(): pass)
	await _wait(1.6)
	await _snap("09_opening")
	_story(DB.ENDINGS["dumbworld"]["cuts"].slice(2), "엔딩 · 멍청이 월드에서 탈출", true, func(): pass)
	await _wait(1.2)
	await _snap("10_glasses_cut")
	_briefing(7)
	await _wait(0.4)
	await _snap("11_briefing")
	get_tree().quit()
