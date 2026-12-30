extends Control
## 화면 관리자: 타이틀 → 모드 → (오프닝) → 브리핑 → 근무 → 급여명세서 → … → 엔딩 → 메인 화면(2026-12-15부터 크레딧은 메인의 크레딧 버튼으로만).
## 실행 인자: --shots=폴더 (자동 스크린샷), --selftest (자동 점검 후 종료)

const WorkScreen := preload("res://scripts/work/work_screen.gd")
const StoryPlayer := preload("res://scripts/story/story_player.gd")
const ManualScreen := preload("res://scripts/screens/manual_screen.gd")
const SettingsPanel := preload("res://scripts/screens/settings_panel.gd")
const TitleLogo := preload("res://scripts/ui/title_logo.gd")
const Wipe := preload("res://scripts/ui/wipe.gd")
const DexDetail := preload("res://scripts/screens/dex_detail.gd")

var cur: Control = null
var shots_dir := ""
var wipe: CanvasLayer = null      # 화면 전환 층 (처음 쓸 때 만듦)
## 전체 화면 촬영(--shots) 동안 근무 시계를 이 값에 붙잡아 둠 (0 보다 클 때만).
## 촬영 중에도 시계가 흐르게 바뀐 뒤(2026-12-14)로는 몇 분짜리 촬영 순서 도중 근무가 끝나 버려 뒤쪽 점검이 줄줄이 틀렸음 (2026-12-17)
var _shot_clock := -1.0


func _ready() -> void:
	theme = UI.theme()
	UI.full(self)
	get_window().min_size = Vector2i(960, 540)
	if bool(Game.profile.get("fullscreen", false)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
		elif a == "--selftest":
			# 점검은 한국어 글을 기준으로 봄: 저장된 설정이 다른 언어여도 한국어로 (언어 점검은 맨 끝에서 따로 바꿔 가며 봄)
			Lang.force = Lang.DEFAULT
			Lang.apply()
			theme = UI.theme()
			payslip_anim = false
			_selftest.call_deferred()
			return
		elif a.begins_with("--tool="):
			# 개발 도구 스크립트 실행 (Game 같은 autoload 가 필요한 것): godot --headless -- --tool=res://tools/x.gd [인자…]
			# 스크립트는 extends RefCounted 에 func run(args: Array) 하나. 끝나면 게임을 닫음
			var tool_args: Array = Array(OS.get_cmdline_user_args()).filter(func(x): return not str(x).begins_with("--tool="))
			(load(a.substr(7)).new()).run(tool_args)
			get_tree().quit()
			return
	if shots_dir != "":
		payslip_anim = false
		# SHOT_LANG=en 처럼 주면 그 언어로 찍음 (저장된 설정은 건드리지 않음). 화면에 한글이 남은 곳은 LEAK 줄로 알려 줌
		if OS.get_environment("SHOT_LANG") != "":
			Lang.force = OS.get_environment("SHOT_LANG")
			Lang.apply()
			theme = UI.theme()
		_shots.call_deferred()
		return
	_title(true)


func _process(_delta: float) -> void:
	if _shot_clock > 0.0 and cur != null and is_instance_valid(cur) and cur.get_script() == WorkScreen:
		cur.time_left = _shot_clock


func _show(c: Control) -> Control:
	if cur:
		cur.queue_free()
	Sfx.stop_loops()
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

## intro = true 면 게임을 켰을 때의 인트로 (2026-12-13 사용자: 트레일러 4~10초 연출을 실제 게임에도):
## 검은 화면에 오프닝 마지막 문장 → 밝은 화면에서 도트가 모여 로고 → 느낌표 → 빛줄기 → 로고가 올라가고 메뉴가 아래에서 올라옴.
## 클릭·아무 키로 바로 건너뜀. 게임 도중 타이틀로 돌아올 때는 인트로 없이 바로 메뉴.
func _title(intro := false) -> void:
	Game.end_nosave()      # 저장하지 않는 출근 모드에서 돌아왔으면 그 판의 도감·엔딩 기록을 버림
	var c := _screen()
	if not intro:
		Sfx.music("title")
	# 로고와 한글 제목은 한 묶음(head)으로 움직임
	var head := Control.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(head)
	var logo: Control = TitleLogo.new()
	UI.place(logo, Vector2(260, 40), Vector2(760, 257))
	head.add_child(logo)
	var kr := UI.label(head, "금속을 조심해!", 26, UI.INK, UI.bold())
	kr.position = Vector2(560, 300)
	if Lang.cur() != Lang.DEFAULT:      # 번역한 제목은 길이가 제각각이라 가운데로 맞춤
		kr.position = Vector2(0, 300)
		kr.size = Vector2(1280, 34)
		kr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 히든 칭호: 도감을 전부 채우면 (2026-12-11 사용자)
	var tl: Label = null
	if Game.dex_complete():
		tl = UI.label(c, "칭호 · %s" % DB.DEX_TITLE, 14, UI.TEAL_D, UI.bold())
		tl.position = Vector2(0, 330)
		tl.size = Vector2(1280, 18)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var v := UI.vbox(c, TITLE_GAP)
	v.position = Vector2(470, 352)
	v.custom_minimum_size = Vector2(340, 0)
	var career_txt := "출근 모드"
	if Game.has_career():
		var d = SaveFile.peek(Game.CAREER_PATH)
		if d is Dictionary:
			career_txt = "출근 모드  ·  %d일차 이어하기" % int(d.get("day", 1))
	var b1 := UI.button(v, career_txt, "primary", 22)
	b1.custom_minimum_size = Vector2(340, 54)
	b1.pressed.connect(func(): _go(_start_career))      # 모드로 들어갈 때는 도트 톱니 전환
	# 저장이 있을 때만: 이어하기 바로 아래 작은 버튼 (2026-12-10 사용자: 오른쪽 아래에선 면책 글과 겹침)
	# 운영자 모드에서는 그 옆에 "저장 없이 출근" (2026-12-13 사용자: 저장 데이터를 건드리지 않는 출근 모드)
	var sub_row := UI.hbox(v, 8)
	var sub_n := (1 if Game.has_career() else 0) + (1 if Game.operator else 0)
	var sub_w := 340.0 if sub_n <= 1 else 166.0
	if Game.has_career():
		var nb := UI.button(sub_row, "출근 모드 처음부터", "plain", 13)
		nb.custom_minimum_size = Vector2(sub_w, 28)
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.pressed.connect(func(): _confirm("저장된 출근 기록을 지우고 1일차부터 시작할까요?", func():
			Game.delete_career()
			_go(_start_career)))
	if Game.operator:
		var pb := UI.button(sub_row, "저장 없이 출근", "plain", 13)
		pb.custom_minimum_size = Vector2(sub_w, 28)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.tooltip_text = "운영자용: 1일차부터, 아무것도 저장하지 않음. 지금 저장은 그대로"
		pb.pressed.connect(func(): _go(_start_career_nosave))
	if sub_n == 0:
		sub_row.queue_free()
	var b2 := UI.button(v, "방사선사 모드", "plain", 22)
	b2.custom_minimum_size = Vector2(340, 54)
	b2.pressed.connect(func(): _go(_start_radio))
	if Game.operator:
		# 운영자 모드 (2026-12-13 사용자): 방사선사 모드 아래 체크 상자. 켜면 특수 캐릭터(101번~)만 나옴
		var ck := UI.checkbox(null, "특수 캐릭터만 등장", 15)
		ck.button_pressed = Game.special_only
		ck.tooltip_text = "운영자용: 방사선사 모드에 특수 캐릭터만 나옵니다. 이 판은 도감·랭킹·해금 기록에 남지 않습니다. 게임을 끄면 꺼집니다"
		ck.toggled.connect(func(on: bool):
			Game.special_only = on
			Sfx.play("tick", 1.2))
		var ckc := CenterContainer.new()
		ckc.add_child(ck)
		v.add_child(ckc)
		c.set_meta("special_only_box", ck)
	var b3 := UI.button(v, "랭킹", "plain", 20)
	b3.custom_minimum_size = Vector2(340, 46)
	b3.pressed.connect(_ranking)
	# 아래 줄: 엔딩 기록 · 도감 · 크레딧 · 설정 · 종료 (2026-12-11: 전체 화면 버튼은 설정 창 안으로)
	var row := UI.hbox(v, 5)
	var small := [["엔딩 기록", 82, "plain"], ["도감", 56, "plain"], ["크레딧", 66, "plain"], ["설정", 56, "plain"], ["종료", 56, "danger"]]
	var acts := [_album, _dex.bind(0, 0), _credits.bind(""), func(): _open_settings(c), func(): get_tree().quit()]
	for i in small.size():
		var sb := UI.button(row, small[i][0], small[i][2], 14)
		sb.custom_minimum_size = Vector2(small[i][1], 38)
		if Lang.cur() != Lang.DEFAULT:      # 번역한 글로 메뉴가 넓어지면 아래 줄도 같은 폭으로
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.pressed.connect(acts[i])
	var disc := UI.label(c, DB.DISCLAIMER, 13, UI.MUTED, UI.small())
	disc.position = Vector2(140, 664)
	disc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	disc.custom_minimum_size = Vector2(1000, 0)
	disc.size = Vector2(1000, 40)
	if Lang.cur() == Lang.DEFAULT:
		# 한글은 낱말 가운데서도 줄이 바뀌어 끝이 "따르세 / 요." 로 끊겼음 (2026-12-28): 한국어일 때는 마지막 문장 앞에서 줄을 바꾸고 폭을 조금 넓힘.
		# 번역 열쇠인 DB.DISCLAIMER 는 그대로 두고 보이는 글만 바꿈
		var cut := DB.DISCLAIMER.rfind(". ", DB.DISCLAIMER.length() - 3)
		if cut > 0:
			disc.text = DB.DISCLAIMER.substr(0, cut + 1) + "\n" + DB.DISCLAIMER.substr(cut + 2)
			disc.position.x = 80
			disc.custom_minimum_size.x = 1120
			disc.size.x = 1120
	disc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ver := UI.label(c, "v" + Ranking.VERSION, 12, UI.MUTED, UI.small())
	ver.position = Vector2(16, 696)
	_title_center(logo, kr, tl, v)
	if intro:
		_title_intro(c, head, logo, kr, v, [disc, ver, tl])


# 타이틀 버튼 사이 간격 (2026-12-18 사용자: 일반·운영자 모드 모두 조금 좁게. 이전 12)
const TITLE_GAP := 7
# 로고~메뉴 한 덩어리가 들어갈 칸: 위 끝 ~ 면책 글 위 여백까지 (면책 글은 664 부터, 34px 띄움)
const TITLE_AREA_TOP := 0.0
const TITLE_AREA_BOTTOM := 630.0


## 로고·한글 제목·(칭호)·메뉴를 한 덩어리로 보고 화면 세로 가운데에 놓음 (면책 글과는 늘 띄움)
## (2026-12-18 사용자: 일반 화면은 로고·버튼이 위로 치우침, 운영자 화면은 버튼이 면책 글에 너무 붙음)
func _title_center(logo: Control, kr: Label, tl: Label, v: Control) -> void:
	var menu_h: float = v.get_combined_minimum_size().y
	var logo_h: float = logo.size.y
	var kr_gap := 3.0            # 로고 아래 ~ 한글 제목
	var kr_h := 30.0
	var tl_h := 22.0 if tl != null else 0.0
	var menu_gap := 18.0         # 한글 제목(또는 칭호) ~ 첫 버튼
	var total := logo_h + kr_gap + kr_h + tl_h + menu_gap + menu_h
	# 화면(720) 세로 가운데가 기준. 메뉴가 길어 면책 글에 닿을 것 같으면(운영자 모드) 그만큼만 위로
	var top := floorf(maxf(TITLE_AREA_TOP + 8.0, minf((720.0 - total) * 0.5, TITLE_AREA_BOTTOM - total)))
	logo.position.y = top
	kr.position.y = top + logo_h + kr_gap
	var y := top + logo_h + kr_gap + kr_h
	if tl != null:
		tl.position.y = y + 2.0
		y += tl_h
	v.position.y = y + menu_gap
	# 번역한 글이 길어 메뉴가 넓어져도 가로 가운데 (한국어는 340 그대로라 470)
	v.position.x = floorf((1280.0 - maxf(340.0, v.get_combined_minimum_size().x)) * 0.5)


const INTRO_LINE := "이건 내가 제대로 인정받는 방사선사가 되기까지의 이야기이다."      # 오프닝 마지막 문장 (확정 문장, 트레일러 표기대로)
# 맨 처음 어두운 화면에 뜨는 안내문 (2026-12-13 사용자 문구, 약 2초). 이 동안은 건너뛸 수 없음
const INTRO_NOTICE := "이 게임은 의료 교육 목적이 아닌,\nMRI 기계의 위험성과 정보를 전달하기 위해 제작되었습니다.\n\n실제 검사와는 차이가 있을 수 있으며,\n어린이나 심약자가 보면 깜짝 놀랄 연출이 다수 포함되어 있습니다.\n\n재미있게 즐겨 주세요."
const INTRO_NOTICE_IN := 0.3
const INTRO_NOTICE_SEC := 3.5       # 2026-12-14 사용자: 2초 → 3.5초
const INTRO_NOTICE_OUT := 0.3
const INTRO_NOTICE_GAP := 0.2
const INTRO_HEAD_DROP := 168.0      # 인트로 동안 로고가 화면 가운데쯤에 있도록 내려 두는 높이
const INTRO_MENU_DROP := 400.0      # 메뉴가 올라오기 전에 숨어 있는 깊이


## 타이틀 인트로 재생. 끝나거나 건너뛰면 평소 타이틀과 똑같은 상태가 됨.
func _title_intro(c: Control, head: Control, logo: Control, kr: Label, menu: Control, fades: Array) -> void:
	Sfx.music("")
	Sfx.loop("mri_hum", true, -4.0)      # 검은 화면에 깔리는 낮은 MRI 소리. 로고가 나오며 끊기고 음악이 시작
	head.position.y = INTRO_HEAD_DROP - (logo.position.y - 40.0)     # 로고가 어디 놓였든 인트로 중엔 같은 자리(예전 기준 위 40)
	kr.modulate.a = 0.0
	menu.position.y += INTRO_MENU_DROP
	menu.modulate.a = 0.0
	for f in fades:
		if f:
			f.modulate.a = 0.0
	# 검은 화면 + 한 어절씩 찍히는 자막
	var black := ColorRect.new()
	black.color = Color("#0b0f12")
	UI.full(black)
	c.add_child(black)
	var notice := UI.label(black, INTRO_NOTICE, 22, Color("#f4f7f7"))
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.add_theme_constant_override("line_spacing", 10)
	notice.position = Vector2(0, 0)
	notice.size = Vector2(1280, 720)
	notice.modulate.a = 0.0
	var intro_line := Lang.t(INTRO_LINE)
	var words := intro_line.split(" ")
	if words.size() < 4:      # 띄어쓰기가 없는 언어(일본어·중국어·태국어)는 몇 글자씩 끊어서 찍음
		words = PackedStringArray()
		for i in range(0, intro_line.length(), 3):
			words.append(intro_line.substr(i, 3))
	var glue := " " if intro_line.contains(" ") and words.size() == intro_line.split(" ").size() else ""
	var line := UI.label(black, "", 24, Color("#f4f7f7"))
	line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	line.position = Vector2((1280.0 - UI.font().get_string_size(intro_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x) * 0.5, 640)
	# 맨 위에서 클릭을 받아 건너뛰게 하는 투명한 판
	var catcher := Control.new()
	UI.full(catcher)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	c.add_child(catcher)
	# 건너뛰기 표시: 다른 화면과 같은 자리(오른쪽 아래). 안내문이 지나가 건너뛸 수 있게 된 뒤부터 보임
	var skip := SkipHint.add_to(c)
	c.set_meta("skip_hint", skip)
	var menu_y := menu.position.y - INTRO_MENU_DROP
	var tw := c.create_tween()
	var done := [false]
	var locked := [true]      # 안내문이 떠 있는 동안은 눌러도 넘어가지 않음
	var end := func():
		if done[0] or locked[0]:
			return
		done[0] = true
		tw.kill()
		black.queue_free()
		catcher.queue_free()
		skip.queue_free()
		Sfx.loop("mri_hum", false)
		c.remove_meta("skip_intro")
		logo.finish()
		head.position.y = 0.0
		kr.modulate.a = 1.0
		menu.position.y = menu_y
		menu.modulate.a = 1.0
		for f in fades:
			if f:
				f.modulate.a = 1.0
		Sfx.music("title")
	c.set_meta("skip_intro", end)
	skip.skip_pressed.connect(end)
	catcher.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			end.call())
	var shown := [0]
	var type_words := func(x: float):
		var n := mini(words.size(), int(x))
		if n != shown[0]:
			shown[0] = n
			line.text = glue.join(words.slice(0, n))
			Sfx.play("tick", 1.5, -13.0)
	tw.tween_interval(0.2)
	tw.tween_property(notice, "modulate:a", 1.0, INTRO_NOTICE_IN)
	tw.tween_interval(INTRO_NOTICE_SEC)
	tw.tween_property(notice, "modulate:a", 0.0, INTRO_NOTICE_OUT)
	tw.tween_interval(INTRO_NOTICE_GAP)
	tw.tween_callback(func():
		locked[0] = false
		skip.show_skip(true))
	tw.tween_interval(0.25)
	tw.tween_method(type_words, 0.0, float(words.size()) + 0.99, 1.35)
	tw.tween_interval(0.9)
	# 밝은 화면으로 뚝 바뀌며 도트가 모여 로고가 됨
	tw.tween_callback(func():
		black.visible = false
		Sfx.loop("mri_hum", false)
		Sfx.music("title")
		logo.play())
	tw.tween_interval(1.9)
	tw.tween_property(kr, "modulate:a", 1.0, 0.18)
	tw.tween_interval(TitleLogo.T_END - 1.9 - 0.18 + 0.15)
	# 로고가 위로 올라가고 메뉴가 아래에서 올라옴
	tw.tween_property(head, "position:y", 0.0, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(menu, "position:y", menu_y, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.08)
	tw.parallel().tween_property(menu, "modulate:a", 1.0, 0.3).set_delay(0.08)
	for f in fades:
		if f:
			tw.parallel().tween_property(f, "modulate:a", 1.0, 0.4).set_delay(0.45)
	tw.tween_callback(end)


## 안내문이 나오는 시간 (인트로 맨 앞)
func _intro_notice_sec() -> float:
	return 0.2 + INTRO_NOTICE_IN + INTRO_NOTICE_SEC + INTRO_NOTICE_OUT + INTRO_NOTICE_GAP


## 도트 톱니 전환을 거쳐 다음 화면으로 (2026-12-13 사용자: 모드를 눌렀을 때 넘어가는 연출을 더 고급스럽게)
func _go(then: Callable) -> void:
	if wipe == null:
		wipe = Wipe.new()
		add_child(wipe)
	wipe.run(then)


func _open_settings(c: Control, tab := 0) -> void:
	var sp: Control = SettingsPanel.new()
	c.add_child(sp)
	sp.open(tab)
	# 언어를 바꾸면 글꼴과 글이 통째로 바뀜: 타이틀을 새로 그리고 설정 창을 언어 탭으로 다시 엶
	sp.lang_changed.connect(func():
		(func():
			theme = UI.theme()
			_title()
			_open_settings(cur, SettingsPanel.TAB_LANG)).call_deferred())
	var cb0 := UI.cb
	var op0 := Game.operator
	var redraw := [false]
	sp.records_reset.connect(func(): redraw[0] = true)
	sp.closed.connect(func():
		sp.queue_free()
		# 색약 모드를 바꿨거나, 운영자 모드가 켜졌거나, 기록을 지웠으면 타이틀을 다시 그림
		if UI.cb != cb0 or Game.operator != op0 or redraw[0]:
			_title())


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
		_story(DB.OPENING, "", true, func(): _maybe_tutorial())
	else:
		_story(DB.OPENING, "", false, func():
			Game.profile["opening_seen"] = true
			Game.save_profile()
			_maybe_tutorial())


## 출근 모드를 처음 시작할 때 한 번만: 1분짜리 간이 튜토리얼을 해 볼지 물어봄 (2026-12-14 사용자).
## 수락하면 1일차 수준 환자로 1분 연습(돈·기록은 남지 않음) 뒤 1일차 브리핑으로, 거절하면 바로 브리핑으로.
func _maybe_tutorial() -> void:
	if bool(Game.profile.get("tutorial_asked", false)) or Game.nosave:
		_begin_day()
		return
	Game.profile["tutorial_asked"] = true
	Game.save_profile()
	var c := _screen()
	Sfx.music("title")
	var box := UI.panel(c, Rect2(310, 170, 660, 380))
	var t := UI.label(box, "첫 출근 전에 연습해 볼까요?", 30, UI.INK, UI.bold())
	t.position = Vector2(40, 34)
	UI.fit_label(t, 580.0, 16)
	var l := UI.label(box, "1분짜리 간이 튜토리얼입니다.\n1일차 수준의 환자로 환복 → 금속 빼기 → 촬영을 직접 해 봅니다.\n연습이라 돈도 패널티도 기록에 남지 않습니다.", 19)
	l.position = Vector2(42, 100)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(580, 0)
	l.size = Vector2(580, 130)
	UI.fit_wrapped(l, 580.0, 130.0, 12)
	var yes := UI.button(box, "튜토리얼 하기 (1분)", "primary", 21)
	UI.place(yes, Vector2(60, 280), Vector2(280, 58))
	yes.name = "TutorialYes"
	yes.pressed.connect(_tutorial)
	var no := UI.button(box, "바로 출근", "plain", 21)
	UI.place(no, Vector2(370, 280), Vector2(230, 58))
	no.name = "TutorialNo"
	no.pressed.connect(func(): _begin_day())


## 간이 튜토리얼: 격리된 판(Game.begin_tutorial)에서 근무 화면을 1분. 끝나면 원래 판으로 되돌리고 1일차 브리핑으로
func _tutorial() -> void:
	Game.begin_tutorial()
	var w: Control = WorkScreen.new()
	_show(w)
	var done := func():
		Game.end_tutorial()
		_tutorial_done()
	w.day_over.connect(done)
	w.stopped.connect(func(_kind): done.call())
	w.quit_to_title.connect(func():
		Game.end_tutorial()
		_title())
	w.begin_tutorial()


func _tutorial_done() -> void:
	var c := _screen()
	Sfx.music("title")
	var box := UI.panel(c, Rect2(340, 210, 600, 300))
	var t := UI.label(box, "연습 끝!", 30, UI.INK, UI.bold())
	t.position = Vector2(40, 34)
	var l := UI.label(box, "순서만 기억하세요.\n① 환복 먼저  ② 금속 빼기  ③ 촬영\n이제 진짜 첫 출근입니다. 여기서부터는 월급이 걸려 있어요.", 19)
	l.position = Vector2(42, 96)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(520, 0)
	l.size = Vector2(520, 110)
	var ok := UI.button(box, "출근하기", "primary", 21)
	UI.place(ok, Vector2(380, 222), Vector2(180, 54))
	ok.name = "TutorialDone"
	ok.pressed.connect(func(): _begin_day())


## 저장하지 않는 출근 모드 (운영자용): 1일차부터, 저장 파일·도감·엔딩 기록은 그대로 둠. 오프닝은 건너뜀
func _start_career_nosave() -> void:
	Game.new_career_nosave()
	_begin_day()


func _resume() -> void:
	var s: Dictionary = Game.s
	if s.get("day_done", false):
		_payslip()
	elif s.get("started_day", false) and float(s.get("time_left", 0.0)) > 0.0:
		_work(false)
	else:
		_weekend_then_begin()


## 주말: 플레이 없이 날마다 한 줄 자막 (2026-12-11 사용자). Space·클릭으로 넘기고, 가만히 있어도 3.5초 뒤 넘어감
func _weekend_then_begin() -> void:
	var off: Array = Game.s.get("weekend", [])
	if off.is_empty():
		_begin_day()
		return
	_weekend_card(off, 0)


func _weekend_card(off: Array, i: int) -> void:
	if i >= off.size():
		Game.s["weekend"] = []
		Game.save_career()
		_begin_day()
		return
	var day := int(off[i])
	var wd := DB.weekday(day)
	var c := Control.new()
	_show(c)
	Sfx.music("")
	var bg := ColorRect.new()
	bg.color = Color("#0b0f12")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(bg)
	c.add_child(bg)
	# 달력 날짜도 같이 (2026-12-20 사용자: 2027년 2월, N일차 = 2월 N일). 숫자 날짜라 번역이 필요 없음
	var top := UI.label(c, Lang.t("%d일차 · %s요일" % [day, wd]) + "   ·   " + DB.date_dots(day), 18, Color("#9aa8ad"), UI.small())
	top.position = Vector2(0, 250)
	top.size = Vector2(1280, 24)
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pool: Array = DB.WEEKEND_LINES.get(wd, DB.WEEKEND_LINES["토"]).duplicate()
	if wd == "일":
		# 토요일은 쉬는 이야기, 일요일은 월요일 걱정 (2026-12-20 주 5일 근무로 주말 이틀이 돌아옴)
		if int(Game.s.get("discipline", 0)) >= 5:
			pool += DB.WEEKEND_LINES["worry"]
		if int(Game.s.get("total", 0)) < DB.rent(day + 1) * 2:
			pool += DB.WEEKEND_LINES["broke"]
	var sub := UI.label(c, str(pool[randi() % pool.size()]), 26, Color("#f4f7f7"))
	sub.position = Vector2(0, 330)
	sub.size = Vector2(1280, 40)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate.a = 0.0
	c.create_tween().tween_property(sub, "modulate:a", 1.0, 0.5)
	# 첫 주말 자막 아래에 이번 주 근무 한 줄 요약 (2026-12-11 사용자)
	var ws: Dictionary = Game.s.get("week_sum", {})
	if i == 0 and not ws.is_empty():
		var miss := int(ws.get("miss", 0))
		var sum := UI.label(c, "이번 주 환자 %d명, %s" % [int(ws.get("n", 0)), ("실수 %d번" % miss) if miss > 0 else "실수 없음"], 16, Color("#7fd6cf"), UI.small())
		sum.position = Vector2(0, 392)
		sum.size = Vector2(1280, 24)
		sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sum.modulate.a = 0.0
		var stw := c.create_tween()
		stw.tween_interval(0.5)
		stw.tween_property(sum, "modulate:a", 1.0, 0.5)
	SkipHint.add_to(c).show_next(true)
	var done := [false]
	var cid := c.get_instance_id()   # 넘긴 뒤 c 가 지워져도 타이머가 안전하게 비교하도록 id 로
	var go := func():
		if done[0] or not is_instance_valid(cur) or cur.get_instance_id() != cid:
			return
		done[0] = true
		_weekend_card(off, i + 1)
	c.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			go.call())
	c.set_meta("advance", go)
	get_tree().create_timer(3.5).timeout.connect(go)


func _unhandled_input(event: InputEvent) -> void:
	# 타이틀 인트로: 아무 키로 건너뜀
	if cur and cur.has_meta("skip_intro") and event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		(cur.get_meta("skip_intro") as Callable).call()
		return
	# 주말 자막: Space·Enter 로 넘김
	if cur and cur.has_meta("advance") and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		(cur.get_meta("advance") as Callable).call()


func _begin_day() -> void:
	var day := int(Game.s["day"])
	if Game.mode == "career" and DB.BRIEFINGS.has(day):
		_briefing(day)
	elif Game.mode == "radio" and not bool(Game.profile.get("radio_guide_seen", false)):
		# 화면에 조작 안내를 띄우지 않는 대신, 방사선사 모드 첫 판에 한 번 안내 (2026-12-06 사용자)
		_briefing(0)
	else:
		_work(true)


func _briefing(day: int) -> void:
	var b: Dictionary = DB.BRIEFINGS[day] if day > 0 else DB.RADIO_GUIDE
	var c := _screen()
	Sfx.music("title")
	var box := UI.panel(c, Rect2(160, 60, 960, 600))
	var d := UI.label(box, (Lang.t("%d일차 (%s) 아침 브리핑" % [day, DB.weekday(day)]) + "   ·   " + DB.date_dots(day)) if day > 0 else "방사선사 모드 안내", 16, UI.MUTED, UI.small())
	d.position = Vector2(40, 30)
	var t := UI.label(box, b["title"], 34, UI.INK, UI.bold())
	t.position = Vector2(40, 54)
	var who := UI.label(box, b["who"], 18, UI.TEAL_D, UI.bold())
	who.position = Vector2(40, 118)
	var line := UI.label(box, "\"%s\"" % Lang.t(str(b["line"])), 20)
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
	Sfx.play("briefing", 1.0, -3.0)      # 2026-12-15 사용자: 브리핑 말소리(띠로로로로록) 대신 출입증 찍는 소리 (Sfx.FILE_SFX)
	var ok := UI.button(box, "확인", "primary", 22)
	UI.place(ok, Vector2(780, 520), Vector2(140, 52))
	ok.pressed.connect(func():
		if day == 0:
			Game.profile["radio_guide_seen"] = true
			Game.save_profile()
			_work(true)
			return
		var st := DB.stage_of(day)
		var has_new := false
		var dated_new := false      # 날짜 이벤트 쪽이 오늘 열림 (16일차 장비 점검, 17일차 기다리다 지친 환자): 그 쪽만 NEW
		for page in DB.MANUAL:
			if page.has("day"):
				dated_new = dated_new or int(page["day"]) == day
			elif int(page["stage"]) == st:
				has_new = true
		if has_new or dated_new:
			var m := ManualScreen.new()
			c.add_child(m)
			m.open(st, -1 if dated_new else st, day)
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


## 급여명세서 줄이 차례로 찍히는 연출. 자동 화면 점검(--shots)·자체 점검 중에는 끔 (찍는 순간 줄이 비어 보이지 않게)
const PAYSLIP_ROW_FIRST := 0.18
const PAYSLIP_ROW_GAP := 0.07
var payslip_anim := true

func _payslip(quiet := false) -> void:
	var s: Dictionary = Game.s
	var c := _screen()
	Sfx.music("title")
	var box := UI.panel(c, Rect2(300, 30, 680, 660), Color.WHITE)
	var t := UI.label(box, "급여명세서" if Game.mode == "career" else "일일 결산", 30, UI.INK, UI.bold())
	t.position = Vector2(40, 26)
	var d := UI.label(box, (Lang.t("%d일차 (%s)   ·   출근 모드%s" % [int(s["day"]), DB.weekday(int(s["day"])), " (저장 안 함)" if Game.nosave else ""]) + "   ·   " + DB.date_dots(int(s["day"]))) if Game.mode == "career" else ("%d일차   ·   방사선사 모드%s" % [int(s["day"]), " (저장 안 함)" if Game.nosave else ""]), 16, UI.MUTED, UI.small())
	d.position = Vector2(42, 72)
	var rent := int(s.get("day_rent", 0))
	var fee := int(s.get("day_fee", 0))
	var rows := [
		["오늘 수당", "+" + Game.won(int(s["day_income"]))],
		["오늘 차감", "-" + Game.won(int(s["day_deduct"]))],
	]
	# 콤보 보너스 (2026-12-11 사용자, 12-13 강화): 실수 없이 연속 5·10·13명째, 15명째부터는 매번
	var bonus := int(s.get("day_bonus", 0))
	if bonus > 0:
		rows.append(["콤보 보너스 (%d회)" % int(s.get("day_combo_n", 0)), "+" + Game.won(bonus)])
	# 일급 받자마자 빠지는 돈 (2026-12-10 사용자)
	if Game.mode == "career":
		rows.append(["숙소 임대료", ("-" + Game.won(rent)) if rent > 0 or int(s.get("skip_day", 0)) != int(s["day"]) else "0원 (하루 스킵)"])
	elif fee > 0:
		rows.append(["보수교육비", "-" + Game.won(fee)])
	rows.append_array([
		["오늘 합계", Game.won(int(s["day_income"]) + bonus - int(s["day_deduct"]) - rent - fee)],
		# 수습 기간(처음 3근무일)에 마이너스면 해고 대신 봐준다는 것을 알려 줌
		# (2026-12-14 테스터: 긴 이름이 금액과 겹침 → 설명은 금액 뒤 작은 글씨로)
		["누적 소득", Game.won(int(s["total"])), "수습 기간이라 봐줌" if Game.mode == "career" and int(s["total"]) < 0 and DB.trainee(int(s["day"])) else ""],
		["패널티", "%d회" % int(s["penalties"])],
		["징계", ("%d / 10" % int(s["discipline"])) if Game.mode == "career" else ("%d / 1" % int(s["discipline"]))],
	])
	if Game.mode == "career" and int(s["day"]) < Game.LAST_DAY:
		# 다음 근무일 임대료. 주말을 건너면 "월요일 임대료" (주말엔 안 빠짐)
		var nd := DB.workday_on_or_after(int(s["day"]) + 1)
		rows.append(["내일 임대료" if nd == int(s["day"]) + 1 else "%s요일 임대료" % DB.weekday(nd), "-" + Game.won(DB.rent(nd)), "" if nd == int(s["day"]) + 1 else "쉬는 주말은 없음"])
	if Game.mode == "radio":
		rows.append(["불필요 이관", "%d / 3" % int(s["unneeded"])])
		if not bool(s.get("broke", false)):
			var next_fee := (int(s["day"]) / DB.EDU_EVERY + 1) * DB.EDU_EVERY
			rows.append(["다음 보수교육비", "%d일차  -%s" % [next_fee, Game.won(DB.EDU_FEE)]])
	var y := 108
	var step := 32 if rows.size() <= 8 else 28
	# 금액 칸은 가장 긴 이름 뒤에서 시작 (이름이 길어도 금액과 겹치지 않게)
	var rfs := 19 if step == 32 else 18
	var vx := 300.0
	for r in rows:
		vx = maxf(vx, 48.0 + UI.font().get_string_size(Lang.t(str(r[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, rfs).x + 24.0)
	# 줄이 위에서부터 차례로 찍히고, '오늘 합계'는 0에서 또르륵 올라감 (2026-12-28 다듬기). 보이는 것만 늦을 뿐 버튼은 처음부터 눌림.
	# 뇌물을 낸 뒤 다시 그릴 때(quiet)와 자동 화면 점검 중에는 바로 다 보임
	var anim := payslip_anim and not quiet
	var row_i := 0
	for r in rows:
		var k := UI.label(box, r[0], rfs, UI.MUTED)
		k.position = Vector2(48, y)
		var v := UI.label(box, r[1], rfs, UI.INK, UI.bold())
		v.position = Vector2(vx, y)
		var shown: Array = [k, v]
		if r.size() > 2 and str(r[2]) != "":
			var note := UI.label(box, str(r[2]), 14, UI.TEAL_D, UI.small())
			note.position = Vector2(vx + UI.bold().get_string_size(Lang.t(str(r[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, rfs).x + 14.0, y + 4)
			UI.fit_label(note, 680.0 - 28.0 - note.position.x, 10)
			shown.append(note)
		if anim:
			var at := PAYSLIP_ROW_FIRST + PAYSLIP_ROW_GAP * row_i
			for l in shown:
				(l as Label).modulate.a = 0.0
			var tw := box.create_tween()
			tw.tween_interval(at)
			tw.tween_callback(func():
				for l in shown:
					(l as Label).modulate.a = 1.0
				Sfx.play("tick", 1.0 + 0.04 * row_i, -8.0))
			if str(r[0]) == "오늘 합계":
				var sum := int(s["day_income"]) + bonus - int(s["day_deduct"]) - rent - fee
				tw.tween_method(func(x: float): v.text = Game.won(int(round(x / 100.0)) * 100), 0.0, float(sum), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				tw.tween_callback(func(): v.text = Game.won(sum))
		row_i += 1
		y += step
	if Game.mode == "career":
		# 출근 모드만 놓친 리스크 표시 (확정)
		var h := UI.label(box, "오늘 놓친 것", 18, UI.RED_D, UI.bold())
		h.position = Vector2(48, y + 10)
		# 오답 노트 (2026-12-11 사용자): 줄을 누르면 왜 위험한지 실제 MRI 안전 지식이 펼쳐짐
		var hh := UI.label(box, "줄을 누르면 오답 노트", 13, UI.MUTED, UI.small())
		hh.position = Vector2(maxf(170.0, 48.0 + h.get_minimum_size().x + 14.0), y + 15)      # 번역한 제목이 길면 그 뒤로
		var sc := ScrollContainer.new()
		sc.position = Vector2(48, y + 40)
		sc.size = Vector2(590, 556 - (y + 40))
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.add_child(sc)
		var list := UI.vbox(sc, 2)
		list.custom_minimum_size = Vector2(572, 0)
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
			var shown_parts := PackedStringArray()      # 조각마다 번역해서 이음 (오답 노트는 한국어 이름으로 찾으므로 parts 는 그대로)
			for x in parts:
				shown_parts.append(Lang.t(str(x)))
			_miss_row(list, "%s  ·  %s  (%s)" % [Lang.person(str(e["name"])), ", ".join(shown_parts), Lang.t(Game.won(int(e["delta"])))], parts)
		if not any:
			hh.visible = false
			UI.label(list, "없음. 깔끔한 하루였습니다.", 16, UI.TEAL_D)
	if not quiet:
		Sfx.play("pay_stamp")      # 급여명세서 도장 (2026-12-13 사용자 제공 효과음)
	var ending := Game.after_day_end() if Game.mode == "career" else ""
	# 원장 뇌물: 다음 출근 전, 돈을 내고 징계 1회 삭제. 하루 횟수는 DB.BRIBE_PER_DAY (2026-12-10 사용자)
	if Game.mode == "career" and ending == "":
		# 2026-12-14 테스터: "원장 뇌물" 버튼만으로는 무엇인지 모르겠음 → 버튼에는 하는 일(징계 1회 지우기)을,
		# 그 위에는 한 줄 설명과 지금 못 누르는 이유를 적음
		var used: bool = Game.bribe_limit_hit()
		var disc := int(s["discipline"])
		var why := "원장 뇌물: %s을 내면 징계 1회가 지워집니다 (지금 징계 %d/10, 10회면 감옥)" % [Game.won(DB.BRIBE_COST), disc]
		if disc <= 0:
			why = "원장 뇌물: 돈을 내고 징계를 지우는 버튼. 지금은 지울 징계가 없습니다"
		elif int(s["total"]) < DB.BRIBE_COST:
			why = "원장 뇌물: %s을 내면 징계 1회 삭제. 지금은 누적 소득이 모자랍니다 (징계 %d/10)" % [Game.won(DB.BRIBE_COST), disc]
		var bl := UI.label(box, why, 13, UI.MUTED, UI.small())
		bl.name = "BribeNote"
		bl.position = Vector2(40, 566)          # 창 왼쪽 여백에 맞춰 한 줄 (버튼 위에서 시작하면 창 밖으로 나감)
		UI.fit_label(bl, 600.0, 9)
		var bribe := UI.button(box, "뇌물 완료" if used else "징계 1회 지우기  -%s" % Game.won(DB.BRIBE_COST), "danger", 17)
		bribe.name = "BribeButton"
		UI.place(bribe, Vector2(182, 594), Vector2(276, 44))
		bribe.tooltip_text = "원장에게 %s을 건네고 징계 1회를 지웁니다. 돈만 있으면 몇 번이든 누를 수 있습니다." % Game.won(DB.BRIBE_COST)
		bribe.disabled = not Game.can_bribe()
		bribe.pressed.connect(func():
			if Game.bribe():
				Sfx.play("coin_down")
				_payslip(true))
	var btn_txt := "출근" if ending == "" else "근무 평가 보기"
	var broke: bool = Game.mode == "radio" and bool(s.get("broke", false))
	if Game.mode == "radio":
		btn_txt = "결과 보기" if broke else "다음 날"
	var ok := UI.button(box, btn_txt, "primary", 22)
	UI.place(ok, Vector2(480, 590), Vector2(160, 50))
	ok.pressed.connect(func():
		if ending != "":
			_ending(ending)
			return
		if broke:
			_result("broke")
			return
		var e2 := Game.on_clock_in()
		if e2 != "":
			_ending(e2)
		elif Game.mode == "radio":
			_work(true)
		else:
			_weekend_then_begin())
	var home := UI.button(box, "타이틀로", "plain", 16)
	UI.place(home, Vector2(40, 598), Vector2(120, 40))
	home.pressed.connect(func():
		if Game.mode == "radio":
			_result("broke" if broke else "quit")
		else:
			_title())


## 급여명세서 '오늘 놓친 것' 한 줄. 누르면 아래에 오답 노트(DB.why_for)가 펼쳐졌다 접힘
func _miss_row(list: Control, text: String, parts: Array) -> void:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.text = "▸ " + text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(570, 26)
	b.add_theme_font_size_override("font_size", 16)
	for st in ["normal", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", UI.box(Color(UI.TEAL, 0.12), Color(0, 0, 0, 0), 0))
	(b.get_theme_stylebox("hover") as StyleBoxFlat).set_content_margin_all(0)
	list.add_child(b)
	var note := UI.label(list, "", 14, UI.TEAL_D)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(548, 0)
	note.add_theme_stylebox_override("normal", UI.box(Color(UI.TEAL, 0.08), UI.TEAL_D, 1))
	note.visible = false
	var lines := []
	var seen := {}
	for nm in parts:
		var why := DB.why_for(str(nm))
		if why != "" and not seen.has(why):
			seen[why] = true
			lines.append("%s: %s" % [Lang.t(str(nm)), Lang.t(why)])
	note.text = "\n".join(lines)
	b.pressed.connect(func():
		if lines.is_empty():
			return
		note.visible = not note.visible
		b.text = ("▾ " if note.visible else "▸ ") + text
		Sfx.play("page"))


# ------------------------------------------------------------------ 도감 (2026-12-11 사용자: 만난 환자·찾은 금속 수집, 전부 모으면 히든 칭호)

const DEX_PER_PAGE := 27

## tab 0 = 환자, 1 = 금속
func _dex(tab := 0, page := 0) -> void:
	var c := _screen()
	Sfx.music("title")
	var box := UI.panel(c, Rect2(140, 24, 1000, 672), Color.WHITE)
	c.set_meta("dex_box", box)
	var t := UI.label(box, "도감", 30, UI.INK, UI.bold())
	t.position = Vector2(36, 20)
	var cnt: Array = Game.dex_counts()
	var done: bool = Game.dex_complete()
	var sub := UI.label(box, "환자 %d / %d (특수 %d / %d)   ·   금속 %d / %d   ·   히든 칭호: %s" % [cnt[0], cnt[1], cnt[4], cnt[5], cnt[2], cnt[3], DB.DEX_TITLE if done else "???"],
		15, UI.TEAL_D if done else UI.MUTED, UI.small())
	sub.position = Vector2(maxf(120.0, 36.0 + t.get_minimum_size().x + 14.0), 34)      # 번역한 제목이 길면 그 뒤로
	UI.fit_label(sub, 1000.0 - 36.0 - sub.position.x, 10)
	var tabs := UI.hbox(box, 8)
	tabs.position = Vector2(36, 68)
	for i in 2:
		var tb := UI.button(tabs, ["환자", "금속"][i], "plain", 17)
		tb.custom_minimum_size = Vector2(110, 38)
		if i == tab:
			tb.add_theme_stylebox_override("normal", UI.box(UI.TEAL, UI.INK, 2, 0))
			tb.add_theme_color_override("font_color", Color.WHITE)
		tb.pressed.connect(_dex.bind(i, 0))
	var back := UI.button(box, "돌아가기", "plain", 18)
	UI.place(back, Vector2(824, 612), Vector2(140, 44))
	back.pressed.connect(_title)
	if Game.operator:
		var opl := UI.label(box, "운영자 모드: 전부 열림", 13, UI.MUTED, UI.small())
		opl.position = Vector2(36, 628)
	if tab == 1:
		_dex_items(box)
		return
	var dc: Dictionary = Game.profile.get("dex_chars", {})
	var tags: Array = _dex_order()
	var pages := int(ceil(float(tags.size()) / DEX_PER_PAGE))
	page = clampi(page, 0, pages - 1)
	for k in DEX_PER_PAGE:
		var idx := page * DEX_PER_PAGE + k
		if idx >= tags.size():
			break
		var tag: String = str(tags[idx])
		var cell := Vector2(36 + (k % 9) * 104, 118 + (k / 9) * 162)
		_dex_cell(box, cell, tag, _dex_no(tag), int(dc.get(tag, 0)), Game.operator)
	var pl := UI.label(box, "%d / %d" % [page + 1, pages], 17, UI.INK, UI.bold())
	pl.position = Vector2(470, 622)
	pl.size = Vector2(60, 24)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var prev := UI.button(box, "◀", "plain", 18)
	UI.place(prev, Vector2(410, 612), Vector2(50, 44))
	prev.disabled = page <= 0
	prev.pressed.connect(_dex.bind(0, page - 1))
	var nxt := UI.button(box, "▶", "plain", 18)
	UI.place(nxt, Vector2(540, 612), Vector2(50, 44))
	nxt.disabled = page >= pages - 1
	nxt.pressed.connect(_dex.bind(0, page + 1))


## 도감 순서: 번호순(일반 1~100번, 특수 101번~). 특수 캐릭터는 칭호 조건에 안 들어감
## 2026-12-18 사용자 "도감에서 예외 캐릭터는 안나오게 해줘!" → 예외 캐릭터 1~4(곽키키·원장·곽소년·이상한 캐릭터)는 도감에 칸이 없음.
## 만난 기록(profile.dex_chars 의 ex_*·weird)은 예전처럼 계속 쌓이므로, 다시 보이게 하려면 여기에 DB.EXCEPTION_NO.keys() 를 덧붙이면 됨
## 2026-12-18 사용자 "이상한 캐릭터는 no.???로 항상 맨 끝에 존재하게" → 이상한 캐릭터만 맨 끝 칸(번호 "No.???")으로 늘 있음.
## 캐릭터가 더 늘어도 맨 끝. 칸이 열리는 조건은 다른 칸과 같음(만나야 얼굴이 보임), 칭호 조건 밖
func _dex_order() -> Array:
	var tags: Array = CharLib.tags().duplicate()
	tags.erase(CharLib.WEIRD_TAG)
	tags.sort_custom(func(a, b): return _dex_sort(str(a)) < _dex_sort(str(b)))
	tags.append(CharLib.WEIRD_TAG)
	return tags


## 도감 번호: 폴더 이름 맨 앞 숫자. 예외 캐릭터는 예외 번호 (이상한 캐릭터 칸에는 번호 대신 "No.???")
func _dex_no(tag: String) -> int:
	return int(DB.EXCEPTION_NO.get(tag, 0)) if DB.EXCEPTION_NO.has(tag) else int(tag.get_slice("_", 0))


## 도감 환자 탭 마지막 쪽 (스크린샷용: 특수 캐릭터 칸이 있는 쪽)
func _dex_last_page() -> int:
	return int(ceil(float(_dex_order().size()) / DEX_PER_PAGE)) - 1


func _dex_sort(tag: String) -> int:
	return 10000 + _dex_no(tag) if DB.EXCEPTION_NO.has(tag) else _dex_no(tag)


## 환자 한 칸: 얼굴 사진(일상복 정면에서 얼굴만), 이름, 만난 횟수. 아직 못 만났으면 검은 실루엣과 ???
## open_all = 운영자 모드 (2026-12-18 사용자: "운영자 모드에서는 도감 싹다 열리게"): 못 만난 칸도 얼굴·이름이 보이고 눌림. 만난 횟수 기록은 그대로
func _dex_cell(box: Control, pos: Vector2, tag: String, no: int, met_real: int, open_all := false) -> void:
	var met := maxi(met_real, 1) if open_all else met_real
	var cs: Dictionary = CharLib.get_set(CharLib.WEIRD_UNHOOD_TAG if tag == CharLib.WEIRD_TAG and Game.weird_friend() else tag)
	var frame := UI.panel(box, Rect2(pos, Vector2(96, 96)), Color("#eef3f4") if met > 0 else Color("#d9e0e2"), UI.INK, 0)
	frame.clip_contents = true
	var ex: Dictionary = DB.EXCEPTION_PEOPLE.get(tag, {})
	if not ex.is_empty() and ResourceLoader.exists(str(ex["front"])):
		# 예외 캐릭터 1~3: 크레딧·원장 그림에서 얼굴만
		var eat := AtlasTexture.new()
		eat.atlas = load(str(ex["front"]))
		eat.region = ex["face"]
		_dex_face(frame, eat, met)
	elif not cs.is_empty():
		var files: Dictionary = cs.get("files", {})
		var f := str(files.get("street_front", files.get("gown_front", "")))
		var path := str(cs["dir"]) + f
		if f != "" and ResourceLoader.exists(path):
			var tex: Texture2D = load(path)
			var l: Dictionary = cs["landmarks"]["front"]
			var top := float(l["top"][1])
			var chin := float(l.get("chin", l.get("neck", [0, top + 380.0]))[1])
			var side := (chin - top) * 1.2
			var cx := float(l.get("face", l["top"])[0])
			var at := AtlasTexture.new()
			at.atlas = tex
			var r := Rect2(cx - side * 0.5, top - side * 0.06, side, side)
			r.position.x = clampf(r.position.x, 0.0, maxf(0.0, tex.get_width() - side))
			r.position.y = maxf(0.0, r.position.y)
			at.region = r
			_dex_face(frame, at, met)
	var weird := tag == CharLib.WEIRD_TAG
	var nm := "???"
	if met > 0:
		nm = "???" if weird else str(ex.get("name", cs.get("name", "?")))
	var nl := UI.label(box, nm, 13, UI.INK if met > 0 else UI.MUTED, UI.bold())
	nl.position = pos + Vector2(-4, 100)
	nl.size = Vector2(104, 18)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nl.clip_text = true
	UI.fit_label(nl, 104.0)
	var info: String = DB.WEIRD_DEX_NO if weird else Lang.t(("예외 No.%03d" if DB.EXCEPTION_NO.has(tag) else "No.%03d") % no)
	if met_real > 0:
		info += "  ×%d" % met_real
	var il := UI.label(box, info, 11, UI.MUTED, UI.small())
	il.position = pos + Vector2(-4, 119)
	il.size = Vector2(104, 14)
	il.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if met > 0:
		# 만난 캐릭터 칸을 누르면 상세 보기 (2026-12-18 사용자: 전신 + 설명). 올려놓으면 청록 테두리
		var hit := Button.new()
		hit.focus_mode = Control.FOCUS_NONE
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var none := StyleBoxEmpty.new()
		for k in ["normal", "disabled", "focus"]:
			hit.add_theme_stylebox_override(k, none)
		var edge := UI.box(Color(0, 0, 0, 0), UI.TEAL_D, 3)
		hit.add_theme_stylebox_override("hover", edge)
		hit.add_theme_stylebox_override("pressed", UI.box(Color(UI.TEAL, 0.18), UI.TEAL_D, 3))
		UI.place(hit, pos, Vector2(96, 96))
		hit.pressed.connect(_dex_detail.bind(tag))
		box.add_child(hit)
		if not box.has_meta("cells"):
			box.set_meta("cells", {})
		(box.get_meta("cells") as Dictionary)[tag] = hit      # 점검용: 태그 -> 누르는 자리


## 도감 캐릭터 상세 보기: 도감 화면 위에 창을 띄움. 닫으면 보던 쪽 그대로
func _dex_detail(tag: String) -> Control:
	var dc: Dictionary = Game.profile.get("dex_chars", {})
	var met: Array = _dex_order().filter(func(t): return Game.operator or int(dc.get(t, 0)) > 0)
	var d: Control = DexDetail.new()
	cur.add_child(d)
	UI.full(d)
	d.open(met, maxi(0, met.find(tag)))
	d.closed.connect(func():
		Sfx.play("page")
		d.queue_free())
	cur.set_meta("dex_detail", d)
	return d


## 도감 얼굴 칸 그림 (못 만났으면 실루엣)
func _dex_face(frame: Control, tex: Texture2D, met: int) -> void:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.position = Vector2(4, 4)
	tr.size = Vector2(88, 88)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if met <= 0:
		# 실루엣: 얼굴·옷 무늬가 비치지 않게 한 가지 색으로 칠함 (2026-12-13 사용자: 더 어둡게)
		var sm := ShaderMaterial.new()
		sm.shader = _dex_sil_shader()
		tr.material = sm
	frame.add_child(tr)


var _dex_sil: Shader

func _dex_sil_shader() -> Shader:
	if _dex_sil == null:
		_dex_sil = Shader.new()
		_dex_sil.code = "shader_type canvas_item;\nvoid fragment() {\n\tCOLOR = vec4(0.035, 0.05, 0.06, step(0.5, texture(TEXTURE, UV).a));\n}\n"
	return _dex_sil


func _dex_items(box: Control) -> void:
	var di: Dictionary = Game.profile.get("dex_items", {})
	var items: Array = DB.dex_items()
	var per_col := int(ceil(items.size() / 3.0))
	for k in items.size():
		var id: String = items[k][0]
		var n_real := int(di.get(id, 0))
		var n := maxi(n_real, 1) if Game.operator else n_real      # 운영자 모드: 이름이 전부 보임 (횟수는 실제 기록)
		var x := 40 + (k / per_col) * 312
		var y := 120 + (k % per_col) * 25
		var l := UI.label(box, ("·  %s" % items[k][1]) if n > 0 else "·  ???", 15, UI.INK if n > 0 else UI.MUTED)
		l.position = Vector2(x, y)
		l.size = Vector2(250, 20)
		l.clip_text = true
		UI.fit_label(l, 250.0, 10)
		if n_real > 0:
			var nl := UI.label(box, "×%d" % n_real, 13, UI.TEAL_D, UI.small())
			nl.position = Vector2(x + 254, y + 2)


# ------------------------------------------------------------------ 방사선사 모드

func _start_radio() -> void:
	Game.new_radio()
	_work(true)


func _result(why: String) -> void:
	var s: Dictionary = Game.s
	var c := _screen()
	Sfx.music("title")
	var box := UI.panel(c, Rect2(340, 90, 600, 540), Color.WHITE)
	var t := UI.label(box, "근무 종료", 32, UI.INK, UI.bold())
	t.position = Vector2(40, 30)
	var reason := "스스로 퇴근했습니다."
	if why == "gameover":
		reason = "징계 1회 또는 불필요 이관 3회로 근무가 끝났습니다."
	elif why == "broke":
		reason = "보수교육비를 내고 나니 남은 돈이 없어 근무가 끝났습니다."
	var r := UI.label(box, reason, 17, UI.RED_D if why in ["gameover", "broke"] else UI.MUTED)
	r.position = Vector2(42, 82)
	var big := UI.label(box, Game.won(int(s["total"])), 44, UI.TEAL_D, UI.bold())
	big.position = Vector2(40, 130)
	var info := UI.label(box, "총 소득   ·   %d일 근무   ·   패널티 %d회" % [int(s["day"]), int(s["penalties"])], 17, UI.MUTED)
	info.position = Vector2(42, 196)
	if Game.nosave:
		# 운영자 판(특수 캐릭터만 등장): 랭킹에 올리지 않고, 도감·해금 기록도 타이틀로 가면 버림
		var note := UI.label(box, "운영자 판 (특수 캐릭터만 등장)\n랭킹·도감·해금 기록에 남지 않습니다.", 17, UI.MUTED)
		note.position = Vector2(42, 262)
		var back := UI.button(box, "타이틀로", "primary", 20)
		UI.place(back, Vector2(40, 460), Vector2(200, 46))
		back.pressed.connect(_title)
		Sfx.play("coin_down" if why == "gameover" else "badge")
		return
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
	Sfx.music("title")
	var box := UI.panel(c, Rect2(240, 40, 800, 640), Color.WHITE)
	var t := UI.label(box, "랭킹", 32, UI.INK, UI.bold())
	t.position = Vector2(40, 26)
	var sub := UI.label(box, "방사선사 모드 총 소득 기준  ·  %s  ·  온라인 랭킹은 준비 중" % Ranking.backend.label(), 15, UI.MUTED, UI.small())
	sub.position = Vector2(42, 74)
	UI.fit_label(sub, 716.0, 10)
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
	# 이야기마다 한 곡 (2026-12-15 사용자 제공 12곡). 첫 컷에서 시작해 컷이 바뀌어도 이어지고, 나갈 때 0.15초로 줄임
	Sfx.music(DB.story_bgm(cuts))
	sp.finished.connect(func():
		Sfx.music("", Sfx.STORY_EXIT_FADE)
		then.call())
	sp.play(cuts, title, can_skip, glasses)


func _ending(id: String) -> void:
	var e: Dictionary = DB.ENDINGS[id]
	var seen := Game.has_seen(id)
	var glasses := id in ["early2", "glasses_on"]
	# 해고 엔딩은 왜 해고됐는지 이번 판의 숫자로 알려 줌 (2026-12-14 테스터)
	_story(DB.ending_cuts(id, int(Game.s.get("total", 0)), true), "엔딩 · %s" % e["title"], seen, func():
		Game.mark_seen(id)
		if Game.mode == "career":
			Game.delete_career()
		# 2026-12-15 사용자: 엔딩 뒤에는 크레딧 창 없이, 게임을 켰을 때처럼 메인 화면으로 (인트로부터)
		_title(true), glasses)


var credit_dolls := []


func _credits(id: String) -> void:
	var c := _screen()
	# 도감 예외 캐릭터 1·3번 (크레딧의 두 사람)은 크레딧 화면을 보면 도감에 오름 (처음 한 번만 셈)
	for ex_tag in ["ex_kiki", "ex_sonyeon"]:
		if not Game.profile.get("dex_chars", {}).has(ex_tag):
			Game.dex_char(ex_tag)
	Sfx.music("title")
	# 세로형 작은 창 (2026-12-10 사용자: 창은 작게, 캐릭터 위·글 아래, 캐릭터와 글 사이 넉넉히)
	const W := 540.0
	var box := UI.panel(c, Rect2((1280.0 - W) * 0.5, 48, W, 624), Color.WHITE)
	# id 가 "" 이면 메인 화면의 크레딧 버튼에서 연 것
	var t := UI.label(box, DB.ENDINGS[id]["title"] if id != "" else "만든 사람들", 22, UI.INK, UI.bold())
	t.position = Vector2(0, 16)
	t.size = Vector2(W, 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var n := UI.label(box, "엔딩 %d / %d 달성" % [Game.profile["seen"].size(), DB.ENDING_ORDER.size()], 13, UI.TEAL_D)
	n.position = Vector2(0, 46)
	n.size = Vector2(W, 18)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if id == "dumbworld":
		n.text = "%s   ·   새로 열림: 출근 모드 책상 위 AI 글라스" % Lang.t(n.text)
	# 만든 사람: 캐릭터가 위, 글이 아래 (A/D 는 같이, 끌기·터치는 각자 돎)
	var dolls := []
	for i in DB.CREDIT_PEOPLE.size():
		var cp: Dictionary = DB.CREDIT_PEOPLE[i]
		var cx := W * (0.25 + 0.5 * i)
		var doll := preload("res://scripts/ui/credit_doll.gd").new()
		doll.setup(cp["front"], cp["back"])
		doll.position = Vector2(cx - 62, 78)
		doll.size = Vector2(124, 180)
		box.add_child(doll)
		dolls.append(doll)
		# 캐릭터 발밑 그림자에서 30px 넘게 띄움
		var role := UI.label(box, cp["role"], 12, UI.TEAL_D, UI.bold())
		role.position = Vector2(cx - 120, 290)
		role.size = Vector2(240, 16)
		role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var nm := UI.label(box, cp["name"], 18, UI.INK, UI.bold())
		nm.position = Vector2(cx - 120, 308)
		nm.size = Vector2(240, 24)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UI.fit_label(nm, 240.0, 11)
		var ds := UI.label(box, cp["desc"], 12, UI.MUTED, UI.small())
		ds.position = Vector2(cx - 116, 340)
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ds.custom_minimum_size = Vector2(232, 0)
		ds.size = Vector2(232, 96)
		UI.fit_wrapped(ds, 232.0, 104.0, 8)
	credit_dolls = dolls
	var sep := ColorRect.new()
	sep.color = Color(UI.INK, 0.12)
	sep.position = Vector2(28, 452)
	sep.size = Vector2(W - 56, 2)
	box.add_child(sep)
	# 근거 자료·폰트·면책 (작게)
	var src := []
	for line in DB.CREDITS:
		if line != "" and line != "금속을 조심해!" and line != "주요 근거":
			src.append(Lang.t(line))
	var sl := UI.label(box, "주요 근거  %s" % "  ·  ".join(src), 11, UI.INK, UI.small())
	sl.position = Vector2(28, 464)
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.custom_minimum_size = Vector2(W - 56, 0)
	sl.size = Vector2(W - 56, 60)
	UI.fit_wrapped(sl, W - 56.0, 70.0, 8)
	var disc := UI.label(box, DB.DISCLAIMER, 10, UI.MUTED, UI.small())
	disc.position = Vector2(28, 540)
	disc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	disc.custom_minimum_size = Vector2(360, 0)
	disc.size = Vector2(360, 60)
	UI.fit_wrapped(disc, 360.0, 62.0, 7)
	var ok := UI.button(box, "타이틀로" if id != "" else "돌아가기", "primary", 16)
	UI.place(ok, Vector2(W - 124, 568), Vector2(96, 36))
	ok.pressed.connect(_title)


func _album() -> void:
	var c := _screen()
	Sfx.music("title")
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
		b.pressed.connect(func(): _story(DB.ending_cuts(eid), "엔딩 · %s" % DB.ENDINGS[eid]["title"], true, _album, eid == "early2"))
	var back := UI.button(box, "돌아가기", "plain", 18)
	UI.place(back, Vector2(620, 580), Vector2(140, 44))
	back.pressed.connect(_title)


# ------------------------------------------------------------------ 자동 점검과 스크린샷

func _selftest() -> void:
	var ok := true
	if CharLib.tags().is_empty():
		print("캐릭터 세트가 없습니다")
		ok = false
	for tag in CharLib.tags():
		var cs := CharLib.get_set(tag)
		for sk in CharLib.SWAP_KEYS:
			if cs.has(sk):
				var fs := CharLib.get_set(str(cs[sk]))
				if fs.is_empty() or CharLib.outfit_image(fs, "gown", "back").get_size() != CharLib.outfit_image(cs, "gown", "back").get_size():
					print("바꿔 낄 그림 세트가 없거나 틀이 다름 ", tag, " ", sk)
					ok = false
		for o in ["body", "gown", "street"]:
			for v in ["front", "back"]:
				var im := CharLib.outfit_image(cs, o, v)
				if im == null or im.is_empty():
					print("그림 없음 ", tag, " ", o, " ", v)
					ok = false
	var n_items := 0
	var seen_chars := {}
	var year_rx := RegEx.new()
	year_rx.compile("(19|20)\\d\\d년")
	for day in [1, 3, 7, 13, 27, 31]:
		for i in 200:      # 캐릭터가 117명으로 늘어 150번으로는 가끔 한 명이 빠짐 (2026-12-21)
			var p := PatientGen.make(day * 777 + i, day, DB.stage_of(day))
			var cs := CharLib.set_for(p)
			if cs.is_empty():
				ok = false
				continue
			seen_chars[p["char"]] = true
			# 나이 규칙: 태어나기 전 연도, 나이에 안 맞는 물건·직업이 없어야 함
			var age: int = p["age"]
			for line in p["history"]:
				for m in year_rx.search_all(str(line)):
					if int(m.get_string().substr(0, 4)) < 2026 - age:
						print("태어나기 전 과거력 ", p["name"], " ", age, " ", line)
						ok = false
			for it in p["items"]:
				for d in DB.ITEMS:
					if d["id"] == it["id"] and age < int(d.get("min_age", 0)):
						print("나이에 안 맞는 물건 ", p["name"], " ", it["id"])
						ok = false
			# 특수 캐릭터(수인·로봇)는 사람 나이 규칙 밖: 전용 직업 그대로
			if age < 19 and not DB.is_special(str(p["char"])) and (p.get("job_metal", false) or not ("학생" in str(p["job"]) or p["job"] == "미취학")):
				print("나이에 안 맞는 직업 ", p["name"], " ", p["job"])
				ok = false
			if age < 19 and p.get("preg", "no") != "no":
				ok = false
			for it in p["items"]:
				n_items += 1
				if it.get("hidden", false):
					if int(p["age"]) < DB.DENTURE_MIN_AGE:
						ok = false
					continue
				if it["kind"] == "layered" and not DB.LAYERED_ENABLED:
					ok = false
				if it["kind"] == "item" and not CharLib.has_acc(cs, it["id"], it["anchor"]):
					print("액세서리 그림 없음 ", it["id"], " ", it["anchor"])
					ok = false
			# 일상복 그대로 촬영하면 무조건 전체 파괴
			var j := PatientGen.judge_scan(p)
			var want_kind := "robot" if p.get("robot", false) else ("alien" if p.get("zipper", false) else "whole")
			if j["ok"] or j["hits"][0]["destroy"] != want_kind:
				print("일상복 촬영 판정 오류 ", p["name"])
				ok = false
			PatientGen.reveal(p)        # 114번: 변신이 풀린 것으로 치고 나머지 판정을 봄 (변신한 채로는 일상복 촬영과 같음)
			p["changed"] = true
			for it in p["items"]:
				it["removed"] = true
			if p.get("zipper", false):
				# 112번: 거죽을 쓴 채로는 무엇을 해도 터짐 → 지퍼를 내려 벗긴 것으로 치고 나머지 판정을 봄
				if PatientGen.judge_scan(p)["ok"]:
					print("거죽을 쓴 채 촬영했는데 터지지 않음 ", p["name"])
					ok = false
				p["peeled"] = true
				p["alien"] = true
			if PatientGen.judge_scan(p)["ok"] == p["refer"]:
				print("환복·제거 뒤 촬영 판정이 이관 정답과 어긋남 ", p["name"])
				ok = false
	if n_items == 0:
		ok = false
	# 장비회사 콜: 대상 환자는 직원 답이 OK 면 촬영이 정답, 아니면 이관이 정답
	var n_vendor := 0
	for i in 600:
		var vp := PatientGen.make(9000 + i, DB.LAST_DAY, DB.MAX_STAGE)
		var v: Dictionary = vp["vendor"]
		if not v["need"]:
			continue
		n_vendor += 1
		# 불가 답이면 이관이 정답. 가능 답이면 장비 때문에 이관할 이유는 없음 (다른 사유로 이관일 수는 있음)
		var vendor_reason := false
		for rr in vp["reasons"]:
			if str(rr["why"]).begins_with("장비회사"):
				vendor_reason = true
		if (not v["ok"] and not vp["refer"]) or v["ok"] == vendor_reason or str(v["say"]) == "":
			print("장비회사 콜 정답 불일치 ", vp["name"], " ", v)
			ok = false
	if n_vendor < 10:
		print("장비회사 콜 대상이 너무 적음 ", n_vendor)
		ok = false
	for i in 200:
		if PatientGen.make(9000 + i, 4, 3)["vendor"]["need"]:
			print("5일차 전에 장비회사 콜 대상이 나옴")
			ok = false
	# 이관 버튼이 잠겨 있는 동안(4일차 전)에는 이관이 정답인 환자가 없어야 함
	for d in [1, 2, 3]:
		for i in 300:
			if PatientGen.make(31000 + i, d, DB.stage_of(d), false, "", DB.cast_size(d))["refer"]:
				print("%d일차에 이관이 정답인 환자가 나옴" % d)
				ok = false
				break
	# 버튼은 처음부터 세 개. 이관은 4일차, 장비회사 콜은 5일차 전까지 어둡게 잠김 (2026-12-10 사용자, 날짜는 2026-12-15 개편)
	var lock_board: Control = preload("res://scripts/work/board.gd").new()
	lock_board.size = Vector2(780, 660)
	add_child(lock_board)
	for row in [[1, true, true], [2, true, true], [3, true, true], [4, false, true], [5, false, false], [8, false, false], [20, false, false]]:
		lock_board.set_patient(PatientGen.make(31500, int(row[0]), DB.stage_of(int(row[0]))), DB.stage_of(int(row[0])))
		if not lock_board.vendor_btn.visible or lock_board.scan_btn.disabled \
				or lock_board.refer_btn.disabled != row[1] or lock_board.vendor_btn.disabled != row[2] \
				or lock_board.refer_btn.text != "진료과로 이관" or lock_board.vendor_btn.text != "장비회사 콜":
			print("버튼 잠금 상태가 다름: ", row[0], "일차")
			ok = false
	lock_board.queue_free()
	# 깨끗한 환자 2% (2026-12-10 사용자): 물건·틀니·이관·콜 대상이 하나도 없어야 함
	var n_clean := 0
	var n_all := 0
	var n_denture := {}
	for d in [1, 2, 5, 20]:
		for i in 2500:
			var cp := PatientGen.make(40000 + d * 5000 + i, d, DB.stage_of(d))
			n_all += 1
			# 틀니는 숨은 금속 단계(2일차)부터
			for it in cp["items"]:
				if it["id"] == "denture":
					n_denture[d] = int(n_denture.get(d, 0)) + 1
			if cp.get("clean", false):
				n_clean += 1
				if not cp["items"].is_empty() or cp["refer"] or cp["vendor"]["need"]:
					print("깨끗한 환자인데 기믹이 있음 ", cp["items"].size(), " ", cp["refer"])
					ok = false
			elif cp["items"].is_empty() and not cp["refer"] and not cp["vendor"]["need"]:
				print("깨끗한 환자 표시 없이 기믹이 없음")
				ok = false
	var clean_rate := float(n_clean) / n_all
	print("틀니 수 (일차별) ", n_denture)
	if n_denture.has(1) or int(n_denture.get(2, 0)) == 0:
		print("틀니가 2일차 전에 나오거나 아예 안 나옴")
		ok = false
	print("깨끗한 환자 비율 %.3f" % clean_rate)
	if clean_rate < 0.012 or clean_rate > 0.028:
		ok = false
	# 헤어집게·자석 속눈썹·진주 헤어핀·초커: 여성에게 자주, 남성에게 드물게 (2026-12-10 사용자)
	var by_sex := {"F": [0, 0], "M": [0, 0]}
	for i in 3000:
		var gp := PatientGen.make(20000 + i, DB.LAST_DAY, DB.MAX_STAGE)
		if int(gp["age"]) < 15:
			continue
		by_sex[gp["sex"]][1] += 1
		for it in gp["items"]:
			if it["id"] in ["hairclaw", "maglash", "pearlpin", "choker"]:
				by_sex[gp["sex"]][0] += 1
	var rate_f: float = float(by_sex["F"][0]) / max(1, by_sex["F"][1])
	var rate_m: float = float(by_sex["M"][0]) / max(1, by_sex["M"][1])
	print("헤어집게·속눈썹·헤어핀·초커 빈도  여 %.3f  남 %.3f" % [rate_f, rate_m])
	if rate_m <= 0.0 or rate_f < rate_m * 4.0:
		ok = false
	# 확인 누락 패널티와 원장 뇌물
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	Game.mode = "radio"            # 저장 파일을 건드리지 않도록
	Game.s = Game._blank()
	Game.s["day"] = 12
	var r1: Dictionary = Game.finish_patient("skip_check", {"name": "시험"})
	if int(r1["delta"]) >= 0 or int(Game.s["penalties"]) != 1 or int(Game.s["discipline"]) != 0:
		print("확인 누락 패널티 ", r1)
		ok = false
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 5
	Game.s["total"] = 700000
	Game.s["discipline"] = 2
	var b_ok: bool = Game.can_bribe()
	Game.s["bribe_day"] = 5
	Game.s["bribe_n"] = 1
	# 하루 횟수 제한이 있으면 두 번째는 막힘, 무제한이면 열림
	var b_twice: bool = Game.can_bribe() != (DB.BRIBE_PER_DAY <= 0 or DB.BRIBE_PER_DAY > 1)
	Game.s["bribe_day"] = 4
	Game.s["total"] = DB.BRIBE_COST - 1
	var b_poor: bool = Game.can_bribe()
	Game.s["total"] = 700000
	Game.s["discipline"] = 0
	var b_clean: bool = Game.can_bribe()
	if not b_ok or b_twice or b_poor or b_clean:
		print("원장 뇌물 조건 ", b_ok, b_twice, b_poor, b_clean)
		ok = false
	# 숙소 임대료 (출근 모드): 근무일 D1·D7·D20 기준점, 쉬는 주말 다음 날로 건너가도 계속 오르거나 같음
	var rents := [DB.rent(1), DB.rent(DB.day_of_workday(DB.RENT_MID_D)), DB.rent(DB.LAST_DAY), DB.rent(DB.LAST_DAY + 5)]
	if rents != [DB.RENT_FIRST, DB.RENT_MID, DB.RENT_LAST, DB.RENT_LAST]:
		print("숙소 임대료 기준점이 다름 ", rents)
		ok = false
	for d in range(1, DB.LAST_DAY):
		if DB.rent(d + 1) < DB.rent(d):
			print("숙소 임대료가 줄어듦 ", d)
			ok = false
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 4
	Game.s["total"] = 200000
	Game.end_day()
	Game.end_day()      # 다시 열어도 두 번 빠지지 않음
	if int(Game.s["total"]) != 200000 - DB.rent(4) or int(Game.s["day_rent"]) != DB.rent(4):
		print("숙소 임대료 차감 오류 ", Game.s["total"])
		ok = false
	# 주 5일 (2026-12-20 사용자): 2027년 2월, 1일차 월요일, 토·일을 건너뜀, 근무 20일, 26일차(금) 마지막, 28일(일)에 달이 끝남
	var cal_ok := DB.LAST_DAY == 26 and DB.workdays_until(DB.LAST_DAY) == DB.WORKDAYS and DB.WORKDAYS == 20 and DB.weekday(1) == "월" and DB.weekday(DB.LAST_DAY) == "금" \
			and not DB.is_weekend(DB.LAST_DAY) and DB.is_weekend(6) and DB.is_weekend(7) and DB.is_weekend(27) and DB.is_weekend(28) and not DB.is_weekend(5) \
			and DB.day_of_workday(20) == DB.LAST_DAY and DB.date_of(1) == "2027-02-01" and DB.date_of(28) == "2027-02-28" and DB.date_dots(17) == "2027.02.17" \
			and DB.CAST_BY_WORKDAY.size() == DB.WORKDAYS
	for wi in DB.STAGE_WORKDAYS.size():
		cal_ok = cal_ok and DB.day_of_workday(int(DB.STAGE_WORKDAYS[wi])) == int(DB.STAGE_DAYS[wi])
	for sd in DB.STAGE_DAYS:
		cal_ok = cal_ok and not DB.is_weekend(sd)
	for bd in DB.BRIEFINGS:
		cal_ok = cal_ok and not DB.is_weekend(int(bd))
	for row in [[5, 8, [6, 7]], [12, 15, [13, 14]], [8, 9, []], [19, 22, [20, 21]], [4, 5, []]]:
		Game.s = Game._blank()
		Game.s["day"] = row[0]
		Game.s["total"] = 100
		Game.on_clock_in()
		if int(Game.s["day"]) != int(row[1]) or Game.s["weekend"] != row[2]:
			print("주말 건너뛰기 오류 ", row, " → ", Game.s["day"], " ", Game.s["weekend"])
			cal_ok = false
	for t in 40:
		Game._pick_weird_plan()
		cal_ok = cal_ok and int(Game.s["weird_day"]) in DB.WEIRD_DAYS and not DB.is_weekend(int(Game.s["weird_day"]))
	print("calendar ", cal_ok)
	ok = ok and cal_ok
	# 운영자 모드 하루 스킵: 그날 임대료 없음
	Game.s = Game._blank()
	Game.s["day"] = 8
	Game.s["total"] = 200000
	Game.s["skip_day"] = 8
	Game.end_day()
	if int(Game.s["total"]) != 200000 or int(Game.s["day_rent"]) != 0:
		print("하루 스킵인데 임대료가 빠짐 ", Game.s["total"])
		ok = false
	# 출근 모드 등장 (2026-12-10·11 사용자): 연속 없음, 하루 최대 2번, 엔딩에 가까울수록 처음 보는 얼굴 위주
	Game.mode = "career"
	Game.s = Game._blank()
	var last_tag := ""
	var repeat := 0
	var near := 0
	var over := 0
	var new_late := 0
	var late_n := 0
	var seq := []
	for d in range(1, DB.LAST_DAY + 1):
		if DB.is_weekend(d):
			continue
		Game.s["day"] = d
		var cast := DB.cast_size(d, false)
		var cnt := {}
		for i in 14:
			var before: Dictionary = Game.s["seen_chars"].duplicate()
			var tg := Game.draw_char(hash("deck:%d:%d" % [d, i]), cast)
			if tg == last_tag:
				repeat += 1
			if seq.slice(maxi(0, seq.size() - 3)).has(tg):
				near += 1
			if d >= 22:
				late_n += 1
				if not before.has(tg):
					new_late += 1
			seq.append(tg)
			last_tag = tg
			cnt[tg] = int(cnt.get(tg, 0)) + 1
		for k in cnt:
			if cnt[k] > DB.SAME_FACE_PER_DAY:
				over += 1
	var met: int = Game.s["seen_chars"].size()
	print("캐릭터 뽑기: 연속 %d번, 3명 안에 다시 %d번, 하루 3번 이상 %d, 만난 얼굴 %d/%d, 마지막 주 새 얼굴 %d/%d" % [repeat, near, over, met, CharLib.cast_pool(int(DB.CAST_BY_WORKDAY[-1])).size(), new_late, late_n])
	# 4주차부터 모두 같은 확률이라(2026-12-21 사용자) 마지막 주에 새 얼굴을 덜 만남 → 만난 얼굴 기준 88 → 80
	if repeat > 0 or near > 0 or over > 0 or met < 80:
		ok = false
	# 가중치: 처음 보는 얼굴 1, 본 얼굴은 D1 1.0 에서 날마다 줄어듦 (+ 나온 횟수만큼 더 낮게).
	# 4주차(22일차~)는 모두 같은 확률 (2026-12-21 사용자 "4주차 부터는 … 확률을 동일하게")
	var w19 := DB.old_face_weight(19, 1)
	var even4 := DB.EVEN_FACE_FROM_DAY == 22
	for d4 in range(22, DB.LAST_DAY + 1):
		for n4 in [0, 1, 5]:
			even4 = even4 and DB.old_face_weight(d4, n4) == 1.0
	if absf(DB.old_face_weight(1, 1) - 1.0 / 1.3) > 0.001 or w19 >= DB.old_face_weight(12, 1) or w19 > 0.5 / 1.3 or DB.old_face_weight(19, 3) >= w19 or DB.old_face_weight(19, 0) != 1.0 or not even4:
		print("본 얼굴 가중치 오류")
		ok = false
	# 방사선사 모드 등장 (2026-12-11 사용자): 99명이 한 번씩 다 나와야 다음 바퀴, 바퀴가 바뀔 때도 연속 없음.
	# 날이 바뀌어도 덱은 이어짐 (start_day 가 덱을 지우지 않음)
	Game.mode = "radio"
	Game.s = Game._blank()
	# 특수 캐릭터(101번~, 2026-12-12 사용자)는 한 바퀴마다 3분의 1 확률로만 섞임: 한 바퀴에 많아야 1번, 여러 바퀴 평균은 3분의 1 언저리.
	var rcast := DB.cast_size(1, true)
	var rseq := []
	var radio_ok := rcast == 100 + DB.SPECIAL_CAST.size()
	var laps := 0
	var sp_seen := {}
	var sp_n := 0
	var lap := {}
	var drawn := 0
	while laps < 60:
		if drawn % 23 == 0:
			Game.s["day"] = 1 + drawn / 23
			Game.start_day()
		var rt := Game.draw_char(hash("radio:%d" % drawn), rcast)
		drawn += 1
		if laps < 4:
			rseq.append(rt)
		if lap.has(rt):
			print("방사선사 덱 %d바퀴째에 겹침: %s" % [laps + 1, rt])
			radio_ok = false
		lap[rt] = true
		if DB.is_special(rt):
			sp_n += 1
			sp_seen[rt] = true
		if (Game.s["char_deck"] as Array).is_empty():
			var regular := 0
			for k in lap:
				if not DB.is_special(str(k)):
					regular += 1
			if regular != 100 - DB.BLOCKED_CAST.size():
				print("방사선사 덱 %d바퀴째 일반 캐릭터 %d/%d" % [laps + 1, regular, 100 - DB.BLOCKED_CAST.size()])
				radio_ok = false
			lap = {}
			laps += 1
	var sp_rate := float(sp_n) / (60.0 * DB.SPECIAL_CAST.size())
	if sp_seen.size() != DB.SPECIAL_CAST.size() or absf(sp_rate - DB.SPECIAL_RATE) > 0.12:
		print("특수 캐릭터 등장 비율 오류: ", sp_seen.size(), "명, 비율 ", sp_rate)
		radio_ok = false
	for i in range(1, rseq.size()):
		if rseq.slice(maxi(0, i - 8), i).has(rseq[i]):
			print("방사선사 덱: %d번째가 8명 안에 다시 나옴 %s" % [i, rseq[i]])
			radio_ok = false
	print("radio deck ", radio_ok, "  특수 캐릭터 한 바퀴 등장 비율 %.2f (목표 %.2f)" % [sp_rate, DB.SPECIAL_RATE])
	ok = ok and radio_ok
	# 보수교육비 (방사선사 모드): 5일마다 DB.EDU_FEE(2026-12-18 사용자: 10만 원), 내고 0원 이하면 종료
	if DB.EDU_FEE != 100000:
		print("보수교육비 금액 오류 ", DB.EDU_FEE)
		ok = false
	for row in [[4, 600000, 600000, false], [5, 600000, 500000, false], [10, 100000, 0, true], [15, 50000, -50000, true]]:
		Game.s = Game._blank()
		Game.s["day"] = row[0]
		Game.s["total"] = row[1]
		Game.end_day()
		if int(Game.s["total"]) != row[2] or bool(Game.s["broke"]) != row[3]:
			print("보수교육비 오류 ", row, " → ", Game.s["total"], " ", Game.s["broke"])
			ok = false
	Game.mode = keep_mode
	Game.s = keep_s
	# 120번 업보(DB.KARMA_CAST)는 평소 뽑기에 안 섞이므로 뺌
	if seen_chars.size() != CharLib.tags().size() - DB.KARMA_CAST.size():
		print("한 번도 안 나온 캐릭터가 있음 ", seen_chars.size(), "/", CharLib.tags().size())
		ok = false
	# 등장 캐릭터 수 (2026-12-15 사용자): 근무일마다 D1 15 → D17 85명, 방사선사 모드 전부
	var cast_ok := true
	for row in [[1, 15], [2, 19], [5, 34], [8, 38], [9, 43], [15, 62], [16, 67], [19, 81], [22, 86], [25, 100], [26, 100]]:
		if DB.cast_size(int(row[0])) != int(row[1]):
			cast_ok = false
	if DB.cast_size(5, true) != DB.CAST_ORDER.size() or DB.CAST_ORDER.size() != 100 + DB.SPECIAL_CAST.size():
		cast_ok = false
	# 잠깐 막아 둔 캐릭터(DB.BLOCKED_CAST, 2026-12-13 사용자 "95번 잠깐 등장 막아줘"): 어느 인원에도 없고, 그림은 그대로 읽힘
	for bid in DB.BLOCKED_CAST:
		if CharLib.tag_of(str(bid)) != "":
			print("막아 둔 캐릭터가 목록에 있음 ", bid)
			cast_ok = false
		for tg in CharLib.cast_pool(DB.CAST_ORDER.size()):
			if DB.is_blocked(str(tg)):
				print("막아 둔 캐릭터가 등장 인원에 있음 ", tg)
				cast_ok = false
	# 곽씨는 100번 곽영욱만 (2026-12-15 사용자 "기존에 곽씨인 놈은 다른 성을 붙여"). 옛 이름 태그로 된 저장도 읽혀야 함
	for t in CharLib.tags():
		if str(CharLib.get_set(str(t)).get("name", "")).begins_with("곽") and not str(t).begins_with("100_"):
			print("곽씨가 100번 말고도 있음 ", t)
			cast_ok = false
	for old_tag in CharLib.RENAMED:
		if CharLib.get_set(str(old_tag)).is_empty() or CharLib.migrate({old_tag: 2}).keys() != [CharLib.RENAMED[old_tag]]:
			print("이름 바뀐 캐릭터의 옛 태그를 못 읽음 ", old_tag)
			cast_ok = false
	var order_set := {}
	for cid in DB.CAST_ORDER:
		order_set[cid] = true
	if order_set.size() != DB.CAST_ORDER.size():
		print("등장 순서표에 같은 번호가 두 번")
		cast_ok = false
	for row in [[1, false], [5, false], [10, false], [15, false], [20, false], [3, true]]:
		var n := DB.cast_size(int(row[0]), bool(row[1]))
		var allowed := {}
		for t in CharLib.cast_pool(n):
			allowed[t] = true
		var seen := {}
		for i in n * 40:
			var cp := PatientGen.make(80000 + int(row[0]) * 1000 + i, int(row[0]), DB.MAX_STAGE if row[1] else DB.stage_of(int(row[0])), false, "", n)
			seen[str(cp["char"])] = true
			if not allowed.has(str(cp["char"])):
				print("그날 나오면 안 되는 캐릭터 ", row, " ", cp["char"])
				cast_ok = false
				break
		if seen.size() != allowed.size():
			print("그날 나와야 할 캐릭터가 덜 나옴 ", row, " ", seen.size(), "/", allowed.size())
			cast_ok = false
	# 특수 캐릭터(101번~)는 방사선사 모드 전용: 출근 모드 최대 인원(100명)엔 없고 방사선사 모드엔 있음.
	# 일반 캐릭터(1~100번)는 출근 모드 마지막 날 전원 등장 (2026-12-20 사용자: 방사선사 전용 14명 구분 없앰)
	if int(DB.CAST_BY_WORKDAY[-1]) != 100 or CharLib.cast_pool(int(DB.CAST_BY_WORKDAY[-1])).size() != 100 - DB.BLOCKED_CAST.size():
		print("출근 모드 마지막 날에 일반 캐릭터가 다 안 나옴 ", CharLib.cast_pool(int(DB.CAST_BY_WORKDAY[-1])).size())
		cast_ok = false
	for ct in CharLib.cast_pool(int(DB.CAST_BY_WORKDAY[-1])):
		if DB.is_special(str(ct)):
			cast_ok = false
	for sid in DB.SPECIAL_CAST:
		var tsp := CharLib.tag_of(str(sid))
		if tsp == "" or CharLib.cast_pool(DB.CAST_BY_WORKDAY[-1]).has(tsp) or not CharLib.cast_pool(DB.CAST_ORDER.size()).has(tsp):
			print("특수 캐릭터가 방사선사 전용이 아님 ", sid)
			cast_ok = false
	# 105번: 수염·머리카락에 덮인 자리(목·배·발목·등·뒤쪽 귀)의 물건은 어느 옷에서도 안 보이고 돋보기로만 보임 (2026-12-12 사용자)
	var cs105 := CharLib.get_set(CharLib.tag_of("105"))
	var lens_n := 0
	for a105 in cs105.get("accessories", []):
		if a105.get("lens", false):
			lens_n += 1
			if a105["shows"].get("street", "") != "none" or a105["shows"].get("gown", "") != "none":
				print("105번 돋보기 전용 물건이 옷 위로 보임 ", a105["item"], " ", a105["anchor"])
				cast_ok = false
	var lens_visits := 0
	var lens_most := 0
	for i in 200:
		var p105 := PatientGen.make(71000 + i, 31, DB.stage_of(31), false, CharLib.tag_of("105"))
		var nl := 0
		for it in p105["items"]:
			if it.get("kind", "item") != "item":
				continue
			if CharLib.lens_only(cs105, str(it["id"]), str(it["anchor"])):      # 앞에서는 보이는 귀걸이는 세지 않음
				nl += 1
		lens_most = maxi(lens_most, nl)
		if nl > 0:
			lens_visits += 1
	print("105번 돋보기 전용: 그림 %d개, 200번 방문 중 %d번에 하나 이상, 한 번에 가장 많이 %d개" % [lens_n, lens_visits, lens_most])
	if lens_n < 30 or lens_visits < 30:
		cast_ok = false
	# 모자·후드·마스크를 쓴 일상복 그림은 얼굴이 몇 칸 옮겨 그려져 있음: 안경이 그만큼 따라가야 하고(pos_street), 모자 밑 머리띠는 일상복에서 안 보여야 함
	var hat_n := 0
	for hnum in ["24", "25", "47", "76", "77", "78", "90"]:
		var hcs := CharLib.get_set(CharLib.tag_of(hnum))
		if hcs.is_empty():
			continue
		var fsh: Array = hcs.get("face_shift", {}).get("street", [])
		var gl: Dictionary = CharLib.acc(hcs, "glasses", "face").get("front", {})
		if fsh.size() < 2 or gl.is_empty() or not gl.has("pos_street"):
			print("모자 쓴 캐릭터 얼굴 자리 보정이 없음 ", hnum)
			cast_ok = false
			continue
		var want := Vector2(float(gl["pos"][0]) + float(fsh[0]), float(gl["pos"][1]) + float(fsh[1]))
		if want.distance_to(Vector2(float(gl["pos_street"][0]), float(gl["pos_street"][1]))) > 1.0:
			print("안경이 얼굴 자리를 안 따라감 ", hnum)
			cast_ok = false
		hat_n += 1
	for hnum2 in ["24", "76", "78", "90"]:
		var hb: Dictionary = CharLib.acc(CharLib.get_set(CharLib.tag_of(hnum2)), "headband", "head_top").get("front", {})
		if not hb.is_empty() and str(hb["shows"].get("street", "full")) != "none":
			print("모자 위에 머리띠가 보임 ", hnum2)
			cast_ok = false
	print("모자·마스크 얼굴 자리 보정: %d명" % hat_n)
	# 106번 해골: 갈비뼈 안 물건(돋보기 전용)을 꼭 들고 오고, 이식물·질환 이력·틀니 없음, 뼈·관절 검사만, 나이 "불명"
	var t106s := CharLib.tag_of("106")
	var cs106 := CharLib.get_set(t106s)
	var bone_ok := true
	var bone_n := 0
	for i in 200:
		var p106 := PatientGen.make(72000 + i, 31, 8, false, t106s)
		var ribs := 0
		for it in p106["items"]:
			if str(it["id"]).begins_with("rib"):
				ribs += 1
				if not CharLib.lens_only(cs106, str(it["id"]), str(it["anchor"])):
					bone_ok = false
			if str(it["id"]) == "denture":
				bone_ok = false
		bone_n += ribs
		if p106["refer"] or p106["vendor"]["need"] or not p106["cards"].is_empty() or DB.age_label(p106) != "불명" or p106["contrast"] \
				or not (str(p106["exam_anchor"]) in DB.BONE_EXAMS) or (ribs == 0) != bool(p106.get("clean", false)) or ribs > int(DB.BONE_ITEMS_N[1]):
			print("106번 설정 오류 ", i, " ", p106["exam"], " ", ribs, " ", p106["reasons"])
			bone_ok = false
	print("106번 해골: 200번 방문에 갈비뼈 속 물건 ", bone_n, "개 ", bone_ok)
	# 107번: 깨끗한 날만 빼고 언제나 빨간 컬러 렌즈(돋보기 전용), 자석 속눈썹과는 같이 안 나옴
	var t107s := CharLib.tag_of("107")
	var cs107 := CharLib.get_set(t107s)
	var eye_ok: bool = CharLib.lens_only(cs107, "colorlens", "clens")
	for i in 200:
		var p107 := PatientGen.make(73000 + i, 31, 8, false, t107s)
		var cl_n := 0
		for it in p107["items"]:
			if str(it["id"]) == "colorlens":
				cl_n += 1
			if str(it["id"]) == "maglash":
				eye_ok = false
		if not p107.get("redeye", false) or cl_n != (0 if p107.get("clean", false) else 1):
			print("107번 렌즈 오류 ", i, " ", cl_n)
			eye_ok = false
	print("107번 빨간 렌즈: ", eye_ok)
	# 108번: 뇌 검사로 온 날(절반쯤)은 머리 코일 때문에 이관이 정답이고 촬영하면 의료 사고, 다른 부위는 평소대로
	var t108s := CharLib.tag_of("108")
	var coil_ok := true
	var coil_n := 0
	for i in 200:
		var p108 := PatientGen.make(74000 + i, 31, 8, false, t108s)
		var is_head: bool = str(p108["exam_anchor"]) == "head"
		var circ := false
		for line in p108["history"]:
			if str(line).begins_with("머리 둘레"):
				circ = true
		if is_head != bool(p108.get("coil_no", false)) or not circ:
			coil_ok = false
		if is_head:
			coil_n += 1
			p108["changed"] = true
			for it in p108["items"]:
				it["removed"] = true
			var j108: Dictionary = PatientGen.judge_scan(p108)
			if not p108["refer"] or str(p108["reasons"][0]["why"]) != DB.BIGHEAD_WHY or j108["ok"] or not j108["medical"] or p108["vendor"]["need"]:
				print("108번 머리 코일 판정 오류 ", i)
				coil_ok = false
	if coil_n < 70 or coil_n > 130:
		coil_ok = false
	print("108번 머리 코일: 200번 방문 중 뇌 검사 ", coil_n, "번 ", coil_ok)
	cast_ok = cast_ok and bone_ok and eye_ok and coil_ok
	# 109번: 깨끗한 날만 빼고 털 위 패치가 1~3개, 전부 뗀 자국 그림이 있음. 털 때문에 배꼽 피어싱·팔·등 문신은 없음
	var t109s := CharLib.tag_of("109")
	var cs109 := CharLib.get_set(t109s)
	var fur_ok := true
	var fur_n := 0
	var fur_spots := 0
	for a109 in cs109.get("accessories", []):
		if str(a109["item"]) in ["navelpierce", "tattoo_arm", "tattoo_back"]:
			fur_ok = false
		if str(a109["anchor"]).begins_with("fur"):
			fur_spots += 1
			if not a109.has("after") or not FileAccess.file_exists(str(cs109["dir"]) + str(a109["after"]) + ".import"):
				print("109번 뗀 자국 그림 없음 ", a109["anchor"])
				fur_ok = false
	for i in 200:
		var p109 := PatientGen.make(75000 + i, 31, 8, false, t109s)
		var fn9 := 0
		for it in p109["items"]:
			if str(it["anchor"]).begins_with("fur"):
				fn9 += 1
				if str(it["action"]) != "peel":
					fur_ok = false
		fur_n += fn9
		var clean9: bool = p109.get("clean", false)
		if not p109.get("fur", false) or (clean9 and fn9 != 0) or (not clean9 and (fn9 < 1 or fn9 > 3)):
			print("109번 패치 오류 ", i, " ", fn9)
			fur_ok = false
	if fur_spots < 5:
		fur_ok = false
	print("109번 털 위 패치: 자리 ", fur_spots, "곳, 200번 방문에 ", fur_n, "개 ", fur_ok)
	# 110번: 깨끗한 날만 빼고 언제나 자석 속눈썹 1 + 마그네틱 네일 1~2 (처음 누르면 한 번 버팀 → 화면 점검은 스크린샷 쪽)
	var t110s := CharLib.tag_of("110")
	var cs110 := CharLib.get_set(t110s)
	var fussy_ok: bool = CharLib.has_acc(cs110, "maglash", "eyes") and CharLib.has_acc(cs110, "magnail", "hand_r")
	for i in 200:
		var p110 := PatientGen.make(76000 + i, 31, 8, false, t110s)
		var lash := 0
		var nail := 0
		for it in p110["items"]:
			if str(it["id"]) == "maglash":
				lash += 1
			if str(it["id"]) == "magnail":
				nail += 1
		var clean10: bool = p110.get("clean", false)
		if not p110.get("fussy", false) or lash != (0 if clean10 else 1) or (clean10 and nail != 0) or (not clean10 and (nail < 1 or nail > 2)):
			print("110번 치장 오류 ", i, " ", lash, " ", nail)
			fussy_ok = false
	print("110번 자석 속눈썹·네일: ", fussy_ok)
	cast_ok = cast_ok and fur_ok and fussy_ok
	# 46번(가슴까지 내려오는 흰 수염): 목이 수염에 통째로 가려져 목걸이류·목 문신이 아예 안 나옴 (2026-12-12 사용자 "아예 안나오게 하자")
	var cs46 := CharLib.get_set(CharLib.tag_of("46"))
	for a46 in cs46.get("accessories", []):
		if str(a46["anchor"]).begins_with("neck"):
			print("46번에 목 물건이 남아 있음 ", a46["item"], " ", a46["anchor"])
			cast_ok = false
	if not CharLib.has_acc(cs46, "lippierce", "lip") or not CharLib.has_acc(cs46, "watch", "wrist_l"):
		print("46번 다른 물건이 빠짐")
		cast_ok = false
	print("cast steps ", cast_ok, " pool sizes ", CharLib.cast_pool(15).size(), "/", CharLib.cast_pool(35).size(), "/", CharLib.cast_pool(85).size(), "/", CharLib.cast_pool(DB.CAST_ORDER.size()).size())
	ok = ok and cast_ok
	# 대사: 나이대·성별마다 상황별 대사가 나오고, 어린이에게는 어른용 잘못된 터치 대사가 안 나옴
	var lines_ok := true
	for age in [8, 16, 25, 45, 70]:
		for sx in ["F", "M"]:
			for kind in ["enter", "change", "item", "wrong", "angry", "refer", "idle"]:
				if DB.line_for(kind, {"age": age, "sex": sx}) == "":
					print("대사 없음 ", kind, " ", age, sx)
					lines_ok = false
	for i in 200:
		var kl := DB.line_for("wrong", {"age": 8, "sex": "F"})
		if kl in DB.TOUCH_LINES and not kl in DB.TOUCH_LINES_CHILD:
			print("어린이에게 어른 대사 ", kl)
			lines_ok = false
			break
	# 캐릭터 전용 대사 (2026-12-12): 이상한 캐릭터(예외 4번)만 빼고 전원, 상황 7가지 × 3줄. 공통 대사와 섞여 나옴
	var own_n := 0
	for tag in CharLib.tags():
		for kind in ["enter", "change", "item", "wrong", "angry", "refer", "idle"]:
			var own: Array = DB.char_lines(str(tag), kind)
			own_n += own.size()
			if own.size() != 3:
				print("전용 대사가 3줄이 아님 ", tag, " ", kind, " ", own.size())
				lines_ok = false
	var t01 := CharLib.tag_of("01")
	var own_hit := 0
	for i in 400:
		if DB.line_for("enter", {"age": 22, "sex": "F", "char": t01}) in DB.char_lines(t01, "enter"):
			own_hit += 1
	if own_hit < 120 or own_hit > 280 or not DB.char_lines(CharLib.WEIRD_TAG, "enter").is_empty():
		print("전용 대사 섞이는 비율이 이상함 ", own_hit, "/400")
		lines_ok = false
	# 차트 직업은 전용 대사 속 인물 설정과 같거나, 금속·미끼 직업(그 방문엔 전용 대사를 쉼)
	for i in 600:
		var jp := PatientGen.make(72000 + i, DB.LAST_DAY, DB.MAX_STAGE)
		var want := DB.char_job(DB.look_tag(jp))       # 114번이 변신해 있으면 흉내 낸 환자의 직업
		if want != "" and not jp.get("job_gimmick", false) and str(jp["job"]) != want:
			print("차트 직업이 인물 설정과 다름 ", jp["name"], " ", jp["job"], " / ", want)
			lines_ok = false
			break
		if jp.get("job_gimmick", false) and DB.line_for("enter", jp) in DB.char_lines(str(jp["char"]), "enter"):
			print("금속·미끼 직업인데 전용 대사가 나옴 ", jp["name"])
			lines_ok = false
			break
	print("char lines ", own_n, " own share ", own_hit, "/400")
	# 방사선사 모드까지 (2026-12-12): 물건은 많아야 5개. 쓸데없는 전화는 근무 12~14일차(2월 16~18일)만 하루 1~3번
	var max7 := 0
	for i in 400:
		var ip := PatientGen.make(71000 + i, 15 if i % 2 == 0 else DB.LAST_DAY, DB.stage_of(15) if i % 2 == 0 else DB.MAX_STAGE)
		if DB.is_special(str(ip["char"])):
			continue        # 특수 캐릭터(샴쌍둥이·수염 링)는 물건 수 규칙이 따로
		var shown_items := 0
		for it in ip["items"]:
			if it.get("kind", "") == "item":
				shown_items += 1
		max7 = max(max7, shown_items)
	if DB.stage_of(15) != DB.FAKE_STAGE or DB.stage_of(19) != DB.TESLA_STAGE or max7 > 5:
		print("물건 개수가 5개를 넘음 ", max7)
		lines_ok = false
	var junk_keep_mode: String = Game.mode
	var junk_keep_s: Dictionary = Game.s
	var jw: Control = WorkScreen.new()
	add_child(jw)
	var junk_ok := true
	for row in [["career", 15, 0, 0], ["career", 16, 1, 3], ["career", 17, 1, 3], ["career", 18, 1, 3], ["career", 19, 0, 0], ["career", 22, 0, 0], ["radio", 17, 0, 0]]:
		Game.mode = str(row[0])
		Game.s = Game._blank()
		Game.s["day"] = int(row[1])
		for i in 40:
			jw.time_left = 300.0
			jw._plan_junk_calls()
			var jn: int = jw.junk_times.size()
			if jn < int(row[2]) or jn > int(row[3]):
				print("쓸데없는 전화 횟수가 이상함 ", row, " ", jn)
				junk_ok = false
			for k in range(1, jn):
				if float(jw.junk_times[k]) >= float(jw.junk_times[k - 1]):
					junk_ok = false
	jw.queue_free()
	Game.mode = junk_keep_mode
	Game.s = junk_keep_s
	var lover_n := 0
	for i in 600:
		if DB.junk_caller()["lover"]:
			lover_n += 1
	if lover_n < 120 or lover_n > 250:
		junk_ok = false
	print("junk calls ", junk_ok, " lover ", lover_n, "/600 max items d22 ", max7)
	lines_ok = lines_ok and junk_ok
	# 보드판 포스트잇: 출근 모드 근무 9~11일차(2월 11·12·15일)에만 하루 1~3장, 쪽지 문장은 쪽지 폭 안에
	var nw: Control = WorkScreen.new()
	add_child(nw)
	var note_ok := true
	var note_start := 0
	for row in [["career", 10, 0, 0], ["career", 11, 1, 3], ["career", 12, 1, 3], ["career", 15, 1, 3], ["career", 16, 0, 0], ["radio", 12, 0, 0]]:
		Game.mode = str(row[0])
		Game.s = Game._blank()
		Game.s["day"] = int(row[1])
		for i in 60:
			nw.time_left = 180.0
			nw._plan_notes(true)
			var nn: int = nw.note_times.size() + (1 if nw.note_at_start else 0)
			if nw.note_at_start:
				note_start += 1
			if nn < int(row[2]) or nn > int(row[3]):
				print("포스트잇 장수가 이상함 ", row, " ", nn)
				note_ok = false
			for k in range(1, nw.note_times.size()):
				if float(nw.note_times[k]) >= float(nw.note_times[k - 1]):
					note_ok = false
		nw.time_left = 180.0
		nw._plan_notes(false)
		if nw.note_at_start:
			note_ok = false         # 이어하기로 들어오면 출근 때 쪽지는 없음
	nw.queue_free()
	Game.mode = junk_keep_mode
	Game.s = junk_keep_s
	var nf: Font = UI.font()
	var all_notes: Array = DB.NOTE_TEXTS.duplicate()
	for bn in DB.BOSS_NOTES:
		all_notes.append(str(bn["text"]))
	for nt in all_notes:
		var nls: PackedStringArray = str(nt).split("\n")
		if nls.size() > 4:
			note_ok = false
			print("포스트잇 줄이 너무 많음 ", nt)
		for nl in nls:
			var SN := preload("res://scripts/work/sticky_note.gd")
			if nf.get_string_size(nl, HORIZONTAL_ALIGNMENT_LEFT, -1, SN.FONT_SIZE).x > SN.TEXT_RECT.size.x:
				note_ok = false
				print("포스트잇 글이 쪽지 밖으로 나감 ", nl)
	if note_start == 0:
		note_ok = false
	print("sticky notes ", note_ok, " start ", note_start, "/180 texts ", DB.NOTE_TEXTS.size())
	lines_ok = lines_ok and note_ok
	var n_lines := 0
	for kind in DB.LINES:
		for g in DB.LINES[kind]:
			n_lines += DB.LINES[kind][g].size()
	print("lines ", lines_ok, " count ", n_lines)
	# 의수: 한쪽 팔 없는 캐릭터(37)에게만, 절반 넘게
	var pt := CharLib.tag_of("37")
	var with_p := 0
	var tot_p := 0
	var other_p := 0
	for i in 400:
		var pp := PatientGen.make(60000 + i, 20, DB.stage_of(20), false, pt)
		if pp.get("clean", false):
			continue
		tot_p += 1
		for it in pp["items"]:
			if it["id"] == "prosthesis":
				with_p += 1
		var op := PatientGen.make(61000 + i, 20, DB.stage_of(20))
		for it in op["items"]:
			if it["id"] == "prosthesis" and str(op["char"]) != pt:
				other_p += 1
	var prate: float = float(with_p) / maxf(1.0, float(tot_p))
	print("prosthesis rate ", snappedf(prate, 0.01), " others ", other_p)
	if prate < 0.45 or prate > 0.65 or other_p > 0:
		ok = false
	# 장비회사 대사: 기기마다 가능 4줄+·불가 3줄+, 콜 불필요 상황 5종이 실제로 나옴
	var v_ok := true
	var v_n := 0
	for dev in DB.VENDOR_LINES:
		var vl: Dictionary = DB.VENDOR_LINES[dev]
		v_n += vl["ok"].size() + vl["no"].size()
		if vl["ok"].size() < 4 or vl["no"].size() < 3:
			v_ok = false
	var ctx_seen := {}
	for i in 1500:
		var vp := PatientGen.make(70000 + i, 31, DB.stage_of(31))
		if vp["vendor"]["need"]:
			var say := str(vp["vendor"]["say"])
			if "[" in say or (vp["exam_anchor"] == "head" and "머리" in say and "촬영만" in say):
				print("장비회사 대답이 검사 부위와 안 맞음: ", vp["exam"], " → ", say)
				v_ok = false
		if not vp["vendor"]["need"]:
			var cx_: String = str(vp.get("vendor_ctx", "none"))
			if cx_ == "passive":
				if not vp.has("vendor_dev"):
					print("수동 이식물 콜인데 기기 이름이 없음")
					v_ok = false
				if not vp.get("vendor_card", false):
					cx_ = "passive_nocard"
				elif str(vp.get("vendor_dev_id", "")) in ["hip", "knee", "spine", "plate"]:
					ctx_seen["passive_ortho"] = true
			ctx_seen[cx_] = true
			# 장비회사 대답이 그 환자 상황과 맞는지 (2026-12-10 사용자: 정맥 포트에 '인공관절이요?')
			for t in 6:
				var vline := DB.vendor_none_line(vp)
				var dev_id := str(vp.get("vendor_dev_id", ""))
				if "%s" in vline or ("관절" in vline and not dev_id in ["hip", "knee"]) or ("정형외과" in vline and not dev_id in ["hip", "knee", "spine", "plate"]) \
						or ("카드에" in vline and cx_ == "passive_nocard"):
					print("장비회사 대답이 상황과 안 맞음: ", dev_id, " ", cx_, " → ", vline)
					v_ok = false
	for k in DB.VENDOR_NONE_LINES:
		v_n += DB.VENDOR_NONE_LINES[k].size()
		if not ctx_seen.has(k):
			v_ok = false
	print("vendor lines ", v_ok, " count ", v_n, " ctx ", ctx_seen.keys())
	ok = ok and v_ok
	ok = ok and lines_ok
	var secs := []
	for d in [1, 4, 5, 11, 12, 18, 19, 26]:
		secs.append(int(DB.round_seconds(d)))
	var keep_mode_r := Game.mode
	Game.mode = "radio"
	secs.append(int(Game.round_seconds()))     # 방사선사 모드 6분 (2026-12-17 사용자)
	Game.mode = keep_mode_r
	if secs != [180, 180, 240, 240, 300, 300, 360, 360, 360]:
		print("라운드 시간 ", secs)
		ok = false
	ok = _selftest_polish() and ok
	ok = _selftest_juice() and ok
	ok = _selftest_trailer() and ok
	var s4 := _selftest_special4()
	print("111 투명인간 · 112 외계인 · 운영자 모드 · 기록 초기화 ", s4)
	ok = s4 and ok
	var s5 := _selftest_fox()
	print("114 변신 여우 ", s5)
	ok = s5 and ok
	ok = _selftest_xray() and ok
	ok = _selftest_schedule() and ok
	var s6 := _selftest_special6()
	print("116 닌자(통나무 변신술) · 117 뱀 하반신 · 118 슬라임(누를 때마다 점액) ", s6)
	ok = s6 and ok
	var s7 := _selftest_deaf()
	print("119 못 알아듣는 할아버지: 환복 3~7번째 · 돌리기 절반은 못 알아듣고 다음엔 됨 ", s7)
	ok = s7 and ok
	var s8 := _selftest_karma()
	print("120 업보: 출근 모드 징계 9번일 때만 약 30% · 한 판에 한 번 · 촬영으로 처치(패널티·징계 없음) · 피 · 바닥 잔해 · 붉은 말풍선 · 음악 끊김 ", s8)
	ok = s8 and ok
	var s115 := _selftest_poly()
	print("115 집주인 (로우 폴리 3D): 모델 · A/D · 커서 · 옆모습에 못 세움 ", s115)
	ok = s115 and ok
	for id in DB.ENDING_ORDER:
		if not DB.ENDINGS.has(id):
			ok = false
	# 스토리 컷 그림: 오프닝·엔딩에 쓰는 장면마다 그림 파일이 있어야 함 (코드로 그리던 임시 도트는 2026-12-17 에 없앰)
	var cut_scenes := {}
	for c in DB.OPENING:
		cut_scenes[str(c["scene"])] = true
	for id in DB.ENDINGS:
		for c in DB.ENDINGS[id]["cuts"]:
			cut_scenes[str(c[0])] = true
	var cut_missing := []
	for k in cut_scenes:
		if not ResourceLoader.exists("res://assets/story/story_%s.png" % k):
			cut_missing.append(k)
	print("스토리 컷 그림 ", cut_scenes.size(), "장, 없는 것 ", cut_missing)
	if not cut_missing.is_empty():
		ok = false
	var sv := _selftest_savefile()
	print("저장 파일 안전장치: 바꿔치기 · 백업에서 되살리기 · 깨진 저장 알림 ", sv)
	ok = sv and ok
	var sb := _selftest_story_bgm()
	print("스토리 곡 12개 (오프닝 + 엔딩 11): 이야기마다 곡 · 다시 보기 · 파일 ", sb)
	ok = sb and ok
	var dv := _selftest_dex_detail()
	print("도감 상세 보기: 전원 전신 · 정보 표 · 두 번 눌러 환복 · 걸어서 넘기기 · 검색 칠하기 · 돋보기 · 설명 저장 ", dv)
	ok = dv and ok
	var lg := _selftest_lang()
	print("언어 목록 16개: 국기 · 자기 나라말 이름 · 언어별 글꼴 · 설정의 언어 탭 ", lg)
	ok = lg and ok
	var a9 := _selftest_acc9()
	print("새 액세서리 9종 (2026-12-30): 그림 · 뽑기 · 주머니 열쇠 · 핫팩 · 설명 · 소리 ", a9)
	ok = a9 and ok
	print("SELFTEST ", "OK" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


## 언어 목록 점검 (2026-12-18): 사용자가 준 16개 언어가 다 있고, 국기 그림이 48×32 이고,
## 언어 이름이 그 언어의 주 글꼴에 정말 들어 있는 글자로만 되어 있는지 (빈 네모로 나오지 않게).
## 설정의 언어 탭은 버튼이 언어 수만큼 생기고, 누르면 저장 값만 바뀌는지
func _selftest_lang() -> bool:
	var ok := true
	var rows: Array = Lang.list()
	if rows.size() != 16:
		print("언어 수가 16 이 아님: ", rows.size())
		ok = false
	var seen := {}
	for e in rows:
		var code := str(e["locale"])
		if seen.has(code):
			print("같은 언어가 두 번: ", code)
			ok = false
		seen[code] = true
		var t := Lang.flag(e)
		if t == null or t.get_width() != 48 or t.get_height() != 32:
			print("국기 그림이 없거나 48×32 가 아님: ", code, " ", e.get("file"))
			ok = false
		var pf := Lang.primary_font(code)
		var label := str(e["label"])
		for i in label.length():
			if label[i] != " " and not pf.has_char(label.unicode_at(i)):
				print("언어 이름 글자가 주 글꼴에 없음: ", code, " '", label[i], "'")
				ok = false
		for k in ["steam_api", "steam_web", "country"]:
			if str(e.get(k, "")) == "":
				print("언어 정보 빠짐: ", code, " ", k)
				ok = false
	for code in Lang.FONTS:
		if Lang.index_of(code) < 0:
			print("글꼴만 있고 목록에 없는 언어: ", code)
			ok = false
	if Lang.index_of("ko") != 0 or Lang.font_for("ko") != UI.font() or Lang.font_for("ru") != UI.font():
		print("한국어가 첫 줄이 아니거나, 기본 글꼴을 쓸 언어가 다른 글꼴을 씀")
		ok = false
	# 번역 파일: 언어마다 있고, 거의 다 채워져 있고, 자리 표시(%d %s {money})가 원문과 같은지
	var src = Lang._read_json(Lang.TEXT_DIR + "source.json")
	if not (src is Array) or (src as Array).size() < 1000:
		print("번역 원문 파일(source.json)이 없거나 비어 있음")
		return false
	var spec := RegEx.new()
	spec.compile("%(?:\\d+\\$)?[-+0 ]*\\d*(?:\\.\\d+)?[sdf]|\\{[a-zA-Z][a-zA-Z0-9_]*\\}")
	var norm := func(text: String) -> Array:
		var out := []
		var num := RegEx.new()
		num.compile("\\d+\\$")
		for m in spec.search_all(text.replace("%%", "")):
			out.append(num.sub(m.get_string(), ""))
		out.sort()
		return out
	for e in rows:
		var code := str(e["locale"])
		if code == Lang.DEFAULT:
			continue
		if not Lang.translated(code):
			# 아직 번역이 없는 언어는 '번역 준비 중'으로 나오니 괜찮음. 영어는 다른 언어의 기댈 곳이라 꼭 있어야 함
			if code == Lang.FALLBACK:
				print("영어 번역 파일이 없음")
				ok = false
			continue
		var tr = Lang._read_json(Lang.TEXT_DIR + code + ".json")
		if not (tr is Dictionary):
			print("번역 파일이 없거나 깨짐: ", code)
			ok = false
			continue
		var have := 0
		var bad := 0
		for r in src:
			var t = (tr as Dictionary).get(str(r["id"]))
			if not (t is String) or t == "":
				continue
			have += 1
			if norm.call(str(r["ko"])) != norm.call(t) or Lang.has_ko(t):
				bad += 1
				if bad <= 3:
					print("번역 오류 (자리 표시가 다르거나 한글이 남음): ", code, " ", r["id"], " ", t)
		# 2026-12-20 사용자 "번역은 냅둬 … 캐릭터 설명 다 쓰면 그때 싹 다 번역": 그때까지 새 글이 쌓이므로 98% → 95% 로 잠깐 낮춤 (한꺼번에 번역한 뒤 0.98 로 되돌릴 것)
		if have < int((src as Array).size() * 0.95) or bad > 0:
			print("번역이 모자라거나 오류가 있음: ", code, " ", have, "/", (src as Array).size(), " 오류 ", bad)
			ok = false
	# 번역 적용: 그대로 찾기 · 틀로 조립한 글 · 금액 · 줄바꿈 · 한국어로 되돌리기
	var keep_pf: Dictionary = Game.profile.duplicate(true)
	var keep_tut: bool = Game.tutorial
	Game.tutorial = true            # 이 값이 켜져 있으면 설정 파일에 쓰지 않음: 점검이 진짜 설정을 바꾸지 않게
	for code in ["en", "ja", "th", "ru"]:
		if not Lang.translated(code):
			continue
		Lang.force = code
		Lang.apply()
		var made: Array = [Lang.t("촬영"), Lang.t("%d일차 (%s) 아침 브리핑" % [3, "수"]), Lang.t("12,300원"), Lang.t("오늘 +%s" % "1,200"),
			Lang.t("콤보 보너스 (%d회)" % 2), Lang.f("%s 뺌", ["목걸이"]), Lang.t(str(DB.ending_cuts("fired", 1234000, true)[0][1])),
			Lang.person("김민수"), Lang.t("%s / 모델 %s" % ["%d년 인공 고관절 치환술 (%s)" % [2019, "좌"], "AXIS-H3"])]
		for text in made:
			if text == "" or Lang.has_ko(text):
				print("번역을 적용했는데 한글이 남음: ", code, " ", text)
				ok = false
		if Lang.cur() != code or UI.font() != Lang.font_for(code):
			print("고른 언어의 글꼴이 화면 글꼴이 되지 않음: ", code)
			ok = false
		if code == "en" and (Lang.wrap("aaaa bbbb cccc dddd", 5).count("\n") != 1 or not str(made[1]).contains("3")):
			print("줄바꿈이나 숫자 끼우기가 틀림: ", made[1])
			ok = false
	Lang.force = ""
	Game.profile["lang"] = "xx"      # 목록에 없는 값이 저장돼 있으면 한국어로
	Lang.apply()
	if Lang.current() != "ko" or Lang.cur() != "ko" or Lang.t("촬영") != "촬영" or Lang.f("%s 뺌", ["목걸이"]) != "목걸이 뺌":
		print("모르는 언어 값인데 한국어로 돌아가지 않음")
		ok = false
	# 설정의 언어 탭
	var sp: Control = SettingsPanel.new()
	sp.open()
	sp._tab_pressed(sp.TAB_LANG)
	if sp.lang_btns.size() != rows.size() or sp.lang_names.size() != rows.size():
		print("언어 탭 버튼 수가 언어 수와 다름: ", sp.lang_btns.size())
		ok = false
	else:
		for i in rows.size():
			if (sp.lang_names[i] as Label).text != str(rows[i]["label"]):
				print("언어 이름이 자기 나라말 그대로가 아님: ", rows[i]["locale"])
				ok = false
		var changed := [0]
		sp.lang_changed.connect(func(): changed[0] += 1)
		(sp.lang_btns[Lang.index_of("ja")] as Button).pressed.emit()
		if Lang.current() != "ja" or Lang.cur() != "ja" or changed[0] != 1 or sp.body.get_node_or_null("LangNote") != null:
			print("일본어를 눌렀는데 저장 값 · 적용 · 알림이 맞지 않음")
			ok = false
		(sp.lang_btns[0] as Button).pressed.emit()
		if Lang.current() != "ko" or Lang.cur() != "ko" or changed[0] != 2:
			print("한국어로 되돌리기가 안 됨")
			ok = false
	sp.free()
	# 근무 중 일시 정지 창에서는 언어를 못 바꿈
	var sp2: Control = SettingsPanel.new()
	sp2.allow_lang = false
	sp2.open(sp2.TAB_LANG)
	(sp2.lang_btns[Lang.index_of("en")] as Button).pressed.emit()
	sp2._pick_lang("en")
	if Lang.current() != "ko" or sp2.body.get_node_or_null("LangNote") == null:
		print("근무 중인데 언어가 바뀌거나 안내가 없음")
		ok = false
	sp2.free()
	Game.profile = keep_pf
	Game.tutorial = keep_tut
	Lang.apply()
	theme = UI.theme()
	return ok


## 도감 상세 보기 (2026-12-18): 도감에 있는 모든 칸이 전신으로 열리고, 옷이 두 번 누르기로 오가고, 검색이 맞게 칠해지는지
func _selftest_dex_detail() -> bool:
	var ok := true
	# 검색 칠하기: 자리·개수, 대소문자, 꺾쇠 글자
	var m: Array = DB.find_all("MRI 는 mri, 금속은 금속", "mri")
	var m2: Array = DB.find_all("금속은 금속금속", "금속")
	var bb := DB.highlight_bbcode("a[b] 금속", "금속", Color("#3b86c8"))
	if m != [[0, 3], [6, 3]] or m2.size() != 3 or not DB.find_all("가나다", " ").is_empty() \
		or bb != "a[lb]b] [bgcolor=#3b86c8][color=#ffffff]금속[/color][/bgcolor]":
		print("검색 칠하기가 다름 ", m, " ", m2, " ", bb)
		ok = false
	# 모든 칸: 겉모습 환자가 만들어지고 옷 그림이 있음
	for t in _dex_order():
		var tag := str(t)
		var sp := PatientGen.showcase(tag)
		if sp.is_empty() or str(sp.get("char", "")) != str(CharLib.get_set(tag).get("tag", "")) or not (sp["items"] as Array).is_empty() or int(sp["height"]) <= 0:
			print("도감 전신을 만들지 못함 ", tag)
			ok = false
	if not PatientGen.showcase("없는_태그").is_empty():
		ok = false
	# 창을 실제로 열어 봄
	var keep_dc: Dictionary = Game.profile.get("dex_chars", {}).duplicate()
	var keep_op := Game.operator
	var dc := {}
	for t in _dex_order():
		dc[str(t)] = 1
	Game.profile["dex_chars"] = dc
	Game.operator = false
	_dex(0, 0)
	var first := str(_dex_order()[0])
	var cell: Button = ((cur.get_meta("dex_box") as Control).get_meta("cells", {}) as Dictionary).get(first, null)
	if cell == null:
		print("만난 캐릭터 칸에 누르는 자리가 없음")
		Game.profile["dex_chars"] = keep_dc
		return false
	cell.pressed.emit()
	var d: Control = cur.get_meta("dex_detail")
	var st: Control = d.stage
	var opened: bool = d.tags.size() == _dex_order().size() and d.tag == first and st.shown and st.showcase and st.outfit() == "street" and d.edit_btn == null \
		and st.walk_dir > 0.0 and st.walk < 0.0      # 처음 열면 왼쪽에서 걸어 들어오는 중
	st._process(3.0)
	opened = opened and st.walk_dir == 0.0 and st.walk == 0.0
	# 필수 정보 표: 인물 설정 직업, 키·몸무게, 등장, 자주 찍은 영상(기록이 있을 때만)
	var keep_ex: Dictionary = Game.profile.get("dex_exams", {}).duplicate(true)
	Game.profile["dex_exams"] = {}
	d._show_char()
	var facts_ok: bool = d.fact_values.get("직업", "") == DB.char_job(first) and d.fact_values.get("등장", "") == "출근 1일차부터" \
		and str(d.fact_values.get("키", "")).ends_with("cm") and d.fact_values.get("자주 찍은 영상", "") == "아직 기록 없음" and d.fact_values.get("만난 횟수", "") == "1번"
	Game.dex_exam(first, "무릎")
	Game.dex_exam(first, "뇌")
	Game.dex_exam(first, "무릎")
	d._show_char()
	facts_ok = facts_ok and d.fact_values.get("자주 찍은 영상", "") == "무릎 (2번)" and Game.dex_top_exam("없는_태그") == ["", 0] \
		and DB.dex_appears(CharLib.tag_of("115")) == "방사선사 모드 희귀" and DB.dex_appears(CharLib.tag_of("61")).begins_with("출근 ")
	Game.profile["dex_exams"] = keep_ex
	# 한 번 누르면 그 캐릭터의 전용 대사 말풍선(옷은 그대로), 두 번이면 검사복, 또 두 번이면 일상복
	# 2026-12-18 사용자: "터치할 때마다, 그 캐릭터들이 하던 특유의 대사들도 도감에서 말풍선" → 21줄을 다 듣기 전엔 같은 말이 또 안 나옴
	var got := []
	st.touched.connect(func(kind: String, _i: int): got.append(kind))
	var body: Vector2 = st.px_to_screen("front", CharLib.landmark(st.cs, "front", "belly"))
	var own_lines: Array = DB.dex_talk_lines(first)
	var heard := {}
	var single_ok: bool = own_lines.size() == 21
	for i in own_lines.size():
		st._click(body)
		single_ok = single_ok and st.bubble.visible and st.bubble_label.text in own_lines and not heard.has(st.bubble_label.text)
		heard[st.bubble_label.text] = true
		st._process(st.DOUBLE_SEC + 0.1)
	var last_line: String = st.bubble_label.text
	st._click(body)
	single_ok = single_ok and st.bubble_label.text in own_lines and st.bubble_label.text != last_line
	st._process(st.DOUBLE_SEC + 0.1)
	single_ok = single_ok and got.count("talk") == own_lines.size() + 1 and got.size() == got.count("talk") and st.outfit() == "street"
	got.clear()
	st._click(body)
	st._click(body)
	var gown_ok: bool = got == ["talk", "change"] and st.outfit() == "gown" and st.bubble_label.text in DB.char_lines(first, "change")
	st._tick_change(1.0)
	st._click(body)
	st._click(body)
	var back_ok: bool = got == ["talk", "change", "talk", "change"] and st.outfit() == "street"
	# 돋보기: 버튼을 누르면 나오고, 다시 누르면 들어감
	d._on_mag_btn()
	var out_ok: bool = d.mag.visible and not d.mag.docked and not d.mag_icon.visible
	d.pop_tw.custom_step(2.0)      # 떨어지는 연출을 끝까지 돌림
	out_ok = out_ok and not d.popping and d.mag.mouse_filter == Control.MOUSE_FILTER_STOP and d.mag.scale.is_equal_approx(Vector2.ONE) and absf(d.mag.rotation) < 0.001
	d._on_mag_btn()
	var in_ok: bool = not d.mag.visible and d.mag_icon.visible
	# 다음·이전, 맨 끝에서 처음으로
	# 이전: 왼쪽으로 걸어 나간 뒤 앞 칸이 오른쪽에서 걸어 들어옴. 다음은 반대. 걸어 나가는 중에 또 누르면 바로 넘어감
	d._step(-1)
	var wrap_ok: bool = d.stepping and d.at == 0 and st.walk_dir < 0.0
	st._process(3.0)
	wrap_ok = wrap_ok and not d.stepping and d.at == d.tags.size() - 1 and st.walk > 0.0 and st.walk_dir < 0.0
	st._process(3.0)
	wrap_ok = wrap_ok and st.walk == 0.0 and st.walk_dir == 0.0
	d._step(1)
	wrap_ok = wrap_ok and d.stepping and st.walk_dir > 0.0
	d._step(1)
	wrap_ok = wrap_ok and not d.stepping and d.at == 1 and st.walk < 0.0 and st.walk_dir > 0.0
	st._process(3.0)
	d._step(-1)
	st._process(3.0)
	st._process(3.0)
	wrap_ok = wrap_ok and d.at == 0 and d.tag == first and st.walk_dir == 0.0
	# 예외 캐릭터 1~3은 도감에 없고, 이상한 캐릭터만 맨 끝 "No.???" (2026-12-18 사용자). 여기서도 옷은 안 갈아입음
	var no_ex_ok: bool = d.tags.find("ex_kiki") < 0 and str(d.tags[-1]) == CharLib.WEIRD_TAG
	# 멍청이 월드 엔딩을 보기 전에는 후드 쓴 모습 (본 뒤의 "동지" 모습은 아래에서 따로 봄)
	var keep_seen: Array = (Game.profile.get("seen", []) as Array).duplicate()
	Game.profile["seen"] = keep_seen.filter(func(e): return e != "dumbworld")
	d._step(-1)
	st._process(3.0)
	st._process(3.0)
	got.clear()
	body = st.px_to_screen("front", CharLib.landmark(st.cs, "front", "belly"))
	st._click(body)
	var weird_said: bool = st.bubble_label.text in DB.WEIRD_LINES
	st._click(body)
	var weird_ok: bool = weird_said and st.bubble_label.text in DB.WEIRD_REFUSE and d.tag == CharLib.WEIRD_TAG and st.visible and d.no_label.text == "No.???" and d.name_label.text == "???" \
		and d.fact_values.get("직업", "") == "???" and d.fact_values.get("만난 횟수", "") == "1번" and got == ["weird", "weird_change"] and st.outfit() == "street"
	weird_ok = weird_ok and str(st.cs.get("tag", "")) == CharLib.WEIRD_TAG
	# 멍청이 월드 엔딩을 본 뒤 (2026-12-23 사용자): 도감도 후드 벗은 모습, 말은 "동지"에게. 옷은 여전히 안 갈아입음
	Game.profile["seen"] = keep_seen + ["dumbworld"]
	d._show_char()
	st._process(3.0)
	got.clear()
	st._click(body)
	var friend_said: bool = st.bubble_label.text in (DB.WEIRD_FRIEND_GREET + DB.WEIRD_FRIEND_TALK)
	st._click(body)
	weird_ok = weird_ok and friend_said and str(st.cs.get("tag", "")) == CharLib.WEIRD_UNHOOD_TAG and st.bubble_label.text in DB.WEIRD_FRIEND_REFUSE \
		and st.outfit() == "street" and d.name_label.text == "???"
	if not weird_ok:
		print("이상한 캐릭터 도감: ", st.cs.get("tag", ""), " / ", st.bubble_label.text, " / ", got)
	Game.profile["seen"] = keep_seen
	d._show_char()
	# 112번(나인간): 도감에서도 검사복 차림에서 지퍼를 끝까지 내리면 거죽이 벗겨짐. 기록은 안 바뀌고, 다시 보면 사람 모습 (2026-12-18 사용자)
	var seen_before: bool = Game.profile.get("alien_seen", false)
	d.at = d.tags.find(CharLib.tag_of("112"))
	d._show_char()
	var alien_ok: bool = d.name_label.text == "나인간" and not st.p.get("alien", false)
	d._on_touched("change", -1)
	st._tick_change(1.0)
	alien_ok = alien_ok and st.zip_on and st.outfit() == "gown"
	st._zip_set(1.0)
	st._process(0.7)
	st._process(0.7)
	alien_ok = alien_ok and st.p.get("alien", false) and not st.zip_on and d.name_label.text == DB.ALIEN_NAME \
		and str(st.cs.get("tag", "")).ends_with("외계인") and Game.profile.get("alien_seen", false) == seen_before
	st._click(st.px_to_screen("front", CharLib.landmark(st.cs, "front", "belly")))
	alien_ok = alien_ok and st.bubble_label.text in (DB.ALIEN_ENTER_LINES + DB.ALIEN_REVEAL_LINES)
	d._show_char()
	alien_ok = alien_ok and d.name_label.text == "나인간" and not st.p.get("alien", false)
	# 긴 이름은 글씨를 줄여 검색 칸에 안 닿게 (2026-12-18 사용자)
	var name_ok := true
	for t in d.tags:
		var nm := "???" if str(t) == CharLib.WEIRD_TAG else str(CharLib.get_set(str(t)).get("name", ""))
		d._set_name(nm)
		var nfs: int = d.name_label.get_theme_font_size("font_size")
		if UI.bold().get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > d.NAME_W or d.name_label.position.x + d.NAME_W > d.search.position.x:
			print("도감 이름이 검색 칸에 닿음 ", nm, " ", nfs)
			name_ok = false
	d._set_name("서하윤")
	name_ok = name_ok and d.name_label.get_theme_font_size("font_size") == d.NAME_SIZE
	# 직업 바꿈 · 43번은 일본 사람 사토 유키 (2026-12-18 사용자). 옛 태그로 된 기록도 읽힘
	var jobs_ok := true
	for jc in [["107", "배우 지망생"], ["106", "도축업자"], ["102", "사무직"], ["104", "백수"], ["111", "유튜버"]]:
		if DB.char_job(CharLib.tag_of(str(jc[0]))) != str(jc[1]):
			print("직업이 다름 ", jc, " ", DB.char_job(CharLib.tag_of(str(jc[0]))))
			jobs_ok = false
	jobs_ok = jobs_ok and str(CharLib.get_set(CharLib.tag_of("43")).get("name", "")) == "사토 유키" \
		and str(CharLib.get_set("43_박유진_25").get("tag", "")) == CharLib.tag_of("43") and CharLib.migrate({"43_박유진_25": 3}) == {CharLib.tag_of("43"): 3}
	d.close()
	var closed_ok: bool = d.is_queued_for_deletion()
	# 화면 없는 실행(headless)에서는 판 그림이 붙은 무대를 지울 때 엔진이 오류 줄을 쏟아냄 → 판을 먼저 떼고 바로 지움
	var drop := func(win: Control) -> void:
		for mi in win.stage.world.find_children("*", "MeshInstance3D", true, false):
			mi.mesh = null
		win.free()
	drop.call(d)
	# 운영자 모드에서 쓴 설명: 저장되고, 검색에 칠해지고, 게임에 든 글과 같게 되돌리면 지워짐
	DB._dex_notes_ensure()
	var keep_user: Dictionary = DB._dex_notes_user.duplicate()
	var had_file := SaveFile.exists(DB.DEX_NOTES_USER)
	Game.operator = true
	d = _dex_detail(first)
	var builtin := str(DB._dex_notes.get(DB.dex_note_key(first), ""))
	d._on_edit_btn()
	d.editor.text = "  금속을 싫어함. 금속 탐지기 [소리]도 싫어함.  "
	d._on_edit_btn()
	d.search.text = "금속"
	d._refresh_note()
	var disk = SaveFile.peek(DB.DEX_NOTES_USER)
	var note_ok: bool = d.edit_btn != null and not d.editor.visible and DB.dex_note(first) == "금속을 싫어함. 금속 탐지기 [소리]도 싫어함." \
		and disk is Dictionary and str(disk.get(DB.dex_note_key(first), "")) == DB.dex_note(first) \
		and d.count_label.text == "2곳" and d.note.get_parsed_text() == DB.dex_note(first)
	DB.set_dex_note(first, builtin)
	note_ok = note_ok and DB.dex_note(first) == builtin and not DB._dex_notes_user.has(DB.dex_note_key(first))
	drop.call(d)
	# 운영자 모드: 한 명도 안 만났어도 도감이 전부 열림 (기록은 그대로). 꺼져 있으면 만난 칸만 눌림
	Game.profile["dex_chars"] = {first: 2}
	_dex(0, 0)
	var cells_op: Dictionary = (cur.get_meta("dex_box") as Control).get_meta("cells", {})
	d = _dex_detail(str(_dex_order()[1]))
	var all_ok: bool = cells_op.size() == DEX_PER_PAGE and d.tags.size() == _dex_order().size() and d.tag == str(_dex_order()[1]) \
		and d.fact_values.get("만난 횟수", "") == "0번" and (Game.profile["dex_chars"] as Dictionary) == {first: 2}
	drop.call(d)
	Game.operator = false
	_dex(0, 0)
	var cells_off: Dictionary = (cur.get_meta("dex_box") as Control).get_meta("cells", {})
	d = _dex_detail(first)
	all_ok = all_ok and cells_off.size() == 1 and cells_off.has(first) and d.tags == [first]
	drop.call(d)
	note_ok = note_ok and all_ok
	# 맨 끝 쪽: 이상한 캐릭터 칸은 만나기 전엔 안 눌리고, 만나면 눌림
	_dex(0, _dex_last_page())
	weird_ok = weird_ok and not ((cur.get_meta("dex_box") as Control).get_meta("cells", {}) as Dictionary).has(CharLib.WEIRD_TAG)
	Game.profile["dex_chars"] = {CharLib.WEIRD_TAG: 1}
	_dex(0, _dex_last_page())
	weird_ok = weird_ok and ((cur.get_meta("dex_box") as Control).get_meta("cells", {}) as Dictionary).has(CharLib.WEIRD_TAG)
	# 되돌리기
	DB._dex_notes_user = keep_user
	if had_file:
		SaveFile.write(DB.DEX_NOTES_USER, keep_user)
	else:
		SaveFile.remove(DB.DEX_NOTES_USER)
	Game.operator = keep_op
	Game.profile["dex_chars"] = keep_dc
	if not (opened and facts_ok and single_ok and gown_ok and back_ok and out_ok and in_ok and wrap_ok and no_ex_ok and weird_ok and alien_ok and name_ok and jobs_ok and closed_ok and note_ok):
		print("도감 상세 보기 점검: ", {"opened": opened, "facts": facts_ok, "single": single_ok, "gown": gown_ok, "back": back_ok, "mag_out": out_ok, "mag_in": in_ok,
			"wrap": wrap_ok, "no_exception": no_ex_ok, "weird": weird_ok, "alien": alien_ok, "name": name_ok, "jobs": jobs_ok, "closed": closed_ok, "note": note_ok})
		ok = false
	return ok


## 저장 파일 안전장치 점검 (2026-12-17): 임시 파일에 쓰고 바꿔치기, 직전 저장은 백업으로, 깨진 파일은 백업에서 되살림.
## 다 깨졌으면 말없이 1일차가 되지 않고 알림이 뜨는지까지
func _selftest_savefile() -> bool:
	var ok := true
	var pth := "user://_selftest_save.json"
	var raw := func(path: String, txt: String) -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(txt)
		f.close()
	SaveFile.remove(pth)
	if FileAccess.file_exists(pth + SaveFile.BROKEN):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(pth + SaveFile.BROKEN))
	# 두 번 쓰면: 본 파일은 새것, 백업은 직전 것, 임시 파일은 남지 않음
	SaveFile.write(pth, {"n": 1})
	SaveFile.write(pth, {"n": 2})
	var a = SaveFile.read(pth)
	var two_ok: bool = a is Dictionary and int(a["n"]) == 2 and SaveFile.last_source == "" and not FileAccess.file_exists(pth + SaveFile.TMP) \
		and int(SaveFile._parse(pth + SaveFile.BAK)["n"]) == 1
	# 쓰다가 꺼짐 (본 파일이 반쯤 쓰인 것과 같음): 백업에서 되살리고, 본 파일도 다시 멀쩡해짐
	raw.call(pth, "{\"n\": 3, \"li")
	var b = SaveFile.read(pth)
	var bak_ok: bool = b is Dictionary and int(b["n"]) == 1 and SaveFile.last_source == "bak" and SaveFile._parse(pth) != null \
		and FileAccess.file_exists(pth + SaveFile.BROKEN)
	# 바꿔치기 직전에 꺼짐 (본 파일 없음 + 다 쓴 임시 파일): 임시 파일이 가장 새것
	SaveFile.write(pth, {"n": 4})
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pth))
	raw.call(pth + SaveFile.TMP, "{\"n\": 5}")
	var c = SaveFile.peek(pth)
	var keep_src := SaveFile.last_source
	var peek_ok: bool = c is Dictionary and int(c["n"]) == 5 and not FileAccess.file_exists(pth) and SaveFile.exists(pth)
	c = SaveFile.read(pth)
	var tmp_ok: bool = peek_ok and keep_src == "bak" and c is Dictionary and int(c["n"]) == 5 and SaveFile.last_source == "tmp"
	# 임시 파일을 쓰다가 꺼짐 (반쯤 쓰인 임시 파일 + 멀쩡한 본 파일): 본 파일 그대로
	raw.call(pth + SaveFile.TMP, "{\"n\": 6, ")
	var d = SaveFile.read(pth)
	var part_ok: bool = d is Dictionary and int(d["n"]) == 5 and SaveFile.last_source == ""
	# 전부 깨짐: null + "lost", 그 뒤에는 "none" (깨진 것들이 치워져 다시 걸리지 않음)
	raw.call(pth, "???")
	raw.call(pth + SaveFile.BAK, "{")
	var e = SaveFile.read(pth)
	var lost_ok: bool = e == null and SaveFile.last_source == "lost" and not SaveFile.exists(pth)
	e = SaveFile.read(pth)
	lost_ok = lost_ok and e == null and SaveFile.last_source == "none"
	SaveFile.remove(pth)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pth + SaveFile.BROKEN))
	if not (two_ok and bak_ok and tmp_ok and part_ok and lost_ok):
		print("저장 파일 안전장치 오류 ", two_ok, " ", bak_ok, " ", tmp_ok, " ", part_ok, " ", lost_ok)
		ok = false
	# 출근 저장: 깨지면 직전 저장(앞 환자)에서 이어 가고, 다 깨졌으면 1일차 + 알림. 엔딩 뒤 지우면 백업까지 지워짐
	var keep_mode := Game.mode
	var keep_s := Game.s
	var keep_note := Game.forced_quit_note
	var files := {}
	for ext in ["", SaveFile.TMP, SaveFile.BAK]:
		var fp: String = Game.CAREER_PATH + ext
		files[fp] = FileAccess.get_file_as_string(fp) if FileAccess.file_exists(fp) else null
	Game.mode = "career"
	Game.nosave = false
	Game.s = Game._blank()
	Game.s["day"] = 9
	Game.s["total"] = 111
	Game.save_career()
	Game.s["total"] = 222
	Game.save_career()
	raw.call(Game.CAREER_PATH, "{\"day\": 9, \"tot")
	var title_day := int((SaveFile.peek(Game.CAREER_PATH) as Dictionary).get("day", 0))
	Game.load_career()
	var rec_ok: bool = title_day == 9 and int(Game.s["day"]) == 9 and int(Game.s["total"]) == 111 and "되살렸습니다" in Game.forced_quit_note
	raw.call(Game.CAREER_PATH, "{\"day\": 9, \"tot")
	raw.call(Game.CAREER_PATH + SaveFile.BAK, "")
	Game.load_career()
	var gone_ok: bool = int(Game.s["day"]) == 1 and int(Game.s["total"]) == 0 and "손상" in Game.forced_quit_note and Game.has_career()
	Game.save_career()
	Game.delete_career()
	var del_ok: bool = not Game.has_career() and not FileAccess.file_exists(Game.CAREER_PATH + SaveFile.BAK)
	Game.load_career()      # 저장이 아예 없으면 알림 없이 새 게임
	var fresh_ok: bool = int(Game.s["day"]) == 1 and Game.forced_quit_note == ""
	if not (rec_ok and gone_ok and del_ok and fresh_ok):
		print("출근 저장 되살리기 오류 ", rec_ok, " ", gone_ok, " ", del_ok, " ", fresh_ok)
		ok = false
	SaveFile.remove(Game.CAREER_PATH)
	if FileAccess.file_exists(Game.CAREER_PATH + SaveFile.BROKEN):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.CAREER_PATH + SaveFile.BROKEN))
	for fp in files:
		if files[fp] != null:
			raw.call(fp, str(files[fp]))
	Game.mode = keep_mode
	Game.s = keep_s
	Game.forced_quit_note = keep_note
	return ok


## 스토리 곡 점검 (2026-12-15 사용자 제공 12곡): 오프닝·엔딩 11개가 저마다 다른 곡을 찾고, 파일이 열리며 반복되는지,
## 해고 엔딩처럼 금액이 들어간 컷·엔딩 기록에서 다시 보기도 같은 곡인지
func _selftest_story_bgm() -> bool:
	var ok := true
	var seen := {}
	var lists := [["opening", DB.OPENING]]
	for id in DB.ENDING_ORDER:
		lists.append([id, DB.ENDINGS[id]["cuts"]])
	for pair in lists:
		var want := "story_" + str(pair[0])
		var got := DB.story_bgm(pair[1])
		if got != want or seen.has(got) or not Sfx.BGM.has(got):
			print("스토리 곡: ", pair[0], " → ", got)
			ok = false
			continue
		seen[got] = true
		var st = load(Sfx.BGM[got])
		if not (st is AudioStreamOggVorbis) or st.get_length() < 20.0:
			print("스토리 곡 파일: ", got)
			ok = false
	for id in ["early", "fired"]:
		if DB.story_bgm(DB.ending_cuts(id, 1234567, true)) != "story_" + id:
			ok = false
	if DB.story_bgm([]) != "":
		ok = false
	return ok and seen.size() == 12


## 근무 18일 개편 점검 (2026-12-15 사용자): 새 기믹(장비 세기·시술 후 대기·과잉 거절 함정), 종합 시험 구성,
## 불필요 이관 배수, 튜토리얼이 저장·기록을 안 건드리는지, 서류 넘기기, 엔딩 자막의 금액 자리
func _selftest_schedule() -> bool:
	var ok := true
	var keep_t: float = PatientGen.machine_t
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	var day_t := DB.day_of_workday(15)      # 2026-12-20 근무 20일: 장비 세기는 19일차(D15)
	var day_x := DB.day_of_workday(18)      # 종합 시험은 24일차(D18)부터
	if day_x != 24 or day_t != 19 or DB.stage_of(23) != DB.TESLA_STAGE or DB.stage_of(18) != DB.FAKE_STAGE or DB.stage_of(day_t) != DB.TESLA_STAGE or DB.stage_of(day_x) != DB.EXAM_STAGE \
			or DB.stage_of(DB.day_of_workday(19)) != DB.BOSS_STAGE or DB.stage_of(8) != DB.VENDOR_STAGE \
			or DB.stage_of(DB.LAST_DAY) != DB.MAX_STAGE or DB.stage_of(DB.day_of_workday(4)) != DB.REFER_STAGE \
			or DB.stage_of(DB.day_of_workday(5)) != DB.VENDOR_STAGE or DB.stage_of(DB.day_of_workday(7)) != DB.XRAY_STAGE:
		print("개편: 단계가 열리는 날이 다름")
		ok = false
	if DB.pay_per_patient(DB.LAST_DAY) != 19800 or DB.pay_per_patient(1) != DB.PAY_START:
		print("개편: 환자당 수당 오류 ", DB.pay_per_patient(1), " ", DB.pay_per_patient(DB.LAST_DAY))
		ok = false
	var date_re := RegEx.new()
	date_re.compile("(\\d{4}-\\d{2}-\\d{2})")
	var today_unix := Time.get_unix_time_from_datetime_string(DB.date_of(day_t))
	var n_tesla := 0
	var n_recent := 0
	var n_old := 0
	var n_low_ok := 0
	for mt in [3.0, 1.5]:
		PatientGen.machine_t = mt
		for i in 3000:
			var q := PatientGen.make(520000 + i * 37, day_t, DB.TESLA_STAGE)
			if q.get("weird", false) or q.get("robot", false):
				continue
			var why_t := false
			var why_r := false
			for r in q["reasons"]:
				if str(r["why"]) == DB.TESLA_WHY:
					why_t = true
				if str(r["why"]) == DB.RECENT_WHY:
					why_r = true
			var low := false
			for c in q["cards"]:
				if str(c.get("field", "")) == "1.5T":
					low = true
				if c.has("field") and str(c["label"]) != "MR Conditional":
					print("개편: 조건 카드가 아닌데 장비 세기가 적힘 ", c)
					ok = false
			var fresh := false
			var old := false
			for h in q["history"]:
				var m := date_re.search(str(h))
				if m == null:
					continue
				var ago := int(round((today_unix - Time.get_unix_time_from_datetime_string(m.get_string(1))) / 86400.0))
				if ago < DB.WAIT_DAYS:
					fresh = true
				else:
					old = true
			if float(q["tesla"]) != mt or str(q["today"]) != DB.date_of(day_t):
				ok = false
			# 3T 인 날: "1.5T 까지" 카드 = 이관. 1.5T 인 날: 그런 카드가 있어도 그것 때문에 이관하지는 않음
			if mt >= 2.9:
				if why_t != low or (why_t and not q["refer"]):
					print("개편: 장비 세기 정답 오류 ", q["seed"], " ", why_t, " ", low)
					ok = false
				if why_t:
					n_tesla += 1
			else:
				if why_t:
					print("개편: 1.5T 장비인 날에 세기 때문에 이관 ", q["seed"])
					ok = false
				if low and q["reasons"].is_empty():
					n_low_ok += 1
			# 시술 날짜가 6주 안쪽 = 이관, 지났으면 그것 때문에 이관하지 않음
			if why_r != fresh or (why_r and not q["refer"]):
				print("개편: 시술 후 대기 정답 오류 ", q["seed"], " ", q["history"], " ", why_r)
				ok = false
			if why_r:
				n_recent += 1
			if old and q["reasons"].is_empty() and not DB.is_special(str(q["char"])):        # 특수 캐릭터는 저마다 다른 숙제가 있음
				n_old += 1
				PatientGen.reveal(q)
				q["changed"] = true
				for it in q["items"]:
					it["removed"] = true
				if q["refer"] or (not q["vendor"].get("need", false) and not PatientGen.judge_scan(q)["ok"]):
					print("개편: 대기 기간이 지난 환자를 못 찍음 ", q["seed"])
					ok = false
		# 그 전 단계에는 날짜·장비 세기가 안 나옴
		for i in 400:
			var b := PatientGen.make(530000 + i * 41, DB.day_of_workday(11), DB.FAKE_STAGE)
			for c in b["cards"]:
				if c.has("field") or c.has("wait"):
					ok = false
			for h in b["history"]:
				if date_re.search(str(h)) != null:
					ok = false
	if n_tesla < 60 or n_recent < 60 or n_old < 30 or n_low_ok < 30:
		print("개편: 새 기믹 환자가 너무 적음 ", [n_tesla, n_recent, n_old, n_low_ok])
		ok = false
	# 종합 시험: 촬영이 정답인 환자가 절반 이상, 그 가운데 "겁나 보이는" 서류(카드·조영 조건)가 있는 환자가 많아야 함
	var ex_n := 0
	var ex_scan := 0
	var ex_scary := 0
	var kinds := {}
	for mt in [3.0, 1.5]:
		PatientGen.machine_t = mt
		for i in 2500:
			var q := PatientGen.make(540000 + i * 43, day_x, DB.EXAM_STAGE)
			if q.get("weird", false) or q.get("robot", false):
				continue
			ex_n += 1
			for r in q["reasons"]:
				kinds[str(r["why"])] = int(kinds.get(str(r["why"]), 0)) + 1
			if not q["refer"]:
				ex_scan += 1
				if not q["cards"].is_empty() or q.get("xray_clear", false) or q.get("contrast", false):
					ex_scary += 1
	var scan_rate := float(ex_scan) / maxf(1.0, ex_n)
	var scary_rate := float(ex_scary) / maxf(1.0, ex_scan)
	print("종합 시험: 촬영이 정답 %.0f%%, 그 가운데 겁나 보이는 환자 %.0f%%, 이관 이유 %d가지" % [scan_rate * 100.0, scary_rate * 100.0, kinds.size()])
	if scan_rate < 0.5 or scan_rate > 0.75 or scary_rate < 0.5 or kinds.size() < 8 or not kinds.has(DB.TESLA_WHY) or not kinds.has(DB.RECENT_WHY):
		ok = false
	PatientGen.machine_t = keep_t
	# 불필요 이관: 2026-12-18 사용자 "2배 차감은 없애고" → 종합 시험·방사선사 모드 모두 1.1배
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = DB.day_of_workday(14)
	var m_before := Game.unneeded_mult()
	Game.s["day"] = day_x
	var m_exam := Game.unneeded_mult()
	Game.mode = "radio"
	var m_radio := Game.unneeded_mult()
	if not is_equal_approx(m_before, DB.UNNEEDED_MULT) or not is_equal_approx(m_exam, DB.UNNEEDED_MULT) or not is_equal_approx(m_radio, DB.UNNEEDED_MULT):
		print("개편: 불필요 이관 배수 오류 ", [m_before, m_exam, m_radio])
		ok = false
	# 튜토리얼: 하던 판·기록을 떠 뒀다가 그대로 되돌림. 저장 파일도 안 건드림
	Game.mode = "radio"
	Game.s = Game._blank()
	Game.s["day"] = 7
	Game.s["total"] = 4321
	var pf_keep: Dictionary = Game.profile
	Game.profile = pf_keep.duplicate(true)
	Game.profile["dex_items"] = {}
	var had_file := FileAccess.file_exists(Game.CAREER_PATH)
	var file_txt := FileAccess.get_file_as_string(Game.CAREER_PATH) if had_file else ""
	Game.begin_tutorial()
	Game.start_day()
	var tp := Game.next_patient()
	Game.finish_patient("ok", tp)
	Game.dex_item("ring")
	Game.save_career()
	var in_tut: bool = Game.tutorial and Game.mode == "career" and int(Game.s["day"]) == 1 and Game.stage() == 0 and int(Game.s["total"]) > 0
	Game.end_tutorial()
	var file_same: bool = FileAccess.file_exists(Game.CAREER_PATH) == had_file and (not had_file or FileAccess.get_file_as_string(Game.CAREER_PATH) == file_txt)
	if not in_tut or Game.tutorial or Game.mode != "radio" or int(Game.s["day"]) != 7 or int(Game.s["total"]) != 4321 \
			or not (Game.profile["dex_items"] as Dictionary).is_empty() or not file_same:
		print("개편: 튜토리얼이 판·기록을 건드림 ", in_tut, " ", Game.mode, " ", Game.s["day"], " ", file_same)
		ok = false
	Game.profile = pf_keep
	# 옛 일정(31일)의 저장은 이어 하지 않고 1일차부터
	if DB.SCHEDULE_VER < 2 or int(Game._blank()["sched"]) != DB.SCHEDULE_VER:
		ok = false
	# 서류 넘기기: Tab 은 다음 장, Shift+Tab 은 앞 장, 한 바퀴 돌면 제자리
	PatientGen.machine_t = 3.0
	var tb: Control = preload("res://scripts/work/board.gd").new()
	tb.size = Vector2(780, 660)
	add_child(tb)
	var with_card := {}
	for i in 400:
		var q := PatientGen.make(550000 + i, day_t, DB.TESLA_STAGE)
		if not q["cards"].is_empty() and not q.get("weird", false):
			with_card = q
			break
	tb.set_patient(with_card, DB.TESLA_STAGE)
	var order: Array = tb.tab_order.duplicate()
	var first := str(tb.tab)
	var walked := []
	for i in order.size():
		tb.cycle_tab(1)
		walked.append(str(tb.tab))
	tb.cycle_tab(-1)
	var back := str(tb.tab)
	if order.size() < 2 or walked[-1] != first or walked.size() != order.size() or back != str(order[posmod(order.find(first) - 1, order.size())]) \
			or not tb.today_l.visible or not ("장비 3T" in tb.today_l.text):
		print("개편: 서류 넘기기·오늘 쪽지 오류 ", order, " ", walked, " ", back, " ", tb.today_l.text)
		ok = false
	tb.set_patient(PatientGen.make(550001, 1, 0), 0)
	if tb.today_l.visible:
		print("개편: 1일차에 장비 세기 쪽지가 보임")
		ok = false
	tb.queue_free()
	PatientGen.machine_t = keep_t
	# 엔딩 자막: 금액 자리가 남지 않고, 해고·조기 해고는 왜 잘렸는지(돈)가 자막에 있음
	for id in DB.ENDINGS:
		for known in [false, true]:
			for c in DB.ending_cuts(str(id), -123456, known):
				if "{" in str(c[1]) or "}" in str(c[1]):
					print("개편: 엔딩 자막에 빈 자리 ", id, " ", c[1])
					ok = false
	var fired_txt := ""
	for c in DB.ending_cuts("fired", 2345678, true):
		fired_txt += str(c[1])
	var early_txt := ""
	for c in DB.ending_cuts("early", -40200, true):
		early_txt += str(c[1])
	if not ("2,345,678원" in fired_txt) or not ("-40,200원" in early_txt):
		print("개편: 해고 엔딩에 금액 설명이 없음 ", fired_txt, " / ", early_txt)
		ok = false
	# 브리핑: 단계가 열리는 날과 마지막 날에 있고, 첫날 브리핑은 환복부터 말함. 매뉴얼은 모든 단계에 쉬운 한 줄 요약
	for sd in DB.STAGE_DAYS:
		if not DB.BRIEFINGS.has(int(sd)):
			print("개편: 브리핑 없는 강화일 ", sd)
			ok = false
	for bd in DB.BRIEFINGS:
		if not (int(bd) in DB.STAGE_DAYS) and not (int(bd) in [DB.LAST_DAY, DB.EQUIP_DAY, DB.MAINT_DAY, DB.IMPATIENT_FROM_DAY]):
			print("개편: 강화일이 아닌 날의 브리핑 ", bd)
			ok = false
	if not ("환복" in str(DB.BRIEFINGS[1]["line"]) or "환복" in str(DB.BRIEFINGS[1]["points"][0])):
		print("개편: 첫날 브리핑이 환복부터 말하지 않음")
		ok = false
	var staged := {}
	for pg in DB.MANUAL:
		staged[int(pg["stage"])] = true
		if str(pg.get("sum", "")) == "" or str(pg["sum"]).length() > 70:
			print("개편: 매뉴얼 한 줄 요약이 없거나 너무 김 ", pg["title"])
			ok = false
	if staged.size() != DB.MAX_STAGE + 1:
		print("개편: 매뉴얼에 빠진 단계가 있음 ", staged.keys())
		ok = false
	ok = _selftest_day16_17() and ok
	ok = _selftest_equip_boss() and ok
	ok = _selftest_debut() and ok
	Game.mode = keep_mode
	Game.s = keep_s
	print("근무 일정 개편(단계·새 기믹·브리핑·매뉴얼) ", ok)
	return ok


## 2026-12-18 사용자: 16일차 장비 점검 날("3T 장비에서만" 카드), 17일차부터 30초 넘으면 환자 퇴장 + 징계, 종합 시험 18일차
func _selftest_day16_17() -> bool:
	var ok := true
	var keep := [PatientGen.machine_t, PatientGen.three_t_only, PatientGen.maint]
	# 1.5T 인 날 + "3T 장비에서만" 이 섞이는 날: 그 카드가 이관 사유가 됨. 1.5T 까지 카드 때문에 이관하는 일은 없음
	PatientGen.machine_t = 1.5
	PatientGen.three_t_only = true
	PatientGen.maint = true
	var n_low := 0
	for i in 400:
		var q := PatientGen.make(600000 + i * 13, DB.MAINT_DAY, DB.TESLA_STAGE)
		for r in q["reasons"]:
			if str(r["why"]) == DB.TESLA_WHY:
				print("16일차: 1.5T 인 날에 '1.5T 까지' 카드로 이관 ", q["seed"])
				ok = false
			if str(r["why"]) == DB.TESLA_LOW_WHY:
				n_low += 1
				var has3 := false
				for c in q["cards"]:
					has3 = has3 or str(c.get("field", "")) == DB.FIELD_3T_ONLY
				if not has3 and not q["cards"].is_empty():
					print("16일차: 3T 전용 이관 사유인데 카드가 3T 전용이 아님 ", q["seed"])
					ok = false
		if not q.get("maint", false):
			ok = false
	# 3T 인 날: "3T 장비에서만" 카드는 미끼(찍어도 됨)
	PatientGen.machine_t = 3.0
	PatientGen.maint = false
	var n_bait := 0
	for i in 400:
		var q := PatientGen.make(610000 + i * 13, DB.MAINT_DAY + 1, DB.TESLA_STAGE)
		var low_reason := false
		for r in q["reasons"]:
			low_reason = low_reason or str(r["why"]) == DB.TESLA_LOW_WHY
		for c in q["cards"]:
			if str(c.get("field", "")) == DB.FIELD_3T_ONLY and not c.get("cond_fail", false):
				n_bait += 1
		if low_reason:
			print("3T 인 날에 3T 전용 카드로 이관 ", q["seed"])
			ok = false
	PatientGen.machine_t = keep[0]
	PatientGen.three_t_only = keep[1]
	PatientGen.maint = keep[2]
	if n_low < 25 or n_bait < 20:
		print("16일차: 3T 전용 카드가 너무 적음 ", [n_low, n_bait])
		ok = false
	if DB.MAINT_DAY != 22 or DB.three_t_only_on("career", 19) or not DB.three_t_only_on("career", 22) or not DB.three_t_only_on("radio", 1):
		print("3T 전용 카드가 섞이는 날 오류")
		ok = false
	# 장비 점검 날은 출근 모드에서 하루 종일 1.5T, 쪽지에 점검 표시
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = DB.MAINT_DAY
	for k in 6:
		Game.start_day()
		if float(Game.s["tesla"]) != 1.5:
			print("장비 점검 날인데 3T")
			ok = false
	var mp := Game.next_patient()
	if not mp.get("maint", false) or float(mp["tesla"]) != 1.5:
		print("장비 점검 날 환자에 표시 없음")
		ok = false
	var tb: Control = preload("res://scripts/work/board.gd").new()
	add_child(tb)
	tb.set_patient(mp, Game.stage())
	if not mp.get("weird", false) and not ("3T 점검 중" in tb.today_l.text):
		print("장비 점검 쪽지 없음 ", tb.today_l.text)
		ok = false
	tb.queue_free()
	# 기다리다 지친 환자: 17일차부터 출근 모드만. 차감 1.3배 + 패널티 + 징계
	if DB.impatient_on("career", 22) or not DB.impatient_on("career", 23) or not DB.impatient_on("career", DB.LAST_DAY) or not DB.impatient_on("radio", 1):
		print("기다리다 지친 환자: 날짜 오류")
		ok = false
	Game.s["day"] = DB.IMPATIENT_FROM_DAY
	Game.start_day()
	var ip := Game.next_patient()
	var d0 := int(Game.s["discipline"])
	var p0 := int(Game.s["penalties"])
	var t0 := int(Game.s["total"])
	var ir := Game.finish_patient("impatient", ip)
	if int(Game.s["discipline"]) != d0 + 1 or int(Game.s["penalties"]) != p0 + 1 or int(ir["delta"]) != -int(round(Game.pay_unit() * DB.IMPATIENT_MULT)) \
			or int(Game.s["total"]) != t0 + int(ir["delta"]) or str(Game.s["log"][-1]["missed"][0]) != DB.IMPATIENT_WHY or DB.why_for(DB.IMPATIENT_WHY) == "" \
			or DB.why_for(DB.TESLA_LOW_WHY) == "":
		print("기다리다 지친 환자: 차감·징계 오류 ", ir, " ", Game.s["discipline"])
		ok = false
	# 매뉴얼: 날짜 쪽은 그날부터 보이고 그날은 맨 위
	var man: Control = ManualScreen.new()
	for case in [[16, ""], [17, "딸려 오는 장비"], [19, ""], [22, "장비 점검 날"], [23, "기다리다 지친 환자"], [24, "종합 시험"], [-1, ""]]:
		man.open(DB.stage_of(maxi(int(case[0]), 1)) if int(case[0]) > 0 else DB.MAX_STAGE, -1, int(case[0]))
		var heads := []
		for card in man.list.get_children():
			if not card.is_queued_for_deletion():
				heads.append(str((card.get_child(0) as Label).text))
		var has16 := heads.has("장비 점검 날")
		var has17 := heads.has("기다리다 지친 환자")
		var has_eq := heads.has("딸려 오는 장비")
		var day := int(case[0])
		if has16 != (day >= 22) or has17 != (day >= 23 or day == -1) or has_eq != (day >= 17 or day == -1) or (str(case[1]) != "" and heads[0] != str(case[1])):
			print("매뉴얼 날짜 쪽 오류 ", case, " ", heads.slice(0, 4))
			ok = false
	man.free()
	print("장비 점검 날·30초 퇴장(22·23일차) ", ok)
	return ok


## 2026-12-20 사용자: 17일차 딸려 오는 장비(미사일 효과), 원장 등장일의 VIP 함정·갑질 쪽지
func _selftest_equip_boss() -> bool:
	var ok := true
	var keep := [PatientGen.equip_on, PatientGen.vip_on]
	var keep_mode := Game.mode
	var keep_s: Dictionary = Game.s
	# 날짜: 출근 모드 17일차부터, 방사선사 모드는 늘. 그림 6장이 다 있어야 함
	if DB.equip_on("career", 16) or not DB.equip_on("career", 17) or not DB.equip_on("career", DB.LAST_DAY) or not DB.equip_on("radio", 1) \
			or DB.is_weekend(DB.EQUIP_DAY) or DB.date_dots(DB.EQUIP_DAY) != "2027.02.17":
		print("딸려 오는 장비: 날짜 오류")
		ok = false
	for id in DB.EQUIP_IDS:
		var info: Dictionary = DB.EQUIP[id]
		var sizes := []
		for safe in [false, true]:
			var tx = load(DB.equip_tex(str(id), safe)) if ResourceLoader.exists(DB.equip_tex(str(id), safe)) else null
			if not (tx is Texture2D):
				print("딸려 오는 장비: 그림 없음 ", id, " ", safe)
				ok = false
				continue
			sizes.append((tx as Texture2D).get_size())
		if sizes.size() == 2 and sizes[0] != sizes[1]:
			print("딸려 오는 장비: 짝 그림 크기가 다름 ", id, " ", sizes)
			ok = false
		if DB.why_for(str(info["why"])) == "" or not DB.EQUIP_SWAP_LINES.has(id) or float(info["h"]) < 60.0:
			print("딸려 오는 장비: 설명·대사 없음 ", id)
			ok = false
	# 뽑기: 비율, 종류 고루, 특수 캐릭터·깨끗한 환자는 장비 없음. 장비를 끄고 뽑은 환자와 나머지가 똑같음 (따로 굴린 주사위)
	var n := 0
	var eq_n := 0
	var safe_n := 0
	var kinds := {}
	var same := true
	for i in 2400:
		var seed_v := 770000 + i * 37
		PatientGen.equip_on = true
		var q := PatientGen.make(seed_v, DB.EQUIP_DAY, DB.stage_of(DB.EQUIP_DAY))
		PatientGen.equip_on = false
		var q0 := PatientGen.make(seed_v, DB.EQUIP_DAY, DB.stage_of(DB.EQUIP_DAY))
		if q0.has("equip"):
			ok = false
		if str(q["char"]) != str(q0["char"]) or q["refer"] != q0["refer"] or (q["items"] as Array).size() != (q0["items"] as Array).size() or q["history"] != q0["history"]:
			same = false
		if not q.get("clean", false) and not DB.is_special(str(q["char"])):
			n += 1
		if not q.has("equip"):
			continue
		eq_n += 1
		var e: Dictionary = q["equip"]
		kinds[str(e["id"])] = int(kinds.get(str(e["id"]), 0)) + 1
		if e.get("safe", false):
			safe_n += 1
		if q.get("clean", false) or DB.is_special(str(q["char"])) or e.get("swapped", true):
			print("딸려 오는 장비: 붙으면 안 되는 환자 ", q["char"])
			ok = false
		if PatientGen.equip_risk(q) == bool(e.get("safe", false)):
			ok = false
	var rate := float(eq_n) / n
	var safe_rate := float(safe_n) / maxf(1.0, eq_n)
	if not same or kinds.size() != DB.EQUIP_IDS.size() or absf(rate - DB.EQUIP_CHANCE) > 0.04 or absf(safe_rate - DB.EQUIP_SAFE_CHANCE) > 0.07:
		print("딸려 오는 장비: 뽑기 비율 오류 ", rate, " ", safe_rate, " ", kinds, " ", same)
		ok = false
	for id in kinds:
		if int(kinds[id]) < eq_n / 5:
			ok = false
	PatientGen.equip_on = true
	for t101 in DB.SPECIAL_CAST:
		for i in 12:
			if PatientGen.make(771000 + i, 26, DB.MAX_STAGE, false, CharLib.tag_of(str(t101))).has("equip"):
				print("딸려 오는 장비: 특수 캐릭터에 붙음 ", t101)
				ok = false
	# 판정: 철제 장비를 두고 찍으면 다른 걸 다 치워도 사고(미사일), 바꾸면 통과. MRI용을 끌고 온 환자는 그대로 통과
	var judged := 0
	for i in 4000:
		var q := PatientGen.make(772000 + i * 11, DB.EQUIP_DAY, DB.stage_of(DB.EQUIP_DAY))
		if not q.has("equip") or q["refer"] or q.get("weird", false):
			continue
		PatientGen.reveal(q)
		q["changed"] = true
		for it in q["items"]:
			it["removed"] = true
		var j := PatientGen.judge_scan(q)
		var steel: bool = not q["equip"]["safe"]
		if j["ok"] == steel:
			print("딸려 오는 장비: 판정 오류 ", q["equip"], " ", j["hits"])
			ok = false
		if steel:
			var why := str(DB.EQUIP[str(q["equip"]["id"])]["why"])
			if str(j["hits"][0]["destroy"]) != "missile" or str(j["hits"][0]["name"]) != why or PatientGen.missed_names(q) != [why] or j["medical"]:
				print("딸려 오는 장비: 사고 내용 오류 ", j["hits"])
				ok = false
			q["equip"]["swapped"] = true
			if not PatientGen.judge_scan(q)["ok"] or not PatientGen.missed_names(q).is_empty():
				print("딸려 오는 장비: 바꿨는데도 사고")
				ok = false
		judged += 1
		if judged >= 60:
			break
	if judged < 40:
		print("딸려 오는 장비: 판정할 환자가 모자람 ", judged)
		ok = false
	# 무대: 장비가 서고, 누르면 MRI용 그림으로 바뀌고, 다음 환자에겐 안 남음
	var st: Control = preload("res://scripts/work/character_stage.gd").new()
	st.size = Vector2(500, 660)
	add_child(st)
	var eq_p := {}
	for i in 600:
		var q := PatientGen.make(773000 + i * 7, DB.EQUIP_DAY, DB.stage_of(DB.EQUIP_DAY))
		if PatientGen.equip_risk(q):
			eq_p = q
			break
	PatientGen.equip_on = false
	var plain_p := PatientGen.make(773001, 1, 0)
	st.set_patient(eq_p)
	var steel_path := str(st.prop_path)
	var built: bool = st.prop != null and st.prop_size.y == float(DB.EQUIP[str(eq_p["equip"]["id"])]["h"]) and steel_path.ends_with("_steel.png")
	var popped := [0]
	st.item_popped.connect(func(_at): popped[0] += 1)
	st.swap_equip()
	var swapped: bool = eq_p["equip"]["swapped"] and str(st.prop_path).ends_with("_mr.png") and popped[0] == 1 and not PatientGen.equip_risk(eq_p)
	st.set_patient(plain_p)
	var gone: bool = st.prop == null
	_free_stage(st)
	if not built or not swapped or not gone:
		print("딸려 오는 장비: 무대 오류 ", [built, swapped, gone], " ", steel_path)
		ok = false
	# 실제 하루: 16일차엔 없고 17일차부터 나옴. 원장 VIP 는 원장 등장일(25·26일차) 출근 모드에만, 이관이 정답인 일이 훨씬 많음
	Game.mode = "career"
	var seen := {16: 0, 17: 0, 24: 0, 25: 0}
	var vip := {24: 0, 25: 0, 26: 0}
	var vip_refer := 0
	var plain_refer := 0
	var plain_n := 0
	for day in [16, 17, 24, 25, 26]:
		for round_i in 6:
			Game.s = Game._blank()
			Game.s["day"] = day
			Game.start_day()
			for i in 60:
				var q := Game.next_patient()
				if q.has("equip") and seen.has(day):
					seen[day] += 1
				if q.get("vip", false):
					vip[day] = int(vip.get(day, 0)) + 1
					if q["refer"]:
						vip_refer += 1
					if DB.is_special(str(q["char"])) or q.get("weird", false):
						ok = false
				elif day >= 25:
					plain_n += 1
					if q["refer"]:
						plain_refer += 1
	var vip_n := int(vip[25]) + int(vip[26])
	if seen[16] != 0 or seen[17] < 60 or seen[25] < 60:
		print("딸려 오는 장비: 날짜별 등장 오류 ", seen)
		ok = false
	if vip[24] != 0 or vip_n < 80 or vip_n > 190 or float(vip_refer) / maxf(1.0, vip_n) < 0.6 or float(vip_refer) / maxf(1.0, vip_n) > 0.95 \
			or float(plain_refer) / maxf(1.0, plain_n) > 0.5 or not Game.boss_day():
		print("원장 VIP: 등장·이관 비율 오류 ", vip, " ", vip_refer, " ", plain_refer, "/", plain_n)
		ok = false
	Game.mode = "radio"
	Game.s = Game._blank()
	Game.start_day()
	var radio_eq := 0
	for i in 200:
		var q := Game.next_patient()
		if q.get("vip", false):
			print("원장 VIP: 방사선사 모드에 나옴")
			ok = false
		if q.has("equip"):
			radio_eq += 1
	if radio_eq < 20 or Game.boss_day():
		print("딸려 오는 장비: 방사선사 모드 오류 ", radio_eq)
		ok = false
	# 갑질 쪽지 판정: 따르다 사고 = deny, 무시하고 제대로 = defy, 상관없으면 ""
	var item := {"removed": false}
	var cases := [
		["nochange", "destroyed", {"changed": false}, "deny"], ["nochange", "destroyed", {"changed": true}, ""], ["nochange", "ok", {"changed": true}, "defy"],
		["keep", "destroyed", {"changed": true, "items": [item]}, "deny"], ["keep", "ok", {"changed": true, "items": [{"removed": true}]}, "defy"], ["keep", "ok", {"changed": true, "items": []}, ""],
		["allscan", "destroyed", {"changed": true, "refer": true}, "deny"], ["allscan", "refer_ok", {"refer": true}, "defy"], ["allscan", "ok", {"refer": false}, ""], ["allscan", "unneeded", {}, ""],
		["nocall", "skip_check", {"vendor": {"need": true, "called": false}}, "deny"], ["nocall", "ok", {"vendor": {"need": true, "called": true}}, "defy"], ["nocall", "ok", {"vendor": {}}, ""],
		["noxray", "skip_check", {"skip_note": DB.XRAY_SKIP_NOTE, "xray_need": true}, "deny"], ["noxray", "refer_ok", {"xray_need": true, "xray_seen": true}, "defy"], ["noxray", "ok", {}, ""],
		["keep", "left", {"items": [item]}, ""], ["nochange", "impatient", {}, ""],
	]
	for c in cases:
		var got := DB.boss_note_result(str(c[0]), str(c[1]), c[2])
		if got != str(c[3]):
			print("원장 쪽지: 판정 오류 ", c, " → ", got)
			ok = false
	var note_ids := {}
	for bn in DB.BOSS_NOTES:
		note_ids[str(bn["id"])] = true
		if not str(bn["text"]).ends_with("-원장") or str(bn["text"]).split("\n").size() != 3:
			print("원장 쪽지: 글 모양 오류 ", bn)
			ok = false
	if note_ids.keys().size() != 5:
		ok = false
	# 쪽지 계획: 원장 등장일에만 하루 1~DB.BOSS_NOTE_MAX 장, 시간순. 전날·방사선사 모드에는 없음
	var ws: Control = WorkScreen.new()
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 25
	var counts := {}
	for i in 200:
		ws.time_left = DB.round_seconds(25)
		ws._plan_boss_notes()
		var times: Array = ws.boss_note_times
		counts[times.size()] = true
		for k in times.size():
			if float(times[k]) > ws.time_left or float(times[k]) < 25.0 or (k > 0 and float(times[k]) >= float(times[k - 1])):
				print("원장 쪽지: 시간 오류 ", times)
				ok = false
	Game.s["day"] = 24
	ws._plan_boss_notes()
	var none_before: bool = ws.boss_note_times.is_empty()
	Game.mode = "radio"
	ws._plan_boss_notes()
	if counts.has(0) or not counts.has(1) or not counts.has(DB.BOSS_NOTE_MAX) or counts.has(DB.BOSS_NOTE_MAX + 1) or not none_before or not ws.boss_note_times.is_empty():
		print("원장 쪽지: 계획 오류 ", counts.keys(), " ", none_before)
		ok = false
	ws.free()
	# 브리핑·매뉴얼에 새 기믹이 적혀 있어야 함
	var b17 := str(DB.BRIEFINGS[DB.EQUIP_DAY]) if DB.BRIEFINGS.has(DB.EQUIP_DAY) else ""
	var b25 := str(DB.BRIEFINGS[25]) if DB.BRIEFINGS.has(25) else ""
	var titles := []
	for pg in DB.MANUAL:
		titles.append(str(pg["title"]))
	if not ("MRI용" in b17) or not ("VIP" in b25) or not ("쪽지" in b25) or not titles.has("딸려 오는 장비") or not titles.has("원장의 VIP 환자") or not titles.has("원장의 쪽지"):
		print("새 기믹: 브리핑·매뉴얼 글 없음")
		ok = false
	PatientGen.equip_on = keep[0]
	PatientGen.vip_on = keep[1]
	Game.mode = keep_mode
	Game.s = keep_s
	print("딸려 오는 장비 %d/%d (MRI용 %.0f%%) · 원장 VIP %d명 중 이관 %d · 갑질 쪽지 " % [eq_n, n, 100.0 * safe_rate, vip_n, vip_refer], ok)
	return ok


## 2026-12-20 사용자: 방사선사 모드·종합 시험에는 모든 기믹이 확률로 섞여 있고(깨끗한 환자 포함), 새 기믹이 열린 첫날엔 그 기믹이 더 자주 나옴
func _selftest_debut() -> bool:
	var ok := true
	var keep := [PatientGen.machine_t, PatientGen.three_t_only, PatientGen.maint, PatientGen.equip_on, PatientGen.vip_on]
	var keep_mode := Game.mode
	var keep_s: Dictionary = Game.s
	var stats = load("res://tools/gimmick_stats.gd")
	# 1) 모든 기믹이 나오는지: 방사선사 모드, 종합 시험 첫날(24일차)
	var skip := ["원장 VIP", "의수"]        # VIP 는 원장 등장일 전용, 의수는 한 캐릭터만
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	for mode in ["radio", "exam"]:
		var day: int = DB.LAST_DAY if mode == "radio" else int(DB.STAGE_DAYS[DB.EXAM_STAGE])
		var st: int = DB.MAX_STAGE if mode == "radio" else DB.EXAM_STAGE
		var cast := DB.cast_size(day, mode == "radio")
		var pool: Array = CharLib.cast_pool(cast)
		PatientGen.three_t_only = true
		PatientGen.maint = false
		PatientGen.equip_on = true
		PatientGen.vip_on = false
		var cnt := {}
		var n := 3000
		for i in n:
			PatientGen.machine_t = 3.0 if rng.randf() < DB.TESLA_3T_CHANCE else 1.5
			var f: Dictionary = stats.flags(PatientGen.make(rng.randi(), day, st, false, str(pool[rng.randi_range(0, pool.size() - 1)]), cast))
			for k in f:
				cnt[k] = int(cnt.get(k, 0)) + (1 if f[k] else 0)
		var missing := []
		for k in cnt:
			if int(cnt[k]) == 0 and not (k in skip):
				missing.append(k)
		var clean_rate := float(cnt.get("물건 0개·바로 촬영(깨끗한 환자)", 0)) / n
		if not missing.is_empty() or clean_rate < 0.008 or clean_rate > 0.04 or cnt.size() < 20:
			print("기믹 분포: ", mode, " 에 안 나오는 기믹 ", missing, " 깨끗한 환자 ", clean_rate)
			ok = false
	# 2) 새 기믹이 열린 첫날: 그 기믹이 평소(같은 단계의 다른 날)보다 뚜렷하게 많음
	PatientGen.three_t_only = false
	PatientGen.machine_t = 3.0
	var rows := [[2, "숨은 금속(돋보기)", 2.0], [2, "틀니", 1.3], [3, "패드·패치·센서", 1.3], [3, "큰 문신(찬 물수건)", 1.2],
		[5, "전기 이식기기(장비회사 콜 또는 이관)", 1.1], [9, "이관: 몸속 금속 파편", 1.25], [11, "이관: 조영·신장·알레르기·임신·폐소공포", 1.5],
		[15, "이관: 위조·불일치 카드", 2.0], [19, "이관: 1.5T 까지 카드(오늘 3T)", 1.6], [19, "이관: 시술 후 6주 안 됨", 1.5]]
	var by_day := {}
	for row in rows:
		var day := int(row[0])
		if not by_day.has(day):
			var st := DB.stage_of(day)
			var cast := DB.cast_size(day, false)
			var pool: Array = CharLib.cast_pool(cast)
			var pair := [{}, {}]
			for i in 1600:
				var seed_v := 310000 + day * 5000 + i * 3
				var tag := str(pool[i % pool.size()])
				for d in 2:
					var f: Dictionary = stats.flags(PatientGen.make(seed_v, day, st, false, tag, cast, d == 1))
					for k in f:
						pair[d][k] = int(pair[d].get(k, 0)) + (1 if f[k] else 0)
			by_day[day] = pair
		var plain := int(by_day[day][0].get(str(row[1]), 0))
		var boosted := int(by_day[day][1].get(str(row[1]), 0))
		if boosted < 40 or float(boosted) < float(row[2]) * maxf(1.0, plain):
			print("새 기믹 첫날: 더 자주 나오지 않음 ", row, " 평소 ", plain, " 첫날 ", boosted)
			ok = false
	# 2-1) 1일차 맛보기 (2026-12-21 사용자 "첫날부터 숨은 물건도 나오게 하고, 개수가 적게 하자"):
	#      출근 1일차에도 검사복 속 물건이 나옴(환자 4명 중 1명쯤, 많아야 하나). 튜토리얼(debut 아님)엔 없음.
	#      같은 날 "더 늘려. 너무 적다. 그냥 2일차에 비해 물건 개수가 적게 해" → 1일차는 환자당 물건 1~2개, 2일차는 3개까지
	var d1_pool: Array = CharLib.cast_pool(DB.cast_size(1, false))
	var d1_hid := 0
	var d1_many := 0
	var d1_plain := 0
	var d1_same_n := true
	var d1_max := 0
	var d2_max := 0
	for i in 1600:
		var seed1 := 77000 + i * 7
		var tag1 := str(d1_pool[i % d1_pool.size()])
		var p_on: Dictionary = PatientGen.make(seed1, 1, 0, false, tag1, d1_pool.size(), true)
		var p_off: Dictionary = PatientGen.make(seed1, 1, 0, false, tag1, d1_pool.size(), false)
		var under_n := 0
		for it in p_on["items"]:
			if str(it.get("layer", "")) == "under":
				under_n += 1
		d1_hid += 1 if under_n > 0 else 0
		d1_max = maxi(d1_max, (p_on["items"] as Array).size())
		d2_max = maxi(d2_max, (PatientGen.make(seed1, 2, 1, false, tag1, d1_pool.size(), true)["items"] as Array).size())
		d1_many += 1 if under_n > 1 else 0
		for it in p_off["items"]:
			if str(it.get("layer", "")) == "under":
				d1_plain += 1
		if under_n == 0 and (p_on["items"] as Array).size() != (p_off["items"] as Array).size():
			d1_same_n = false
	if d1_hid < 256 or d1_hid > 560 or d1_many > 0 or d1_plain > 0 or not d1_same_n or d1_max != 2 or d2_max != 3:
		print("1일차 숨은 물건: 1일차 ", d1_hid, "/1600 둘 이상 ", d1_many, " 튜토리얼 ", d1_plain, " 물건 수 그대로 ", d1_same_n, " 최대 물건 1일차 ", d1_max, " 2일차 ", d2_max)
		ok = false
	# 3) 게임이 켜는 날: 출근 모드에서 단계가 열린 당일만. 방사선사 모드·튜토리얼·다른 날은 아님
	var days_ok: bool = DB.debut_day("career", 15) and not DB.debut_day("career", 16) and not DB.debut_day("radio", 15) and not DB.debut_day("career", DB.EQUIP_DAY)
	for sd in DB.STAGE_DAYS:
		days_ok = days_ok and DB.debut_day("career", int(sd))
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 15
	Game.start_day()
	var on15: bool = Game.next_patient().get("debut", false)
	Game.s["day"] = 16
	Game.start_day()
	var on16: bool = Game.next_patient().get("debut", false)
	Game.mode = "radio"
	Game.s = Game._blank()
	Game.s["day"] = 15
	Game.start_day()
	var on_radio: bool = Game.next_patient().get("debut", false)
	if not days_ok or not on15 or on16 or on_radio:
		print("새 기믹 첫날: 켜지는 날 오류 ", [days_ok, on15, on16, on_radio])
		ok = false
	PatientGen.machine_t = keep[0]
	PatientGen.three_t_only = keep[1]
	PatientGen.maint = keep[2]
	PatientGen.equip_on = keep[3]
	PatientGen.vip_on = keep[4]
	Game.mode = keep_mode
	Game.s = keep_s
	print("기믹 분포(방사선사·종합 시험에 전부 등장) · 새 기믹 첫날 강화 ", ok)
	return ok


## 114번 일미호 (2026-12-14 사용자): 일반 환자(1~99번)로 변신해서 오고, 누르면 본모습. 그 뒤는 여느 환자와 같음
func _selftest_fox() -> bool:
	var ok := true
	var t114 := CharLib.tag_of("114")
	var c114 := CharLib.get_set(t114)
	if c114.is_empty() or (c114.get("accessories", []) as Array).size() < 60 or not DB.special(t114).get("shift", false):
		print("114번 세트 오류")
		return false
	var looks := {}
	for i in 300:
		var p := PatientGen.make(114000 + i * 7, 31, 8, false, t114)
		var d := str(p.get("disguise", ""))
		if not DB.disguised(p) or d == "" or DB.is_special(d) or DB.is_blocked(d) or CharLib.get_set(d).is_empty():
			print("114번: 변신 대상이 이상함 ", d)
			ok = false
			continue
		looks[d] = true
		var ds := CharLib.get_set(d)
		# 변신해 있는 동안: 차트 인적 사항·말투는 흉내 낸 환자, 촬영하면 일상복 그대로 촬영한 것과 같음
		var hr: Array = ds.get("height_range", [0, 999])
		if str(p["name"]) != str(ds["name"]) or int(p["age"]) != int(ds["age"]) or str(p["sex"]) != str(ds["sex"]) or DB.sex_label(p) == "암컷" \
				or int(p["height"]) < int(hr[0]) or int(p["height"]) > int(hr[1]) or DB.look_tag(p) != d or str(p["char"]) != t114:
			print("114번: 변신 중 차트가 흉내 낸 환자 것이 아님 ", p["name"], " ", d)
			ok = false
		var j := PatientGen.judge_scan(p)
		if j["ok"] or j["hits"].size() != 1 or str(j["hits"][0]["destroy"]) != "whole":
			print("114번: 변신한 채 촬영 판정 오류")
			ok = false
		var hint := false
		for h in p["history"]:
			if str(h) in DB.FOX_HINTS:
				hint = true
		if not hint:
			print("114번: 차트 단서 없음")
			ok = false
		# 변신이 풀리면: 본인 차트, 그 뒤는 여느 환자와 같음
		PatientGen.reveal(p)
		var hr2: Array = c114.get("height_range", [0, 999])
		if DB.disguised(p) or str(p["name"]) != str(c114["name"]) or int(p["age"]) != 34 or str(p["sex"]) != "F" or DB.sex_label(p) != "암컷" \
				or (str(p["job"]) != DB.char_job(t114) and not p.get("job_gimmick", false)) or int(p["height"]) < int(hr2[0]) or int(p["height"]) > int(hr2[1]) or p.has("self") or DB.look_tag(p) != t114:
			print("114번: 변신이 풀린 뒤 차트가 본인 것이 아님 ", p["name"], " ", p["job"])
			ok = false
		p["changed"] = true
		for it in p["items"]:
			if not CharLib.has_acc(c114, str(it["id"]), str(it["anchor"])) and not it.get("hidden", false):
				print("114번: 그림에 없는 물건 ", it["id"], " ", it["anchor"])
				ok = false
			it["removed"] = true
		if PatientGen.judge_scan(p)["ok"] == p["refer"]:
			print("114번: 변신이 풀린 뒤 판정이 여느 환자와 다름")
			ok = false
	if looks.size() < 60:
		print("114번: 변신 대상이 한쪽으로 쏠림 ", looks.size())
		ok = false
	# 출근 모드에는 안 나오고(특수 캐릭터), 변신 대상도 그 모드에 나올 수 있는 환자 안에서만
	var p15 := PatientGen.make(114999, 1, 0, false, t114, 15)
	if not CharLib.cast_pool(15).has(str(p15.get("disguise", ""))):
		print("114번: 등장 인원 밖의 환자로 변신 ", p15.get("disguise", ""))
		ok = false
	for l in DB.FOX_REVEAL_LINES + DB.FOX_SLIP_LINES:
		if str(l).length() > 34:
			print("114번: 대사가 김 ", l)
			ok = false
	if not Sfx.streams.has("poof") or DB.char_lines(t114, "wrong").size() != 3:
		ok = false
	return ok


## 119 못 알아듣는 할아버지 (2026-12-21 사용자): 환복은 3~7번째 시도에야 되고(그 전엔 붉게 움찔 + 엉뚱한 대답, 패널티 없음),
## 돌리기는 절반은 못 알아듣되 못 알아들은 바로 다음 시도는 무조건 됨. 급하게 마구 누르면 평소 규칙대로 잘못된 터치
func _selftest_deaf() -> bool:
	var ok := true
	var t119 := CharLib.tag_of("119")
	var c119 := CharLib.get_set(t119)
	if c119.is_empty() or not DB.special(t119).get("deaf", false) or not ("119" in DB.SPECIAL_CAST) or DB.char_lines(t119, "change").size() != 3 \
			or CharLib.cast_pool(100).has(t119):
		print("119번 세트·대사 오류")
		return false
	for a in c119.get("accessories", []):
		if str(a["anchor"]).begins_with("wrist") or str(a["anchor"]).begins_with("hand_") or str(a["anchor"]).begins_with("forearm"):
			print("119번: 뒷짐 진 손에 물건 ", a["item"], "@", a["anchor"])
			ok = false
	var needs := {}
	for i in 300:
		var p := PatientGen.make(119000 + i * 7, 31, 8, false, t119)
		var need := int(p.get("deaf_need", 0))
		needs[need] = true
		var hint := false
		for h in p["history"]:
			if str(h) in DB.DEAF_HISTORY:
				hint = true
		if not p.get("deaf", false) or need < int(DB.DEAF_CHANGE_N[0]) or need > int(DB.DEAF_CHANGE_N[1]) or int(p.get("deaf_tries", -1)) != 0 or not hint:
			print("119번: 차트·시도 횟수 오류 ", need)
			ok = false
		for it in p["items"]:
			if not it.get("hidden", false) and not CharLib.has_acc(c119, str(it["id"]), str(it["anchor"])):
				print("119번: 그림에 없는 물건 ", it["id"], " ", it["anchor"])
				ok = false
		p["changed"] = true
		for it in p["items"]:
			it["removed"] = true
		if PatientGen.judge_scan(p)["ok"] == p["refer"]:
			print("119번: 다 뺀 뒤 판정이 여느 환자와 다름")
			ok = false
	if needs.size() != int(DB.DEAF_CHANGE_N[1]) - int(DB.DEAF_CHANGE_N[0]) + 1:
		print("119번: 시도 횟수가 고루 안 나옴 ", needs.keys())
		ok = false
	for l in DB.DEAF_CHANGE_LINES + DB.DEAF_TURN_LINES:
		if str(l).length() > 34:
			print("119번: 대사가 김 ", l)
			ok = false
	# ---- 근무 화면: 환복은 deaf_need 번째 시도에야. 그 전 시도는 붉게 움찔 + 엉뚱한 대답, 패널티·잘못된 터치 없음
	var keep_mode := Game.mode
	var keep_s: Dictionary = Game.s
	Game.mode = "radio"
	Game.s = Game._blank()
	Game.start_day()
	var w: Control = WorkScreen.new()
	add_child(w)
	w.running = true
	w.busy = false
	var st: Control = w.stage
	var dt := 1.0 / 60.0
	var p := PatientGen.make(119321, 31, 8, false, t119)
	var need := int(p["deaf_need"])
	w.p = p
	st.set_patient(p)
	st._process(dt)
	var said := {}
	for k in need - 1:
		w._on_touched("change", -1)
		if p.get("changed", false) or st.refuse_t < 0.0 or not (st.bubble_label.text in DB.DEAF_CHANGE_LINES) or int(p["deaf_tries"]) != k + 1:
			print("119번: %d번째 시도에 못 알아듣는 연출이 아님 " % (k + 1), st.bubble_label.text)
			ok = false
		said[st.bubble_label.text] = true
		for i in 50:
			st._process(dt)
		if st.refuse_t >= 0.0:
			print("119번: 붉게 움찔거림이 안 끝남")
			ok = false
	if need >= 3 and said.size() < 2:
		print("119번: 같은 대답만 되풀이 ", said.keys())
		ok = false
	if int(Game.s["penalties"]) != 0 or int(p.get("touches", 0)) != 0:
		print("119번: 못 알아들은 시도에 패널티 ", Game.s["penalties"])
		ok = false
	w._on_touched("change", -1)
	if not p.get("changed", false) or st.outfit() != "gown":
		print("119번: %d번째 시도에도 환복이 안 됨" % need)
		ok = false
	st._tick_change(1.0)
	# 급해서 환복된 뒤에도 누르면 평소 규칙대로 잘못된 터치 (이게 함정)
	st.last_change_ms = -100000
	var kinds := []
	st.touched.connect(func(kind: String, _i: int): kinds.append(kind))
	st._click(st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest")))
	if not kinds.has("wrong") or int(p.get("touches", 0)) != 1:
		print("119번: 환복된 뒤 누른 것이 잘못된 터치가 아님 ", kinds)
		ok = false
	# ---- 돌리기: 못 알아들으면 안 돌고 붉게 움찔, 바로 다음 시도는 무조건 됨. 300번 가운데 첫 시도 실패가 절반쯤
	var heard := []
	st.deaf.connect(func(kind: String): heard.append(kind))
	var miss := 0
	for i in 300:
		st.deaf_turn_miss = false
		var y0: float = st.yaw_target
		heard.clear()
		st.rotate_step(1)
		if st.yaw_target == y0:
			miss += 1
			if heard != ["turn"] or not (st.bubble_label.text in DB.DEAF_TURN_LINES) or st.refuse_t < 0.0:
				print("119번: 못 알아들었는데 연출이 없음")
				ok = false
			st.rotate_step(1)
			if st.yaw_target == y0 or heard.size() != 1:
				print("119번: 두 번째 돌리기 시도가 안 됨")
				ok = false
		elif not heard.is_empty():
			print("119번: 돌았는데 못 알아들은 신호")
			ok = false
	if miss < 110 or miss > 190:
		print("119번: 돌리기 첫 시도 실패 %d/300 (목표 절반)" % miss)
		ok = false
	# 일반 환자·도감 상세 보기에서는 언제나 돎
	st.set_patient(PatientGen.make(6001, 31, 8, false, CharLib.tag_of("01")))
	st._process(dt)
	for i in 20:
		var y1: float = st.yaw_target
		st.rotate_step(1)
		if st.yaw_target == y1:
			print("119번이 아닌데 돌리기가 막힘")
			ok = false
	st.showcase = true
	st.set_patient(PatientGen.showcase(t119))
	st._process(dt)
	for i in 20:
		var y2: float = st.yaw_target
		st.rotate_step(1)
		if st.yaw_target == y2:
			print("119번: 도감에서 돌리기가 막힘")
			ok = false
	st.showcase = false
	st.clear()
	remove_child(w)
	for n in w.find_children("*", "MeshInstance3D", true, false):
		n.material_override = null
		n.mesh = null
	w.free()
	Game.mode = keep_mode
	Game.s = keep_s
	return ok


## 120 업보 (2026-12-21 사용자): 출근 모드에서 징계가 9번 쌓여 있을 때만, 다른 얼굴보다 훨씬 높은 확률로(무조건은 아님) 등장.
## 촬영으로 처치하는 것이 정답이고 패널티·징계 없음, 붉은 말풍선, 와 있는 동안 음악만 꺼짐
func _selftest_karma() -> bool:
	var ok := true
	var tk := CharLib.tag_of("120")
	var ck := CharLib.get_set(tk)
	if ck.is_empty() or not DB.special(tk).get("karma", false) or not DB.is_karma(tk) or not DB.is_special(tk) or ("120" in DB.SPECIAL_CAST) or ("120" in DB.CAST_ORDER) \
			or not ck.get("accessories", []).is_empty() or CharLib.cast_pool(-1).has(tk) or CharLib.cast_pool(DB.CAST_ORDER.size()).has(tk) or not CharLib.tags().has(tk):
		print("120번 세트·목록 오류")
		return false
	for kind in ["enter", "change", "item", "wrong", "angry", "refer", "idle"]:
		if DB.char_lines(tk, kind).size() != 3:
			print("120번: 대사 없음 ", kind)
			ok = false
	# ---- 환자: 치울 물건·이관 사유 없음, 촬영하면 처치(통째로), 차트 성별 "괴물"·나이 "불명"
	for i in 60:
		var q := PatientGen.make(120000 + i * 13, 20, 9, false, tk)
		var j: Dictionary = PatientGen.judge_scan(q)
		var hint := 0
		for h in q["history"]:
			if str(h) in DB.KARMA_HISTORY:
				hint += 1
		if not q.get("karma", false) or not q["items"].is_empty() or q["refer"] or not j.get("karma", false) or j["hits"].size() != 1 or str(j["hits"][0]["destroy"]) != "whole" \
				or DB.sex_label(q) != "괴물" or DB.age_label(q) != "불명" or str(q["job"]) != DB.char_job(tk) or hint < 3 or q.get("vip", false) or q.has("equip"):
			print("120번: 환자 만들기 오류 ", q.get("job", ""), " ", hint)
			ok = false
		q["changed"] = true
		if not PatientGen.judge_scan(q).get("karma", false):
			print("120번: 환복하면 판정이 달라짐")
			ok = false
	# ---- 등장: 출근 모드 · 마지막 주(22~26일차) · 징계 9번일 때만. 날마다 첫 환자로 뽑아 보면 약 KARMA_CHANCE
	var keep_mode := Game.mode
	var keep_s: Dictionary = Game.s
	var keep_tut: bool = Game.tutorial
	Game.tutorial = false
	Game.mode = "career"
	Game.s = Game._blank()
	var cast := DB.cast_size(24, false)
	if DB.karma_week(19) or not DB.karma_week(22) or not DB.karma_week(DB.LAST_DAY) or DB.day_of_workday(DB.KARMA_FROM_WORKDAY) != 22 \
			or DB.KARMA_FROM_WORKDAY != DB.WORKDAYS - 4:
		print("120번: 마지막 주 판정이 22~26일차가 아님")
		ok = false
	for d in [0, 1, 5, 8, 10]:
		for i in 250:
			Game.s["discipline"] = d
			Game.s["day"] = 24
			Game.s["today_day"] = 0
			if Game.draw_char(771000 + d * 1000 + i, cast) == tk:
				print("120번: 징계 %d번인데 등장" % d)
				ok = false
				break
	# 마지막 주가 되기 전에는 징계가 9번이어도 안 나옴 (2026-12-30 사용자). 1~19일차의 근무일마다 뽑아 봄
	for day0 in range(1, 22):
		if DB.is_weekend(day0):
			continue
		for i in 60:
			Game.s["discipline"] = DB.KARMA_AT
			Game.s["day"] = day0
			Game.s["today_day"] = 0
			Game.s["recent_chars"] = []
			Game.s["karma_seen"] = false
			if Game.draw_char(552000 + day0 * 100 + i, DB.cast_size(day0, false)) == tk or Game.s.get("karma_seen", false):
				print("120번: 마지막 주가 아닌 %d일차에 등장" % day0)
				ok = false
				break
	var hit := 0
	for i in 600:
		Game.s["discipline"] = DB.KARMA_AT
		Game.s["day"] = [22, 23, 24, 25, 26][i % 5]
		Game.s["today_day"] = 0
		Game.s["recent_chars"] = []
		Game.s["karma_seen"] = false
		if Game.draw_char(880000 + i * 3, cast) == tk:
			hit += 1
	if absf(hit / 600.0 - DB.KARMA_CHANCE) > 0.07 or DB.KARMA_CHANCE < 0.1 or DB.KARMA_CHANCE > 0.6:
		print("120번: 징계 9번일 때 등장 %d/600 (목표 %.2f)" % [hit, DB.KARMA_CHANCE])
		ok = false
	# 한 번 나오면 그 출근 모드 판에서는 다시 안 나옴 (2026-12-21 사용자). 날이 바뀌어도, 새 판을 시작하면 다시 나올 수 있음
	Game.s = Game._blank()
	Game.s["discipline"] = DB.KARMA_AT
	var run_n := 0
	for i in 120:
		Game.s["day"] = 22 + i / 40
		if Game.draw_char(990000 + i * 11, cast) == tk:
			run_n += 1
	if run_n != 1 or not Game.s.get("karma_seen", false) or Game._blank().get("karma_seen", false):
		print("120번: 한 판에 %d번 등장 (딱 한 번이어야 함)" % run_n)
		ok = false
	# 방사선사 모드에는 (징계 수와 상관없이) 안 나옴
	Game.mode = "radio"
	Game.s = Game._blank()
	Game.s["discipline"] = DB.KARMA_AT
	for i in 400:
		if Game.draw_char(660000 + i, DB.cast_size(1, true)) == tk:
			print("120번: 방사선사 모드에 등장")
			ok = false
			break
	# ---- 결과: 처치는 수당 한 명분, 패널티·징계 그대로(9번인 채), 감옥 아님. 몸을 눌러도 패널티 없음
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 24
	Game.s["discipline"] = DB.KARMA_AT
	Game.s["penalties"] = 12
	Game.s["combo"] = 3
	var p := PatientGen.make(120777, 24, 9, false, tk)
	var unit := Game.pay_unit()
	var r1: Dictionary = Game.wrong_touch(p)
	var r2: Dictionary = Game.wrong_touch(p)
	var r3: Dictionary = Game.wrong_touch(p)
	if int(r1["delta"]) != 0 or r2.get("left", true) or r3.get("left", true) or int(Game.s["penalties"]) != 12 or int(Game.s["discipline"]) != DB.KARMA_AT or int(Game.s["total"]) != 0 or p.get("touch_penalized", false):
		print("120번: 몸을 눌렀는데 패널티 ", Game.s["penalties"], " ", Game.s["discipline"], " ", Game.s["total"])
		ok = false
	var rk: Dictionary = Game.finish_patient("karma_kill", p)
	if int(rk["delta"]) != unit or str(rk["stop"]) != "" or int(Game.s["penalties"]) != 12 or int(Game.s["discipline"]) != DB.KARMA_AT or int(Game.s["total"]) != unit \
			or int(Game.s["combo"]) != 4 or str(Game.s["log"][-1]["kind"]) != "ok" or int(Game.s["patients_total"]) != 1:
		print("120번: 처치 결과 오류 ", rk, " ", Game.s["penalties"], " ", Game.s["discipline"])
		ok = false
	# ---- 근무 화면: 붉은 말풍선, 누르면 전용 대사만(패널티 없음), 음악만 꺼졌다 켜짐
	var w: Control = WorkScreen.new()
	add_child(w)
	w.running = true
	w.busy = false
	var st: Control = w.stage
	var dt := 1.0 / 60.0
	p = PatientGen.make(120778, 20, 9, false, tk)
	w.p = p
	st.set_patient(p)
	st._process(dt)
	w._on_touched("wrong", -1)
	var panel: StyleBoxFlat = st.bubble.get_theme_stylebox("panel")
	if not st.bubble_red or not st.bubble.visible or panel.bg_color != Color(DB.KARMA_BUBBLE) or not (st.bubble_label.text in DB.char_lines(tk, "wrong")) \
			or int(Game.s["penalties"]) != 12 or int(Game.s["discipline"]) != DB.KARMA_AT:
		print("120번: 붉은 말풍선·누름 처리 오류 ", st.bubble_label.text, " ", panel.bg_color)
		ok = false
	st.set_patient(PatientGen.make(6001, 20, 9, false, CharLib.tag_of("01")))
	st._process(dt)
	st.say("안녕하세요")
	panel = st.bubble.get_theme_stylebox("panel")
	if st.bubble_red or panel.bg_color != Color.WHITE:
		print("120번이 아닌데 붉은 말풍선")
		ok = false
	# ---- 촬영: 피가 사방으로 터지고 화면에도 튐. 부서진 조각·핏자국은 그날 검사실 바닥에 남아 다음 촬영 때도 보임
	p = PatientGen.make(120779, 20, 9, false, tk)
	w.p = p
	st.set_patient(p)
	st._process(dt)
	var gore_n := [0]
	st.gore.connect(func(_pw: float): gore_n[0] += 1)
	var sc = st.scan
	st.start_scan(PatientGen.judge_scan(p))
	var goo_max := 0
	for i in 900:
		sc._process(dt)
		var g := 0
		for f in sc.fx:
			if f["kind"] == "goo":
				g += 1
		goo_max = maxi(goo_max, g)
		if sc.phase == "stopped" and sc.ph_t > 2.2:
			break
	if not sc.triggered or goo_max < 600 or gore_n[0] < 4 or w.slime.blobs.size() < int(DB.KARMA_SPLAT_N[0]):
		print("120번: 피가 덜 터짐 방울 %d · 화면 %d번 · 화면 덩이 %d" % [goo_max, gore_n[0], w.slime.blobs.size()])
		ok = false
	sc.reset()
	var kept: int = sc.pile_count()
	var hidden := true
	for batch in sc.pile:
		for n in batch:
			if (n as Node3D).visible or (n as Node).get_parent() != st.world:
				hidden = false
	if kept < 30 or kept > sc.PILE_PER or sc.stains.size() < 80 or not hidden or sc.heap.is_empty():
		print("120번: 바닥 잔해가 안 남음 조각 %d · 얼룩 %d · 숨김 %s" % [kept, sc.stains.size(), hidden])
		ok = false
	# 다음 환자(사고 없는 촬영): 검사실 장면에서만 잔해가 보이고, 끝나면 다시 숨음. 조각 수는 그대로
	var pn := PatientGen.make(6002, 20, 9, false, CharLib.tag_of("01"))
	st.set_patient(pn)
	st._process(dt)
	var core_up: bool = st.core_front != null and st.core_front.visible
	st.start_scan({"ok": true, "hits": [], "medical": false})
	for i in 40:
		sc._process(dt)
	# 촬영대에 누워 있는 동안은 판의 하얀 속을 그리지 않음 (2026-12-21 사용자: "누울때는 아예 안보이게"). 끝나면 다시 보임
	st._process(dt)
	var core_flat: bool = sc.lying() and st.core_front != null and not st.core_front.visible and not st.core_back.visible
	var shown: bool = sc.pile_on
	for batch in sc.pile:
		for n in batch:
			if not (n as Node3D).visible:
				shown = false
	sc.reset()
	st._process(dt)
	if not core_up or not core_flat or sc.lying() or not st.core_front.visible:
		print("누운 모습: 판의 하얀 속 숨김 오류 ", core_up, " ", core_flat, " ", sc.lying(), " ", st.core_front.visible)
		ok = false
	if not shown or sc.pile_on or sc.pile_count() != kept:
		print("120번: 다음 촬영에서 바닥 잔해가 안 보임 ", shown, " ", sc.pile_count(), "/", kept)
		ok = false
	sc.clear_pile()
	if sc.pile_count() != 0 or not sc.stains.is_empty():
		print("120번: 잔해 치우기 오류")
		ok = false
	w.slime.clear()
	Sfx.hush(true)
	Sfx.duck(true)
	var hushed_ok: bool = Sfx.hushed
	Sfx.hush(false)
	if not hushed_ok or Sfx.hushed:
		print("120번: 음악 끄기 오류")
		ok = false
	st.clear()
	remove_child(w)
	for n in w.find_children("*", "MeshInstance3D", true, false):
		n.material_override = null
		n.mesh = null
	w.free()
	Game.mode = keep_mode
	Game.s = keep_s
	Game.tutorial = keep_tut
	return ok


## 116 닌자 · 117 뱀 하반신 · 118 슬라임 (2026-12-21 사용자 "얘네 작업해. 기믹은 봐도 알겠지?" / "118번은 클릭할때마다 화면에 점액질이 튀게 하자")
func _selftest_special6() -> bool:
	var ok := true
	var tags := {}
	for no in ["116", "117", "118"]:
		var tg := CharLib.tag_of(no)
		tags[no] = tg
		if CharLib.get_set(tg).is_empty() or not DB.is_special(tg) or not (no in DB.SPECIAL_CAST) or DB.char_lines(tg, "wrong").size() != 3 or DB.char_job(tg) == "":
			print(no, "번 세트·대사 오류")
			return false
	var t116: String = tags["116"]
	var t117: String = tags["117"]
	var t118: String = tags["118"]
	# 출근 모드 등장 인원에는 없음 (특수 캐릭터)
	for tg in [t116, t117, t118]:
		if CharLib.cast_pool(100).has(tg):
			print(tg, ": 출근 모드에 나옴")
			ok = false
	# ---- 116: 통나무에 박힌 수리검·쿠나이만, 통나무로 바뀐 뒤에만 보임. 일상복(닌자) 그대로 찍으면 전신 파괴
	var c116 := CharLib.get_set(t116)
	var ninja_kinds := {}
	for i in 200:
		var p := PatientGen.make(116000 + i * 7, 31, 8, false, t116)
		var flavor := false
		for h in p["history"]:
			if str(h) in DB.NINJA_HISTORY:
				flavor = true
		if not p.get("ninja", false) or not flavor or (p["items"].is_empty() != bool(p.get("clean", false))) or p["items"].size() > int(DB.NINJA_ITEMS_N[1]):
			print("116번: 물건 수·차트 오류 ", p["items"].size(), " ", p.get("clean", false))
			ok = false
		for it in p["items"]:
			ninja_kinds[str(it["id"])] = true
			if not str(it["id"]) in ["shuriken", "kunai"] or not it.get("gown_only", false) or not CharLib.has_acc(c116, str(it["id"]), str(it["anchor"])):
				print("116번: 통나무에 없는 물건 ", it["id"], " ", it["anchor"])
				ok = false
		var j := PatientGen.judge_scan(p)
		if j["ok"] or str(j["hits"][0]["destroy"]) != "whole":
			print("116번: 일상복 그대로 촬영 판정 오류")
			ok = false
		p["changed"] = true
		if not p["items"].is_empty() and PatientGen.judge_scan(p)["ok"]:
			print("116번: 박힌 것을 남겼는데 촬영이 됨")
			ok = false
		for it in p["items"]:
			it["removed"] = true
		if PatientGen.judge_scan(p)["ok"] == p["refer"]:
			print("116번: 다 뽑은 뒤 판정이 여느 환자와 다름")
			ok = false
	if ninja_kinds.size() != 2:
		print("116번: 수리검·쿠나이가 고루 안 나옴 ", ninja_kinds.keys())
		ok = false
	# ---- 117: 다리가 없음 → 발찌·다리 검사·다리 이식물 없음, 꼬리 링 1~3개, 다리 검사는 꼬리 검사로
	var c117 := CharLib.get_set(t117)
	var tail_exam := 0
	for i in 400:
		var p := PatientGen.make(117000 + i * 7, 31, 8, false, t117)
		var rings := 0
		for it in p["items"]:
			if str(it["id"]) == "tailring":
				rings += 1
			if str(it["id"]).begins_with("anklet") or str(it["anchor"]).begins_with("ankle") or str(it["anchor"]).begins_with("calf") \
					or (not it.get("hidden", false) and not CharLib.has_acc(c117, str(it["id"]), str(it["anchor"]))):
				print("117번: 다리에 다는 물건·그림에 없는 물건 ", it["id"], " ", it["anchor"])
				ok = false
		if not p.get("snake", false) or DB.sex_label(p) != "암컷" or (rings == 0) != bool(p.get("clean", false)) or rings > int(DB.SNAKE_ITEMS_N[1]):
			print("117번: 꼬리 링 수·차트 오류 ", rings, " ", p.get("clean", false))
			ok = false
		if str(p["exam"]) in ["무릎", "골반", "발목"] or str(p["exam_anchor"]) in ["thigh", "foot"]:
			print("117번: 다리 검사가 나옴 ", p["exam"])
			ok = false
		if str(p["exam"]) == str(DB.SNAKE_EXAM[0]):
			tail_exam += 1
		for r in p["reasons"]:
			if str(r["anchor"]) in DB.SNAKE_NO_ANCHORS:
				print("117번: 다리 쪽 이관 사유 ", r["text"])
				ok = false
		for h in p["history"]:
			if "무릎" in str(h) or "고관절" in str(h) or "발목" in str(h) or "다리" in str(h) or "%" in str(h):
				print("117번: 과거력 문장 오류 ", h)
				ok = false
		p["changed"] = true
		for it in p["items"]:
			it["removed"] = true
		if PatientGen.judge_scan(p)["ok"] == p["refer"]:
			print("117번: 다 뺀 뒤 판정이 여느 환자와 다름")
			ok = false
	if tail_exam < 40:
		print("117번: 꼬리 검사가 너무 드묾 ", tail_exam)
		ok = false
	# ---- 118: 몸속에 떠 있는 동전·열쇠·옷핀 1~3개, 이식물·이관 사유 없음, 귀 물건·패치·문신 없음
	var c118 := CharLib.get_set(t118)
	var slime_kinds := {}
	for i in 300:
		var p := PatientGen.make(118000 + i * 7, 31, 8, false, t118)
		var inside := 0
		for it in p["items"]:
			if str(it["id"]).begins_with("slime"):
				inside += 1
				slime_kinds[str(it["id"])] = true
			if str(it["anchor"]).begins_with("ear") or str(it.get("action", "")) in ["peel", "cool"] \
					or (not it.get("hidden", false) and not CharLib.has_acc(c118, str(it["id"]), str(it["anchor"]))):
				print("118번: 붙을 수 없는 물건 ", it["id"], " ", it["anchor"])
				ok = false
		var flavor := false
		for h in p["history"]:
			if str(h) in DB.SLIME_HISTORY:
				flavor = true
		if not p.get("slime", false) or not flavor or p["refer"] or not p["reasons"].is_empty() or not p["cards"].is_empty() \
				or (inside == 0) != bool(p.get("clean", false)) or inside > int(DB.SLIME_ITEMS_N[1]):
			print("118번: 물건 수·차트 오류 ", inside, " ", p.get("clean", false), " ", p["reasons"].size())
			ok = false
		p["changed"] = true
		for it in p["items"]:
			it["removed"] = true
		if not PatientGen.judge_scan(p)["ok"]:
			print("118번: 다 뺐는데 촬영이 안 됨")
			ok = false
	if slime_kinds.size() != 3:
		print("118번: 동전·열쇠·옷핀이 고루 안 나옴 ", slime_kinds.keys())
		ok = false
	for l in DB.NINJA_POOF_LINES + DB.NINJA_BACK_LINES:
		if str(l).length() > 34:
			print("116번: 대사가 김 ", l)
			ok = false
	for nm in ["poof", "squish"]:
		if not Sfx.streams.has(nm):
			ok = false
	# ---- 무대: 116번은 환복 대신 연기와 함께 통나무와 바뀌고, 나갈 때 닌자가 돌아옴
	var dt := 1.0 / 60.0
	var st: Control = preload("res://scripts/work/character_stage.gd").new()
	st.size = Vector2(500, 668)
	add_child(st)
	var pn := {}
	for i in 200:
		pn = PatientGen.make(116500 + i, 31, 8, false, t116)
		if pn["items"].size() >= 2:
			break
	st.set_patient(pn)
	st._process(dt)
	var heard := []
	st.ninja.connect(func(kind: String): heard.append(kind))
	var street_img: Image = st.img["front_show"]
	if not st.hits.get("front_show", []).is_empty() or st.outfit() != "street":
		print("116번: 닌자 모습에 물건이 보임")
		ok = false
	st.change_clothes()
	if heard != ["log"] or st.poof_t < 0.0 or st.puffs.is_empty() or not pn.get("changed", false) or st.img["front_show"] != street_img:
		print("116번: 환복 때 연기가 안 터짐 ", heard)
		ok = false
	for i in 90:
		st._process(dt)
	var shown_n: int = st.hits.get("front_show", []).size() + st.hits.get("back_show", []).size()
	var lens_n: int = st.hits.get("front_lens", []).size() + st.hits.get("back_lens", []).size()
	if st.poof_t >= 0.0 or st.outfit() != "gown" or st.img["front_show"] == street_img or lens_n != pn["items"].size() or shown_n > lens_n:
		print("116번: 통나무로 안 바뀜 ", st.outfit(), " ", shown_n, " ", lens_n, " / ", pn["items"].size())
		ok = false
	var left := [false]
	st.walk_out(false, func(): left[0] = true)
	if heard != ["log", "back"] or not st.ninja_back or st.walk_dir != 0.0:
		print("116번: 나갈 때 닌자가 안 돌아옴 ", heard)
		ok = false
	for i in 30:
		st._process(dt)
	if st.outfit() != "street" or not st.hits.get("front_show", []).is_empty() or st.walk_dir == 0.0:
		print("116번: 돌아온 닌자 모습이 이상함 ", st.outfit(), " ", st.walk_dir)
		ok = false
	for i in 120:
		st._process(dt)
	if not left[0]:
		print("116번: 걸어 나가지 않음")
		ok = false
	# 환복 전에 화나서 나가면 그냥 닌자인 채로 (연기 없음)
	var pn2 := PatientGen.make(116777, 31, 8, false, t116)
	st.set_patient(pn2)
	st._process(dt)
	st.walk_out(true, func(): pass)
	if st.ninja_back or st.poof_t >= 0.0 or st.walk_dir == 0.0 or heard.size() != 2:
		print("116번: 환복 전 퇴장에 연기가 터짐")
		ok = false
	# ---- 무대: 118번은 몸을 누를 때마다 poked (환복 전·후, 물건을 눌러도), 몸 밖은 아님
	var ps := {}
	for i in 200:
		ps = PatientGen.make(118500 + i, 31, 8, false, t118)
		if not ps["items"].is_empty():
			break
	st.set_patient(ps)
	st._process(dt)
	var pokes := []
	var kinds := []
	st.poked.connect(func(at: Vector2): pokes.append(at))
	st.touched.connect(func(kind: String, _i: int): kinds.append(kind))
	var chest: Vector2 = st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest"))
	st._click(Vector2(6, 6))
	if not pokes.is_empty():
		print("118번: 몸 밖을 눌렀는데 점액이 튐")
		ok = false
	st._click(chest)
	st._click(chest)
	if pokes.size() != 2 or kinds != ["change"]:
		print("118번: 환복 더블클릭 때 점액 ", pokes.size(), " ", kinds)
		ok = false
	st.change_clothes()
	st._tick_change(1.0)
	st.last_change_ms = -100000
	st._click(chest)
	if pokes.size() != 3 or kinds != ["change", "wrong"]:
		print("118번: 환복 뒤 잘못된 터치 때 점액 ", pokes.size(), " ", kinds)
		ok = false
	# 일반 환자는 눌러도 점액이 안 튐
	st.set_patient(PatientGen.make(6001, 31, 8, false, CharLib.tag_of("01")))
	st._process(dt)
	st._click(st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest")))
	if pokes.size() != 3:
		print("118번이 아닌데 점액이 튐")
		ok = false
	_free_stage(st)
	# ---- 점액 층: 누를 때마다 덩이가 붙고, 흘러내리다 사라지고, 한도를 안 넘음
	var sl: Control = preload("res://scripts/work/slime_splat.gd").new()
	add_child(sl)
	sl.size = Vector2(1280, 720)
	sl.splat(Vector2(300, 400))
	var n0: int = sl.blobs.size()
	if n0 < int(DB.SLIME_SPLAT_N[0]) or n0 > int(DB.SLIME_SPLAT_N[1]) or sl.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		print("118번: 점액 덩이 수 ", n0)
		ok = false
	for i in 40:
		sl._process(dt)
	if sl.landed_total != n0 or sl.blobs.size() != n0:
		print("118번: 점액이 화면에 안 붙음 ", sl.landed_total)
		ok = false
	for i in 40:
		sl.splat(Vector2(300, 400))
	if sl.blobs.size() > int(DB.SLIME_SPLAT_MAX):
		print("118번: 점액이 한도를 넘음 ", sl.blobs.size())
		ok = false
	for i in int(float(DB.SLIME_SPLAT_SEC) * 1.3 * 60.0):
		sl._process(dt)
	if not sl.blobs.is_empty() or sl.is_processing():
		print("118번: 점액이 안 사라짐 ", sl.blobs.size())
		ok = false
	sl.free()
	return ok


## 트레일러 연출 점검 (2026-12-13): 타이틀 로고 조각, 화면 전환, 귀여운 버릇 표, 새 소리
## 저장하지 않는 출근 모드 (2026-12-13 사용자): 출근 저장 파일·도감·엔딩 기록은 그대로, 설정만 저장됨
## 111번 투명인간, 112번 사람 거죽을 쓴 외계인, 운영자 모드(설정 창 버튼 다섯 번), 기록 초기화 (2026-12-13 사용자)
func _selftest_special4() -> bool:
	var ok := true
	var keep_pf: Dictionary = Game.profile.duplicate(true)
	var keep_mode := Game.mode
	var keep_s: Dictionary = Game.s.duplicate(true)
	# 111: 몸은 안 보이는데(얼굴 자리가 투명) 물건은 얼굴·귀·손목 자리에 구워져 있어야 함
	var t111 := CharLib.tag_of("111")
	var c111 := CharLib.get_set(t111)
	if c111.is_empty() or not c111.get("invisible", false) or (c111.get("accessories", []) as Array).size() < 80:
		print("111번 세트 오류")
		ok = false
	else:
		var eye := CharLib.landmark(c111, "front", "eyes")
		for o in ["body", "gown", "street"]:
			if CharLib.outfit_image(c111, o, "front").get_pixelv(Vector2i(eye)).a > 0.1:
				print("111번: 얼굴 자리가 투명하지 않음 ", o)
				ok = false
		for pr in [["glasses", "face"], ["earring", "ear_r"], ["watch", "wrist_r"], ["necklace", "neck"], ["ring", "hand_r"], ["anklet", "ankle_r"]]:
			if not CharLib.has_acc(c111, pr[0], pr[1]):
				print("111번: 허공에 뜰 물건이 없음 ", pr)
				ok = false
		var n_it := 0
		for i in 60:
			var ip := PatientGen.make(71100 + i, 31, 8, false, t111)
			n_it += (ip["items"] as Array).size()
			if not ip.get("invisible", false):
				ok = false
		if n_it < 60:
			print("111번: 물건이 너무 적게 나옴 ", n_it)
			ok = false
	# 112: 지퍼 자리·외계인 세트·거죽 그림, 등장 규칙
	var t112 := CharLib.tag_of("112")
	var c112 := CharLib.get_set(t112)
	var al := CharLib.get_set(str(c112.get("alien", "")))
	if c112.is_empty() or al.is_empty() or not c112.has("zipper") or not (c112.get("skin", {}) as Dictionary).has("back") \
			or not (al.get("accessories", []) as Array).is_empty():
		print("112번 세트 오류")
		ok = false
	else:
		Game.profile.erase("alien_seen")
		var n_alien := 0
		for i in 200:
			var zp := PatientGen.make(71200 + i, 31, 8, false, t112)
			if zp.get("alien", false) or not zp.get("zipper", false):
				n_alien += 1
			# 사람 모습은 환복하고 물건을 다 떼도 터짐. 거죽을 벗기면 차트 사유만 남음
			zp["changed"] = true
			for it in zp["items"]:
				it["removed"] = true
			var zj := PatientGen.judge_scan(zp)
			if zj["ok"] or str(zj["hits"][0]["destroy"]) != "alien":
				ok = false
			zp["peeled"] = true
			zp["alien"] = true
			if PatientGen.judge_scan(zp)["ok"] == zp["refer"] or CharLib.set_for(zp) != al:
				ok = false
		if n_alien != 0:
			print("112번: 거죽을 벗긴 적이 없는데 외계인으로 옴 ", n_alien)
			ok = false
		Game.profile["alien_seen"] = true
		n_alien = 0
		for i in 400:
			var ap := PatientGen.make(71200 + i, 31, 8, false, t112)
			if ap.get("alien", false):
				n_alien += 1
				if str(ap["name"]) != DB.ALIEN_NAME or not (ap["items"] as Array).is_empty() or ap.get("zipper", false) \
						or PatientGen.judge_scan(ap)["ok"] == ap["refer"] and ap.get("changed", false):
					print("112번: 외계인 모습 환자 오류")
					ok = false
		if n_alien < 160 or n_alien > 240:
			print("112번: 외계인 모습 비율이 절반이 아님 ", n_alien, "/400")
			ok = false
	Game.profile = keep_pf.duplicate(true)
	# 운영자 모드: 켤 때는 꺼져 있고, 설정 창의 "소리 · 화면" 버튼을 다섯 번 눌러야 켜짐
	var op_ok: bool = not Game.operator and not Game.special_only
	var sp: Control = SettingsPanel.new()
	sp.open()
	for i in DB.OPERATOR_TAPS - 1:
		sp._tab_pressed(0)
	op_ok = op_ok and not Game.operator
	sp._tab_pressed(1)          # 다른 탭을 누르면 처음부터
	sp._tab_pressed(0)
	op_ok = op_ok and not Game.operator
	for i in DB.OPERATOR_TAPS - 1:
		sp._tab_pressed(0)
	op_ok = op_ok and Game.operator
	sp.free()
	# 특수 캐릭터만 등장: 방사선사 모드 덱이 특수 캐릭터로만 채워짐 (꺼져 있으면 평소대로)
	Game.special_only = true
	Game.new_radio()
	if not Game.nosave:
		print("특수 캐릭터만 등장 판이 저장하는 판으로 시작됨")
		op_ok = false
	var seen_sp := {}
	for i in 36:
		var tg := Game.draw_char(5100 + i, DB.cast_size(1, true))
		if not DB.is_special(tg):
			op_ok = false
		seen_sp[tg] = true
	if seen_sp.size() != DB.SPECIAL_CAST.size():
		op_ok = false
	# 이 판에서 만난 환자·찾은 금속·거죽 벗긴 기록은 파일에 안 쓰이고, 타이틀로 돌아오면 메모리에서도 사라짐
	var dex_before: Dictionary = (Game.profile.get("dex_chars", {}) as Dictionary).duplicate(true)
	var items_before: Dictionary = (Game.profile.get("dex_items", {}) as Dictionary).duplicate(true)
	var alien_before: bool = bool(Game.profile.get("alien_seen", false))
	var disk_before := FileAccess.get_file_as_string(Game.PROFILE_PATH)
	Game.dex_char(CharLib.tag_of("111"))
	Game.dex_item("ring")
	Game.profile["alien_seen"] = true
	Game.save_profile()
	var disk_mid = Game._read_json(Game.PROFILE_PATH)
	var kept: bool = disk_mid is Dictionary and (disk_mid.get("dex_chars", {}) as Dictionary).size() == dex_before.size() \
		and bool(disk_mid.get("alien_seen", false)) == alien_before
	Game.end_nosave()
	kept = kept and (Game.profile.get("dex_chars", {}) as Dictionary) == dex_before and (Game.profile.get("dex_items", {}) as Dictionary) == items_before \
		and bool(Game.profile.get("alien_seen", false)) == alien_before
	if disk_before != "":
		var f := FileAccess.open(Game.PROFILE_PATH, FileAccess.WRITE)      # 점검 전 파일 그대로
		f.store_string(disk_before)
		f.close()
	if not kept:
		print("특수 캐릭터만 등장 판의 기록이 남음")
		op_ok = false
	Game.operator = false          # 운영자 모드가 꺼져 있으면 체크해 둔 것도 안 먹음
	Game.new_radio()
	if Game.nosave:
		op_ok = false
	var normal := 0
	for i in 40:
		if not DB.is_special(Game.draw_char(5200 + i, DB.cast_size(1, true))):
			normal += 1
	if normal < 30:
		op_ok = false
	Game.special_only = false
	if not op_ok:
		print("운영자 모드 오류 ", seen_sp.size())
		ok = false
	# 기록 초기화: 출근 저장·엔딩·도감·랭킹은 지워지고 설정은 남음 (점검 뒤 원래 파일로 되돌림)
	var paths := [Game.CAREER_PATH, Game.PROFILE_PATH, LocalRankingBackend.PATH]
	var backup := []
	for pth in paths:
		backup.append(FileAccess.get_file_as_string(pth) if FileAccess.file_exists(pth) else null)
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 7
	Game.save_career()
	Game.profile["seen"] = ["mom", "fired"]
	Game.profile["glasses"] = true
	Game.profile["dex_chars"] = {"01_서하윤_22": 3}
	Game.profile["dex_items"] = {"ring": 2}
	Game.profile["alien_seen"] = true
	Game.profile["opening_seen"] = true
	Game.profile["vol_bgm"] = 0.25
	Game.profile["font_size"] = 3
	Game.save_profile()
	Ranking.submit("점검", 1000, 0, 1, func(_ok): pass)
	Game.reset_records()
	var disk = Game._read_json(Game.PROFILE_PATH)
	var reset_ok: bool = not Game.has_career() and not FileAccess.file_exists(LocalRankingBackend.PATH) and disk is Dictionary \
		and (Game.profile["seen"] as Array).is_empty() and not Game.profile["glasses"] and (Game.profile["dex_chars"] as Dictionary).is_empty() \
		and (Game.profile["dex_items"] as Dictionary).is_empty() and not Game.profile.get("alien_seen", false) and not Game.profile["opening_seen"] \
		and is_equal_approx(float(Game.profile["vol_bgm"]), 0.25) and int(Game.profile["font_size"]) == 3
	if reset_ok:
		reset_ok = (disk["seen"] as Array).is_empty() and is_equal_approx(float(disk["vol_bgm"]), 0.25) and not disk.has("alien_seen")
	if not reset_ok:
		print("기록 초기화 오류")
		ok = false
	for i in paths.size():
		if backup[i] != null:
			var f := FileAccess.open(str(paths[i]), FileAccess.WRITE)
			f.store_string(str(backup[i]))
			f.close()
		else:
			SaveFile.remove(str(paths[i]))      # 임시·백업까지 (하나만 지우면 백업에서 되살아남)
	Game.mode = keep_mode
	Game.s = keep_s
	Game.profile = keep_pf
	return ok


func _selftest_nosave() -> bool:
	var ok := true
	var keep_mode := Game.mode
	var keep_s := Game.s
	var keep_pf: Dictionary = Game.profile.duplicate(true)
	var had_career := FileAccess.file_exists(Game.CAREER_PATH)
	var career_txt := FileAccess.get_file_as_string(Game.CAREER_PATH) if had_career else ""
	var had_pf := FileAccess.file_exists(Game.PROFILE_PATH)
	var pf_txt := FileAccess.get_file_as_string(Game.PROFILE_PATH) if had_pf else ""
	# 진짜 저장이 하나 있는 상태에서 시작
	Game.new_career()
	Game.s["day"] = 9
	Game.s["total"] = 123456
	Game.save_career()
	var real_txt := FileAccess.get_file_as_string(Game.CAREER_PATH)
	Game.profile["seen"] = ["mom"]
	Game.profile["dex_chars"] = {}
	Game.profile["dex_items"] = {}
	Game.profile["volume"] = 0.8
	Game.save_profile()
	# 저장 없이 한 판: 환자를 받고, 도감·엔딩이 생기고, 엔딩이 저장을 지우려 해도
	Game.new_career_nosave()
	Game.start_day()
	var p := Game.next_patient()
	Game.finish_patient("ok", p)
	Game.dex_item("ring")
	Game.mark_seen("fired")
	Game.delete_career()
	Game.profile["volume"] = 0.33      # 설정은 평소처럼 저장돼야 함
	Game.save_profile()
	var disk = Game._read_json(Game.PROFILE_PATH)
	var in_game: bool = Game.nosave and int(Game.s["day"]) == 1 and Game.has_seen("fired") and not (Game.profile["dex_chars"] as Dictionary).is_empty()
	var files_ok: bool = FileAccess.get_file_as_string(Game.CAREER_PATH) == real_txt and disk is Dictionary \
		and disk["seen"] == ["mom"] and (disk["dex_chars"] as Dictionary).is_empty() and (disk["dex_items"] as Dictionary).is_empty() and is_equal_approx(float(disk["volume"]), 0.33)
	Game.end_nosave()
	var back_ok: bool = not Game.nosave and Game.profile["seen"] == ["mom"] and (Game.profile["dex_chars"] as Dictionary).is_empty() \
		and is_equal_approx(float(Game.profile["volume"]), 0.33)
	# 이어하기는 진짜 저장 그대로
	Game.load_career()
	var resume_ok: bool = int(Game.s["day"]) == 9 and int(Game.s["total"]) == 123456
	if not (in_game and files_ok and back_ok and resume_ok):
		print("저장 없는 출근 모드 오류 ", in_game, " ", files_ok, " ", back_ok, " ", resume_ok)
		ok = false
	# 점검 전 상태로
	Game.mode = keep_mode
	Game.s = keep_s
	Game.profile = keep_pf
	for row in [[Game.CAREER_PATH, had_career, career_txt], [Game.PROFILE_PATH, had_pf, pf_txt]]:
		if row[1]:
			var f := FileAccess.open(str(row[0]), FileAccess.WRITE)
			f.store_string(str(row[2]))
			f.close()
		else:
			SaveFile.remove(str(row[0]))
	return ok


func _selftest_trailer() -> bool:
	var ok := true
	# 로고: 조각으로 나뉘고, 느낌표 칸이 따로 잡혀야 함
	var logo: Control = TitleLogo.new()
	logo._build_cells()
	var bang_cells := 0
	for c in logo.cells:
		if (c["bang"] as Rect2).has_area():
			bang_cells += 1
	if logo.cells.size() < 1500 or bang_cells < 20 or logo.ink.get_luminance() > 0.2:
		print("로고 조각 오류 ", logo.cells.size(), " ", bang_cells)
		ok = false
	logo.sound = false
	logo.playing = true
	logo._process(TitleLogo.T_END + 0.1)
	if logo.playing:
		print("로고 연출이 끝나지 않음")
		ok = false
	logo.free()
	# 화면 전환: 다 덮였을 때 한 번만 화면을 바꾸고, 끝나면 다시 눌림. 전환 중에 또 부르면 무시
	var wp: CanvasLayer = Wipe.new()
	add_child(wp)
	var calls := [0, 0]
	wp.run(func(): calls[0] += 1)
	wp.run(func(): calls[1] += 1)
	var stops: bool = wp.rect.mouse_filter == Control.MOUSE_FILTER_STOP
	for i in 60:
		wp._process(1.0 / 30.0)
	if calls != [1, 0] or wp.busy or wp.rect.visible or not stops or wp.rect.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		print("화면 전환 오류 ", calls, " ", wp.busy)
		ok = false
	wp.free()
	# 귀여운 버릇: 실제로 있는 일반 캐릭터에게만, 아는 몸짓만
	var st: Control = preload("res://scripts/work/character_stage.gd").new()
	for id in DB.QUIRKS:
		var tag := CharLib.tag_of(str(id))
		if tag == "" or DB.is_special(tag) or not (DB.QUIRKS[id] in DB.QUIRK_KINDS) or DB.quirk_of(tag) != DB.QUIRKS[id]:
			print("버릇 표 오류 ", id)
			ok = false
	for kind in DB.QUIRK_KINDS:
		if not st.QUIRK_SEC.has(kind) or not (kind in DB.QUIRKS.values()):
			print("버릇 몸짓 오류 ", kind)
			ok = false
	if DB.quirk_of(CharLib.tag_of("01")) != "" or DB.QUIRKS.size() > 12 or DB.QUIRK_CHANCE <= 0.0 or DB.QUIRK_CHANCE >= 1.0:
		ok = false
	st.free()
	for n in ["logo_pop", "logo_shine", "logo_roll", "wipe_in", "wipe_out", "boing"]:
		if not Sfx.streams.has(n):
			print("소리 없음 ", n)
			ok = false
	# 사고 촬영 전용 MRI 음원 (2026-12-13 사용자: 터질 때만 새 음원, 평소엔 원래 소리)
	if not Sfx.streams.has("mri_start") or not Sfx.streams.has("mri_scan") or not ("mri_scan" in Sfx.LOOP_SFX):
		print("사고 촬영 소리 없음")
		ok = false
	# 매뉴얼: 새로 배운 것이 맨 위 (2026-12-13 사용자). 최근 단계부터, 같은 단계 안은 원래 순서
	var man: Control = ManualScreen.new()
	man.open(4, 4)
	var heads := []
	for card in man.list.get_children():
		heads.append(str((card.get_child(0) as Label).text))
	var want := []
	for stg in range(4, -1, -1):
		for pg in DB.MANUAL:
			if int(pg["stage"]) == stg:
				want.append(str(pg["title"]))
	if heads != want or heads.is_empty() or heads[0] != "전기 이식기기" or heads[-1] != "원장 뇌물":
		print("매뉴얼 순서 오류 ", heads)
		ok = false
	man.free()
	ok = _selftest_nosave() and ok
	print("trailer fx ", ok)
	return ok


## 손맛·보기 편하게 점검 (2026-12-13): 물건마다 떼는 소리가 있는지, 색약 모드 색, 글씨 배율, 흔들림 끄기
func _selftest_juice() -> bool:
	var ok := true
	var kinds := {}
	for it in DB.ITEMS + [DB.PROSTHESIS, DB.CANE, DB.COLLAR, DB.COLORLENS] + DB.BONE_ITEMS.values() + DB.HAIR_ITEMS.values() \
			+ DB.NINJA_ITEMS.values() + DB.SNAKE_ITEMS.values() + DB.SLIME_ITEMS.values():
		var n := Sfx.item_sound_name(it)
		kinds[n] = true
		if not Sfx.streams.has(n):
			print("떼는 소리 없음 ", it["id"], " ", n)
			ok = false
	if Sfx.item_sound_name({"id": "denture", "hidden": true}) != "m_denture" or Sfx.item_sound_name({"id": "necklace"}) != "m_necklace" or Sfx.item_sound_name({"id": "watch"}) != "m_watch" \
			or Sfx.item_sound_name({"id": "ring"}) != "m_ring" or Sfx.item_sound_name({"id": "nicotine", "action": "peel"}) != "peel" or kinds.size() < 6:
		print("떼는 소리 종류 ", kinds.keys())
		ok = false
	for n in ["combo", "sparkle", "thud"]:
		if not Sfx.streams.has(n):
			ok = false
	# 색약 모드: 좋은 색·나쁜 색 한 쌍이 통째로 바뀌고, 끄면 원래대로
	var keep := {"cb": Game.profile.get("cb", false), "shake": Game.profile.get("shake", true), "font_size": Game.profile.get("font_size", 1)}
	UI.apply_palette(true)
	var cb_on: bool = UI.TEAL == UI.CB_GOOD and UI.RED == UI.CB_BAD and UI.mark(true) != "" and UI.mark(false) != UI.mark(true)
	UI.apply_palette(false)
	if not cb_on or UI.TEAL != UI.TEAL_BASE or UI.RED_D != UI.RED_D_BASE or UI.mark(true) != "":
		print("색약 모드 색 오류")
		ok = false
	# 색약 모드 색이 실제로 구별되는지: 적록 색약에서도 남는 파랑-노랑 축과 밝기 차이가 충분해야 함
	var by: float = absf((UI.CB_GOOD.b - (UI.CB_GOOD.r + UI.CB_GOOD.g) * 0.5) - (UI.CB_BAD.b - (UI.CB_BAD.r + UI.CB_BAD.g) * 0.5))
	if by < 0.6:
		print("색약 모드 색 차이 부족 ", by)
		ok = false
	# 엔딩 기준 (2026-12-13 사용자, 금액은 2026-12-15 개편으로 400(럭셔리, 2026-12-15 사용자)·300·180만): 패널티 상한 15회, 수습 3근무일은 마이너스여도 해고 없음
	var keep_mode := Game.mode
	var keep_s := Game.s
	Game.mode = "radio"            # 저장 파일을 건드리지 않게 만든 뒤 출근 모드 값으로
	Game.s = Game._blank()
	var ends := []
	# 2026-12-13 밤 사용자: 내 집 마련은 패널티 0회 + 500만 원, 나머지는 그대로
	for row in [[DB.END_LUXURY, 0], [DB.END_HOME, 0], [DB.END_HOME - 1, 0], [DB.END_LUXURY, 1], [DB.END_LUXURY - 1, 15], [DB.END_PROMO, 16], [DB.END_DECENT, 15], [DB.END_DECENT - 1, 0]]:
		Game.s["total"] = row[0]
		Game.s["penalties"] = row[1]
		ends.append(Game._salary_ending())
	if ends != ["home", "home", "decent", "luxury", "promo", "mom", "decent", "fired"]:
		print("엔딩 기준 ", ends)
		ok = false
	var grace := []
	for day in [1, 2, 3, 4, 8]:
		Game.s = Game._blank()
		Game.mode = "career"
		Game.s["day"] = day
		Game.s["total"] = -5000
		var keep_path := FileAccess.file_exists(Game.CAREER_PATH)
		var keep_txt := FileAccess.get_file_as_string(Game.CAREER_PATH) if keep_path else ""
		grace.append(Game.on_clock_in())
		if keep_path:
			var f := FileAccess.open(Game.CAREER_PATH, FileAccess.WRITE)
			f.store_string(keep_txt)
			f.close()
		else:
			Game.delete_career()
	if grace != ["", "", "", "early", "early"]:
		print("수습 기간 ", grace)
		ok = false
	Game.mode = keep_mode
	Game.s = keep_s
	# 글씨 크기 4단계, 화면 흔들림 끄기
	var sizes := []
	for lv in 4:
		Game.profile["font_size"] = lv
		sizes.append(UI.fs(20))
	if sizes != [18, 20, 24, 28]:
		print("글씨 배율 ", sizes)
		ok = false
	var j: Control = preload("res://scripts/work/juice.gd").new()
	Game.profile["shake"] = false
	j.impact(1.0)
	j.jolt(0.5)
	var off: bool = j.shake == 0.0 and j.flash == 0.0
	Game.profile["shake"] = true
	j.impact(1.0)
	if not off or j.shake < 0.9 or not Game.shake_on():
		print("화면 흔들림 설정 오류")
		ok = false
	j.free()
	for k in keep:
		Game.profile[k] = keep[k]
	UI.apply_palette(bool(keep["cb"]))
	print("juice ", ok)
	return ok


## 다듬기 묶음 점검 (2026-12-11): 콤보 · 접수 마감 · 단골 · 주말 요약 · 오답 노트 · 도감 · 배경음
func _selftest_polish() -> bool:
	var ok := true
	var keep_mode := Game.mode
	var keep_s := Game.s
	var keep_dc: Dictionary = Game.profile.get("dex_chars", {}).duplicate()
	var keep_di: Dictionary = Game.profile.get("dex_items", {}).duplicate()
	# 콤보 (2026-12-13 강화): 5·10·13명째와 15명째부터 매번 보너스(그날 1명분의 DB.COMBO_BONUS_RATE), 실수하면 0부터 다시. 시간 종료는 세지도 끊지도 않음
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 1
	Game.start_day()
	var unit := Game.pay_unit()
	var fake := {"name": "시험", "items": [], "reasons": [], "refer": false, "touches": 0}
	var bonuses := []
	for i in 17:
		if i == 7:
			Game.finish_patient("timeout", fake)
		var r: Dictionary = Game.finish_patient("ok", fake)
		bonuses.append(int(r["bonus"]))
	var want := int(round(unit * DB.COMBO_BONUS_RATE))
	var steps := []
	for cn in range(1, 17):
		steps.append(DB.combo_step(cn))
	if steps != [1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 1, 2, 3] or want <= 0 or want >= unit / 2:
		print("콤보 걸음 오류 ", steps, " ", want)
		ok = false
	if bonuses != [0, 0, 0, 0, want, 0, 0, 0, 0, want, 0, 0, want, 0, want, want, want] or int(Game.s["day_bonus"]) != want * 6 or int(Game.s["total"]) != unit * 17 + want * 6:
		print("콤보 보너스 오류 ", bonuses, " ", Game.s["day_bonus"], " ", Game.s["total"])
		ok = false
	Game.finish_patient("unneeded", fake)
	var after: Dictionary = Game.finish_patient("ok", fake)
	var touched := fake.duplicate()
	Game.wrong_touch(touched)
	if int(after["combo"]) != 1 or int(Game.s["combo"]) != 0 or int(Game.s["day_combo_n"]) != 6:
		print("콤보 끊김 오류 ", after, " ", Game.s["combo"])
		ok = false
	# 주말 요약: 금요일 [출근] 때 이번 주 환자 수·실수 횟수를 넘겨주고 0으로 (2026-12-20 주 5일: 토·일 휴일)
	Game.s["day"] = 5
	Game.s["total"] = 100000
	var wn := int(Game.s["week_n"])
	var wm := int(Game.s["week_miss"])
	Game.on_clock_in()
	var ws: Dictionary = Game.s["week_sum"]
	if wn != 19 or wm != 2 or int(ws.get("n", -1)) != 19 or int(ws.get("miss", -1)) != 2 or int(Game.s["week_n"]) != 0 or Game.s["weekend"] != [6, 7]:
		print("주말 요약 오류 ", wn, " ", wm, " ", ws, " ", Game.s["weekend"])
		ok = false
	# 접수 마감: 그날 등장 인원의 2배. 단골: 두 번째 방문부터 revisit, 같은 날이면 revisit_today
	for m in ["career", "radio"]:
		Game.mode = m
		Game.s = Game._blank()
		Game.s["day"] = 1
		Game.start_day()
		var cap := Game.day_cap()
		var n := 0
		var first_ok := true
		var re := 0
		var re_today := 0
		while not Game.day_cap_hit() and n < 400:
			var p := Game.next_patient()
			n += 1
			var times := int(Game.s["seen_chars"].get(str(p["char"]), 0))
			if int(p.get("revisit", -1)) != times - 1:
				first_ok = false
			if int(p["revisit"]) > 0:
				re += 1
			if p.get("revisit_today", false):
				re_today += 1
			Game.finish_patient("ok", p)
		var want_cap := 30 if m == "career" else 202     # 방사선사: 2 × (일반 100명 + 특수 몫 1명), 2026-12-15 곽영욱 추가로 200 → 202
		if cap != want_cap or n != want_cap or not first_ok or re != n - (15 if m == "career" else int(Game.s["seen_chars"].size())) or re_today != re:
			print("접수 마감·단골 오류 ", m, " cap ", cap, " n ", n, " ", first_ok, " re ", re, " today ", re_today)
			ok = false
	for age in [8, 16, 25, 45, 70]:
		for sx in ["F", "M"]:
			for kind in ["revisit", "revisit_today"]:
				if DB.line_for(kind, {"age": age, "sex": sx}) == "":
					print("단골 대사 없음 ", kind, " ", age, sx)
					ok = false
	# 오답 노트: 급여명세서에 나올 수 있는 모든 이름에 설명이 있어야 함
	var names := {"잘못된 터치": true, "환자 퇴장": true, "불필요 이관": true, "장비회사 확인 누락": true}
	for i in 3000:
		var np := PatientGen.make(90000 + i, DB.LAST_DAY, DB.MAX_STAGE)
		for nm in PatientGen.missed_names(np):
			names[str(nm)] = true
	for it in DB.dex_items():
		names[str(it[1])] = true
	var no_note := []
	for nm in names:
		if DB.why_for(str(nm)) == "":
			no_note.append(nm)
	for k in DB.WHY_BY_NAME.values() + DB.WHY_BY_ID.values() + DB.WHY_BY_SHAPE.values():
		if not DB.WHY.has(k):
			no_note.append("key:" + str(k))
	print("오답 노트: 이름 %d개, 설명 없는 것 %s" % [names.size(), str(no_note)])
	if not no_note.is_empty():
		ok = false
	# 도감: 환자·금속을 다 채우면 칭호
	Game.profile["dex_chars"] = {}
	Game.profile["dex_items"] = {}
	var c0: Array = Game.dex_counts()
	for t in CharLib.tags():
		Game.dex_char(str(t))
	var half: bool = Game.dex_complete()
	for it in DB.dex_items():
		Game.dex_item(str(it[0]))
	var c1: Array = Game.dex_counts()
	if c0[0] != 0 or c0[2] != 0 or c0[1] != 100 - DB.BLOCKED_CAST.size() or half or not Game.dex_complete() or c1[0] != c1[1] or c1[2] != c1[3] or c1[4] != DB.SPECIAL_CAST.size() + DB.KARMA_CAST.size() or c1[5] != c1[4]:
		print("도감 오류 ", c0, " ", c1, " ", half)
		ok = false
	print("도감: 환자 %d명 + 특수 %d명, 금속 %d종" % [c1[1], c1[5], c1[3]])
	# 예외 캐릭터 1~4 (2026-12-15 사용자: 곽예진·원장·곽소년·이상한 캐릭터): 도감 맨 끝에 번호순, 그림이 있어야 함
	# 2026-12-18 사용자: 예외 캐릭터는 도감에 안 나옴 (그림·번호는 그대로 둠)
	# 같은 날 사용자: 이상한 캐릭터만 "No.???" 로 늘 맨 끝에 있음
	var ex_shown: Array = _dex_order().filter(func(t): return DB.EXCEPTION_NO.has(str(t)))
	if ex_shown != [CharLib.WEIRD_TAG] or str(_dex_order()[-1]) != CharLib.WEIRD_TAG or _dex_order().count(CharLib.WEIRD_TAG) != 1:
		print("도감 맨 끝이 이상한 캐릭터가 아님 ", ex_shown, " ", _dex_order()[-1])
		ok = false
	for ex_tag in DB.EXCEPTION_PEOPLE:
		if not ResourceLoader.exists(str(DB.EXCEPTION_PEOPLE[ex_tag]["front"])):
			print("예외 캐릭터 그림 없음 ", ex_tag)
			ok = false
	Game.profile["dex_chars"] = keep_dc
	Game.profile["dex_items"] = keep_di
	Game.save_profile()
	# 배경음: 근무일 D11(15일차)에 바뀌고 원장 등장(근무일 D19 = 25일차)부터 마지막 곡. 파일이 실제로 읽혀야 함
	var tr := []
	for d in [1, 12, 15, 17, 19, 24, 25, 26]:
		tr.append(Sfx.work_track(d))
	if tr != ["first", "first", "charts", "charts", "charts", "charts", "rush", "rush"] or Sfx.work_track(1, true) != "charts" or Sfx.work_track(2, true) != "first":
		print("배경음 순서 오류 ", tr)
		ok = false
	for k in Sfx.BGM:
		var st = load(Sfx.BGM[k])
		if not (st is AudioStream) or (st as AudioStream).get_length() < 20.0 or not Sfx.BGM_GAIN.has(k):
			print("배경음 파일 오류 ", k)
			ok = false
	# 사용자 제공 효과음 (2026-12-13): 파일이 다 읽혔는지, 반복용은 반복으로 설정됐는지
	for k in Sfx.FILE_SFX:
		if k in Sfx.PENDING_SFX and not ResourceLoader.exists("res://assets/audio/sfx/%s.wav" % Sfx.FILE_SFX[k][0]):
			if not Sfx.streams.has(k):
				print("효과음 대신 소리 없음 ", k)
				ok = false
			continue      # 파일이 없어 코드로 만든 소리를 쓰는 자리
		var fs = Sfx.streams.get(k)
		if not (fs is AudioStreamWAV) or (fs as AudioStreamWAV).get_length() < 0.2 or not Sfx.file_gain.has(k) \
				or ((fs as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD) != (k in Sfx.LOOP_SFX):
			print("효과음 파일 오류 ", k)
			ok = false
	Sfx.loop("phone_loop", true)
	var looping: bool = Sfx.loops.has("phone_loop")
	Sfx.stop_loops()
	if not looping or not Sfx.loops.is_empty() or Sfx.BGM_ALIAS.get("title") != "first" or not Sfx.streams.has("logo_roll"):
		print("반복 효과음·타이틀 곡 오류")
		ok = false
	if DB.workdays_until(25) != DB.FINAL_WEEK_D or DB.stage_of(25) != DB.BOSS_STAGE or DB.stage_of(24) >= DB.BOSS_STAGE:
		print("원장 등장일 오류 ", DB.workdays_until(25))
		ok = false
	print("polish ", ok)
	Game.mode = keep_mode
	Game.s = keep_s
	return ok


## 캐릭터별 스크린샷은 첫 15명(1일차부터 나오는 얼굴, 원래 7명 포함)만. 99명 전부 찍으면 테스트가 너무 길어짐
func _shot_cast() -> Array:
	# SHOT_CAST=76,77,78 처럼 번호를 주면 그 캐릭터만 찍음 (점검용)
	var only := OS.get_environment("SHOT_CAST")
	if only != "":
		var tags := []
		for cid in only.split(","):
			var t := CharLib.tag_of(cid.strip_edges())
			if t != "":
				tags.append(t)
		return tags
	return CharLib.cast_pool(DB.cast_size(1))


## 설정 > 언어 탭 (2026-12-18): 국기 버튼 + 자기 나라말 이름 16개. 눌러서 고르고 한국어로 되돌림
func _shots_lang() -> bool:
	var keep_lang := Lang.current()
	Game.profile["lang"] = "ko"
	_title()
	await _wait(0.5)
	_open_settings(cur)
	await _wait(0.3)
	# 언어를 고르면 타이틀과 설정 창이 새로 그려지므로, 설정 창은 누를 때마다 다시 찾음
	var find := func() -> Control:
		for ch in cur.get_children():
			if ch is SettingsPanel:
				return ch
		return null
	var sp: Control = find.call()
	var tabb: Button = sp.tab_btns[sp.TAB_LANG]
	await _tap(tabb.global_position + tabb.size * 0.5)
	await _wait(0.3)
	await _snap("60a_lang_list_korean")
	var ok: bool = sp.tab == sp.TAB_LANG and sp.lang_btns.size() == Lang.list().size()
	for code in ["th", "es-419", "ja", "en"]:
		sp = find.call()
		var b: Button = sp.lang_btns[Lang.index_of(code)]
		await _tap(b.global_position + b.size * 0.5)
		await _wait(0.4)
		sp = find.call()
		ok = ok and Lang.current() == code and Lang.cur() == code and sp != null and sp.tab == sp.TAB_LANG
		await _snap("60b_lang_picked_" + code.replace("-", "_"))
		if code == "en":      # 고른 언어로 바뀐 타이틀
			sp.closed.emit()
			await _wait(0.3)
			await _snap("60c_title_" + code)
			_open_settings(cur, SettingsPanel.TAB_LANG)
			await _wait(0.3)
	sp = find.call()
	var kb: Button = sp.lang_btns[0]
	await _tap(kb.global_position + kb.size * 0.5)
	await _wait(0.4)
	sp = find.call()
	ok = ok and Lang.current() == "ko" and Lang.cur() == "ko"
	sp.closed.emit()
	await _wait(0.3)
	Lang.set_current(keep_lang)
	Lang.apply()
	return ok


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(name + ".png"))
	print("shot ", name)
	if Lang.cur() != Lang.DEFAULT or OS.get_environment("SHOT_SCAN") != "":      # SHOT_SCAN=1: 한국어로도 겹침을 봄 (비교 기준)
		_scan_items.clear()
		_leak_scan(self, name)
		_overlap_scan(name)


## 다른 언어로 찍을 때: 화면에 보이는 글 가운데 한글이 남은 것(번역이 새는 곳)과 화면 밖으로 나간 글을 알려 줌
var _leaks := {}
func _leak_scan(n: Node, shot: String) -> void:
	if n is CanvasItem and not (n as CanvasItem).visible:
		return
	if n is Label or n is Button or n is RichTextLabel or n is LineEdit:
		var raw := str(n.get("text"))
		if n is LineEdit and raw == "":
			raw = (n as LineEdit).placeholder_text
		var shown: String = n.atr(raw)      # 자동 번역을 끈 글자는 atr 이 받은 그대로 돌려줌
		if n is RichTextLabel:
			shown = (n as RichTextLabel).get_parsed_text()
		if Lang.cur() != Lang.DEFAULT and Lang.has_ko(shown) and not n.has_meta("own_lang"):
			for ln in shown.split("\n"):      # 한글이 남은 줄만
				if Lang.has_ko(ln) and not _leaks.has(ln):
					_leaks[ln] = true
					print("LEAK ", shot, " ", n.get_class(), " ", ln.strip_edges().left(110))
		var r: Rect2 = (n as Control).get_global_rect()
		if shown != "" and (n as Control).get_global_transform().get_rotation() == 0.0 and (r.position.x < -2 or r.end.x > 1282) and r.size.x < 1280 and not _leaks.has("off:" + shown):
			_leaks["off:" + shown] = true
			print("OFFSCREEN ", shot, " ", n.get_class(), " x=", int(r.position.x), "..", int(r.end.x), " ", shown.replace("\n", "⏎").left(60))
		if shown.strip_edges() != "" and (n is Label or n is Button) and (n as Control).get_global_transform().get_rotation() == 0.0 \
				and (n as Control).get_global_transform().get_scale().is_equal_approx(Vector2.ONE) and (n as Control).modulate.a > 0.5:
			# 글이 실제로 차지하는 칸: 글자 크기로 다시 잼 (칸보다 글이 길어 넘친 것도 잡히게)
			var want: Vector2 = (n as Control).get_combined_minimum_size()
			var clip: bool = bool(n.get("clip_text")) or (n is Label and (n as Label).autowrap_mode != TextServer.AUTOWRAP_OFF)
			_scan_items.append({"n": n, "r": r, "t": shown.replace("\n", "⏎").left(40), "clip": clip, "want": want})
	for c in n.get_children():
		_leak_scan(c, shot)


## 번역한 글 때문에 생긴 겹침 찾기: 같은 부모 아래의 글자·버튼끼리 칸이 겹치면 OVERLAP, 버튼이 글보다 좁아 글이 잘리면 CLIP.
## 한국어로 찍어도 나오는 줄은 원래 그런 것이니(일부러 겹친 장식 등) 번역판에서 새로 생긴 줄만 보면 됨
var _scan_items: Array = []
func _overlap_scan(shot: String) -> void:
	for i in _scan_items.size():
		var a: Dictionary = _scan_items[i]
		if a["n"] is Button and a["clip"] and a["want"].x > a["r"].size.x + 1.0 and not _leaks.has("clip:" + a["t"]):
			_leaks["clip:" + a["t"]] = true
			print("CLIP ", shot, " ", a["t"])
		# 글이 자기가 놓인 창(패널) 밖으로 삐져나감
		var host: Node = a["n"].get_parent()
		while host != null and not (host is Panel or host is PanelContainer):
			host = host.get_parent()
		if host != null and not _leaks.has("out:" + a["t"]):
			var pr: Rect2 = (host as Control).get_global_rect()
			if a["r"].position.x < pr.position.x - 2.0 or a["r"].end.x > pr.end.x + 2.0:
				_leaks["out:" + a["t"]] = true
				print("OUT ", shot, " ", a["t"])
		for j in range(i + 1, _scan_items.size()):
			var b: Dictionary = _scan_items[j]
			if a["n"].get_parent() != b["n"].get_parent():
				continue
			var x: Rect2 = (a["r"] as Rect2).intersection(b["r"])
			if x.size.x > 3.0 and x.size.y > 3.0 and not _leaks.has("ov:" + a["t"] + b["t"]):
				_leaks["ov:" + a["t"] + b["t"]] = true
				print("OVERLAP ", shot, " ", a["t"], " | ", b["t"])


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


## 도감 캐릭터 상세 보기 (SHOT_ONLY=dexview, SHOT_CAST=번호들 로 볼 캐릭터를 고름). 저장 파일은 건드리지 않음
func _shots_dexview() -> void:
	var keep_dc: Dictionary = Game.profile.get("dex_chars", {}).duplicate()
	var keep_user: Dictionary = DB._dex_notes_user.duplicate()
	var dc := {}
	for t in _dex_order():
		dc[str(t)] = 1 + (hash(str(t)) % 7)
	Game.profile["dex_chars"] = dc
	var sample := "스물두 살 대학생. 금속 액세서리를 좋아해서 올 때마다 무언가를 달고 온다.\n\n검사복으로 갈아입는 건 빠르지만, 귀걸이는 늘 깜빡한다. 금속 탐지기 소리를 들으면 괜히 주머니를 뒤진다.\n\n(이 글은 화면 점검용 예시입니다.)"
	var first := str(_dex_order()[0])
	DB._dex_notes_user[DB.dex_note_key(first)] = sample
	_dex(0, 0)
	await _wait(0.4)
	await _snap("60a_dex_grid")
	var d: Control = _dex_detail(first)
	await _wait(0.6)
	await _snap("60b_detail_street")
	d.search.text = "금속"
	d._refresh_note(true)
	await _wait(0.3)
	await _snap("60c_search_blue")
	# 누르면 그 캐릭터의 대사 말풍선
	d._on_touched("talk", -1)
	await _wait(0.3)
	await _snap("60v_talk_bubble")
	await _wait(2.6)
	d.stage.rotate_step(1)
	await _wait(0.12)
	await _snap("60d_turning")
	await _wait(0.6)
	await _snap("60e_back")
	d.stage.rotate_step(1)
	await _wait(0.6)
	d._on_touched("change", -1)
	await _wait(0.16)
	await _snap("60f_change_flash")
	await _wait(0.6)
	await _snap("60g_gown")
	d._on_mag_btn()
	for i in 4:
		await _wait(0.1)
		await _snap("60h_mag_pop_%d" % i)
	await _wait(0.6)
	await _snap("60i_mag_landed")
	var sp: Vector2 = d.BOX.position + d.STAGE_RECT.position + d.stage.position
	d.mag.place_lens_at(sp + d.stage.px_to_screen("front", CharLib.landmark(d.stage.cs, "front", "chest")))
	await _wait(0.3)
	await _snap("60j_mag_on_gown")
	d.search.text = ""
	d._refresh_note(true)
	d._mag_back()
	# 다음 버튼: 걸어 나가고 걸어 들어옴
	d._step(1)
	await _wait(0.25)
	await _snap("60r_step_walk_out")
	await _wait(0.45)
	await _snap("60s_step_walk_in")
	await _wait(1.0)
	await _snap("60t_step_arrived")
	# 설명이 없는 캐릭터 · 고른 캐릭터들
	for cid in OS.get_environment("SHOT_CAST").split(",", false):
		var tg := CharLib.tag_of(cid.strip_edges()) if cid.strip_edges().is_valid_int() else cid.strip_edges()
		if d.tags.find(tg) < 0:
			continue
		d.at = d.tags.find(tg)
		d._show_char()
		await _wait(0.6)
		await _snap("60k_char_%s" % cid.strip_edges())
		d._on_touched("weird" if tg == CharLib.WEIRD_TAG else "talk", -1)
		await _wait(0.3)
		await _snap("60w_talk_%s" % cid.strip_edges())
	# 112번: 검사복 뒷모습에 돋보기를 대고 지퍼를 내리면 거죽이 벗겨짐
	d.at = d.tags.find(CharLib.tag_of("112"))
	d._show_char()
	await _wait(0.5)
	d._on_touched("change", -1)
	await _wait(0.8)
	d.stage.rotate_step(1)
	await _wait(0.7)
	d._on_mag_btn()
	await _wait(1.2)
	var zst: Control = d.stage
	var zsp: Vector2 = d.BOX.position + d.STAGE_RECT.position + zst.position
	var tabr: Rect2 = zst._zip_tab_rect()
	var tab_at: Vector2 = zst.px_to_screen("back", tabr.get_center())
	d.mag.place_lens_at(zsp + tab_at + Vector2(0, 50))
	await _wait(0.3)
	await _snap("62a_zip_lens")
	var grabbed: bool = zst._zip_grab_at(tab_at)
	zst._zip_move(tab_at + Vector2(0, 60))
	await _wait(0.2)
	await _snap("62b_zip_half")
	print("DEX zipper: grab=", grabbed, " k=", snappedf(zst.zip_k, 0.01))
	zst._zip_set(1.0)
	await _wait(0.5)
	await _snap("62c_peeling")
	await _wait(1.6)
	await _snap("62d_alien")
	d._mag_back()
	zst.rotate_step(1)
	await _wait(0.8)
	d._on_touched("talk", -1)
	await _wait(0.3)
	await _snap("62e_alien_front")
	print("DEX zipper: alien=", zst.p.get("alien", false), " name=", d.name_label.text)
	d.at = 0
	d._show_char()
	# 운영자 모드: 설명 쓰기
	d.close()
	Game.operator = true
	d = _dex_detail(first)
	await _wait(0.5)
	await _snap("60m_operator")
	d._on_edit_btn()
	await _wait(0.3)
	await _snap("60n_operator_editing")
	d._end_edit(false)
	d.close()
	# 운영자 모드: 아무도 안 만났어도 전부 열림
	Game.profile["dex_chars"] = {}
	_dex(0, _dex_last_page())
	await _wait(0.4)
	await _snap("60p_operator_all_open")
	Game.operator = false
	_dex(0, _dex_last_page())
	await _wait(0.4)
	await _snap("60q_player_locked")
	# 맨 끝 칸: 이상한 캐릭터 "No.???" (만난 뒤)
	Game.profile["dex_chars"] = dc
	_dex(0, _dex_last_page())
	await _wait(0.4)
	await _snap("60u_last_page_weird")
	DB._dex_notes_user = keep_user
	Game.profile["dex_chars"] = keep_dc


## 캐릭터별 일상복·검사복 모습과 차트 (21_cast_*). SHOT_ONLY=cast SHOT_CAST=100 처럼 이것만 따로 찍을 수 있음 (2026-12-15)
func _shots_cast(w: Control) -> void:
	var st: Control = w.stage
	var cast_items := [["watch", "wrist_l"], ["necklace", "neck"], ["earring", "ear_r"], ["glasses", "face"], ["ring", "hand_r"],
		["anklet", "ankle_r"], ["bracelet", "wrist_r"], ["headband", "head_top"], ["pocketphone", "hip_l"]]
	for tag in _shot_cast():
		var p := _shot_patient(5000, 9, cast_items, "knee", tag)
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(9))
		await _wait(0.5)
		await _snap("21_cast_%s_street" % str(tag).get_slice("_", 0))
		p["changed"] = true
		st._compose()
		await _wait(0.3)
		await _snap("21_cast_%s_gown" % str(tag).get_slice("_", 0))


## 스크린샷용 환자: 물건을 직접 골라 붙임
func _shot_patient(seed_value: int, day: int, ids: Array, exam := "", char_tag := "") -> Dictionary:
	var p := PatientGen.make(seed_value, day, DB.stage_of(day), false, char_tag)
	var cs := CharLib.get_set(str(p["char"]))
	p["items"] = []
	p["reasons"] = []
	p["refer"] = false
	for pair in ids:
		if CharLib.SWAP_ITEMS.has(pair[0]):
			p.erase(CharLib.SWAP_ITEMS[pair[0]][1])
			cs = CharLib.set_for(p)
		for it in DB.ITEMS + [DB.PROSTHESIS, DB.CANE, DB.COLLAR, DB.COLORLENS] + DB.BONE_ITEMS.values():
			if it["id"] == pair[0] and CharLib.has_acc(cs, pair[0], pair[1]):
				p["items"].append({"kind": "item", "id": it["id"], "name": it["name"], "anchor": pair[1], "layer": it["layer"],
					"destroy": it["destroy"], "action": it["action"], "removed": false, "gown_only": it.get("gown_only", false)})
	if exam != "":
		for e in DB.EXAMS:
			if e[1] == exam:
				p["exam"] = e[0]
				p["exam_anchor"] = e[1]
				break
	return p


func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(shots_dir)
	if OS.get_environment("SHOT_ONLY") == "lang":       # 설정의 언어 탭 (2026-12-18)
		print("INPUT language list: ", await _shots_lang())
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "text":       # 글이 많은 창만 (번역한 글이 넘치는지 언어마다 빨리 보기)
		await _shots_text()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "title":      # 타이틀 배치: 일반·운영자 (2026-12-18)
		var op0: bool = Game.operator
		for opm in [false, true]:
			Game.operator = opm
			_title()
			await _wait(0.6)
			await _snap("title_%s" % ("operator" if opm else "normal"))
		Game.operator = op0
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "sched":      # 근무 18일 개편
		await _shots_sched()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "polish":
		await _shots_polish()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "juice":
		await _shots_juice()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "polish2":      # 말풍선 꼬리 · 무사한 촬영 · 돈 숫자 · 떼는 순간 번쩍 (2026-12-28)
		print("INPUT polish2: ", await _shots_polish2())
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "acc9":      # 새 액세서리 9종 (2026-12-30)
		print("INPUT acc9: ", await _shots_acc9())
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "ink":      # 다시 그린 액세서리·문신, 새 문신 4종 (2026-12-28)
		print("INPUT ink: ", await _shots_ink())
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "xray":
		await _shots_xray()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "junk":
		await _shots_junk()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "towel":       # 찬 물수건·도구 칸 순서 (2026-12-19)
		print("INPUT cold towel: ", await _shots_towel())
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "equip":       # 딸려 오는 장비 · 원장 VIP · 갑질 쪽지 (2026-12-20)
		print("INPUT equip & boss: ", await _shots_equip())
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "note":
		await _shots_note()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "intro":
		await _shots_intro()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "nosave":
		await _shots_nosave()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "skip":
		await _shots_skip()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "dexview":      # 도감 캐릭터 상세 보기
		await _shots_dexview()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "fit":
		Game.mode = "radio"            # 저장 파일을 건드리지 않도록
		Game.s = Game._blank()
		var fw: Control = WorkScreen.new()
		_show(fw)
		fw.begin(true)
		await _wait(1.0)
		print("INPUT earrings and refit: ", await _shots_fit(fw))
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "cast":      # 캐릭터별 모습만 (SHOT_CAST 와 같이)
		Game.mode = "radio"            # 저장 파일을 건드리지 않도록
		Game.s = Game._blank()
		var cw: Control = WorkScreen.new()
		_show(cw)
		cw.begin(true)
		await _wait(1.0)
		await _shots_cast(cw)
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "poly":      # 115 집주인 (로우 폴리 3D)
		Game.mode = "radio"            # 저장 파일을 건드리지 않도록
		Game.s = Game._blank()
		var pw: Control = WorkScreen.new()
		_show(pw)
		pw.begin(true)
		await _wait(1.0)
		print("INPUT special character 115: ", await _shots_poly(pw))
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "special4":      # 111 투명인간 · 112 외계인 · 운영자 모드
		Game.mode = "radio"            # 저장 파일을 건드리지 않도록
		Game.s = Game._blank()
		var s4w: Control = WorkScreen.new()
		_show(s4w)
		s4w.begin(true)
		await _wait(1.0)
		print("INPUT special characters 111-112: ", await _shots_special4(s4w))
		print("INPUT operator mode: ", await _shots_operator())
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "lying":      # 촬영대에 누운 모습: 윤곽선 밖으로 하얀 점이 안 보이는지 (2026-12-21)
		Game.new_career_nosave()
		Game.s["day"] = 20
		var lw: Control = WorkScreen.new()
		_show(lw)
		lw.begin(true)
		await _wait(1.0)
		print("INPUT lying flat: ", await _shots_lying(lw))
		Game.end_nosave()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "friend":      # 멍청이 월드 엔딩을 본 뒤의 이상한 캐릭터 (2026-12-23)
		Game.new_career_nosave()
		Game.s["day"] = 10
		var fw: Control = WorkScreen.new()
		_show(fw)
		fw.begin(true)
		await _wait(1.0)
		print("INPUT weird friend: ", await _shots_weird_friend(fw))
		Game.end_nosave()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "special7":      # 119 못 알아듣는 할아버지 · 120 업보
		Game.new_career_nosave()       # 저장 파일을 건드리지 않도록 (120번은 출근 모드에서만 나옴)
		Game.s["day"] = 20
		var s7w: Control = WorkScreen.new()
		_show(s7w)
		s7w.begin(true)
		await _wait(1.0)
		print("INPUT special characters 119-120: ", await _shots_special7(s7w))
		Game.end_nosave()
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "special6":      # 116 닌자 · 117 뱀 하반신 · 118 슬라임
		Game.mode = "radio"            # 저장 파일을 건드리지 않도록
		Game.s = Game._blank()
		var s6w: Control = WorkScreen.new()
		_show(s6w)
		s6w.begin(true)
		await _wait(1.0)
		print("INPUT special characters 116-118: ", await _shots_special6(s6w))
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "special5":      # 114 변신 여우
		Game.mode = "radio"            # 저장 파일을 건드리지 않도록
		Game.s = Game._blank()
		var s5w: Control = WorkScreen.new()
		_show(s5w)
		s5w.begin(true)
		await _wait(1.0)
		print("INPUT special character 114: ", await _shots_fox(s5w))
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") in ["special", "special2", "special3"]:      # special2 = 106~108 만, special3 = 109·110 만
		Game.mode = "radio"            # 저장 파일을 건드리지 않도록
		Game.s = Game._blank()
		var sw: Control = WorkScreen.new()
		_show(sw)
		sw.begin(true)
		await _wait(1.0)
		if OS.get_environment("SHOT_ONLY") == "special":
			print("INPUT special characters: ", await _shots_special(sw))
		if OS.get_environment("SHOT_ONLY") != "special3":
			print("INPUT special characters 106-108: ", await _shots_special2(sw))
		print("INPUT special characters 109-110: ", await _shots_special3(sw))
		if OS.get_environment("SHOT_ONLY") == "special":
			print("INPUT special characters 111-112: ", await _shots_special4(sw))
			print("INPUT special character 114: ", await _shots_fox(sw))
		# 도감 마지막 쪽: 특수 캐릭터 칸
		var keep_dc: Dictionary = Game.profile.get("dex_chars", {}).duplicate()
		var dc2: Dictionary = keep_dc.duplicate()
		for sid in DB.SPECIAL_CAST:
			dc2[CharLib.tag_of(str(sid))] = 1
		Game.profile["dex_chars"] = dc2
		_dex(0, _dex_last_page())
		await _wait(0.6)
		await _snap("39q_dex_special")
		Game.profile["dex_chars"] = keep_dc
		get_tree().quit()
		return
	if OS.get_environment("SHOT_ONLY") == "collar":
		Game.mode = "radio"            # 저장 파일을 건드리지 않도록
		Game.s = Game._blank()
		var cw: Control = WorkScreen.new()
		_show(cw)
		cw.begin(true)
		await _wait(0.6)
		print("INPUT collar: ", await _shots_collar(cw))
		_dex(0, _dex_last_page())
		await _wait(0.6)
		await _snap("34b_dex_last_page")
		get_tree().quit()
		return
	_title()
	await _wait(0.6)
	await _snap("01_title")
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 9
	var w: Control = WorkScreen.new()
	_show(w)
	w.begin(true)
	_shot_clock = w.time_left      # 이 근무 화면으로 찍는 동안은 시계를 붙잡아 둠 (아래 하루 스킵 점검 앞에서 풂)
	w.stage.scan_finished.disconnect(w._on_scan_done)
	var st: Control = w.stage
	var p := _shot_patient(4242, 9, [["watch", "wrist_l"], ["necklace", "neck"], ["earring", "ear_r"], ["glasses", "face"],
		["hairclaw", "hair_back"], ["navelpierce", "belly"], ["ring", "hand_r"], ["anklet", "ankle_r"], ["nicotine", "arm_upper_r"], ["pocketphone", "hip_l"]], "knee", str(CharLib.tags()[0]))
	w.p = p
	st.set_patient(p)
	w.board.set_patient(p, DB.stage_of(9))
	st.walk_in(func(): w.busy = false)
	await _wait(1.6)
	await _snap("02_work_street")
	await _input_test(w)
	p = _shot_patient(4242, 9, [["watch", "wrist_l"], ["necklace", "neck"], ["earring", "ear_r"], ["glasses", "face"],
		["hairclaw", "hair_back"], ["navelpierce", "belly"], ["ring", "hand_r"], ["anklet", "ankle_r"], ["nicotine", "arm_upper_r"], ["pocketphone", "hip_l"]], "knee", str(CharLib.tags()[0]))
	w.p = p
	st.set_patient(p)
	w.busy = false
	await _wait(0.3)
	# 돌리는 중: 판의 두께가 보임
	st.left_down = true
	st.drag_mode = "spin"
	for a in [[0.7, "03a_spin"], [1.25, "03b_spin"], [1.5, "03c_spin_edge"], [2.3, "03d_spin_back"]]:
		st.yaw = a[0]
		st.yaw_target = a[0]
		await _wait(0.15)
		await _snap(a[1])
	st.left_down = false
	st.drag_mode = ""
	st.yaw_target = PI
	await _wait(0.5)
	await _snap("04_back_street")
	st.rotate_step(1)
	await _wait(0.5)
	st.yaw = 0.0
	st.yaw_target = 0.0
	# 자동 맞춤 확인: 얼굴·손·발 액세서리 확대 컷
	st._zoom_to(4.2, st.size * Vector2(0.5, 0.165))
	await _wait(0.6)
	await _snap("05a_fit_face")
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.4)
	# 확대해도 돋보기 크기는 그대로
	st._zoom_to(2.6, st.size * Vector2(0.5, 0.16))
	await _wait(0.6)
	await _snap("05_zoom_face")
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.6)
	# 환복 섬광 (느리게 돌려 장면마다 찍음)
	Engine.time_scale = 0.05
	w._on_touched("change", -1)
	for a in [[0.05, "06a_change_flash"], [0.10, "06b_change_bulge"], [0.24, "06c_change_wipe"], [0.34, "06d_change_wipe"]]:
		while st.change_t >= 0.0 and st.change_t < a[0]:
			await get_tree().process_frame
		await _snap(a[1])
	Engine.time_scale = 1.0
	await _wait(0.8)
	await _snap("07_gown")
	# 돋보기: 렌즈 안은 신체 그림
	w.mag.place_lens_at(st.position + st.size * Vector2(0.52, 0.42))
	await _wait(0.3)
	await _snap("08_lens_body")
	st._zoom_to(2.2, st.size * Vector2(0.5, 0.42))
	await _wait(0.6)
	await _snap("08b_lens_zoomed")
	st._zoom_to(1.0, st.size * 0.5)
	w.mag.dock()
	await _wait(0.6)
	# 액세서리 떼기: 있던 쪽으로 커지며 사라짐
	for i in p["items"].size():
		if p["items"][i]["id"] in ["watch", "necklace"]:
			w._on_touched("item", i)
	await _wait(0.3)
	await _snap("09a_remove_fly")
	await _wait(0.4)
	await _snap("09b_remove_fly")
	await _wait(0.6)
	# 물건 뺌 알림과 환자 말풍선이 같이 나와도 겹치지 않아야 함 (알림은 상단 바)
	for i in p["items"].size():
		if not p["items"][i]["removed"] and p["items"][i].get("action", "remove") == "remove":
			w._on_touched("item", i)
			break
	st.say(DB.line_for("item", p), 1.6)
	await _wait(0.25)
	await _snap("09c_toast_and_bubble")
	var tr := Rect2()
	for c in w.toasts.get_children():
		tr = c.get_global_rect()
	print("INPUT toast clear of bubble: ", w.toasts.get_child_count() <= 1 and tr.size.x > 0 and not tr.intersects(st.bubble.get_global_rect()) and tr.end.y <= 52.0)
	await _wait(1.8)
	# 안경 치트
	Game.profile["glasses"] = true
	w.desk_glasses.visible = true
	await _wait(0.3)
	await _snap("10_glasses_on_desk")
	# 책상 위 안경을 눌러서 씀
	await _tap(w.desk_glasses.position + w.desk_glasses.size * 0.5)
	await _wait(0.15)
	await _snap("10_glasses_lifting")
	print("INPUT desk glasses wear: ", w.glasses_on)
	await _wait(0.7)
	await _snap("10_glasses")
	await _wait(0.45)
	await _snap("10a_glasses_frame2")
	# 아직 일상복인 환자: 사람 윤곽 전체가 빛남
	var gp := _shot_patient(4243, 11, [["watch", "wrist_l"], ["earring", "ear_r"], ["necklace", "neck"]], "knee")
	w.p = gp
	st.set_patient(gp)
	w.board.set_patient(gp, DB.stage_of(11))
	await _wait(1.2)
	await _snap("10b_glasses_street")
	w.p = p
	st.set_patient(p)
	w.board.set_patient(p, DB.stage_of(9))
	w._toggle_glasses()
	# 글씨 크기 3단계
	var keep := int(Game.profile.get("font_size", 1))
	for i in 3:
		Game.profile["font_size"] = i
		w.board.apply_font()
		await _wait(0.2)
		await _snap("11_font_%d" % i)
	Game.profile["font_size"] = keep
	w.board.apply_font()
	w._set_paused(true)
	await _wait(0.2)
	await _snap("11d_pause_menu")
	w._set_paused(false)
	# 촬영: 금속 하나를 놓침 (그 부위에 구멍)
	for it in p["items"]:
		it["removed"] = it["id"] != "ring"
	st._compose()
	await _scan_shots(w, "12_hole", [0.5, 1.2, 2.6, 4.2, 5.2, 6.4, 7.6])
	# 촬영: 깨끗이 준비 (머리 검사 = 머리만 기계 안)
	p = _shot_patient(4243, 9, [], "head")
	p["changed"] = true
	w.p = p
	st.set_patient(p)
	w.board.set_patient(p, DB.stage_of(9))
	await _wait(0.3)
	await _scan_shots(w, "13_ok_head", [1.2, 3.0, 5.5])
	# 촬영: 다리 검사 = 몸이 다 들어감
	p = _shot_patient(4244, 9, [], "foot")
	p["changed"] = true
	w.p = p
	st.set_patient(p)
	await _wait(0.3)
	await _scan_shots(w, "14_ok_foot", [3.5, 6.2])
	# 촬영: 일상복 그대로 = 전체 박살
	p = _shot_patient(4245, 9, [["watch", "wrist_l"]], "belly")
	w.p = p
	st.set_patient(p)
	await _wait(0.3)
	await _scan_shots(w, "15_whole", [1.2, 2.6, 3.0, 3.4, 4.2, 5.6])
	# 화상과 폭발
	p = _shot_patient(4246, 9, [["tattoo_arm", "forearm_r"], ["smartwatch", "wrist_l"]], "chest")
	p["changed"] = true
	w.p = p
	st.set_patient(p)
	await _wait(0.3)
	await _scan_shots(w, "16_burn_explode", [3.4, 4.2, 5.4])
	w._set_dim(false)
	# 틀니: 50대 이상, 입이 꾸물거림
	p = _shot_patient(4247, 9, [])
	p["age"] = 67
	p["changed"] = true
	p["items"].append({"kind": "item", "id": "denture", "name": "틀니", "anchor": "lip", "layer": "outer", "destroy": "projectile", "action": "remove", "removed": false, "hidden": true})
	w.p = p
	w.busy = false
	st.set_patient(p)
	st._zoom_to(3.4, st.size * Vector2(0.5, 0.17))
	await _wait(0.7)
	Engine.time_scale = 0.05
	st.wiggle_t = 0.0
	for a in [[0.04, "17a_denture_wiggle"], [0.10, "17b_denture_wiggle"]]:
		while st.wiggle_t < a[0]:
			await get_tree().process_frame
		await _snap(a[1])
	Engine.time_scale = 1.0
	w._on_touched("item", 0)
	await _wait(0.25)
	await _snap("17c_denture_pop")
	await _wait(1.0)
	# 캐릭터 전원: 일상복·검사복 모습과 차트
	await _shots_cast(w)
	# 새 문신 4종 (2026-12-10): 캐릭터마다 검사복 위로 보이는 것은 바로 누르고, 검사복 속은 돋보기로
	var tat_items := [["tattoo_tribal", "arm_upper_r"], ["tattoo_swallow", "chest"], ["tattoo_snake", "calf_l"], ["tattoo_rose", "neck_side_r"]]
	var tat_ok := true
	for tag in _shot_cast():
		var cs_t := CharLib.get_set(str(tag))
		if int(cs_t.get("age", 30)) < 19:
			continue      # 문신은 19세부터라 어린이에게는 나오지 않음
		p = _shot_patient(5002, 9, tat_items, "knee", tag)
		var tat_room := 0     # 그림에 자리가 있는 문신 수 (자리 없는 곳은 도구가 비워 둠)
		for ti2 in tat_items:
			if CharLib.has_acc(cs_t, ti2[0], ti2[1]):
				tat_room += 1
		if p["items"].size() != tat_room or tat_room < 2:
			print("문신이 다 안 붙음 ", tag, " ", p["items"].size(), "/", tat_room)
			tat_ok = false
		p["changed"] = true
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(9))
		await _wait(0.4)
		var sw_acc = CharLib.acc(st.cs, "tattoo_swallow", "chest")
		if sw_acc:
			var r2: Rect2 = st._item_screen_rect(sw_acc["front"], "front")
			w.mag.place_lens_at(st.position + r2.get_center())
		await _wait(0.3)
		await _snap("25_tattoo_%s_front" % str(tag).substr(0, 2))
		# 장미(목, 검사복 밖)는 찬 물수건을 끌어다 놓음 (2026-12-19: 손으로 누르면 안내만)
		var ri := -1
		for i in p["items"].size():
			if p["items"][i]["id"] == "tattoo_rose":
				ri = i
		var rose_acc = CharLib.acc(st.cs, "tattoo_rose", "neck_side_r")
		if ri >= 0 and rose_acc:
			w.mag.dock()
			await _wait(0.2)
			var rr: Rect2 = st._item_screen_rect(rose_acc["front"], "front")
			w._on_towel_drop(st.position + rr.get_center())
			await _wait(0.4)
			if not p["items"][ri]["removed"] or not p["items"][ri].get("cooled", false):
				print("장미 문신이 안 눌림 ", tag)
				tat_ok = false
		st.rotate_step(1)
		await _wait(0.9)
		var sn_acc = CharLib.acc(st.cs, "tattoo_snake", "calf_l")
		if sn_acc and sn_acc.has("back"):
			var r3: Rect2 = st._item_screen_rect(sn_acc["back"], "back")
			w.mag.place_lens_at(st.position + r3.get_center())
		await _wait(0.3)
		await _snap("25_tattoo_%s_back" % str(tag).substr(0, 2))
		w.mag.dock()
		st.rotate_step(-1)
		await _wait(0.9)
	print("INPUT tattoos: ", tat_ok)
	# 초커·안경 3종·진주 헤어핀 (2026-12-10): 캐릭터마다 붙고, 눌러서 빠지는지
	var acc_ok := true
	var styles := ["glasses_round", "glasses_horn", "glasses_aviator"]
	var ti := 0
	for tag in _shot_cast():
		var cs_a := CharLib.get_set(str(tag))
		var want := [[styles[ti % 3], "face"], ["pearlpin", "hair_side_r"]]
		if int(cs_a.get("age", 30)) >= 13:
			want.append(["choker", "neck"])
		ti += 1
		p = _shot_patient(5003, 9, want, "knee", tag)
		if p["items"].size() != want.size():
			print("새 액세서리가 다 안 붙음 ", tag, " ", p["items"].size(), "/", want.size())
			acc_ok = false
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(9))
		await _wait(0.4)
		await _snap("26_acc_%s" % str(tag).substr(0, 2))
		# 옷(스카프·목도리 등)에 가린 초커도 있으니 검사복으로 갈아입힌 뒤 누름
		p["changed"] = true
		st._compose()
		await _wait(0.3)
		for i in p["items"].size():
			var it: Dictionary = p["items"][i]
			var ac = CharLib.acc(st.cs, str(it["id"]), str(it["anchor"]))
			if not ac or not ac.has("front"):
				continue
			var ra: Rect2 = st._item_screen_rect(ac["front"], "front")
			var at_a := ra.get_center()
			if str(it["id"]).begins_with("glasses"):
				# 두 알 사이(코)가 아니라 오른쪽 눈 앞 알 한가운데를 누름 (유리도 눌림)
				at_a = st._world_to_screen(st._px_to_local("front", CharLib.landmark(st.cs, "front", "eye_r")))
			await _tap(st.position + at_a)
			await _wait(0.35)
			if not it["removed"]:
				print("눌러도 안 빠짐 ", tag, " ", it["id"])
				acc_ok = false
	print("INPUT choker glasses pin: ", acc_ok)
	# 의수 (2026-12-10): 한쪽 팔 없는 캐릭터. 일상복·검사복에서 보이고, 누르면 빠짐
	var pro_ok := false
	var ptag := CharLib.tag_of("37")
	if ptag != "" and CharLib.has_acc(CharLib.get_set(ptag), "prosthesis", "arm_stump"):
		p = _shot_patient(5004, 9, [["prosthesis", "arm_stump"]], "knee", ptag)
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(9))
		await _wait(0.5)
		await _snap("29a_prosthesis_street")
		p["changed"] = true
		st._compose()
		await _wait(0.3)
		await _snap("29b_prosthesis_gown")
		var pac = CharLib.acc(st.cs, "prosthesis", "arm_stump")
		var pr: Rect2 = st._item_screen_rect(pac["front"], "front")
		await _tap(st.position + pr.get_center() + Vector2(0, pr.size.y * 0.15))
		await _wait(0.4)
		pro_ok = p["items"].size() == 1 and p["items"][0]["removed"]
		await _snap("29c_prosthesis_removed")
	print("INPUT prosthesis: ", pro_ok)
	# 지팡이 (2026-12-10): 86번. 지팡이를 누르면 치워지고 지팡이 없는 그림 세트로 바뀜
	var cane_ok := false
	var ctag := CharLib.tag_of("86")
	if ctag != "" and CharLib.has_acc(CharLib.get_set(ctag), "cane", "cane"):
		p = _shot_patient(5005, 27, [["cane", "cane"], ["earring", "ear_l"], ["watch", "wrist_l"]], "knee", ctag)
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(27))
		await _wait(0.5)
		await _snap("29d_cane_street")
		var cac = CharLib.acc(st.cs, "cane", "cane")
		var cr: Rect2 = st._item_screen_rect(cac["front"], "front")
		var before: String = str(st.cs["tag"])
		await _tap(st.position + cr.get_center() + Vector2(0, cr.size.y * 0.2))
		await _wait(0.5)
		cane_ok = p["items"][0]["removed"] and str(st.cs["tag"]) != before and p.get("cane_off", false)
		await _snap("29e_cane_removed")
		p["changed"] = true
		st._compose()
		st._swap_cores()
		await _wait(0.3)
		await _snap("29f_cane_free_gown")
	# 지팡이를 든 날과 안 든 날이 섞여 나오는지, 지팡이와 같이 나오는 물건은 두 벌 모두 맞는 자리인지
	var with_cane := 0
	var n86 := 0
	if ctag != "":
		var base := CharLib.get_set(ctag)
		var okset := {}
		for k in base.get("cane_ok", []):
			okset[k] = true
		for i in 120:
			var cp := PatientGen.make(9100 + i, 27, DB.stage_of(27), false, ctag)
			n86 += 1
			var has_cane := false
			for it in cp["items"]:
				if it["id"] == "cane":
					has_cane = true
			if has_cane:
				with_cane += 1
				for it in cp["items"]:
					if it.get("kind", "") == "item" and it["id"] != "cane" and not it.get("hidden", false) and not okset.has("%s:%s" % [it["id"], it["anchor"]]):
						print("지팡이와 안 맞는 물건 ", it["id"], ":", it["anchor"])
						cane_ok = false
			elif not cp.get("cane_off", false):
				print("지팡이 없는데 지팡이 그림 ", i)
				cane_ok = false
			else:
				var fs := CharLib.set_for(cp)
				for it in cp["items"]:
					if it.get("kind", "") == "item" and not it.get("hidden", false) and not CharLib.has_acc(fs, it["id"], it["anchor"]):
						print("지팡이 없는 그림에 없는 물건 ", it["id"])
						cane_ok = false
	print("INPUT cane: ", cane_ok, " (", with_cane, "/", n86, " with cane)")
	var collar_ok: bool = await _shots_collar(w)
	print("INPUT earrings and refit: ", await _shots_fit(w))
	var keep_mode_sp: String = Game.mode
	var keep_s_sp: Dictionary = Game.s
	Game.mode = "radio"            # 특수 캐릭터는 방사선사 모드 전용 (로봇 폭발 뒤에도 근무가 이어지는지 봄)
	Game.s = Game._blank()
	Game.start_day()
	print("INPUT special characters: ", await _shots_special(w))
	print("INPUT special characters 106-108: ", await _shots_special2(w))
	print("INPUT special characters 109-110: ", await _shots_special3(w))
	Game.mode = keep_mode_sp
	Game.s = keep_s_sp
	var with_collar := 0
	var n101 := 0
	var chip_scan := 0
	var ltag := CharLib.tag_of("101")
	if ltag != "":
		var lbase := CharLib.get_set(ltag)
		var lok := {}
		for k in lbase.get("collar_ok", []):
			lok[k] = true
		for i in 120:
			var cp := PatientGen.make(9300 + i, 27, DB.stage_of(27), false, ltag)
			n101 += 1
			# 마이크로칩: 깨끗한 환자만 빼고 언제나 콜 대상. 경추면 불가(이관), 다른 부위면 가능(촬영)
			if not cp.get("clean", false):
				var cv: Dictionary = cp["vendor"]
				var near: bool = str(cp["exam_anchor"]) in DB.MICROCHIP_NEAR
				if not cv["need"] or cp["cards"].size() != 1 or bool(cv["ok"]) == near or cp["refer"] == bool(cv["ok"]):
					print("마이크로칩 판정이 어긋남 ", i, " ", cp["exam"], " ", cv)
					collar_ok = false
				if cv["ok"]:
					chip_scan += 1
			var has_collar := false
			for it in cp["items"]:
				if it["id"] == "collar":
					has_collar = true
			if has_collar:
				with_collar += 1
				for it in cp["items"]:
					if it.get("kind", "") == "item" and it["id"] != "collar" and not it.get("hidden", false) and not lok.has("%s:%s" % [it["id"], it["anchor"]]):
						print("목걸이와 안 맞는 물건 ", it["id"], ":", it["anchor"])
						collar_ok = false
			elif not cp.get("collar_off", false):
				print("목걸이 없는데 목걸이 그림 ", i)
				collar_ok = false
			else:
				var lfs := CharLib.set_for(cp)
				for it in cp["items"]:
					if it.get("kind", "") == "item" and not it.get("hidden", false) and not CharLib.has_acc(lfs, it["id"], it["anchor"]):
						print("목걸이 없는 그림에 없는 물건 ", it["id"])
						collar_ok = false
	# 다른 캐릭터에는 마이크로칩이 나오지 않음
	for i in 300:
		var op := PatientGen.make(9500 + i, 27, DB.stage_of(27), false, "", 100)
		if str(op["char"]) != ltag:
			for h in op["history"]:
				if str(h).find("마이크로칩") >= 0:
					print("다른 캐릭터에 마이크로칩 ", op["char"])
					collar_ok = false
	print("INPUT collar: ", collar_ok, " (", with_collar, "/", n101, " with collar, chip scan ok ", chip_scan, ")")
	# 가장 큰 체형과 가장 작은 체형이 기계에 들어가는 모습
	for tag in CharLib.tags():
		if not (str(tag).begins_with("61") or str(tag).begins_with("14")):
			continue
		p = _shot_patient(5001, 9, [], "belly", tag)
		p["changed"] = true
		w.p = p
		st.set_patient(p)
		await _wait(0.3)
		await _scan_shots(w, "22_scan_%s" % str(tag).substr(0, 2), [1.4, 3.2, 5.0])
	w._set_dim(false)
	# 장비회사 콜: 버튼 세 개, 통화 결과
	Game.s["day"] = 11
	var vseed := 0
	for i in 4000:
		var cand := PatientGen.make(7000 + i, 11, DB.stage_of(11))
		if cand["vendor"]["need"] and cand["vendor"]["ok"]:
			vseed = 7000 + i
			break
	p = PatientGen.make(vseed, 11, DB.stage_of(11))
	Game.s["day"] = 11
	p["changed"] = true
	for it in p["items"]:
		it["removed"] = true
	w.p = p
	w.running = true
	w.paused = false
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, DB.stage_of(11))
	w.board.tab = "card"
	w.board.refresh()
	await _wait(0.4)
	await _snap("23a_vendor_buttons")
	w._on_vendor()
	await _wait(0.9)
	var phone_up: bool = w.phone.visible and w.phone.position.y < 720.0 - w.phone.size.y * 0.5
	await _snap("23c_vendor_calling")
	await _wait(DB.VENDOR_CALL_SEC - 0.4)
	print("INPUT vendor call: called=", p["vendor"]["called"], " ok=", p["vendor"]["ok"], " btn=", w.board.vendor_btn.text)
	var bub_near: bool = w.phone_bubble.visible and w.phone_bubble.get_global_rect().end.y <= w.phone.position.y and absf(w.phone_bubble.get_global_rect().get_center().x - (w.phone.position.x + w.phone.size.x * 0.5)) < 200.0
	await _snap("23b_vendor_answer")
	await _wait(5.2)
	print("INPUT vendor phone: up_while_calling=", phone_up, " bubble_by_phone=", bub_near, " gone_after=", not w.phone.visible and not w.phone_bubble.visible)
	# 안경: 콜 "촬영 가능" 뒤엔 촬영 버튼 테두리가 흐름
	w.board.set_glasses(true)
	await _wait(0.3)
	var sb: StyleBoxFlat = w.board.scan_btn.get_theme_stylebox("normal")
	var scan_glow: bool = sb.border_width_left >= 4 and w.board.scan_btn in w.board.glow_btns
	await _snap("23d_glasses_scan_glow")
	w.board.set_glasses(false)
	await _wait(0.1)
	var sb2: StyleBoxFlat = w.board.scan_btn.get_theme_stylebox("normal")
	print("INPUT glasses scan glow: ", scan_glow and sb2.border_width_left < 4 and w.board.glow_btns.is_empty())
	# 1일차: 버튼 세 개, 이관과 장비회사 콜은 어둡게 잠겨 있고 눌러도 반응 없음
	Game.s["day"] = 1
	var p1 := _shot_patient(4260, 1, [["watch", "wrist_l"], ["necklace", "neck"]], "knee")
	w.p = p1
	w.busy = false
	st.set_patient(p1)
	w.board.set_patient(p1, DB.stage_of(1))
	var pats0: int = int(Game.s["patients_total"])
	w._on_refer()
	w._on_vendor()
	await _wait(0.5)
	print("INPUT locked buttons day 1: refer_dark=", w.board.refer_btn.disabled, " vendor_dark=", w.board.vendor_btn.disabled,
		" ignored=", not w.busy and w.board.vendor_btn.text == "장비회사 콜" and int(Game.s["patients_total"]) == pats0 and int(Game.s["unneeded"]) == 0)
	await _snap("24a_day1_buttons")
	Game.s["day"] = 9
	w.board.set_patient(p1, DB.stage_of(9))
	await _wait(0.3)
	await _snap("24b_day7_buttons")
	w.p = p
	st.set_patient(p)
	w.running = false
	Game.s["day"] = 9
	w.board.set_patient(p, DB.stage_of(9))
	# 이상한 캐릭터
	var wp := PatientGen.make(99, 12, DB.stage_of(12), true)
	w.p = wp
	st.set_patient(wp)
	w.board.set_patient(wp, DB.stage_of(12))
	await _wait(0.6)
	await _snap("18_weird")
	# 이상한 캐릭터 실제 입장: 사용자 그림(후드), 촬영 잠김, 두 번 눌러 환복하면 붉게 반짝 + 거부, 옷은 그대로
	var keep_run: bool = w.running
	Game.s["weird_at"] = int(Game.s["patient_index"])
	Game.s["weird_seen"] = false
	w.time_left = maxf(w.time_left, 120.0)
	w.running = true
	w.paused = false
	w.busy = false
	for c in w.toasts.get_children():
		c.queue_free()
	w._next()
	await _wait(0.45)
	await _snap("28_walk_in")
	var g2 := 0
	while w.busy and g2 < 80:
		g2 += 1
		await _wait(0.1)
	var wp2: Dictionary = w.p
	await _wait(1.0)      # 첫 그림 불러오기로 프레임이 튀면 더블클릭 간격이 넘어가므로 잠깐 기다림
	var chest: Vector2 = st.position + st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest"))
	await _tap(chest)
	await _wait(0.12)
	await _tap(chest)
	await _wait(0.25)
	var red_on: bool = float(st.refuse_t) >= 0.0
	await _snap("27_weird_refuse")
	await _wait(1.4)
	await _tap(chest)
	await _wait(0.12)
	await _tap(chest)
	await _wait(0.2)
	var red_again: bool = float(st.refuse_t) >= 0.0
	await _snap("27b_weird_refuse_again")
	print("INPUT weird refuse: art=", str(st.cs.get("tag", "")) == CharLib.WEIRD_TAG, " weird=", wp2.get("weird", false),
		" scan_locked=", w.board.scan_btn.disabled, " refer_open=", not w.board.refer_btn.disabled,
		" red=", red_on and red_again," (", red_on, "/", red_again, ")", " still_street=", not wp2.get("changed", false) and st.outfit() == "street")
	w.board.set_glasses(true)
	await _wait(0.3)
	var rb: StyleBoxFlat = w.board.refer_btn.get_theme_stylebox("normal")
	print("INPUT glasses weird refer glow: ", rb.border_width_left >= 4 and w.board.refer_btn in w.board.glow_btns)
	await _snap("27c_weird_glasses")
	w.board.set_glasses(false)
	await _wait(1.5)
	w.running = keep_run
	# 촬영 뒤 다음 환자: 화면이 기본 배율로 돌아오고 확대가 먹어야 함. 뒤돌아 있어도 정면으로 눕는지도 확인
	p = _shot_patient(4250, 9, [], "knee")
	p["changed"] = true
	w.p = p
	st.set_patient(p)
	w.board.set_patient(p, DB.stage_of(9))
	w.stage.scan_finished.connect(w._on_scan_done)
	Game.s["in_patient"] = true
	w.running = true
	w.paused = false
	w.busy = false
	w.time_left = 200.0
	st.rotate_step(1)
	await _wait(0.5)
	var was_back: bool = st.facing == "back"
	w._on_scan()
	await _wait(0.8)
	print("INPUT scan lies face-up: ", was_back and st.facing == "front", "  (was_back=", was_back, " facing=", st.facing, ")")
	await _snap("18b_scan_from_back")
	Engine.time_scale = 3.0
	var guard := 0.0
	while st.scan.active and guard < 40.0:
		await get_tree().process_frame
		guard += get_process_delta_time()
	Engine.time_scale = 1.0
	await _wait(2.2)
	print("INPUT next patient default view: ", st.shown and st.view_override == 0.0 and is_equal_approx(st.zoom, 1.0),
		"  (override=", st.view_override, " zoom=", st.zoom, " view=", snapped(st._cur_view_cm(), 0.1), ")")
	await _snap("18c_next_patient_default")
	w.busy = false
	st._zoom_to(0.4, st.size * 0.5)
	await _wait(0.3)
	var zmin: float = st.zoom
	st._zoom_to(99.0, st.size * Vector2(0.5, 0.2))
	await _wait(0.6)
	print("INPUT zoom limits: min=", zmin, " max=", st.zoom, "  ok=", is_equal_approx(zmin, 1.0) and is_equal_approx(st.zoom, st.ZOOM_MAX) and is_equal_approx(st.ZOOM_MAX, 3.75))
	await _snap("18d_zoom_max")
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.4)
	# 운영자 모드: 하루 스킵 버튼 → 바로 근무 종료
	var skipped := [false]
	w.day_over.connect(func(): skipped[0] = true)
	w.running = true
	w.busy = false
	_shot_clock = -1.0
	var keep_op: bool = Game.operator
	Game.operator = true            # 하루 스킵 버튼은 운영자 모드에서만 생김 (2026-12-14)
	w._operator_tools()
	Game.operator = keep_op
	if w.skip_btn:
		await _tap(w.skip_btn.global_position + w.skip_btn.size * 0.5)
		await _wait(0.9)
	print("INPUT day skip button: ", skipped[0], "  running=", w.running)
	# 급여명세서, 브리핑, 매뉴얼
	Game.s["log"] = [{"name": "서하윤", "kind": "destroyed", "missed": ["검사복 환복 안 함", "손목시계"], "delta": -18000}]
	Game.s["day_income"] = 54000
	Game.s["day_deduct"] = 18000
	Game.s["day"] = 9
	Game.s["charged_day"] = 0
	print("INPUT day skip marks no rent: ", int(Game.s.get("skip_day", 0)) > 0)
	Game.s["skip_day"] = 0
	Game.s["day"] = 9
	Game.s["total"] = 812000 + DB.rent(9)
	Game.s["discipline"] = 3
	Game._charge_day()
	_payslip()
	await _wait(0.5)
	await _snap("19_payslip")
	var could: bool = Game.can_bribe()
	var paid: bool = Game.bribe()
	_payslip(true)
	await _wait(0.3)
	print("INPUT bribe: ", could and paid and int(Game.s["discipline"]) == 2 and int(Game.s["total"]) == 812000 - DB.BRIBE_COST and Game.can_bribe() == not Game.bribe_limit_hit())
	await _snap("19b_payslip_bribed")
	# 방사선사 모드 일일 결산: 5일차 보수교육비, 내고 나서 0원 이하면 결과 화면으로
	var keep_s2: Dictionary = Game.s
	Game.mode = "radio"
	Game.s = Game._blank()
	Game.s["day"] = 5
	Game.s["day_income"] = 396000
	Game.s["day_deduct"] = 19800
	Game.s["total"] = 1650000
	Game._charge_day()
	_payslip()
	await _wait(0.4)
	await _snap("19c_radio_fee")
	Game.s = Game._blank()
	Game.s["day"] = 10
	Game.s["day_income"] = 198000
	Game.s["day_deduct"] = 39600
	Game.s["total"] = 420000
	Game._charge_day()
	_payslip(true)
	await _wait(0.4)
	print("INPUT radio fee broke: ", bool(Game.s["broke"]), " total=", Game.s["total"])
	await _snap("19d_radio_broke")
	Game.mode = "career"
	Game.s = keep_s2
	_briefing(1)
	await _wait(0.4)
	await _snap("20_briefing")
	# 시네마틱 컷 (사용자 그림)
	_story(DB.OPENING, "", true, func(): pass)
	await _wait(2.6)
	await _snap("30a_story_opening")
	_story(DB.ENDINGS["jail"]["cuts"], "엔딩 · " + DB.ENDINGS["jail"]["title"], true, func(): pass)
	await _wait(2.6)
	await _snap("30b_story_jail")
	# 크레딧 이스터에그: A/D 는 둘 다 같은 방향, 끌기는 각자
	_credits("promo")
	await _wait(0.6)
	await _snap("31a_credits")
	var kd := InputEventKey.new()
	kd.keycode = KEY_D
	kd.pressed = true
	Input.parse_input_event(kd)
	var ku := InputEventKey.new()
	ku.keycode = KEY_D
	ku.pressed = false
	Input.parse_input_event(ku)
	await _wait(0.18)
	await _snap("31b_credits_turning")
	await _wait(1.2)
	var both_back: bool = credit_dolls.size() == 2 and absf(credit_dolls[0].yaw - PI) < 0.05 and absf(credit_dolls[1].yaw - PI) < 0.05
	await _snap("31c_credits_back")
	# 첫 번째 사람만 끌어서 돌림
	var d0: Control = credit_dolls[0]
	var c0: Vector2 = d0.get_global_rect().get_center()
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = c0
	ev.global_position = c0
	Input.parse_input_event(ev)
	await _wait(0.05)
	for k in 6:
		var mv := InputEventMouseMotion.new()
		mv.position = c0 + Vector2(30.0 * (k + 1), 0)
		mv.global_position = mv.position
		mv.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(mv)
		await _wait(0.03)
	var up := ev.duplicate()
	up.pressed = false
	up.position = c0 + Vector2(180, 0)
	up.global_position = up.position
	Input.parse_input_event(up)
	await _wait(1.0)
	var solo: bool = absf(credit_dolls[0].yaw - TAU) < 0.05 and absf(credit_dolls[1].yaw - PI) < 0.05
	await _snap("31d_credits_drag_one")
	print("INPUT credits turn: ad_both=", both_back, " drag_one=", solo, " (", snappedf(credit_dolls[0].yaw, 0.01), "/", snappedf(credit_dolls[1].yaw, 0.01), ")")
	# 메인 화면: 크레딧 버튼, "출근 모드 처음부터" 는 이어하기 바로 아래 (2026-12-10 사용자)
	Game.save_career()
	_title()
	await _wait(0.5)
	await _snap("31e_title_buttons")
	_credits("")
	await _wait(0.6)
	await _snap("31f_credits_from_title")
	# 주말 자막 (2026-12-11, 2026-12-14 주 6일로): 토요일 결산 뒤 출근 → 일요일 한 줄 → 월요일 브리핑
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 13
	Game.s["total"] = 300000
	Game.s["discipline"] = 6
	Game.end_day()
	_payslip(true)
	await _wait(0.5)
	await _snap("32a_payslip_saturday")
	Game.on_clock_in()
	var off_days: Array = Game.s.get("weekend", []).duplicate()
	_weekend_then_begin()
	await _wait(1.0)
	await _snap("32b_weekend_sun")
	var key_ev := InputEventKey.new()
	key_ev.keycode = KEY_SPACE
	key_ev.pressed = true
	Input.parse_input_event(key_ev)
	await _wait(1.2)
	await _snap("32d_monday_briefing")
	print("INPUT weekend to monday: ", off_days == [14] and int(Game.s["day"]) == 15 and Game.s.get("weekend", [0]).is_empty())
	await _shots_polish()
	get_tree().quit()


## 다듬기 묶음 화면 (2026-12-11): 설정 · 도감 · 오답 노트 · 주말 요약 · 마지막 주 · 콤보 · 접수 마감
## 글이 많은 창만 찍음: 급여명세서(출근·방사선사·토요일) · 크레딧 · 랭킹 · 엔딩 기록 · 타이틀.
## SHOT_ONLY=text SHOT_LANG=de 처럼 언어마다 돌려 OVERLAP · OUT · OFFSCREEN 줄을 봄
func _shots_text() -> void:
	var keep_s: Dictionary = Game.s
	var keep_mode: String = Game.mode
	var keep_tut: bool = Game.tutorial
	Game.tutorial = true            # 켜 두면 저장 파일에 쓰지 않음
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["log"] = [{"name": "서하윤", "kind": "destroyed", "missed": ["검사복 환복 안 함", "손목시계"], "delta": -18000},
		{"name": "강도현", "kind": "unneeded", "missed": ["불필요 이관"], "delta": -9900}]
	Game.s["day_income"] = 54000
	Game.s["day_deduct"] = 27900
	Game.s["day"] = 9
	Game.s["total"] = 812000 + DB.rent(9)
	Game.s["discipline"] = 3
	Game._charge_day()
	_payslip()
	await _wait(0.5)
	await _snap("70a_text_payslip")
	Game.mode = "radio"
	Game.s = Game._blank()
	Game.s["day"] = 5
	Game.s["day_income"] = 396000
	Game.s["day_deduct"] = 19800
	Game.s["total"] = 1650000
	Game._charge_day()
	_payslip()
	await _wait(0.4)
	await _snap("70b_text_radio_fee")
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 13
	Game.s["total"] = 300000
	Game.s["discipline"] = 6
	Game._charge_day()
	_payslip(true)
	await _wait(0.4)
	await _snap("70c_text_payslip_saturday")
	_credits("promo")
	await _wait(0.5)
	await _snap("70d_text_credits_ending")
	_credits("")
	await _wait(0.5)
	await _snap("70e_text_credits")
	_ranking()
	await _wait(0.5)
	await _snap("70f_text_ranking")
	_album()
	await _wait(0.5)
	await _snap("70g_text_endings")
	_briefing(16)
	await _wait(0.4)
	await _snap("70h_text_briefing16")
	Game.s = keep_s
	Game.mode = keep_mode
	Game.tutorial = keep_tut
	_title()
	await _wait(0.5)
	await _snap("70i_text_title")


func _shots_polish() -> void:
	var keep_pf: Dictionary = Game.profile.duplicate(true)
	var tags: Array = CharLib.tags().duplicate()
	tags.sort()
	# 도감: 일부만 모은 상태
	var dc := {}
	for i in tags.size():
		if i < 31 and i % 4 != 3:
			dc[tags[i]] = 1 + (i * 7) % 5
	dc[tags[95]] = 2
	Game.profile["dex_chars"] = dc
	var di := {}
	var all_items: Array = DB.dex_items()
	for i in all_items.size():
		if i % 3 != 1:
			di[all_items[i][0]] = 1 + (i * 5) % 9
	Game.profile["dex_items"] = di
	_dex(0, 0)
	await _wait(0.6)
	await _snap("34a_dex_patients")
	_dex(0, _dex_last_page())
	await _wait(0.6)
	await _snap("34b_dex_last_page")
	_dex(1, 0)
	await _wait(0.4)
	await _snap("34c_dex_items")
	# 전부 모으면 칭호
	for t in tags:
		dc[t] = 3
	dc[CharLib.WEIRD_TAG] = 1
	for ex_tag in DB.EXCEPTION_PEOPLE:
		dc[ex_tag] = 1
	for it in all_items:
		di[it[0]] = 4
	_dex(0, _dex_last_page())
	await _wait(0.6)
	await _snap("34d_dex_complete")
	_title()
	await _wait(0.5)
	await _snap("33a_title_badge")
	print("INPUT title music: ", Sfx.music_name == "first")
	_open_settings(cur)
	await _wait(0.4)
	await _snap("33b_settings_sound")
	var sp: Control = cur.get_child(cur.get_child_count() - 1)
	sp._show_tab(2)
	await _wait(0.3)
	await _snap("33c_settings_keys")
	# 음소거·볼륨이 버스에 적용되는지
	Game.profile["mute"] = true
	Game.profile["vol_bgm"] = 0.5
	Sfx.apply_volumes()
	var mi := AudioServer.get_bus_index("Music")
	print("INPUT mute and bgm volume: ", AudioServer.is_bus_mute(0) and absf(AudioServer.get_bus_volume_db(mi) - linear_to_db(0.5)) < 0.01)
	Game.profile["mute"] = false
	Game.profile["vol_bgm"] = 0.7
	Sfx.apply_volumes()
	# 급여명세서: 콤보 보너스 줄 + 오답 노트 펼침
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 16
	Game.s["total"] = 1250000
	Game.s["day_income"] = 216000
	Game.s["day_deduct"] = 86400
	Game.s["day_bonus"] = 13500
	Game.s["day_combo_n"] = 2
	Game.s["penalties"] = 4
	Game.s["discipline"] = 2
	Game.s["log"] = [
		{"name": "강도현", "kind": "destroyed", "missed": ["니코틴 패치", "실핀"], "delta": -28800},
		{"name": "김순례", "kind": "destroyed", "missed": ["틀니"], "delta": -28800},
		{"name": "한지호", "kind": "unneeded", "missed": ["불필요 이관"], "delta": -17280},
		{"name": "서하윤", "kind": "ok", "missed": [], "touch": true, "delta": 14400},
		{"name": "오미란", "kind": "skip_check", "missed": ["장비회사 확인 누락"], "delta": -14400},
	]
	Game._charge_day()
	_payslip(true)
	await _wait(0.5)
	await _snap("35a_payslip_combo")
	var rows: Array = cur.find_children("", "Button", true, false).filter(func(b): return (b as Button).flat)
	if rows.size() >= 2:
		await _tap((rows[0] as Button).global_position + Vector2(60, 12))
		await _wait(0.3)
		await _tap((rows[1] as Button).global_position + Vector2(60, 12))
		await _wait(0.4)
	var open_notes := cur.find_children("", "Label", true, false).filter(func(l): return (l as Label).visible and "FDA 2009" in (l as Label).text).size()
	print("INPUT payslip note opens: ", rows.size() == 5 and open_notes == 1)
	await _snap("35b_payslip_notes")
	# 주말 자막 + 이번 주 요약 (12일차 금요일 → 13·14일차 주말)
	Game.s["day"] = 12
	Game.s["week_n"] = 62
	Game.s["week_miss"] = 3
	Game.on_clock_in()
	_weekend_then_begin()
	await _wait(1.6)
	await _snap("35c_weekend_summary")
	print("INPUT weekend summary: ", int(Game.s["week_sum"]["n"]) == 62 and int(Game.s["week_sum"]["miss"]) == 3 and int(Game.s["week_n"]) == 0)
	# 원장 등장 (25일차 = 근무일 D19): 긴장된 곡 + 원장 한마디
	Game.s = Game._blank()
	Game.s["day"] = 25
	Game.s["total"] = 3200000
	var w: Control = WorkScreen.new()
	_show(w)
	w.begin(true)
	await _wait(1.75)
	await _snap("36a0_director_walking_in")
	await _wait(1.0)
	print("INPUT final week music and director: ", Sfx.music_name == "rush" and w.boss_bubble.visible and w.boss.visible and w.boss.texture == w.BOSS_FRONT)
	await _snap("36a_final_week_director")
	await _wait(2.65)
	await _snap("36a2_director_leaving")
	await _wait(0.8)
	print("INPUT director gone: ", not w.boss.visible and not w.boss_bubble.visible)
	w._combo_toast({"bonus": 9900, "combo": 5})
	await _wait(1.3)
	await _snap("36b_combo_toast")
	w._set_paused(true)
	await _wait(0.3)
	await _snap("36c_pause_menu")
	w._open_settings()
	await _wait(0.3)
	await _snap("36d_pause_settings")
	w.settings_layer.closed.emit()
	w._set_paused(false)
	# 접수 마감: 그날 등장 인원의 2배를 받으면 다음 환자 대신 근무 종료
	Game.s["day_patients"] = Game.day_cap()
	Game.s["in_patient"] = false
	w.p = {}
	w._next()
	await _wait(0.5)
	print("INPUT day cap ends the day: ", not w.running and Game.day_cap() == DB.DAY_CAP_MULT * DB.cast_size(int(Game.s["day"]), false))
	await _snap("36e_day_cap")
	await _wait(1.5)
	await _shots_junk()
	await _shots_note()
	Sfx.music("")
	Game.profile = keep_pf
	Game.save_profile()
	Sfx.apply_volumes()


## 보드판 포스트잇 (2026-12-14): 15~18일. 출근 때 붙어 있거나 촬영 뒤에 붙고, 이관 뒤에는 안 붙음. 눌러 떼면 사라짐
## 찬 물수건 (2026-12-19 사용자): 문신은 손으로 누르면 안내만, 물수건을 끌어다 놓으면 닦여서 그대로 남고 반짝임.
## 검사복 속 문신은 돋보기를 대 둔 채 렌즈 안에. 도구는 필요한 날부터만, 안경은 늘 맨 아래(전화기 바로 위).
func _shots_towel() -> bool:
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	var keep_tut: bool = Game.tutorial
	Game.tutorial = true            # 켜 두면 저장 파일에 쓰지 않음
	Game.mode = "career"
	Game.s = Game._blank()
	var w: Control = WorkScreen.new()
	_show(w)
	# 1) 날짜별 도구: 1일차부터 돋보기 (2026-12-21 사용자) / 3일차 + 물수건 / 9일차 + 모니터 (위에서부터 돋보기 → 물수건 → 모니터, 2026-12-23)
	var vis := {}
	for d in [1, 2, 3, 9]:
		Game.s["day"] = d
		w.begin(true)
		await _wait(0.3)
		vis[d] = [w.mag.visible, w.towel.visible, w.xmon.visible]
		if d == 1:
			await _snap("70a_tools_day1")
	var days_ok: bool = vis[1] == [true, false, false] and vis[2] == [true, false, false] and vis[3] == [true, true, false] and vis[9] == [true, true, true]
	var order_ok: bool = w.towel.position.y + w.towel.size.y <= w.xmon.position.y and w.mag.position.y + w.mag.size.y <= w.towel.position.y
	var dents_ok: bool = w.dents.marks.size() == 3
	# 안경: 늘 맨 아래, 전화기가 올라오는 자리 바로 위
	await _snap("70b0_tools_day9")
	var gap_free: float = w.xmon.position.y - (w.towel.position.y + w.towel.size.y)
	w.desk_glasses.visible = true
	w._layout_tools()            # 안경이 있으면 그 위까지만 (안경은 begin 전에 정해짐)
	var gap_glasses: float = w.xmon.position.y - (w.towel.position.y + w.towel.size.y)
	order_ok = order_ok and gap_free >= w.TOOL_GAP_MIN and gap_glasses >= w.TOOL_GAP_MIN
	print("  tools gap: %.0f (안경 없음) / %.0f (안경 있음)" % [gap_free, gap_glasses])
	var phone_top: float = w._phone_pos(true).y
	var g_bottom: float = w.desk_glasses.position.y + w.desk_glasses.size.y
	var glasses_ok: bool = g_bottom <= phone_top and g_bottom >= phone_top - 16.0 and w.xmon.position.y + w.xmon.size.y <= w.desk_glasses.position.y
	await _snap("70b_tools_day9_glasses")
	w._phone_up()
	await _wait(0.6)
	await _snap("70c_tools_phone_up")
	var g_rect: Rect2 = w.desk_glasses.get_global_rect()
	glasses_ok = glasses_ok and not g_rect.intersects(w.phone.get_global_rect())
	w._phone_down()
	await _wait(0.4)
	w.desk_glasses.visible = false
	# 2) 3일차 환자: 팔 문신(겉) + 가슴 제비 문신(검사복 속)
	Game.s["day"] = 3
	w.begin(true)
	await _wait(0.3)
	var st = w.stage
	var p := {}
	for tag in _shot_cast():
		var cs_t := CharLib.get_set(str(tag))
		if int(cs_t.get("age", 30)) >= 19 and CharLib.has_acc(cs_t, "tattoo_rose", "neck_side_r") and CharLib.has_acc(cs_t, "tattoo_swallow", "chest"):
			p = _shot_patient(5003, 3, [["tattoo_rose", "neck_side_r"], ["tattoo_swallow", "chest"]], "knee", tag)
			break
	if p.is_empty():
		print("물수건 점검: 문신 두 개가 다 붙는 캐릭터가 없음")
		return false
	p["changed"] = true
	w.p = p
	w.busy = false
	Game.s["in_patient"] = true
	st.set_patient(p)
	w.board.set_patient(p, DB.stage_of(3))
	await _wait(0.6)
	var arm: Rect2 = st._item_screen_rect(CharLib.acc(st.cs, "tattoo_rose", "neck_side_r")["front"], "front")
	var arm_at: Vector2 = st.position + arm.get_center()
	# 손으로 누르면: 패널티 없이 안내만
	var pen0 := int(Game.s["penalties"])
	await _tap(arm_at)
	await _wait(0.5)
	await _snap("70d_tattoo_tap_hint")
	var tap_ok: bool = not p["items"][0]["removed"] and int(Game.s["penalties"]) == pen0
	# 물수건을 끌어다 문신 위에
	var from: Vector2 = w.towel.get_global_rect().get_center()
	await _drag(from, arm_at)
	await _wait(0.5)
	var cool_ok: bool = p["items"][0]["removed"] and p["items"][0].get("cooled", false) and w.towel.position == w.towel.dock_pos
	# 닦은 문신은 그림에 그대로 남음 (반짝이는 그림으로 판정 칸에 있음) + 다시 눌러도 잘못된 터치가 아님
	var still := false
	for h in st.hits["front_show"]:
		if int(h["index"]) == 0 and h.get("cooled", false):
			still = true
	await _tap(arm_at)
	await _wait(0.3)
	var retap_ok: bool = int(Game.s["penalties"]) == pen0
	st._zoom_to(2.6, arm_at - st.position)
	await _wait(1.0)
	arm = st._item_screen_rect(CharLib.acc(st.cs, "tattoo_rose", "neck_side_r")["front"], "front")
	await _snap("70e_tattoo_glossy_zoom")
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(1.0)
	# 검사복 속(가슴): 렌즈 없이 놓으면 아무 일 없음 → 돋보기를 대 둔 채 렌즈 안에 놓으면 닦임
	var chest: Rect2 = st._item_screen_rect(CharLib.acc(st.cs, "tattoo_swallow", "chest")["front"], "front")
	var chest_at: Vector2 = st.position + chest.get_center()
	await _drag(w.towel.get_global_rect().get_center(), chest_at)
	await _wait(0.4)
	var blind_ok: bool = not p["items"][1]["removed"]
	w.mag.place_lens_at(chest_at)
	await _wait(0.3)
	await _snap("70f_chest_lens_before")
	await _drag(w.towel.get_global_rect().get_center(), chest_at)
	await _wait(0.5)
	await _snap("70g_chest_lens_after")
	var lens_ok: bool = p["items"][1].get("cooled", false)
	w.mag.dock()
	print("  towel: days=%s order=%s dents=%s glasses=%s tap=%s cool=%s still=%s retap=%s blind=%s lens=%s" % [days_ok, order_ok, dents_ok, glasses_ok, tap_ok, cool_ok, still, retap_ok, blind_ok, lens_ok])
	w.queue_free()
	Game.mode = keep_mode
	Game.s = keep_s
	Game.tutorial = keep_tut
	return days_ok and order_ok and dents_ok and glasses_ok and tap_ok and cool_ok and still and retap_ok and blind_ok and lens_ok


## 딸려 오는 장비 · 원장 VIP · 갑질 쪽지 화면 (SHOT_ONLY=equip, 2026-12-20): 장비 3종의 철제·MRI용 모습, 눌러서 교체, 그대로 촬영(미사일), VIP 표, 붉은 쪽지
func _shots_equip() -> bool:
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	var keep_tut: bool = Game.tutorial
	var keep_gen := [PatientGen.equip_on, PatientGen.vip_on]
	Game.tutorial = true            # 켜 두면 저장 파일에 쓰지 않음
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = DB.EQUIP_DAY
	var w: Control = WorkScreen.new()
	_show(w)
	w.begin(true)
	w.tutorial = false
	await _wait(0.3)
	var st = w.stage
	var ok := true
	var k := 0
	for id in DB.EQUIP_IDS:
		k += 1
		PatientGen.equip_on = true
		var q := {}
		for i in 3000:
			var c := PatientGen.make(880000 + k * 5000 + i * 13, DB.EQUIP_DAY, DB.stage_of(DB.EQUIP_DAY))
			if PatientGen.equip_risk(c) and str(c["equip"]["id"]) == str(id) and not c["refer"] and not c.get("vip", false):
				q = c
				break
		if q.is_empty():
			print("장비 점검: 환자를 못 찾음 ", id)
			ok = false
			continue
		w.p = q
		w.busy = false
		Game.s["in_patient"] = true
		st.set_patient(q)
		w.board.set_patient(q, Game.stage())
		await _wait(0.7)
		await _snap("81%s_equip_%s_steel" % ["ace"[k - 1], id])
		# 몸에 가리지 않은 장비 자리를 찾아 누름
		var r: Rect2 = st.prop_screen_rect()
		var at := Vector2(-1, -1)
		for gy in 12:
			for gx in 12:
				var c2: Vector2 = r.position + r.size * Vector2((gx + 0.5) / 12.0, (gy + 0.5) / 12.0)
				if at.x < 0 and st.prop_hit(c2) and not st._opaque(st.facing + "_show", st._to_pixel(c2)):
					at = c2
		var pen0 := int(Game.s["penalties"])
		if at.x < 0:
			print("장비 점검: 누를 자리가 없음(몸에 다 가림) ", id)
			ok = false
			continue
		await _tap(st.global_position + at)
		await _wait(0.5)
		if not q["equip"]["swapped"] or PatientGen.equip_risk(q) or int(Game.s["penalties"]) != pen0:
			print("장비 점검: 눌러도 안 바뀜 ", id, " ", at)
			ok = false
		await _snap("81%s_equip_%s_mr" % ["bdf"[k - 1], id])
		# 다시 눌러도 아무 일 없음
		await _tap(st.global_position + at)
		await _wait(0.2)
		if int(Game.s["penalties"]) != pen0:
			ok = false
	# 철제 휠체어를 그대로 두고 촬영: 다른 건 다 치워도 장비가 날아들어 사고
	var qm := {}
	for i in 3000:
		var c := PatientGen.make(895000 + i * 17, DB.EQUIP_DAY, DB.stage_of(DB.EQUIP_DAY))
		if PatientGen.equip_risk(c) and str(c["equip"]["id"]) == "tank" and not c["refer"]:
			qm = c
			break
	PatientGen.reveal(qm)
	qm["changed"] = true
	for it in qm["items"]:
		it["removed"] = true
	w.p = qm
	w.busy = false
	st.set_patient(qm)
	w.board.set_patient(qm, Game.stage())
	await _wait(0.6)
	var d0 := int(Game.s["discipline"])
	w._on_scan()
	for f in 9:
		await _wait(0.75)
		await _snap("82%s_equip_missile" % "abcdefghi"[f])
	var waited := 0.0
	while w.busy and waited < 14.0:
		await _wait(0.3)
		waited += 0.3
	await _snap("82j_equip_missile_after")
	var boom: bool = int(Game.s["discipline"]) == d0 + 1 and str(Game.s["log"][-1]["missed"][0]) == str(DB.EQUIP["tank"]["why"])
	if not boom:
		print("장비 점검: 미사일 사고 기록 오류 ", Game.s["log"][-1])
		ok = false
	# 원장 등장일: VIP 환자 + 원장의 재촉, 붉은 쪽지
	Game.s["day"] = 25
	w.begin(true)
	w.tutorial = false
	await _wait(0.3)
	PatientGen.vip_on = true
	var qv := {}
	for i in 3000:
		var c := PatientGen.make(897000 + i * 19, 25, DB.stage_of(25))
		if c.get("vip", false) and c["refer"] and not c.has("equip"):
			qv = c
			break
	w.p = qv
	w.busy = false
	st.set_patient(qv)
	w.board.set_patient(qv, Game.stage())
	w.vip_l.visible = true
	w._boss_pass()
	await _wait(1.3)
	await _snap("83a_boss_vip")
	w.boss_note_times = [w.time_left + 5.0]
	w._boss_note_enter()
	await _wait(1.0)
	await _snap("83b_boss_note")
	var note_on: bool = w._notes_on() and w.boss_note_id != ""
	# 쪽지를 무시하고 제대로 이관: 원장이 투덜대기만 함
	var t0 := int(Game.s["total"])
	while w.busy:
		await _wait(0.2)
	w._on_refer()
	await _wait(1.0)
	await _snap("83c_boss_react")
	if not note_on or int(Game.s["total"]) <= t0:
		print("원장 점검: 쪽지·이관 오류 ", note_on, " ", Game.s["total"] - t0)
		ok = false
	w.queue_free()
	PatientGen.equip_on = keep_gen[0]
	PatientGen.vip_on = keep_gen[1]
	Game.tutorial = keep_tut
	Game.mode = keep_mode
	Game.s = keep_s
	return ok


func _shots_note() -> void:
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	Game.mode = "radio"            # 저장 파일을 건드리지 않도록 만든 뒤 출근 모드 값으로
	Game.s = Game._blank()
	Game.mode = "career"
	Game.s["day"] = 15
	var w: Control = WorkScreen.new()
	_show(w)
	seed(15)
	w.begin(true)
	if not w._notes_on():
		w._stick_notes(false)       # 출근 때 쪽지가 안 뽑힌 판이면 같은 모습으로 붙임
	await _wait(1.6)
	var on_n := _notes_count(w)
	var cols := {}
	for nt in w.notes:
		if nt.on:
			cols[nt.col.to_html()] = true
	var at_start: bool = on_n >= 2 and on_n <= 3 and cols.size() == on_n
	await _snap("47a_note_at_start")
	# 쪽지가 붙어 있어도 촬영·이관 버튼은 그대로 (보드판 아래라 가리지 않음)
	var btn_free := true
	for nt in w.notes:
		if nt.on and (nt.get_global_rect().intersects(w.board.scan_btn.get_global_rect()) or nt.get_global_rect().intersects(w.board.refer_btn.get_global_rect())):
			btn_free = false
	await _tap(_top_note(w).get_global_rect().get_center())
	await _wait(0.12)
	await _snap("47b_note_peeling")
	var one_less: bool = _notes_count(w) == on_n - 1
	for k in 4:
		if not w._notes_on():
			break
		await _tap(_top_note(w).get_global_rect().get_center())
		await _wait(0.1)
	await _wait(0.4)
	var peeled: bool = not w._notes_on() and one_less
	# 이관 뒤에는 붙지 않음 (붙을 때가 지났어도)
	w.note_times = [w.time_left + 30.0, w.time_left + 20.0]
	while w.busy:
		await _wait(0.2)
	w._on_refer()
	while w.busy:
		await _wait(0.2)
	var none_after_refer: bool = not w._notes_on() and w.note_times.size() == 2
	# 촬영을 마치고 돌아오면 붙음
	w._on_scan_done({"ok": true, "hits": []})
	var after_scan: bool = _notes_count(w) >= 2 and w.note_times.size() == 1
	await _wait(1.4)
	await _snap("47c_note_after_scan")
	# 붙어 있는 동안엔 또 붙지 않음
	while w.busy:
		await _wait(0.2)
	w._on_scan_done({"ok": true, "hits": []})
	var one_at_a_time: bool = w.note_times.size() == 1
	# 떼기는 돈·패널티·콤보를 바꾸지 않음
	await _wait(1.2)
	var before := [int(Game.s["day_income"]), int(Game.s["penalties"]), int(Game.s.get("combo", 0))]
	for k in 4:
		if not w._notes_on():
			break
		await _tap(_top_note(w).get_global_rect().get_center())
		await _wait(0.1)
	await _wait(0.5)
	var same: bool = before == [int(Game.s["day_income"]), int(Game.s["penalties"]), int(Game.s.get("combo", 0))]
	print("INPUT sticky note: ", at_start and btn_free and peeled and none_after_refer and after_scan and one_at_a_time and same and not w._notes_on(),
		"  (start=", at_start, " n=", on_n, " buttons=", btn_free, " peeled=", peeled, " refer=", none_after_refer, " scan=", after_scan,
		" one=", one_at_a_time, " same=", same, ")")
	# 방사선사 모드·다른 날에는 계획 자체가 없음
	Game.s["day"] = 19
	w._plan_notes(true)
	var d19: bool = w.note_times.is_empty() and not w.note_at_start
	print("INPUT sticky note only on note days: ", d19)
	w.running = false
	Sfx.music("")
	Game.mode = keep_mode
	Game.s = keep_s


func _notes_count(w: Control) -> int:
	var n := 0
	for nt in w.notes:
		if nt.on:
			n += 1
	return n


## 맨 위(나중에 붙은) 쪽지: 누르면 이게 먼저 떨어짐
func _top_note(w: Control) -> Control:
	var top: Control = null
	for nt in w.notes:
		if nt.on:
			top = nt
	return top


## 쓸데없는 전화 (2026-12-12): 출근 모드 22~24일. 폰이 울리면 촬영이 잠기고, 폰을 눌러 끊으면 풀림. 곽소년이면 문자가 옴.
func _shots_junk() -> void:
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	Game.mode = "radio"            # 저장 파일을 건드리지 않도록 만든 뒤 출근 모드 값으로
	Game.s = Game._blank()
	Game.mode = "career"
	Game.s["day"] = int(DB.JUNK_CALL_DAYS[0])      # 쓸데없는 전화가 오는 첫날 (16일차)
	var w: Control = WorkScreen.new()
	_show(w)
	w.begin(true)
	await _wait(1.2)
	var planned: int = w.junk_times.size()
	w.busy = false
	w.junk_times = [w.time_left + 1.0]
	await _wait(0.8)
	w.junk_caller = {"who": DB.JUNK_LOVER, "lover": true, "after": DB.JUNK_LOVER_TEXTS[1]}
	w._phone_say("전화: " + DB.JUNK_LOVER, UI.RED_D)
	var ringing: bool = w.junk_on and w.phone.visible and w.board.scan_btn.disabled
	w._on_scan()
	var blocked: bool = not w.stage.scan.active
	await _wait(3.4)
	await _snap("37a_junk_call_ringing")
	await _tap(w.phone.position + w.phone.size * 0.5)
	await _wait(0.5)
	var hung: bool = not w.junk_on and not w.board.scan_btn.disabled and w.phone_bubble.visible
	await _snap("37b_junk_call_lover_text")
	await _wait(3.6)
	print("INPUT junk call: ", planned >= 1 and planned <= 3 and ringing and blocked and hung and not w.phone.visible,
		"  (planned=", planned, " ringing=", ringing, " blocked=", blocked, " hung=", hung, ")")
	# 환복 버티기: 61번은 첫 환복 시도에 말풍선만, 두 번째에 갈아입음. 다른 캐릭터는 바로 갈아입음
	var shy_tag := CharLib.tag_of("61")
	var sp: Dictionary = PatientGen.make(5061, 31, 8, false, shy_tag)
	w.p = sp
	w.busy = false
	w.stage.set_patient(sp)
	w.board.set_patient(sp, 8)
	await _wait(0.4)
	w._on_touched("change", -1)
	await _wait(0.3)
	var held: bool = not sp.get("changed", false) and w.stage.bubble.visible
	await _snap("37c_shy_holds_out")
	w._on_touched("change", -1)
	await _wait(0.9)
	var other: Dictionary = PatientGen.make(5062, 31, 8, false, CharLib.tag_of("08"))
	print("INPUT shy change: ", sp.get("shy", false) and held and sp.get("changed", false) and not other.get("shy", false))
	await _snap("37d_shy_changed")
	w.running = false
	Sfx.music("")
	Game.mode = keep_mode
	Game.s = keep_s


## 타이틀 인트로 · 화면 전환 · 귀여운 버릇 (2026-12-13 사용자: 트레일러 연출을 게임에)
## 저장 없이 출근 (운영자용): 타이틀 버튼 → 1일차 브리핑 → 근무 화면 표시 → 급여명세서 표시. 저장 파일은 그대로여야 함
func _shots_nosave() -> void:
	var before := FileAccess.get_file_as_string(Game.CAREER_PATH) if Game.has_career() else "(없음)"
	_title()
	await _wait(0.4)
	await _snap("45a_title_nosave_button")
	_start_career_nosave()
	await _wait(0.4)
	await _snap("45b_nosave_briefing")
	_work(true)
	await _wait(2.6)
	await _snap("45c_nosave_hud")
	Game.end_day()
	_payslip(true)
	await _wait(0.4)
	await _snap("45d_nosave_payslip")
	var mid: bool = Game.nosave
	_title()
	await _wait(0.3)
	var after := FileAccess.get_file_as_string(Game.CAREER_PATH) if Game.has_career() else "(없음)"
	print("INPUT nosave career: ", mid and not Game.nosave and before == after)


## 넘기기·건너뛰기 표시가 어느 화면에서나 같은 자리·같은 모양인지 (2026-12-14 사용자)
func _shots_skip() -> void:
	var ok := true
	var spots := []       # [화면 이름, 표시의 오른쪽 아래 끝]
	var corner := func(h: SkipHint) -> Vector2:
		return h.global_position + h.size
	# 타이틀 인트로: 안내문 동안은 표시 없음, 그 뒤엔 건너뛰기
	_title(true)
	await _wait(1.6)
	var ih: SkipHint = cur.get_meta("skip_hint")
	ok = ok and not ih.skip_btn.visible and not ih.next_box.visible
	await _snap("49a_skip_intro_notice")
	await _wait(_intro_notice_sec() - 1.6 + 1.0)
	ok = ok and ih.skip_btn.visible and not ih.next_box.visible
	spots.append(["intro", corner.call(ih), ih.skip_btn.global_position + ih.skip_btn.size])
	await _snap("49b_skip_intro_line")
	await _wait(3.2)
	await _snap("49c_skip_intro_logo")
	await _tap(ih.skip_btn.global_position + ih.skip_btn.size * 0.5)
	await _wait(0.2)
	ok = ok and not cur.has_meta("skip_intro")
	# 스토리: 처음 보는 장면(Space 만) / 본 장면(건너뛰기 + Space)
	_story(DB.OPENING, "", false, func(): pass)
	await _wait(2.4)
	var sh: SkipHint = cur.hint
	ok = ok and not sh.skip_btn.visible and sh.next_box.visible
	spots.append(["story", corner.call(sh), sh.next_box.global_position + sh.next_box.size])
	await _snap("49d_skip_story_first")
	var fin := [false]
	_story(DB.ENDINGS["jail"]["cuts"], "엔딩 · " + DB.ENDINGS["jail"]["title"], true, func(): fin[0] = true)
	await _wait(2.4)
	sh = cur.hint
	ok = ok and sh.skip_btn.visible and sh.next_box.visible and sh.skip_btn.global_position.x < sh.next_box.global_position.x
	spots.append(["story seen", corner.call(sh), sh.next_box.global_position + sh.next_box.size])
	await _snap("49e_skip_story_seen")
	await _tap(sh.skip_btn.global_position + sh.skip_btn.size * 0.5)
	await _wait(0.2)
	ok = ok and fin[0]
	# 주말 자막: Space
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	Game.mode = "radio"            # 저장 파일을 건드리지 않도록
	Game.s = Game._blank()
	_weekend_card([6, 7], 0)
	await _wait(1.2)
	var wh: SkipHint = null
	for ch in cur.get_children():
		if ch is SkipHint:
			wh = ch
	ok = ok and wh != null and wh.next_box.visible and not wh.skip_btn.visible
	if wh:
		spots.append(["weekend", corner.call(wh), wh.next_box.global_position + wh.next_box.size])
	await _snap("49f_skip_weekend")
	_title()
	Game.mode = keep_mode
	Game.s = keep_s
	for sp in spots:
		if (sp[1] as Vector2).distance_to(spots[0][1]) > 0.5 or (sp[2] as Vector2).distance_to(spots[0][2]) > 0.5:
			print("넘기기 표시 자리가 다름 ", sp)
			ok = false
	print("INPUT skip hints same place: ", ok, " ", spots[0][2])


func _shots_intro() -> void:
	_title(true)
	var intro_on: bool = cur.has_meta("skip_intro")
	# 맨 앞 안내문: 떠 있는 동안은 아무 키를 눌러도 그대로
	await _wait(1.3)
	await _snap("42_0_intro_notice")
	var ev0 := InputEventKey.new()
	ev0.keycode = KEY_SPACE
	ev0.pressed = true
	Input.parse_input_event(ev0)
	await _wait(0.2)
	var held: bool = cur.has_meta("skip_intro")
	await _wait(_intro_notice_sec() - 1.5)
	for step in [[1.2, "42a_intro_line"], [1.75, "42b_intro_gather1"], [0.35, "42c_intro_gather2"], [0.35, "42d_intro_gather3"],
			[0.55, "42e_intro_bang"], [0.6, "42f_intro_shine"], [0.3, "42g_intro_star"], [0.55, "42h_intro_rise"], [1.2, "42i_intro_done"]]:
		await _wait(step[0])
		await _snap(step[1])
	var settled: bool = not cur.has_meta("skip_intro")
	# 건너뛰기: 다시 틀고 아무 키
	_title(true)
	await _wait(_intro_notice_sec() + 0.6)
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.2)
	var skipped: bool = not cur.has_meta("skip_intro")
	await _snap("42j_intro_skipped")
	print("INPUT title intro: ", intro_on and held and settled and skipped, "  (on=", intro_on, " notice held=", held, " settled=", settled, " skipped=", skipped, ")")
	# 화면 전환: 덮는 중 → 다 덮임(이때 화면이 바뀜) → 걷히는 중
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	var swapped := [false]
	var before := cur
	_go(func():
		swapped[0] = true
		Game.mode = "radio"            # 저장 파일을 건드리지 않도록
		Game.s = Game._blank()
		_work(true))
	_go(func(): swapped[0] = false)      # 전환 중에 또 눌러도 무시돼야 함
	await _wait(0.2)
	await _snap("43a_wipe_cover")
	await _wait(0.12)
	await _snap("43b_wipe_cover2")
	await _wait(0.3)
	await _snap("43c_wipe_open")
	await _wait(0.14)
	await _snap("43d_wipe_open2")
	await _wait(0.6)
	var w: Control = cur
	print("INPUT wipe: ", swapped[0] and cur != before and not wipe.busy and not wipe.rect.visible)
	# 귀여운 버릇: 버릇마다 한 명씩
	var all_ok := true
	for row in [["15", "hop", [0.3, 0.42]], ["14", "tiptoe", [0.6]], ["79", "sway", [0.55, 0.55]], ["60", "bow", [0.5]], ["65", "doze", [1.5, 0.35]], ["27", "jog", [0.45]]]:
		var qp: Dictionary = PatientGen.make(7000 + int(row[0]), 31, 8, false, CharLib.tag_of(row[0]))
		w.p = qp
		w.busy = false
		w.stage.set_patient(qp)
		w.board.set_patient(qp, 8)
		w.stage.walk = 0.0
		w.stage.walk_dir = 0.0
		await _wait(0.3)
		var kind := DB.quirk_of(str(qp["char"]))
		w.stage.set_quirk(kind)
		w.stage.quirk_wait = 0.0
		var moved := false
		var i := 0
		for dt in row[2]:
			await _wait(dt)
			moved = moved or (w.stage.quirk_t >= 0.0 and (w.stage.q_lift != 0.0 or w.stage.q_lean != 0.0 or w.stage.q_tilt != 0.0))
			await _snap("44_quirk_%s_%s_%d" % [row[1], row[0], i])
			i += 1
		await _wait(float(w.stage.QUIRK_SEC[row[1]]) + 0.5)
		var ended: bool = w.stage.quirk_t < 0.0 and w.stage.quirk_wait > float(DB.QUIRK_GAP[0]) * 0.5      # 끝났고, 다음 차례는 한참 뒤
		moved = moved and ended
		# 하는 도중에 누르면 바로 멈추고 제자리로
		w.stage.quirk_wait = 0.0
		await _wait(0.25)
		moved = moved and w.stage.quirk_t >= 0.0
		await _tap(w.stage.position + Vector2(8, 8))      # 그림 밖 빈 구석 (잘못된 터치로 세지 않는 자리)
		await _wait(0.1)
		var rested: bool = w.stage.quirk_t < 0.0 and w.stage.rig.rotation.x == 0.0 and w.stage.rig.scale == Vector3.ONE
		if kind != row[1] or not moved or not rested:
			print("버릇 오류 ", row[0], " ", kind, " moved=", moved, " rested=", rested)
			all_ok = false
	print("INPUT quirks: ", all_ok)
	w.running = false
	Sfx.music("")
	Game.mode = keep_mode
	Game.s = keep_s


## 목걸이 (2026-12-12): 101번(방사선사 모드 전용). 버클은 뒤에 있음. 누르면 풀리고 목걸이 없는 그림 세트로 바뀜

## 새 귀걸이 2종 + 맞춤 엔진(옷 그림에 따로 맞춘 자리, 턱수염 아래 목걸이) 점검 컷 (2026-12-12)
func _shots_fit(w: Control) -> bool:
	var st: Control = w.stage
	var ok := true
	var p: Dictionary
	# 귀걸이: 얼굴을 크게 당겨 찍음
	for num in ["01", "71"]:
		var tag := CharLib.tag_of(num)
		if tag == "":
			continue
		p = _shot_patient(5010, 9, [["earring_chandelier", "ear_r"], ["earring_heart", "ear_l"]], "knee", tag)
		if p["items"].size() != 2:
			print("새 귀걸이가 다 안 붙음 ", tag, " ", p["items"].size(), "/2")
			ok = false
			continue
		p["changed"] = true
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(9))
		await _wait(0.5)
		await _snap("38a_earrings_%s" % num)
		st._zoom_to(3.0, st.px_to_screen("front", CharLib.landmark(st.cs, "front", "eyes")))
		await _wait(0.9)
		await _snap("38b_earrings_%s_zoom" % num)
		var er: Rect2 = st._item_screen_rect(CharLib.acc(st.cs, "earring_heart", "ear_l")["front"], "front")
		await _tap(st.position + er.get_center())
		await _wait(0.3)
		ok = ok and p["items"][1]["removed"]
		st._zoom_to(1.0, st.size * 0.5)
		await _wait(0.7)
	# 옷 그림에 따로 맞춘 물건(pos_gown / pos_street): 그 옷 그림의 손 위에 놓이고, 그 자리를 눌러 뗄 수 있어야 함
	var moved_tag := ""
	var moved_item := []
	var moved_outfit := ""
	for tag2 in CharLib.tags():
		var cs2 := CharLib.get_set(str(tag2))
		for a in cs2.get("accessories", []):
			if a["view"] != "front" or not (str(a["item"]) in ["ring", "couplering", "watch", "bangle"]):
				continue
			for o2 in ["gown", "street"]:
				if a.has("pos_" + o2) and moved_tag == "":
					moved_tag = str(tag2)
					moved_item = [str(a["item"]), str(a["anchor"])]
					moved_outfit = o2
			if moved_tag != "":
				break
		if moved_tag != "":
			break
	if moved_tag != "":
		p = _shot_patient(5011, 9, [moved_item], "knee", moved_tag)
		p["changed"] = moved_outfit == "gown"
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(9))
		await _wait(0.5)
		var mr: Rect2 = st._item_screen_rect(CharLib.acc(st.cs, moved_item[0], moved_item[1])["front"], "front")
		st._zoom_to(3.0, mr.get_center())
		await _wait(0.9)
		await _snap("38c_refit_%s_%s" % [moved_outfit, moved_tag.substr(0, 2)])
		mr = st._item_screen_rect(CharLib.acc(st.cs, moved_item[0], moved_item[1])["front"], "front")
		await _tap(st.position + mr.get_center())
		await _wait(0.3)
		ok = ok and p["items"].size() == 1 and p["items"][0]["removed"]
		st._zoom_to(1.0, st.size * 0.5)
		await _wait(0.7)
	# 턱수염: 목걸이가 수염 아래 목에 걸림
	var btag := CharLib.tag_of("77")
	if btag != "":
		p = _shot_patient(5012, 9, [["necklace", "neck"]], "knee", btag)
		p["changed"] = true
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(9))
		await _wait(0.5)
		st._zoom_to(3.0, st.px_to_screen("front", CharLib.landmark(st.cs, "front", "neck")))
		await _wait(0.9)
		await _snap("38d_beard_necklace_77")
		var nk := CharLib.landmark(st.cs, "front", "neck")
		var ch := CharLib.landmark(st.cs, "front", "lip")
		ok = ok and nk.y - ch.y > 30.0
		st._zoom_to(1.0, st.size * 0.5)
		await _wait(0.7)
	# 모자를 쓴 일상복 그림(얼굴이 몇 칸 아래에 그려짐): 안경이 눈 위에 놓이고 그 자리를 눌러 뗄 수 있어야 함
	for hnum in ["77", "90"]:
		var htag := CharLib.tag_of(hnum)
		if htag == "":
			continue
		p = _shot_patient(5014, 9, [["glasses", "face"], ["browpierce", "brow"]], "knee", htag)
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(9))
		await _wait(0.5)
		var gr: Rect2 = st._item_screen_rect(CharLib.acc(st.cs, "glasses", "face")["front"], "front")
		st._zoom_to(3.0, gr.get_center())
		await _wait(0.9)
		await _snap("38g_hat_glasses_%s" % hnum)
		gr = st._item_screen_rect(CharLib.acc(st.cs, "glasses", "face")["front"], "front")
		await _tap(st.position + gr.position + gr.size * Vector2(0.25, 0.5))      # 한가운데(코받침 아래)는 비어 있어 왼쪽 알을 누름
		await _wait(0.3)
		ok = ok and p["items"].size() >= 1 and p["items"][0]["removed"]
		st._zoom_to(1.0, st.size * 0.5)
		await _wait(0.7)
	# 가슴까지 내려오는 수염(46번): 목걸이류는 아예 없음(사용자 결정). 입술 피어싱은 콧수염 아래 입술에
	var ltag := CharLib.tag_of("46")
	if ltag != "":
		p = _shot_patient(5013, 22, [["necklace", "neck"], ["choker", "neck"], ["lippierce", "lip"]], "knee", ltag)
		p["changed"] = true
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(22))
		await _wait(0.5)
		st._zoom_to(2.4, st.px_to_screen("front", CharLib.landmark(st.cs, "front", "lip")))
		await _wait(0.9)
		await _snap("38e_beard_46")
		print("INPUT beard 46 no neck items: ", p["items"].size() == 1, "  (items=", p["items"].size(), ")")
		ok = ok and p["items"].size() == 1
		st._zoom_to(1.0, st.size * 0.5)
		await _wait(0.7)
	return ok


## 특수 캐릭터 101~105 (2026-12-12, 106~108 은 _shots_special2): 수컷 표기, 요정 비행·확대, 로봇 나사·폭발(패널티 없음), 샴쌍둥이 발찌·목걸이, 수염 링
func _shots_special(w: Control) -> bool:
	var st: Control = w.stage
	var ok := true
	var p: Dictionary
	var stage8 := 8
	w.running = true
	# 101: 차트 성별 칸 "수컷", 18세
	var t101 := CharLib.tag_of("101")
	p = PatientGen.make(6101, 31, stage8, false, t101)
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("39a_101_chart")
	if DB.sex_label(p) != "수컷" or int(p["age"]) != 18:
		print("101번 성별·나이 표기 오류 ", DB.sex_label(p), " ", p["age"])
		ok = false
	for line in p["history"]:
		if str(line).begins_with("-") or "-1년" in str(line):
			print("101번 과거력 연도 오류 ", line)
			ok = false
	# 102 요정: 날아 들어옴 → 제자리 비행 → 확대해서 물건 떼기 → 뒷모습(날개가 몸 위로) → 촬영
	var t102 := CharLib.tag_of("102")
	p = _shot_patient(6102, 31, [["necklace", "neck"], ["watch", "wrist_l"], ["anklet", "ankle_l"], ["earring_heart", "ear_r"], ["hairclaw", "hair_back"]], "knee", t102)
	w.p = p
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	st.walk_in(func(): pass)
	await _wait(0.62)
	await _snap("39b_fairy_fly_in")
	await _wait(1.2)
	await _snap("39c_fairy_hover")
	if not st.fairy or st.wing.size() != 2 or int(p["height"]) > 40:
		print("요정 설정 오류 ", st.fairy, " ", st.wing.size(), " ", p["height"])
		ok = false
	st._zoom_to(3.0, st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest")))
	await _wait(0.9)
	await _snap("39d_fairy_zoom_a")
	var wf: int = st.wing_frame
	var guard := 0
	while st.wing_frame == wf and guard < 30:
		guard += 1
		await _wait(0.02)
	await _snap("39d_fairy_zoom_b")
	var fr: Rect2 = st._item_screen_rect(CharLib.acc(st.cs, "watch", "wrist_l")["front"], "front")
	await _tap(st.position + fr.get_center())
	await _wait(0.3)
	if not p["items"][1]["removed"]:
		print("요정: 확대해서 누른 시계가 안 빠짐")
		ok = false
	w._on_touched("change", -1)
	await _wait(1.0)
	await _snap("39e_fairy_gown_zoom")
	st.yaw = PI
	st.yaw_target = PI
	await _wait(0.4)
	await _snap("39f_fairy_back_zoom")
	st.yaw = 0.0
	st.yaw_target = 0.0
	st._zoom_to(1.0, st.size * 0.5)
	for it in p["items"]:
		it["removed"] = true
	st._compose()
	await _wait(0.6)
	await _scan_shots(w, "39g_fairy_scan", [0.5, 1.4, 2.6])
	await _wait(0.4)
	# 103 로봇: 차트 "로봇", 환복 뒤 누르면 나사만(패널티 없음), 촬영하면 폭발하지만 징계 없이 근무 계속
	var t103 := CharLib.tag_of("103")
	p = PatientGen.make(6103, 31, stage8, false, t103)
	w.p = p
	w.busy = false
	w.running = true
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("39h_robot_street")
	if not p.get("robot", false) or not p["refer"] or not p["items"].is_empty() or DB.sex_label(p) != "로봇":
		print("로봇 설정 오류")
		ok = false
	w._on_touched("change", -1)
	await _wait(1.0)
	var pen0: int = int(Game.s["penalties"])
	var disc0: int = int(Game.s["discipline"])
	var total0: int = int(Game.s["total"])
	var body_c: Vector2 = st.position + st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest"))
	for i in 7:
		await _tap(body_c + Vector2((i % 3 - 1) * 26.0, (i % 4) * 34.0 - 30.0))
		await _wait(0.12)
	await _snap("39i_robot_bits")
	if st.bits.is_empty() or int(Game.s["penalties"]) != pen0 or int(Game.s["total"]) != total0 or int(p.get("touches", 0)) != 0:
		print("로봇: 나사가 안 나오거나 패널티가 붙음 ", st.bits.size(), " ", Game.s["penalties"], " ", p.get("touches", 0))
		ok = false
	await _wait(1.2)
	await _scan_shots(w, "39j_robot_boom", [1.0, 2.0, 2.3, 2.7, 3.4])
	await _wait(1.2)
	if int(Game.s["penalties"]) != pen0 or int(Game.s["discipline"]) != disc0 or int(Game.s["total"]) != total0 or not w.running:
		print("로봇 폭발 뒤 패널티·징계·중단 ", Game.s["penalties"], " ", Game.s["discipline"], " ", Game.s["total"], " ", w.running)
		ok = false
	# 로봇은 이관이 정답 (수당을 받음)
	var rp := PatientGen.make(6104, 31, stage8, false, t103)
	var rr: Dictionary = Game.finish_patient("refer_ok" if rp["refer"] else "unneeded", rp)
	if int(rr["delta"]) <= 0:
		print("로봇 이관이 정답이 아님")
		ok = false
	# 104 샴쌍둥이: 두 목에 목걸이, 네 발목에 발찌
	var t104 := CharLib.tag_of("104")
	p = _shot_patient(6105, 31, [["necklace", "neck"], ["cross", "neck_b"], ["anklet", "ankle_r"], ["anklet", "ankle_l"],
		["anklet_charm", "ankle_r_b"], ["anklet_double", "ankle_l_b"], ["glasses_round", "face_b"], ["watch", "wrist_r"]], "knee", t104)
	p["changed"] = true
	w.p = p
	w.busy = false
	w.running = true
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("39k_twins_gown")
	if p["items"].size() != 8:
		print("샴쌍둥이: 물건이 다 안 붙음 ", p["items"].size(), "/8")
		ok = false
	st._zoom_to(2.0, (st.px_to_screen("front", CharLib.landmark(st.cs, "front", "ankle_l")) + st.px_to_screen("front", CharLib.landmark(st.cs, "front", "ankle_r_b"))) * 0.5)
	await _wait(0.9)
	await _snap("39l_twins_anklets")
	for idx in [3, 5]:
		var it: Dictionary = p["items"][idx] if idx < p["items"].size() else {}
		if it.is_empty():
			continue
		var tr: Rect2 = st._item_screen_rect(CharLib.acc(st.cs, str(it["id"]), str(it["anchor"]))["front"], "front")
		await _tap(st.position + tr.get_center())
		await _wait(0.3)
		if not it["removed"]:
			print("샴쌍둥이: 발찌가 안 빠짐 ", it["anchor"])
			ok = false
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.6)
	# 저절로 뽑힌 쌍둥이 200명: 발찌·목걸이가 여러 개인 방문이 꽤 있어야 함
	var multi_ank := 0
	var multi_neck := 0
	var max_items := 0
	for i in 200:
		var tp := PatientGen.make(61000 + i, 31, stage8, false, t104)
		var na := 0
		var nn := 0
		for it in tp["items"]:
			if str(it["id"]).begins_with("anklet"):
				na += 1
			if str(it["anchor"]).begins_with("neck"):
				nn += 1
		max_items = maxi(max_items, tp["items"].size())
		if na >= 2:
			multi_ank += 1
		if nn >= 2:
			multi_neck += 1
	print("샴쌍둥이 200명: 발찌 2개 이상 %d, 목걸이 2개 %d, 가장 많은 물건 %d" % [multi_ank, multi_neck, max_items])
	if multi_ank < 20 or multi_neck < 10:
		ok = false
	# 105: 수염 링·헤어 커프 (앞·뒤), 눌러서 뗌
	var t105 := CharLib.tag_of("105")
	var hp := {}
	for i in 60:
		var cand := PatientGen.make(62000 + i, 31, stage8, false, t105)
		var nb := 0
		var nl_back := 0
		for it in cand["items"]:
			if str(it["id"]) == "beardring":
				nb += 1
			if str(it["id"]) == "haircuff" and not CharLib.acc(CharLib.get_set(t105), "haircuff", str(it["anchor"])).has("front"):
				nl_back += 1
		if nb >= 1 and nl_back >= 1 and not cand.get("clean", false):
			hp = cand
			break
	if hp.is_empty():
		print("105번: 수염 링과 뒷머리 커프가 함께 나온 방문이 없음")
		return false
	p = hp
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("39m_hair_street")
	w._on_touched("change", -1)
	await _wait(1.0)
	await _snap("39n_hair_gown")
	for it in p["items"]:
		if str(it["id"]) != "beardring":
			continue
		var br: Rect2 = st._item_screen_rect(CharLib.acc(st.cs, "beardring", str(it["anchor"]))["front"], "front")
		st._zoom_to(3.0, br.get_center())
		await _wait(0.9)
		await _snap("39o_hair_ring_zoom")
		br = st._item_screen_rect(CharLib.acc(st.cs, "beardring", str(it["anchor"]))["front"], "front")
		await _tap(st.position + br.get_center())
		await _wait(0.3)
		if not it["removed"]:
			print("105번: 수염 링이 안 빠짐")
			ok = false
		break
	st._zoom_to(1.0, st.size * 0.5)
	st.yaw = PI
	st.yaw_target = PI
	await _wait(0.7)
	await _snap("39p_hair_back")
	st.yaw = 0.0
	st.yaw_target = 0.0
	await _wait(0.3)
	# 105: 수염·머리카락에 덮인 자리(목·배·발목·귀 뒤…)의 물건은 돋보기로만 보이고, 돋보기 속에서 눌러 뗌 (2026-12-12 사용자)
	p = _shot_patient(5105, 31, [["necklace", "neck"], ["anklet", "ankle_r"], ["navelpierce", "belly"], ["hearingaid", "ear_back_l"]], "knee", t105)
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	var lens_ok: bool = p["items"].size() == 4
	lens_ok = lens_ok and st.hits["front_show"].is_empty() and st.hits["back_show"].is_empty()      # 일상복: 아무것도 안 보임
	w._on_touched("change", -1)
	await _wait(1.0)
	lens_ok = lens_ok and st.hits["front_show"].is_empty() and st.hits["back_show"].is_empty()      # 검사복: 돋보기 없이는 안 보임
	lens_ok = lens_ok and st.hits["front_lens"].size() == 4
	await _snap("39r_hair_lens_off")
	for pair in [["necklace", "neck", "39s_hair_lens_necklace"], ["anklet", "ankle_r", "39t_hair_lens_anklet"]]:
		var la: Dictionary = CharLib.acc(st.cs, pair[0], pair[1])["front"]
		var lr: Rect2 = st._item_screen_rect(la, "front")
		st._zoom_to(2.4, lr.get_center())
		await _wait(0.9)
		lr = st._item_screen_rect(la, "front")
		w.mag.place_lens_at(st.position + lr.get_center())
		await _wait(0.4)
		await _snap(pair[2])
		# 사슬처럼 가운데가 빈 물건도 있어서, 그림에서 가운데에 가장 가까운 칸을 누름
		var limg: Image = CharLib.acc_image(st.cs, la, "body")
		var lc := Vector2(limg.get_size()) * 0.5
		var lbest := lc
		var lbd := INF
		for yy in limg.get_height():
			for xx in limg.get_width():
				if limg.get_pixel(xx, yy).a > 0.5 and Vector2(xx + 0.5, yy + 0.5).distance_to(lc) < lbd:
					lbd = Vector2(xx + 0.5, yy + 0.5).distance_to(lc)
					lbest = Vector2(xx + 0.5, yy + 0.5)
		await _tap(st.position + st.px_to_screen("front", Vector2(float(la["pos"][0]), float(la["pos"][1])) + lbest))
		await _wait(0.3)
		for it in p["items"]:
			if str(it["id"]) == pair[0] and not it["removed"]:
				print("105번: 돋보기 속 ", pair[0], " 이(가) 안 빠짐")
				lens_ok = false
		w.mag.dock()
		st._zoom_to(1.0, st.size * 0.5)
		await _wait(0.6)
	print("INPUT 105 lens-only items: ", lens_ok)
	ok = ok and lens_ok
	return ok


## 돋보기를 그 물건 위에 놓고(확대), 그림에서 가운데에 가장 가까운 칸을 눌러 뗌. 찍을 이름이 있으면 누르기 전에 한 컷.
func _lens_pick(w: Control, id: String, an: String, zoom: float, shot := "") -> bool:
	var st: Control = w.stage
	var la: Dictionary = CharLib.acc(st.cs, id, an)["front"]
	var lr: Rect2 = st._item_screen_rect(la, "front")
	st._zoom_to(zoom, lr.get_center())
	await _wait(0.9)
	lr = st._item_screen_rect(la, "front")
	w.mag.place_lens_at(st.position + lr.get_center())
	await _wait(0.5)
	if shot != "":
		await _snap(shot)
	var limg: Image = CharLib.acc_image(st.cs, la, "body")
	var lc := Vector2(limg.get_size()) * 0.5
	var lbest := lc
	var lbd := INF
	for yy in limg.get_height():
		for xx in limg.get_width():
			if limg.get_pixel(xx, yy).a > 0.5 and Vector2(xx + 0.5, yy + 0.5).distance_to(lc) < lbd:
				lbd = Vector2(xx + 0.5, yy + 0.5).distance_to(lc)
				lbest = Vector2(xx + 0.5, yy + 0.5)
	await _tap(st.position + st.px_to_screen("front", Vector2(float(la["pos"][0]), float(la["pos"][1])) + lbest))
	await _wait(0.3)
	for it in w.p["items"]:
		if str(it["id"]) == id and str(it["anchor"]) == an:
			return it["removed"]
	return false


## 특수 캐릭터 106~108 (2026-12-12): 해골의 갈비뼈 속 물건, 감은 눈 속 빨간 렌즈, 머리 코일에 안 들어가는 머리
func _shots_special2(w: Control) -> bool:
	var st: Control = w.stage
	var ok := true
	var p: Dictionary
	var stage8 := 8
	w.running = true
	# 106 해골: 일상복(가발·목도리) → 검사복 → 돋보기로 갈비뼈 안을 봄
	var t106 := CharLib.tag_of("106")
	p = _shot_patient(6106, 31, [["ribcoin", "ribcoin_1"], ["ribkey", "ribkey_1"], ["ribphone", "ribphone_1"], ["watch", "wrist_l"]], "knee", t106)
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("39u_bone_street")
	if p["items"].size() != 4 or DB.age_label(p) != "불명" or st.hits["front_show"].size() > 1:      # 손목시계는 코트 소매 속일 수 있음
		print("106번: 물건·나이 표기 오류 ", p["items"].size(), " ", DB.age_label(p), " ", st.hits["front_show"].size())
		ok = false
	w._on_touched("change", -1)
	await _wait(1.0)
	await _snap("39v_bone_gown")
	if st.hits["front_show"].size() != 1 or st.hits["front_lens"].size() != 4:
		print("106번: 갈비뼈 속 물건이 돋보기 전용이 아님 ", st.hits["front_show"].size(), " ", st.hits["front_lens"].size())
		ok = false
	var first := true
	for pair in [["ribkey", "ribkey_1"], ["ribcoin", "ribcoin_1"], ["ribphone", "ribphone_1"]]:
		if not await _lens_pick(w, pair[0], pair[1], 1.6, "39w_bone_lens_ribs" if first else ""):
			print("106번: 돋보기 속 ", pair[0], " 이(가) 안 빠짐")
			ok = false
		first = false
	await _snap("39x_bone_lens_empty")
	w.mag.dock()
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.6)
	st.rotate_step(1)
	await _wait(0.9)
	await _snap("39y_bone_back")
	st.rotate_step(1)
	await _wait(0.6)
	# 107: 감은 눈 → 돋보기 속에서는 빨간 눈과 마주침 → 렌즈를 눌러 뺌
	var t107 := CharLib.tag_of("107")
	p = _shot_patient(6107, 31, [["colorlens", "clens"], ["necklace", "neck"]], "knee", t107)
	p["redeye"] = true
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("39z_eye_street")
	w._on_touched("change", -1)
	await _wait(2.4)
	var pen7: int = int(Game.s["penalties"])
	var eye_px := CharLib.landmark(st.cs, "front", "clens")
	st._zoom_to(2.6, st.px_to_screen("front", eye_px))
	await _wait(0.9)
	await _snap("39za_eye_gown_closed")
	if p.get("eye_met", false):
		print("107번: 돋보기 없이 눈이 마주침")
		ok = false
	w.mag.place_lens_at(st.position + st.px_to_screen("front", eye_px))
	await _wait(0.6)
	await _snap("39zb_eye_lens_met")
	if not p.get("eye_met", false) or not st.bubble.visible:
		print("107번: 돋보기로 비춰도 눈 마주침 대사가 없음")
		ok = false
	if not await _lens_pick(w, "colorlens", "clens", 2.6):
		print("107번: 컬러 렌즈가 안 빠짐")
		ok = false
	await _wait(0.4)
	await _snap("39zc_eye_lens_removed")
	if int(Game.s["penalties"]) != pen7:
		print("107번: 렌즈를 뺐는데 패널티 ", Game.s["penalties"])
		ok = false
	w.mag.dock()
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.6)
	# 108: 뇌 검사로 온 날. 차트 과거력의 머리 둘레, 장비회사 답, 그대로 찍으면 의료 사고
	var t108 := CharLib.tag_of("108")
	p = {}
	for i in 60:
		var cand := PatientGen.make(64000 + i, 31, stage8, false, t108)
		if cand.get("coil_no", false) and cand["items"].size() <= 2:
			p = cand
			break
	if p.is_empty():
		print("108번: 뇌 검사로 온 방문이 없음")
		return false
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("39zd_head_chart")
	w._vendor_answer(p)
	await _wait(0.5)
	await _snap("39ze_head_vendor")
	if not p.get("vendor_none", false) or not p["refer"]:
		print("108번: 콜·이관 설정 오류")
		ok = false
	await _wait(3.2)
	w._on_touched("change", -1)
	await _wait(1.0)
	await _snap("39zf_head_gown")
	for it in p["items"]:
		it["removed"] = true
	# 방사선사 모드는 징계 한 번에 근무가 끝남: 빈 장부로 판정만 보고, 종료 신호는 잠깐 끊어 둠 (저장 파일은 안 건드림)
	var keep_s: Dictionary = Game.s
	Game.s = Game._blank()
	Game.start_day()
	var conns: Array = w.stopped.get_connections()
	for c in conns:
		w.stopped.disconnect(c["callable"])
	await _scan_shots(w, "39zg_head_coil", [1.4, 3.0, 4.4])
	await _wait(1.4)
	# 전체 점검에서는 촬영 결과 신호를 끊어 둔 채로 여기를 지나므로(그림만 찍음), 신호가 이어진 빠른 실행에서만 장부를 확인
	if w.stage.scan_finished.is_connected(w._on_scan_done) and (int(Game.s["discipline"]) != 1 or w.running):
		print("108번: 뇌 검사를 그대로 찍었는데 징계·근무 종료가 없음 ", Game.s["discipline"], " ", w.running)
		ok = false
	for c in conns:
		w.stopped.connect(c["callable"])
	Game.s = keep_s
	w.running = true
	w.busy = false
	return ok


## 옷 위에 보이는 물건을 확대해서 한 번 누름 (view = 지금 보고 있는 면). 눌러서 빠졌으면 true
func _show_pick(w: Control, id: String, an: String, view: String, zoom: float, shot := "") -> bool:
	var st: Control = w.stage
	var la: Dictionary = CharLib.acc(st.cs, id, an)[view]
	var lr: Rect2 = st._item_screen_rect(la, view)
	# 이미 확대해 둔 채로 화면 밖의 다른 물건으로 갈 때는 먼저 전체 보기로 돌아옴
	if not Rect2(Vector2(40, 40), st.size - Vector2(80, 80)).has_point(lr.get_center()):
		st._zoom_to(1.0, st.size * 0.5)
		await _wait(0.8)
		lr = st._item_screen_rect(la, view)
	st._zoom_to(zoom, lr.get_center())
	await _wait(0.9)
	if shot != "":
		await _snap(shot)
	var limg: Image = CharLib.acc_image(st.cs, la, st.outfit())
	var lc := Vector2(limg.get_size()) * 0.5
	var lbest := lc
	var lbd := INF
	for yy in limg.get_height():
		for xx in limg.get_width():
			if limg.get_pixel(xx, yy).a > 0.5 and Vector2(xx + 0.5, yy + 0.5).distance_to(lc) < lbd:
				lbd = Vector2(xx + 0.5, yy + 0.5).distance_to(lc)
				lbest = Vector2(xx + 0.5, yy + 0.5)
	await _tap(st.position + st.px_to_screen(view, Vector2(st._acc_pos(la, st.outfit())) + lbest))
	await _wait(0.12)
	for it in w.p["items"]:
		if str(it["id"]) == id and str(it["anchor"]) == an:
			return it["removed"]
	return false


## 특수 캐릭터 109·110 (2026-12-13): 털 위 패치를 떼면 왁싱(비명·털 뭉치·맨살 자국), 공들인 치장은 한 번 버팀
func _shots_special3(w: Control) -> bool:
	var st: Control = w.stage
	var ok := true
	var p: Dictionary
	var stage8 := 8
	w.running = true
	w.mag.dock()
	st._zoom_to(1.0, st.size * 0.5)
	# 109: 일상복 → 검사복(팔뚝·발등 패치가 보임) → 떼면 비명 + 털 뭉치 + 맨살 자국
	var t109 := CharLib.tag_of("109")
	p = _shot_patient(6109, 31, [["nicotine", "furnic_1"], ["nicotine", "furnic_2"], ["magtherapy", "furmag_1"], ["fentanyl", "furfen_1"], ["fentanyl", "furfen_2"]], "knee", t109)
	p["fur"] = true
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("39zh_fur_street")
	if p["items"].size() != 5:
		print("109번: 털 위 패치가 다 안 붙음 ", p["items"].size())
		ok = false
	w._on_touched("change", -1)
	await _wait(2.4)
	await _snap("39zi_fur_gown")
	var pen9: int = int(Game.s["penalties"])
	var base9: Image = st.img["front_show"].duplicate()
	if not await _show_pick(w, "nicotine", "furnic_1", "front", 2.4, "39zj_fur_patch"):
		print("109번: 팔뚝 패치가 안 떼짐")
		ok = false
	await _wait(0.16)
	await _snap("39zk_fur_wax")
	if not st.bubble.visible or not str(st.bubble_label.text) in DB.WAX_LINES or w.juice.sparks.size() < 8:
		print("109번: 왁싱 비명·털 뭉치가 없음 ", st.bubble_label.text, " ", w.juice.sparks.size())
		ok = false
	await _wait(1.6)
	await _snap("39zl_fur_mark")
	# 뗀 자리가 패치 붙기 전(털)과도, 패치가 붙어 있을 때와도 다른 그림이어야 함 = 맨살 자국
	var a9: Dictionary = CharLib.acc(st.cs, "nicotine", "furnic_1")["front"]
	var c9: Vector2i = st._acc_pos(a9, "gown") + Vector2i(int(a9["size"][0]) / 2, int(a9["size"][1]) / 2)
	var fur_px: Color = CharLib.outfit_image(st.cs, "gown", "front").get_pixelv(c9)
	var now_px: Color = st.img["front_show"].get_pixelv(c9)
	if now_px.is_equal_approx(fur_px) or now_px.is_equal_approx(base9.get_pixelv(c9)):
		print("109번: 뗀 자리에 맨살 자국이 없음 ", now_px, " ", fur_px)
		ok = false
	if not await _show_pick(w, "magtherapy", "furmag_1", "front", 2.4):
		print("109번: 발등 패치가 안 떼짐")
		ok = false
	if not await _show_pick(w, "fentanyl", "furfen_1", "front", 2.4):
		print("109번: 발등 진통제 패치가 안 떼짐")
		ok = false
	await _wait(1.4)
	await _snap("39zm_fur_feet")
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.6)
	st.rotate_step(1)
	await _wait(0.9)
	if not await _show_pick(w, "fentanyl", "furfen_2", "back", 2.0, "39zn_fur_back"):
		print("109번: 뒤쪽 팔 패치가 안 떼짐")
		ok = false
	await _wait(1.4)
	if int(Game.s["penalties"]) != pen9:
		print("109번: 패치를 뗐는데 패널티 ", Game.s["penalties"])
		ok = false
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.6)
	st.rotate_step(1)
	await _wait(0.8)
	# 110: 자석 속눈썹·마그네틱 네일. 처음 누르면 버팀(물건 그대로·패널티 없음), 한 번 더 누르면 뗌
	var t110 := CharLib.tag_of("110")
	p = _shot_patient(6110, 31, [["maglash", "eyes"], ["magnail", "hand_r"], ["magnail", "hand_l"]], "knee", t110)
	p["fussy"] = true
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("39zo_fussy_street")
	if p["items"].size() != 3:
		print("110번: 속눈썹·네일이 다 안 붙음 ", p["items"].size())
		ok = false
	w._on_touched("change", -1)
	await _wait(2.4)
	await _snap("39zp_fussy_gown")
	var pen10: int = int(Game.s["penalties"])
	var basket10: int = w.basket
	if await _show_pick(w, "maglash", "eyes", "front", 2.6, "39zq_fussy_face"):
		print("110번: 속눈썹이 한 번에 떼짐(버티지 않음)")
		ok = false
	await _snap("39zr_fussy_no")
	if not st.bubble.visible or not str(st.bubble_label.text) in DB.FUSSY_LINES["maglash"] or w.basket != basket10:
		print("110번: 버티는 대사가 없음 ", st.bubble_label.text)
		ok = false
	await _wait(0.8)
	if not await _show_pick(w, "maglash", "eyes", "front", 2.6):
		print("110번: 두 번째에도 속눈썹이 안 떼짐")
		ok = false
	await _snap("39zs_fussy_give")
	if not str(st.bubble_label.text) in DB.FUSSY_GIVE_LINES:
		print("110번: 떼어 줄 때 대사가 없음 ", st.bubble_label.text)
		ok = false
	await _wait(0.8)
	# 네일도 종류마다 한 번만 버팀: 오른손에서 버티면 왼손은 바로 뗌
	if await _show_pick(w, "magnail", "hand_r", "front", 2.6):
		print("110번: 네일이 한 번에 떼짐(버티지 않음)")
		ok = false
	await _snap("39zt_fussy_nail_no")
	await _wait(0.6)
	if not await _show_pick(w, "magnail", "hand_r", "front", 2.6) or not await _show_pick(w, "magnail", "hand_l", "front", 2.6):
		print("110번: 네일이 안 떼짐")
		ok = false
	if int(Game.s["penalties"]) != pen10 or w.basket != basket10 + 3:
		print("110번: 패널티·바구니 오류 ", Game.s["penalties"], " ", w.basket)
		ok = false
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.8)
	await _snap("39zu_fussy_done")
	w.running = true
	w.busy = false
	return ok


## 특수 캐릭터 111·112 (2026-12-13 사용자): 투명인간의 물건은 허공에, 112번은 지퍼를 내려 거죽을 벗김·거죽째 찍으면 보랏빛 폭발
func _shots_special4(w: Control) -> bool:
	var st: Control = w.stage
	var ok := true
	var p: Dictionary
	var stage8 := 8
	var keep_pf: Dictionary = Game.profile.duplicate(true)
	w.running = true
	w.mag.dock()
	st._zoom_to(1.0, st.size * 0.5)
	# 111: 옷 밖 물건은 허공에, 검사복 속 물건은 돋보기 속 허공에. 눌러서 뗄 수 있어야 함
	var t111 := CharLib.tag_of("111")
	p = _shot_patient(6111, 31, [["glasses", "face"], ["earring", "ear_r"], ["necklace", "neck"], ["watch", "wrist_r"], ["ring", "hand_l"],
		["anklet", "ankle_r"], ["navelpierce", "belly"], ["pearlpin", "hair_side_r"]], "knee", t111)
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("46a_invisible_street")
	if p["items"].size() < 7:
		print("111번: 물건이 다 안 붙음 ", p["items"].size())
		ok = false
	w._on_touched("change", -1)
	await _wait(2.4)
	await _snap("46b_invisible_gown")
	var pen11: int = int(Game.s["penalties"])
	if not await _show_pick(w, "glasses", "face", "front", 2.4, "46c_invisible_face"):
		print("111번: 허공의 안경이 안 떼짐")
		ok = false
	await _wait(0.9)
	if not await _show_pick(w, "watch", "wrist_r", "front", 2.4, "46d_invisible_wrist"):
		print("111번: 허공의 시계가 안 떼짐")
		ok = false
	await _wait(0.9)
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.7)
	# 검사복 속 배꼽 피어싱: 돋보기로 비춰야 보이고 눌림
	for it in p["items"]:
		if str(it["id"]) == "navelpierce":
			var ba: Dictionary = CharLib.acc(st.cs, "navelpierce", "belly")["front"]
			var br: Rect2 = st._item_screen_rect(ba, "front")
			w.mag.place_lens_at(st.position + br.get_center())
			await _wait(0.4)
			await _snap("46e_invisible_lens")
			await _tap(st.position + br.get_center())
			await _wait(0.3)
			if not it["removed"]:
				print("111번: 돋보기 속 배꼽 피어싱이 안 떼짐")
				ok = false
	w.mag.dock()
	if int(Game.s["penalties"]) != pen11:
		print("111번: 물건을 뗐는데 패널티 ", Game.s["penalties"])
		ok = false
	await _wait(0.8)
	await _snap("46f_invisible_done")

	# 112: 사람 모습 → 환복 → 뒤로 → 돋보기 → 지퍼
	var t112 := CharLib.tag_of("112")
	Game.profile.erase("alien_seen")
	p = _shot_patient(6112, 31, [["watch", "wrist_r"], ["glasses", "face"]], "knee", t112)
	if not p.get("zipper", false):
		print("112번: 처음인데 사람 모습이 아님")
		ok = false
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.5)
	await _snap("47a_zipper_street")
	w._on_touched("change", -1)
	await _wait(2.4)
	st.rotate_step(1)
	await _wait(0.9)
	await _snap("47b_zipper_back_gown")
	var zp: Dictionary = st.zip
	var tab_c := func() -> Vector2: return st.position + st.px_to_screen("back", st._zip_tab_rect().get_center())
	st._zoom_to(1.7, st.px_to_screen("back", Vector2(float(zp["x"]), (float(zp["top"]) + float(zp["bottom"])) * 0.5)))
	await _wait(0.9)
	w.mag.place_lens_at(st.position + st.px_to_screen("back", Vector2(float(zp["x"]), float(zp["top"]) + 60.0)))
	await _wait(0.4)
	await _snap("47c_zipper_lens")
	# 지퍼 근처는 몇 번을 눌러도 패널티 없음
	var pen12: int = int(Game.s["penalties"])
	var touches12: int = int(p.get("touches", 0))
	var total12: int = int(Game.s["total"])
	for i in 4:
		await _tap(st.position + st.px_to_screen("back", Vector2(float(zp["x"]) + 30.0, float(zp["top"]) + 60.0 + i * 40.0)))
		await _wait(0.45)
	if int(Game.s["penalties"]) != pen12 or int(p.get("touches", 0)) != touches12 or int(Game.s["total"]) != total12 or w.p != p:
		print("112번: 지퍼 근처를 눌렀는데 패널티 ", Game.s["penalties"], " ", p.get("touches", 0))
		ok = false
	await _snap("47d_zipper_touch")
	# 조금만 내리고 놓으면 그 자리에 멈춤
	var from: Vector2 = tab_c.call()
	await _drag(from, from + Vector2(0, st._zip_travel() * 0.3 * st._px_per_cm() * st.k_cm))
	await _wait(0.5)
	await _snap("47e_zipper_30")
	if st.zip_k < 0.2 or st.zip_k > 0.4 or not st.zip_on or st.zip_auto:
		print("112번: 30% 에서 놓았는데 ", st.zip_k, " ", st.zip_on, " ", st.zip_auto)
		ok = false
	# 절반 넘게 내리고 놓으면 저절로 끝까지 → 몸짓 → 외계인 + 바닥의 거죽 (돋보기를 손잡이 쪽으로 옮겨 다시 잡음)
	w.mag.place_lens_at(tab_c.call() + Vector2(0, 30))
	await _wait(0.3)
	from = tab_c.call()
	await _drag(from, from + Vector2(0, st._zip_travel() * 0.32 * st._px_per_cm() * st.k_cm))
	await _wait(0.05)
	await _snap("47f_zipper_auto")
	if st.zip_k < 0.5 or not (st.zip_auto or st.peel_t >= 0.0):
		print("112번: 절반 넘게 내렸는데 저절로 안 내려감 ", st.zip_k)
		ok = false
	var guard := 0
	while st.peel_t < 0.0 and guard < 60:
		await _wait(0.03)
		guard += 1
	await _wait(0.3)
	await _snap("47g_peel_wobble")
	await _wait(0.5)
	await _snap("47h_peel_flash")
	await _wait(0.6)
	w.mag.dock()
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.6)
	await _snap("47i_alien_back_skin")
	var board_txt := str(w.board.text.get_parsed_text())
	if not p.get("alien", false) or str(p["name"]) != DB.ALIEN_NAME or not Game.profile.get("alien_seen", false) or st.skin_alpha() < 0.9 \
			or str(st.cs.get("tag", "")) != str(CharLib.get_set(t112)["alien"]):
		print("112번: 거죽을 벗겼는데 외계인이 아님 ", p.get("alien", false), " ", p["name"], " ", st.skin_alpha())
		ok = false
	if board_txt != "" and not DB.ALIEN_NAME in board_txt:
		print("112번: 차트 이름이 안 바뀜")
		ok = false
	for it in p["items"]:
		if not it["removed"]:
			print("112번: 거죽에 붙은 물건이 남음")
			ok = false
	st.rotate_step(1)
	await _wait(0.9)
	await _snap("47j_alien_front_skin")
	# 거죽은 잠깐 있다가 3초에 걸쳐 사라짐
	guard = 0
	while st.skin_t >= 0.0 and st.skin_t < DB.ALIEN_FADE_HOLD + DB.ALIEN_FADE_SEC * 0.5 and guard < 400:
		await _wait(0.03)
		guard += 1
	var mid_a: float = st.skin_alpha()
	var mid_t: float = st.skin_t
	await _snap("47k_skin_fading")
	await _wait(DB.ALIEN_FADE_SEC * 0.5 + 0.4)
	await _snap("47l_skin_gone")
	if mid_t < 0.0 or mid_t > DB.ALIEN_FADE_HOLD + DB.ALIEN_FADE_SEC * 0.5 + 0.3:
		print("112번: 거죽이 너무 일찍 사라짐 ", mid_t)
		ok = false
	if mid_a < 0.25 or mid_a > 0.75 or st.skin_alpha() > 0.0 or st.skin_root != null:
		print("112번: 거죽이 3초에 걸쳐 사라지지 않음 ", mid_a, " ", st.skin_alpha())
		ok = false
	if not PatientGen.judge_scan(p)["ok"]:
		print("112번: 거죽을 벗겼는데 촬영이 안 됨")
		ok = false
	# 거죽을 쓴 채 촬영: 무조건 터지고 보랏빛 액체
	p = _shot_patient(6113, 31, [], "knee", t112)
	p["zipper"] = true
	p.erase("alien")
	p.erase("peeled")
	p["name"] = str(CharLib.get_set(t112)["name"])
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.4)
	w._on_touched("change", -1)
	await _wait(1.2)
	var pen13: int = int(Game.s["penalties"])
	w._on_scan()
	var goo := 0
	var shot_n := 0
	guard = 0
	while w.busy and guard < 400:
		await _wait(0.05)
		guard += 1
		var g := 0
		for f in st.scan.fx:
			if str(f["kind"]) == "goo":
				g += 1
		goo = maxi(goo, g)
		if g > 0 and shot_n < 4 and guard % 6 == 0:
			shot_n += 1
			await _snap("47m_alien_burst_%d" % shot_n)
	if goo < 100 or int(Game.s["penalties"]) <= pen13:
		print("112번: 거죽째 촬영했는데 보랏빛 폭발·징계가 없음 ", goo, " ", Game.s["penalties"])
		ok = false
	await _wait(0.5)
	# 한 번 벗긴 뒤: 절반은 처음부터 외계인 모습으로 옴 (이름은 읽을 수 없는 글자)
	Game.profile["alien_seen"] = true
	var ap := {}
	for i in 40:
		ap = PatientGen.make(71200 + i, 31, 8, false, t112)
		if ap.get("alien", false):
			break
	if not ap.get("alien", false):
		print("112번: 외계인 모습으로 오는 환자가 없음")
		ok = false
	else:
		Game.s["stop"] = ""
		w.running = true
		w.p = ap
		w.busy = false
		st.set_patient(ap)
		w.board.set_patient(ap, stage8)
		await _wait(0.5)
		await _snap("47n_alien_arrives")
		w._on_touched("change", -1)
		await _wait(2.0)
		await _snap("47o_alien_gown")
	Game.profile = keep_pf
	Game.save_profile()
	w.running = true
	w.busy = false
	return ok


## 115 집주인 (2026-12-14 사용자 "이녀석만 3d로 처리해줘"): 화면 없이 확인할 수 있는 것.
## 모델·깊이 표가 있는지, A/D 는 옆모습을 거쳐 출렁임 없이 반 바퀴, 커서는 기세가 실려 살짝 지나쳤다 돌아옴, 옆모습에는 못 세워 둠.
func _selftest_poly() -> bool:
	var ok := true
	var t115 := CharLib.tag_of("115")
	var c := CharLib.get_set(t115)
	if c.is_empty() or not c.has("model") or not DB.special(t115).get("poly", false) or not ("115" in DB.SPECIAL_CAST):
		print("115번 세트 오류")
		return false
	for a in c.get("accessories", []):
		if str(a["anchor"]).begins_with("ear") or str(a["item"]) in ["bobbypin", "snapclip", "pearlpin", "headband"]:
			print("115번: 귀도 머리카락도 없는데 ", a["item"], "@", a["anchor"])
			ok = false
	var st: Control = preload("res://scripts/work/character_stage.gd").new()
	st.size = Vector2(500, 668)
	add_child(st)
	var p := PatientGen.make(6115, 31, 8, false, t115)
	st.set_patient(p)
	var dt := 1.0 / 60.0
	if st.poly == null or st.poly.depth.is_empty() or st.poly.parts.size() != 4:
		print("115번: 3D 모델이나 깊이 표를 못 읽음")
		_free_stage(st)
		return false
	for nm in ["head", "nude", "gown", "street"]:
		if not st.poly.parts.has(nm):
			print("115번: 모델에 덩어리가 없음 ", nm)
			ok = false
	# 일반 환자는 3D 모델이 없어야 함
	var st2: Control = preload("res://scripts/work/character_stage.gd").new()
	add_child(st2)
	st2.set_patient(PatientGen.make(6001, 31, 8, false, CharLib.tag_of("01")))
	if st2.poly != null:
		print("115번이 아닌데 3D 모델이 붙음")
		ok = false
	_free_stage(st2)
	# A/D: 옆모습을 지나 뒤로. 뒤돌아가는 일 없이 한 방향으로, 끝나면 판 그림
	st._process(dt)
	if st.poly_shown:
		print("115번: 서 있는데 판 그림이 아님")
		ok = false
	st.rotate_step(1)
	var side := false
	var one_way := true
	var last := 0.0
	var t90 := -1
	for i in 240:
		st._process(dt)
		if st.yaw < last - 0.000001:
			one_way = false
		last = st.yaw
		if abs(st.yaw - PI * 0.5) < 0.35 and st.poly_shown:
			side = true
		if t90 < 0 and st.yaw > PI * 0.9:
			t90 = i
	if not side or not one_way or st.yaw != PI or st.poly_shown or st.facing != "back" or t90 < 8 or t90 > 36:
		print("115번 A/D 오류: 옆모습 ", side, " 한 방향 ", one_way, " 끝 ", st.yaw, " 3D 표시 ", st.poly_shown, " 90%까지 ", t90, " 프레임")
		ok = false
	# 커서로 옆모습까지 끌고 가서 멈추고 있으면: 잠깐은 옆을 보지만 곧 가까운 앞/뒤로 돌아감
	st.left_down = true
	st.drag_mode = "spin"
	st.poly_mode = "drag"
	st.poly_drag = PI + 1.4
	st.poly_still = 0.0
	for i in 14:
		st._process(dt)
	var held: float = st.yaw - PI
	for i in 120:
		st._process(dt)
	if held < 1.0 or abs(st.yaw - PI) > 0.03:
		print("115번: 옆모습에 세워 둘 수 있음 ", held, " → ", st.yaw - PI)
		ok = false
	# 휘두르다 놓으면: 기세가 실려 반 바퀴를 넘어갔다가 돌아와 앞에 섬 (A/D 와 다른 박자)
	st.poly_drag = PI + 1.2
	st.poly_still = 0.0
	for i in 5:
		st._process(dt)
	st.yaw_vel = 11.0
	st.left_down = false
	st._end_spin()
	st.drag_mode = ""
	var peak := 0.0
	for i in 300:
		st._process(dt)
		peak = maxf(peak, st.yaw)
	if st.yaw != TAU or peak < TAU + 0.03 or peak > TAU + 0.6 or st.poly_shown:
		print("115번 커서 놓기 오류: 끝 ", st.yaw, " 가장 멀리 ", peak - TAU)
		ok = false
	# 환복: 3D 모델도 검사복으로, 물건 조각은 옷에 맞춰 다시 얹힘
	st.change_clothes()
	st.yaw = 0.6
	st.yaw_target = 0.6
	st.yaw_vel = 0.0
	st._process(dt)
	if not st.poly_shown or st.poly.cur_outfit != "gown" or not st.poly.parts["gown"].visible or st.poly.parts["street"].visible:
		print("115번: 환복 뒤 3D 모델 옷이 안 바뀜")
		ok = false
	_free_stage(st)
	return ok


## 도는 모습을 30장/초로 찍어 둠 (SHOT_GIF=1 일 때만. 화면 없는 서버는 느려서, 시간을 손으로 한 칸씩 넘기며 찍음)
## 순서: A/D 두 번 → 커서로 천천히 끌다 휙 놓기 → 커서로 옆까지 끌고 멈춰 있기. 파일 이름 film_<장면>_<번호>.png
func _poly_film(w: Control) -> void:
	var st: Control = w.stage
	var dt := 1.0 / 30.0
	st.set_process(false)
	st.yaw = 0.0
	st.yaw_target = 0.0
	st.yaw_vel = 0.0
	var cnt := [0]          # 람다는 바깥 변수를 값으로 가져가므로 번호는 배열에 담아 넘김
	var step := func(tag: String) -> void:
		st._process(dt)
		await _snap("film_%s_%03d" % [tag, cnt[0]])
		cnt[0] += 1
	for i in 8:
		await step.call("key")
	for k in 2:
		st.rotate_step(1)
		for i in 28:
			await step.call("key")
	st.yaw = 0.0
	st.yaw_target = 0.0
	cnt[0] = 0
	for i in 6:
		await step.call("drag")
	# 손: 천천히 끌다가(0.5초) 빠르게 휙(0.2초) 하고 놓음
	st.left_down = true
	st.drag_mode = "spin"
	st.poly_mode = "drag"
	st.poly_drag = 0.0
	for i in 21:
		st.poly_drag += 0.035 if i < 15 else 0.33
		st.poly_still = 0.0
		await step.call("drag")
	st.left_down = false
	st._end_spin()
	st.drag_mode = ""
	for i in 40:
		await step.call("drag")
	st.yaw = 0.0
	st.yaw_target = 0.0
	st.yaw_vel = 0.0
	cnt[0] = 0
	for i in 6:
		await step.call("hold")
	st.left_down = true
	st.drag_mode = "spin"
	st.poly_mode = "drag"
	st.poly_drag = 0.0
	for i in 54:
		if i < 14:
			st.poly_drag += 0.1
			st.poly_still = 0.0
		await step.call("hold")
	st.left_down = false
	st._end_spin()
	st.drag_mode = ""
	for i in 10:
		await step.call("hold")
	st.set_process(true)
	st.yaw = 0.0
	st.yaw_target = 0.0
	st.yaw_vel = 0.0


## 점검용 무대 치우기. 화면 없는 실행에서는 그림이 붙은 채로 지우면 엔진이 오류 줄을 잔뜩 찍으므로 먼저 떼어 냄
func _free_stage(st: Control) -> void:
	for n in st.find_children("*", "MeshInstance3D", true, false):
		n.material_override = null
		n.mesh = null
	st.free()


## 무대 그림 두 장이 얼마나 다른지 (색 차이 평균 0~255, 눈에 띄게 다른 칸의 비율)
func _stage_diff(a: Image, b: Image) -> Array:
	var sum := 0.0
	var off := 0
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d: float = (abs(ca.r - cb.r) + abs(ca.g - cb.g) + abs(ca.b - cb.b)) * 85.0 + abs(ca.a - cb.a) * 255.0
			sum += d
			n += 1
			if d > 40.0:
				off += 1
	return [sum / maxf(1.0, n), float(off) / maxf(1.0, n)]


func _stage_image(st: Control) -> Image:
	await RenderingServer.frame_post_draw
	return st.vp.get_texture().get_image()


## 115 집주인 (2026-12-14 사용자): 혼자만 로우 폴리 3D. 돌릴 때 옆모습을 거쳐 부드럽게 돌고, 옆모습에 세워 둘 수는 없음.
## 서 있을 때의 판 그림과 도는 3D 모델이 티 없이 이어지는지, A/D 와 커서의 박자가 다른지, 물건·돋보기·환복이 같이 도는지.
func _shots_poly(w: Control) -> bool:
	var st: Control = w.stage
	var ok := true
	var stage8 := 8
	w.running = true
	w.mag.dock()
	st._zoom_to(1.0, st.size * 0.5)
	var t115 := CharLib.tag_of("115")
	var p := _shot_patient(6115, 31, [["glasses", "face"], ["necklace", "neck"], ["watch", "wrist_r"], ["ring", "hand_l"],
		["anklet", "ankle_r"], ["navelpierce", "belly"], ["fentanyl", "back_upper"]], "knee", t115)
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, stage8)
	await _wait(0.6)
	await _snap("50a_poly_street_front")
	if st.poly == null or st.poly_shown:
		print("115번: 3D 모델이 없거나, 서 있는데 판 그림이 아님")
		return false
	# 이음매: 똑바로 선 판 그림과, 아주 조금 돌린 3D 모델이 같은 그림인지 (앞·뒤, 옷마다)
	for side in [0.0, PI]:
		st.yaw = side
		st.yaw_target = side
		st.yaw_vel = 0.0
		await _wait(0.15)
		var flat: Image = await _stage_image(st)
		st.yaw = side + 0.004
		st.yaw_target = st.yaw
		await _wait(0.15)
		var solid: Image = await _stage_image(st)
		var df := _stage_diff(flat, solid)
		print("115번 이음매 일상복 ", "앞" if side == 0.0 else "뒤", ": 평균 차이 %.2f, 다른 칸 %.2f%%" % [df[0], df[1] * 100.0], " 3D 표시 ", st.poly_shown)
		if not st.poly_shown or df[0] > 2.5 or df[1] > 0.03:
			ok = false
	# 돌린 모습 (옆모습을 거쳐 감): 사진을 찍으려고 각도를 붙잡아 둠
	var names := {30: "b", 60: "c", 90: "d", 120: "e", 150: "f", 180: "g", 270: "h"}
	for deg in names:
		st.yaw = deg_to_rad(float(deg))
		st.yaw_target = st.yaw
		st.yaw_vel = 0.0
		await _wait(0.2)
		await _snap("50%s_poly_street_%03d" % [names[deg], deg])
	st.yaw = 0.0
	st.yaw_target = 0.0
	await _wait(0.2)
	# A/D: 반 바퀴를 매끈하게. 도중에 옆모습을 지나가고, 끝나면 판 그림으로 돌아옴
	var trace_key: Array = []
	st.rotate_step(1)
	var seen_side := false
	for i in 90:
		await get_tree().process_frame
		trace_key.append(st.yaw)
		if abs(st.yaw - PI * 0.5) < 0.5:
			seen_side = true
		if st.yaw == st.yaw_target:
			break
	var key_frames := trace_key.size()
	print("115번 A/D: ", key_frames, " 프레임, 옆모습 지남 ", seen_side, ", 끝 ", snappedf(st.yaw, 0.001))
	if not seen_side or abs(st.yaw - PI) > 0.001:
		ok = false
	await _wait(0.2)
	if st.poly_shown or st.facing != "back":
		print("115번: 뒤로 돈 뒤 판 그림으로 안 돌아옴")
		ok = false
	await _snap("50i_poly_street_back_rest")
	st.rotate_step(1)
	await _wait(1.2)
	st.yaw = 0.0
	st.yaw_target = 0.0
	# 커서: 빨리 휘두르고 놓으면 기세가 실려 반 바퀴를 넘어갔다 돌아옴 (A/D 보다 빠르기 변화가 큼)
	var c: Vector2 = st.position + st.size * 0.5
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = c + Vector2(-90, 0)
	down.global_position = down.position
	Input.parse_input_event(down)
	await _wait(0.05)
	var prev: Vector2 = down.position
	var vmax_drag := 0.0
	var last_yaw: float = st.yaw
	for i in 9:
		var mm := InputEventMouseMotion.new()
		mm.position = c + Vector2(-90.0 + 20.0 * (i + 1), 0)
		mm.global_position = mm.position
		mm.relative = mm.position - prev
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		prev = mm.position
		Input.parse_input_event(mm)
		await get_tree().process_frame
		await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = prev
	up.global_position = prev
	Input.parse_input_event(up)
	var peak := 0.0
	var snapped := false
	for i in 120:
		await get_tree().process_frame
		peak = maxf(peak, st.yaw)
		vmax_drag = maxf(vmax_drag, abs(st.yaw - last_yaw))
		last_yaw = st.yaw
		if not snapped and st.yaw > PI * 0.45:
			snapped = true
			await _snap("50j_poly_cursor_fling")
		if st.yaw == st.yaw_target and st.yaw_vel == 0.0:
			break
	print("115번 커서 휘두르기: 끝 ", snappedf(st.yaw, 0.001), ", 가장 멀리 ", snappedf(peak, 0.001))
	if abs(st.yaw - PI) > 0.001 or peak < PI + 0.02:
		print("115번: 커서로 휘둘렀는데 기세가 안 실림")
		ok = false
	st.yaw = 0.0
	st.yaw_target = 0.0
	st.yaw_vel = 0.0
	await _wait(0.2)
	# 옆모습에 세워 둘 수 없음: 옆까지 끌고 가서 손을 멈추고 있으면 가까운 앞/뒤로 돌아감
	down = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = c + Vector2(-60, 0)
	down.global_position = down.position
	Input.parse_input_event(down)
	await _wait(0.05)
	prev = down.position
	for i in 10:
		var mm2 := InputEventMouseMotion.new()
		mm2.position = c + Vector2(-60.0 + 10.4 * (i + 1), 0)       # 104px = 1.3 rad (옆모습 조금 못 미쳐)
		mm2.global_position = mm2.position
		mm2.relative = mm2.position - prev
		mm2.button_mask = MOUSE_BUTTON_MASK_LEFT
		prev = mm2.position
		Input.parse_input_event(mm2)
		await _wait(0.03)
	await _wait(0.12)
	var held: float = st.yaw
	await _snap("50k_poly_cursor_side_hold")
	await _wait(1.3)
	print("115번 옆에서 멈춤: 끌어 둔 각도 ", snappedf(held, 0.01), " → 1.3초 뒤 ", snappedf(st.yaw, 0.01))
	if held < 0.9 or abs(st.yaw) > 0.05:
		print("115번: 옆모습에 세워 둘 수 있음")
		ok = false
	up = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = prev
	up.global_position = prev
	Input.parse_input_event(up)
	await _wait(0.5)
	if OS.get_environment("SHOT_GIF") != "":
		await _poly_film(w)
	# 환복: 판 그림에서 섬광 → 검사복. 그 뒤 이음매·돌린 모습
	w._on_touched("change", -1)
	await _wait(2.2)
	await _snap("50l_poly_gown_front")
	for side in [0.0, PI]:
		st.yaw = side
		st.yaw_target = side
		st.yaw_vel = 0.0
		await _wait(0.15)
		var flat2: Image = await _stage_image(st)
		st.yaw = side + 0.004
		st.yaw_target = st.yaw
		await _wait(0.15)
		var solid2: Image = await _stage_image(st)
		var df2 := _stage_diff(flat2, solid2)
		print("115번 이음매 검사복 ", "앞" if side == 0.0 else "뒤", ": 평균 차이 %.2f, 다른 칸 %.2f%%" % [df2[0], df2[1] * 100.0])
		if df2[0] > 2.5 or df2[1] > 0.03:
			ok = false
	for deg in [45, 90, 135, 180]:
		st.yaw = deg_to_rad(float(deg))
		st.yaw_target = st.yaw
		await _wait(0.2)
		await _snap("50m_poly_gown_%03d" % deg)
	# 돋보기: 서 있을 때도 도는 중에도 검사복이 걷히고 속의 물건이 보임
	st.yaw = 0.0
	st.yaw_target = 0.0
	await _wait(0.2)
	var belly: Vector2 = st.px_to_screen("front", CharLib.landmark(st.cs, "front", "belly"))
	w.mag.place_lens_at(st.position + belly)
	await _wait(0.4)
	await _snap("50n_poly_lens_rest")
	var lens_flat: Image = await _stage_image(st)
	st.yaw = 0.004
	st.yaw_target = st.yaw
	await _wait(0.15)
	var lens_solid: Image = await _stage_image(st)
	var df3 := _stage_diff(lens_flat, lens_solid)
	if OS.get_environment("SHOT_SEAM") != "":
		lens_flat.save_png(shots_dir.path_join("50z_seam_flat.png"))
		lens_solid.save_png(shots_dir.path_join("50z_seam_solid.png"))
	print("115번 이음매 돋보기: 평균 차이 %.2f, 다른 칸 %.2f%%" % [df3[0], df3[1] * 100.0])
	if df3[0] > 2.5 or df3[1] > 0.03:
		ok = false
	st.yaw = deg_to_rad(40.0)
	st.yaw_target = st.yaw
	await _wait(0.2)
	await _snap("50o_poly_lens_turn")
	st.yaw = 0.0
	st.yaw_target = 0.0
	w.mag.dock()
	await _wait(0.4)
	# 물건 떼기: 다른 환자와 똑같이 눌러서 뗌. 뗀 물건은 도는 모습에서도 사라짐
	if not await _show_pick(w, "glasses", "face", "front", 2.2, "50p_poly_pick_glasses"):
		print("115번: 안경이 안 떼짐")
		ok = false
	await _wait(0.8)
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.7)
	st.yaw = deg_to_rad(25.0)
	st.yaw_target = st.yaw
	await _wait(0.2)
	await _snap("50q_poly_after_pick_turn")
	st.yaw = 0.0
	st.yaw_target = 0.0
	await _wait(0.3)
	# 촬영: 반쯤 돌려 둔 채 눌러도 판 그림으로 돌아와 다른 환자와 똑같이 진행 (시계를 안 뗐으니 사고)
	st.yaw = 1.2
	st.yaw_target = PI
	st.poly_mode = "key"
	await get_tree().process_frame
	var pen15: int = int(Game.s["penalties"])
	w._on_scan()
	var guard := 0
	var shot_n := 0
	var poly_seen := false
	while w.busy and guard < 400:
		await _wait(0.05)
		guard += 1
		if st.scan.active and st.poly_shown:
			poly_seen = true
		if guard in [14, 40, 70] :
			shot_n += 1
			await _snap("50r_poly_scan_%d" % shot_n)
	if poly_seen or int(Game.s["penalties"]) <= pen15:
		print("115번 촬영 오류: 촬영 중 3D 표시 ", poly_seen, " 패널티 ", pen15, " → ", Game.s["penalties"])
		ok = false
	await _wait(0.5)
	w.running = true
	w.busy = false
	return ok


## 운영자 모드 (2026-12-13 사용자): 평소엔 운영자용 버튼이 없고, 설정 창의 "소리 · 화면" 버튼을 다섯 번 누르면 켜짐
func _shots_operator() -> bool:
	var ok := true
	Game.operator = false
	Game.special_only = false
	_title()
	await _wait(0.5)
	await _snap("48a_title_normal")
	var has_op := func() -> bool:
		for b in cur.find_children("*", "Button", true, false):
			if (b as Button).text in ["저장 없이 출근", "특수 캐릭터만 등장"]:
				return true
		return false
	if has_op.call():
		print("운영자 모드가 꺼져 있는데 운영자용 버튼이 보임")
		ok = false
	_open_settings(cur)
	await _wait(0.3)
	await _snap("48b_settings_reset_button")
	var sp: Control = null
	for ch in cur.get_children():
		if ch is SettingsPanel:
			sp = ch
	var tabb: Button = sp.tab_btns[0]
	for i in DB.OPERATOR_TAPS:
		await _tap(tabb.global_position + tabb.size * 0.5)
		await _wait(0.1)
	await _snap("48c_settings_operator_on")
	if not Game.operator:
		print("버튼을 다섯 번 눌렀는데 운영자 모드가 안 켜짐")
		ok = false
	sp._ask_reset()
	await _wait(0.3)
	await _snap("48d_reset_confirm")
	sp.closed.emit()
	await _wait(0.5)
	await _snap("48e_title_operator")
	if not has_op.call():
		print("운영자 모드를 켰는데 버튼이 안 보임")
		ok = false
	var ck: CheckBox = cur.get_meta("special_only_box", null)
	if ck == null:
		ok = false
	else:
		await _tap(ck.global_position + Vector2(14, ck.size.y * 0.5))
		await _wait(0.2)
		await _snap("48f_special_only_checked")
		if not Game.special_only:
			print("체크 상자를 눌렀는데 안 켜짐")
			ok = false
	# 특수 캐릭터만 등장 판: 근무 화면에 "비저장", 끝나면 랭킹 등록 없이 타이틀로, 도감 파일은 그대로
	var disk0 := FileAccess.get_file_as_string(Game.PROFILE_PATH)
	var dex0: Dictionary = (Game.profile.get("dex_chars", {}) as Dictionary).duplicate(true)
	_start_radio()
	await _wait(2.8)
	var met: bool = Game.nosave and (Game.profile.get("dex_chars", {}) as Dictionary) != dex0      # 이 판 안에서는 만난 기록이 생김
	await _snap("48g_special_only_run")
	if cur.get("running") != null:
		cur.running = false
	_result("quit")
	await _wait(0.4)
	await _snap("48h_special_only_result")
	_title()
	await _wait(0.3)
	var clean: bool = not Game.nosave and (Game.profile.get("dex_chars", {}) as Dictionary) == dex0 \
		and FileAccess.get_file_as_string(Game.PROFILE_PATH) == disk0
	if not met or not clean:
		print("특수 캐릭터만 등장 판의 기록 오류 met=", met, " clean=", clean)
		ok = false
	Game.operator = false
	Game.special_only = false
	return ok


func _shots_collar(w: Control) -> bool:
	var collar_ok := false
	var st: Control = w.stage
	var p: Dictionary
	var ltag := CharLib.tag_of("101")
	if ltag != "" and CharLib.has_acc(CharLib.get_set(ltag), "collar", "collar"):
		p = _shot_patient(5006, 27, [["collar", "collar"], ["watch", "wrist_l"]], "knee", ltag)
		w.p = p
		w.busy = false
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(27))
		# 마이크로칩: 과거력 + 등록 카드 + 장비회사 콜
		var chip: Dictionary = DB.MICROCHIP
		var cline: String = chip["line"] % 2016
		p["history"] = [cline, "2023년 건강검진 (이상 없음)"]
		p["cards"] = [{"holder": p["name"], "birth": p["birth"], "device": chip["name"], "model": chip["model"], "label": "MR Conditional", "issued": "2016-05", "flaw": ""}]
		p["card_note"] = ""
		p["vendor"] = {"need": true, "ok": true, "called": false, "device": chip["name"], "say": DB.MICROCHIP_LINES["ok"][1]}
		w.board.set_patient(p, DB.stage_of(27))
		await _wait(0.5)
		await _snap("29g_collar_street")
		w.board.tab = "card"
		w.board.refresh()
		await _wait(0.2)
		await _snap("29g2_chip_card")
		w._on_vendor()
		await _wait(DB.VENDOR_CALL_SEC + 0.8)
		await _snap("29g3_chip_call_ok")
		w.board.tab = "chart"
		w.board.refresh()
		st.yaw = PI
		st.yaw_target = PI
		st._apply_camera()
		await _wait(0.3)
		await _snap("29h_collar_back")
		st.yaw = 0.0
		st.yaw_target = 0.0
		p["changed"] = true
		st._compose()
		st._swap_cores()
		st._apply_camera()
		await _wait(0.3)
		await _snap("29i_collar_gown")
		var lac = CharLib.acc(st.cs, "collar", "collar")
		var lr: Rect2 = st._item_screen_rect(lac["front"], "front")
		var lbefore: String = str(st.cs["tag"])
		await _tap(st.position + lr.get_center())
		await _wait(0.25)
		await _snap("29j_collar_flying")
		await _wait(1.2)
		collar_ok = p["items"][0]["removed"] and str(st.cs["tag"]) != lbefore and p.get("collar_off", false)
		await _snap("29k_collar_removed")
	return collar_ok


## 2026-12-30 새 액세서리 9종 (사용자: "악세서리 종류 추가하고"): 무선 이어폰 · 스마트 반지 · 활동량 밴드 · 군번줄 · 진주 목걸이 ·
## 은비녀 · 코걸이 · 검사복 주머니 속 열쇠 꾸러미 · 붙이는 핫팩
const ACC9 := ["earbud", "smartring", "fitband", "dogtag", "pearls", "binyeo", "septum", "pocketkeys", "hotpack"]


func _selftest_acc9() -> bool:
	var ok := true
	var by_id := {}
	for it in DB.ITEMS:
		by_id[str(it["id"])] = it
	# 그림: 일반 캐릭터 100명 가운데 몇 명에게 맞춰 구워졌는지 (머리 모양·귀가 덮인 정도에 따라 빠지는 캐릭터가 있음)
	var need := {"earbud": 80, "smartring": 70, "fitband": 80, "dogtag": 80, "pearls": 80, "binyeo": 60, "septum": 85, "pocketkeys": 85, "hotpack": 80}
	var have := {}
	for id in ACC9:
		have[id] = 0
		if not by_id.has(id):
			print("새 액세서리: DB.ITEMS 에 없음 ", id)
			return false
		var it: Dictionary = by_id[id]
		if DB.why_for(str(it["name"])) == "" or not Sfx.streams.has(Sfx.item_sound_name(it)):
			print("새 액세서리: 설명이나 소리가 없음 ", id)
			ok = false
	for tag in CharLib.tags():
		if DB.is_special(str(tag)) or DB.is_karma(str(tag)):
			continue
		var cs := CharLib.get_set(str(tag))
		for id in ACC9:
			for an in by_id[id]["anchors"]:
				if CharLib.has_acc(cs, id, str(an)):
					have[id] += 1
					break
	for id in ACC9:
		if int(have[id]) < int(need[id]):
			print("새 액세서리: 그림이 있는 캐릭터가 적음 ", id, " ", have[id], "/", need[id])
			ok = false
	if DB.why_for("붙이는 핫팩") != DB.WHY["hotpack"] or DB.why_for("진주 목걸이") != DB.WHY["collar"] or DB.why_for("스마트 반지") != DB.WHY["device"] \
			or DB.why_for("검사복 주머니 속 열쇠 꾸러미") != DB.WHY["pocket"] or DB.why_for("무선 이어폰") != DB.WHY["device"] or DB.why_for("은비녀") != DB.WHY["hairpin"]:
		print("새 액세서리: 놓쳤을 때 설명이 엉뚱함")
		ok = false
	# 뽑기: 9종 모두 나오고, 열쇠는 검사복 주머니 물건, 핫팩은 검사복 속에서 떼는 물건, 비녀는 45세부터, 진주는 여성에게 훨씬 자주
	var seen := {}
	var pearl := {"F": [0, 0], "M": [0, 0]}
	for i in 4000:
		var gp := PatientGen.make(930000 + i * 3, DB.LAST_DAY, DB.MAX_STAGE)
		if DB.is_special(str(gp.get("char", ""))):
			continue
		if int(gp["age"]) >= 19:
			pearl[gp["sex"]][1] += 1
		for it in gp["items"]:
			var id := str(it["id"])
			if not id in ACC9:
				continue
			seen[id] = int(seen.get(id, 0)) + 1
			if id == "pocketkeys" and (not it.get("gown_only", false) or not str(it["anchor"]).begins_with("hip_")):
				ok = false
			if id == "hotpack" and (str(it["layer"]) != "under" or str(it["action"]) != "peel" or str(it["destroy"]) != "burn" or not str(it["anchor"]) in ["belly", "spine"]):
				ok = false
			if id == "binyeo" and int(gp["age"]) < 45:
				ok = false
			if id in ["smartring", "dogtag", "pearls"] and int(gp["age"]) < 19:
				ok = false
			if id == "pearls":
				pearl[gp["sex"]][0] += 1
	for id in ACC9:
		if int(seen.get(id, 0)) < 8:
			print("새 액세서리: 거의 안 나옴 ", id, " ", seen.get(id, 0))
			ok = false
	var pf: float = float(pearl["F"][0]) / maxf(1.0, pearl["F"][1])
	var pm: float = float(pearl["M"][0]) / maxf(1.0, pearl["M"][1])
	if pf < pm * 4.0:
		print("새 액세서리: 진주 목걸이 빈도 여 %.3f 남 %.3f" % [pf, pm])
		ok = false
	# 1일차(단계 0)에는 이어폰·반지·밴드·군번줄·진주만, 핫팩은 3일차(단계 2)부터
	for i in 600:
		var p0 := PatientGen.make(940000 + i, 1, 0)
		for it in p0["items"]:
			if str(it["id"]) in ["binyeo", "septum", "pocketkeys", "hotpack"]:
				print("새 액세서리: 1일차에 ", it["id"])
				ok = false
		var p1 := PatientGen.make(950000 + i, 2, 1)
		for it in p1["items"]:
			if str(it["id"]) == "hotpack":
				print("새 액세서리: 2일차에 핫팩")
				ok = false
	# 그대로 촬영하면 사고: 이어폰은 폭발, 핫팩은 화상
	for pair in [["earbud", "explode"], ["hotpack", "burn"], ["pocketkeys", "projectile"]]:
		var found := false
		for i in 400:
			var q := PatientGen.make(960000 + i * 7, DB.LAST_DAY, DB.MAX_STAGE)
			if q["refer"] or DB.is_special(str(q.get("char", ""))):
				continue
			var has := false
			for it in q["items"]:
				has = has or str(it["id"]) == pair[0]
			if not has:
				continue
			q["changed"] = true
			var j: Dictionary = PatientGen.judge_scan(q)
			for h in j["hits"]:
				if str(h.get("destroy", "")) == pair[1]:
					found = true
			if found:
				break
		if not found:
			print("새 액세서리: 그대로 촬영해도 사고가 안 남 ", pair[0])
			ok = false
	return ok


## 새 액세서리 9종 화면 (SHOT_ONLY=acc9, SHOT_CAST=번호들, 97a~97g): 일상복·검사복 앞, 얼굴·손·주머니 확대, 돋보기로 본 핫팩, 뒤(비녀·진주 잠금쇠·허리 핫팩)
func _shots_acc9() -> bool:
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	var keep_tut: bool = Game.tutorial
	Game.tutorial = true            # 켜 두면 저장 파일에 쓰지 않음
	Game.mode = "career"
	Game.s = Game._blank()
	var w: Control = WorkScreen.new()
	_show(w)
	Game.s["day"] = 9
	w.begin(true)
	await _wait(0.3)
	var st = w.stage
	var tags: Array = _shot_cast() if OS.get_environment("SHOT_CAST") != "" else [CharLib.tag_of("01"), CharLib.tag_of("80")]
	var ok := true
	for tag in tags:
		var cs_t := CharLib.get_set(str(tag))
		var no := str(tag).get_slice("_", 0)
		# 목걸이는 한 번에 하나라 두 묶음으로: A = 진주, B = 군번줄 (뒤에서는 A 의 허리 핫팩, B 의 비녀)
		var sets := [
			[["earbud", "ear_r"], ["septum", "nose"], ["pearls", "neck"], ["smartring", "hand_l"], ["fitband", "wrist_r"], ["pocketkeys", "hip_l"], ["hotpack", "belly"], ["binyeo", "hair_back"]],
			[["earbud", "ear_l"], ["dogtag", "neck"], ["fitband", "wrist_l"], ["smartring", "hand_r"], ["pocketkeys", "hip_r"], ["hotpack", "spine"]]]
		for k in sets.size():
			var want: Array = sets[k]
			var ab := "ab"[k]
			var p := _shot_patient(5030 + k, 9, want, "knee", tag)
			var room := 0
			for pr in want:
				if CharLib.has_acc(cs_t, pr[0], pr[1]):
					room += 1
			if p["items"].size() != room:
				print("  acc9: 물건이 다 안 붙음 ", tag, " ", p["items"].size(), "/", room)
				ok = false
			p["changed"] = false
			w.p = p
			w.busy = false
			Game.s["in_patient"] = true
			st.set_patient(p)
			w.board.set_patient(p, DB.stage_of(9))
			await _wait(0.5)
			await _snap("97a_acc9_%s%s_street" % [no, ab])
			p["changed"] = true
			st.set_patient(p)
			await _wait(0.5)
			await _snap("97b_acc9_%s%s_gown_front" % [no, ab])
			if k == 0:
				var ear = CharLib.acc(st.cs, "earbud", "ear_r")
				if ear and ear.has("front"):
					st._zoom_to(3.0, st._item_screen_rect(ear["front"], "front").get_center())
					await _wait(0.9)
					await _snap("97c_acc9_%s_face" % no)
					st._zoom_to(1.0, st.size * 0.5)
					await _wait(0.8)
				var key = CharLib.acc(st.cs, "pocketkeys", "hip_l")
				if key and key.has("front"):
					st._zoom_to(2.4, st._item_screen_rect(key["front"], "front").get_center())
					await _wait(0.9)
					await _snap("97d_acc9_%s_pocket_hand" % no)
					st._zoom_to(1.0, st.size * 0.5)
					await _wait(0.8)
				# 검사복 속 핫팩: 돋보기를 대고 눌러 뗌
				var hp = CharLib.acc(st.cs, "hotpack", "belly")
				var idx := -1
				for i in p["items"].size():
					if p["items"][i]["id"] == "hotpack":
						idx = i
				if idx >= 0 and hp and hp.has("front"):
					var at: Vector2 = st.position + st._item_screen_rect(hp["front"], "front").get_center()
					w.mag.place_lens_at(at)
					await _wait(0.3)
					await _snap("97e_acc9_%s_hotpack_lens" % no)
					await _tap(at)
					await _wait(0.4)
					if not p["items"][idx]["removed"]:
						print("  acc9: 돋보기 속 핫팩이 안 떼어짐 ", tag)
						ok = false
					w.mag.dock()
					await _wait(0.2)
			st.rotate_step(1)
			await _wait(0.9)
			await _snap("97f_acc9_%s%s_back" % [no, ab])
			if k == 1:
				var hb = CharLib.acc(st.cs, "hotpack", "spine")
				if hb and hb.has("back"):
					w.mag.place_lens_at(st.position + st._item_screen_rect(hb["back"], "back").get_center())
					await _wait(0.3)
					await _snap("97g_acc9_%s_back_hotpack_lens" % no)
					w.mag.dock()
			st.rotate_step(-1)
			await _wait(0.9)
	w.queue_free()
	Game.mode = keep_mode
	Game.s = keep_s
	Game.tutorial = keep_tut
	return ok


## 2026-12-28 다시 그린 액세서리·문신 화면 (SHOT_ONLY=ink, SHOT_CAST=번호들, 96a~96e): 새 문신 4종(단검·연꽃·하트·나비)과
## 다시 그린 날개·팔 띠가 캐릭터에 붙는지, 검사복 속 문신은 돋보기를 댄 채 찬 물수건으로 닦이는지
func _shots_ink() -> bool:
	var keep_mode: String = Game.mode
	var keep_s: Dictionary = Game.s
	var keep_tut: bool = Game.tutorial
	Game.tutorial = true            # 켜 두면 저장 파일에 쓰지 않음
	Game.mode = "career"
	Game.s = Game._blank()
	var w: Control = WorkScreen.new()
	_show(w)
	Game.s["day"] = 9
	w.begin(true)
	await _wait(0.3)
	var st = w.stage
	var want := [["tattoo_arm", "forearm_r"], ["tattoo_tribal", "arm_upper_l"], ["tattoo_rose", "neck_side_r"], ["tattoo_lotus", "chest"],
		["tattoo_heart", "thigh"], ["tattoo_dagger", "calf_l"], ["tattoo_back", "back_upper"], ["tattoo_butterfly", "spine"],
		["bracelet", "wrist_l"], ["necklace", "neck"], ["hairclaw", "hair_back"]]
	var tags: Array = _shot_cast() if OS.get_environment("SHOT_CAST") != "" else [CharLib.tag_of("01"), CharLib.tag_of("02")]
	var ok := true
	for tag in tags:
		var cs_t := CharLib.get_set(str(tag))
		var p := _shot_patient(5004, 9, want, "knee", tag)
		var room := 0
		for pr in want:
			if CharLib.has_acc(cs_t, pr[0], pr[1]):
				room += 1
		if p["items"].size() != room:
			print("  ink: 물건이 다 안 붙음 ", tag, " ", p["items"].size(), "/", room)
			ok = false
		var no := str(tag).substr(0, 2)
		p["changed"] = false
		w.p = p
		w.busy = false
		Game.s["in_patient"] = true
		st.set_patient(p)
		w.board.set_patient(p, DB.stage_of(9))
		await _wait(0.5)
		await _snap("96a_ink_%s_street" % no)
		p["changed"] = true
		st.set_patient(p)
		await _wait(0.5)
		await _snap("96b_ink_%s_gown_front" % no)
		# 검사복 속 문신: 돋보기를 대고 찬 물수건
		for pair in [["tattoo_lotus", "chest", "96c"], ["tattoo_heart", "thigh", "96d"]]:
			var a = CharLib.acc(st.cs, pair[0], pair[1])
			var idx := -1
			for i in p["items"].size():
				if p["items"][i]["id"] == pair[0]:
					idx = i
			if idx < 0 or not a or not a.has("front"):
				continue
			var at: Vector2 = st.position + st._item_screen_rect(a["front"], "front").get_center()
			w.mag.place_lens_at(at)
			await _wait(0.3)
			await _snap("%s_ink_%s_%s_lens" % [pair[2], no, pair[0]])
			if not p["items"][idx]["removed"]:      # 검사복 밖으로 드러난 캐릭터는 렌즈 없이도 닦임
				await _drag(w.towel.get_global_rect().get_center(), at)
				await _wait(0.5)
			if not p["items"][idx].get("cooled", false):
				print("  ink: 검사복 속 문신이 안 닦임 ", tag, " ", pair[0])
				ok = false
			w.mag.dock()
			await _wait(0.2)
		st.rotate_step(1)
		await _wait(0.9)
		var wing = CharLib.acc(st.cs, "tattoo_back", "back_upper")
		if wing and wing.has("back"):
			w.mag.place_lens_at(st.position + st._item_screen_rect(wing["back"], "back").get_center())
			await _wait(0.3)
		await _snap("96e_ink_%s_back_wings" % no)
		var bf = CharLib.acc(st.cs, "tattoo_butterfly", "spine")
		if bf and bf.has("back"):
			w.mag.place_lens_at(st.position + st._item_screen_rect(bf["back"], "back").get_center())
			await _wait(0.3)
			await _snap("96f_ink_%s_back_butterfly" % no)
		w.mag.dock()
		st.rotate_step(-1)
		await _wait(0.9)
	w.queue_free()
	Game.mode = keep_mode
	Game.s = keep_s
	Game.tutorial = keep_tut
	return ok


## 2026-12-28 다듬기 화면 (SHOT_ONLY=polish2, 90a~94b): 타이틀 안내문 줄바꿈, 말풍선 꼬리와 등장, 떼는 순간 하얀 번쩍임,
## 상단 돈 숫자 굴리기, 무사히 끝나는 촬영의 표시등·보어 빛·완료 반짝임, 급여명세서 줄이 차례로 찍힘
func _shots_polish2() -> bool:
	var ok := true
	_title()
	await _wait(0.4)
	await _snap("90a_title_disclaimer")
	Game.mode = "radio"            # 저장 파일을 건드리지 않도록
	Game.s = Game._blank()
	var w: Control = WorkScreen.new()
	_show(w)
	w.begin(true)
	w.stage.scan_finished.disconnect(w._on_scan_done)
	var st: Control = w.stage
	var tag := str(CharLib.tags()[0])
	var p := _shot_patient(4242, 9, [["necklace", "neck"], ["watch", "wrist_l"]], "head", tag)
	w.p = p
	st.set_patient(p)
	w.board.set_patient(p, 8)
	st.walk_in(func(): w.busy = false)
	await _wait(1.6)
	# 1) 말풍선: 나오는 중(작음) → 다 나온 뒤(꼬리가 머리를 가리킴)
	st.say("저 오늘 처음인데요.")
	await get_tree().process_frame
	await get_tree().process_frame
	var popping: bool = st.bubble.scale.x < 0.99
	await _snap("91a_bubble_pop")
	await _wait(0.4)
	if not popping or st.bubble.scale != Vector2.ONE or st.bubble_tail < 0.0:
		print("말풍선: 등장·꼬리가 안 나옴 ", popping, " ", st.bubble.scale, " ", st.bubble_tail)
		ok = false
	await _snap("91b_bubble_tail")
	w._on_touched("change", -1)
	await _wait(1.0)
	# 2) 떼는 순간: 물건 모양 그대로 하얗게 번쩍
	w._on_touched("item", 1)
	await _wait(0.03)
	if st.flyers.is_empty() or not (st.flyers[0] as Dictionary).has("white"):
		print("떼는 순간 번쩍임이 없음")
		ok = false
	await _snap("92a_remove_flash")
	w._on_touched("item", 0)
	await _wait(0.6)
	# 3) 상단 돈 숫자: 바로 바뀌지 않고 굴러감
	Game.s["day_income"] = int(Game.s["day_income"]) + 19800
	Game.s["total"] = int(Game.s["total"]) + 19800
	w._refresh_hud()
	await _wait(0.12)
	var mid: int = w._money_shown("today")
	await _snap("93a_money_rolling")
	await _wait(0.7)
	if mid <= 0 or mid >= 19800 or w._money_shown("today") != 19800 or w.l_today.text != "오늘 +19,800":
		print("돈 숫자 굴리기: 중간 값 ", mid, " 끝 값 ", w._money_shown("today"), " ", w.l_today.text)
		ok = false
	# 4) 무사히 끝나는 촬영: 들어가는 중(표시등 하나씩) → 찍는 중(보어 안 빛) → 완료(표시등 셋 + 별)
	w.busy = true
	w.mag.dock()
	w._set_dim(true)
	st.start_scan(PatientGen.judge_scan(p))
	var sc = st.scan
	var seen := {}
	var guard := 0
	while sc.active and sc.phase != "end" and guard < 900:
		guard += 1
		await get_tree().process_frame
		var lit := 0
		for l in sc.leds:
			lit += 1 if bool((l as Node3D).get_meta("on", false)) else 0
		if sc.phase == "in" and lit == 1 and not seen.has("in") and sc.ph_t > 0.5:
			seen["in"] = true
			await _snap("94a_scan_led_chase")
		elif sc.phase == "scan" and sc.glow_k > 0.8 and not seen.has("scan") and sc.ph_t > 0.3:
			seen["scan"] = true
			await _snap("94b_scan_bore_glow")
		elif sc.phase == "done" and lit == 3 and not seen.has("done") and sc.ph_t > 0.12:
			seen["done"] = true
			await _snap("94c_scan_done_twinkle")
	if seen.size() != 3:
		print("무사한 촬영 연출: 못 본 단계가 있음 ", seen.keys())
		ok = false
	st.clear()
	w._set_dim(false)
	# 5) 급여명세서: 줄이 차례로 찍힘 (점검 중에는 꺼 두는 연출을 여기서만 켬)
	Game.s["day_income"] = 158400
	Game.s["day_deduct"] = 19800
	Game.s["total"] = 138600
	Game.s["log"] = []
	payslip_anim = true
	_payslip()
	await _wait(0.42)
	await _snap("95a_payslip_rows_coming")
	await _wait(1.6)
	await _snap("95b_payslip_done")
	payslip_anim = false
	return ok


func _scan_shots(w: Control, name: String, times: Array) -> void:
	w.busy = true
	w.mag.dock()
	w._set_dim(true)
	w.stage.start_scan(PatientGen.judge_scan(w.p))
	var t0 := 0.0
	for i in times.size():
		await _wait(times[i] - t0)
		t0 = times[i]
		await _snap("%s_%d" % [name, i])
	var guard := 0
	while w.stage.scan.active and w.stage.scan.phase != "end" and guard < 200:
		guard += 1
		await _wait(0.1)
	w.stage.clear()


## 116 닌자 · 117 뱀 하반신 · 118 슬라임 (SHOT_ONLY=special6, 51a~53k)
func _shots_special6(w: Control) -> bool:
	var ok := true
	var st: Control = w.stage
	var keep_pf: Dictionary = Game.profile.duplicate(true)
	w.running = true
	w.mag.dock()
	st._zoom_to(1.0, st.size * 0.5)
	# ---- 116: 닌자 → 두 번 누르면 연기 → 검사복 입은 통나무 → 박힌 것 뽑기 → 이관하면 닌자가 돌아와 걸어 나감
	var t116 := CharLib.tag_of("116")
	var p := {}
	for i in 400:
		p = PatientGen.make(61160 + i, 31, 8, false, t116)
		if p["items"].size() == 3:
			break
	p["reasons"] = []
	p["refer"] = false
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, 8)
	await _wait(0.5)
	st.say(w._enter_line(), 2.0)
	await _wait(0.3)
	await _snap("51a_ninja_street")
	var body: Vector2 = st.position + st.px_to_screen("front", Vector2(321, 800))
	await _tap(body)
	await _wait(0.05)
	await _tap(body)
	await _wait(0.03)
	await _snap("51b_ninja_poof")
	await _wait(0.2)
	await _snap("51c_ninja_poof_swap")
	await _wait(0.45)
	await _snap("51d_ninja_smoke_clearing")
	await _wait(0.9)
	await _snap("51e_ninja_log_gown")
	if not p.get("changed", false) or st.outfit() != "gown" or int(p.get("touches", 0)) != 0:
		print("116번: 두 번 눌렀는데 통나무로 안 바뀜")
		ok = false
	await _wait(2.2)
	# 돋보기로 검사복 속을 비춤 (통나무에 박힌 것이 보임)
	w.mag.place_lens_at(st.position + st.px_to_screen("front", Vector2(321, 1000)))
	w._sync_lens()
	await _wait(0.4)
	await _snap("51f_ninja_log_lens")
	w.mag.dock()
	w._sync_lens()
	st.rotate_step(1)
	await _wait(0.9)
	await _snap("51g_ninja_log_back")
	st.rotate_step(1)
	await _wait(0.9)
	w._on_refer()
	await _wait(0.1)
	await _snap("51h_ninja_back_poof")
	await _wait(0.5)
	await _snap("51i_ninja_back_walk")
	await _wait(2.4)
	# ---- 117: 뱀 하반신. 일상복·검사복·뒷모습, 꼬리 링
	var t117 := CharLib.tag_of("117")
	for i in 400:
		p = PatientGen.make(61170 + i, 31, 8, false, t117)
		var rings := 0
		for it in p["items"]:
			if str(it["id"]) == "tailring":
				rings += 1
		if rings == 3 and str(p["exam"]) == str(DB.SNAKE_EXAM[0]):
			break
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, 8)
	await _wait(0.5)
	st.say(w._enter_line(), 2.0)
	await _wait(0.3)
	await _snap("52a_snake_street")
	st.rotate_step(1)
	await _wait(0.9)
	await _snap("52b_snake_street_back")
	st.rotate_step(1)
	await _wait(0.9)
	w._on_touched("change", -1)
	await _wait(1.4)
	await _snap("52c_snake_gown")
	st.rotate_step(1)
	await _wait(0.9)
	await _snap("52d_snake_gown_back")
	st.rotate_step(1)
	await _wait(0.9)
	st._zoom_to(2.2, st.px_to_screen("front", CharLib.landmark(st.cs, "front", "tail_2")))
	await _wait(0.6)
	await _snap("52e_snake_tail_zoom")
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.6)
	# ---- 118: 슬라임. 누를 때마다 화면에 점액이 튐
	var t118 := CharLib.tag_of("118")
	for i in 400:
		p = PatientGen.make(61180 + i, 31, 8, false, t118)
		if p["items"].size() >= 4:
			break
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, 8)
	await _wait(0.5)
	st.say(w._enter_line(), 2.0)
	await _wait(0.3)
	await _snap("53a_slime_street")
	var chest: Vector2 = st.position + st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest"))
	var pen: int = int(Game.s["penalties"])
	await _tap(chest)
	await _snap("53b_slime_tap_flying")
	await _tap(chest)
	await _wait(0.3)
	await _snap("53c_slime_changed_splat")
	if not p.get("changed", false) or w.slime.blobs.size() < 2 * int(DB.SLIME_SPLAT_N[0]) or int(Game.s["penalties"]) != pen:
		print("118번: 두 번 눌러 환복했는데 점액·환복 상태가 이상함 ", w.slime.blobs.size(), " ", p.get("changed", false))
		ok = false
	await _wait(1.6)
	await _snap("53d_slime_dripping")
	await _wait(3.6)
	await _snap("53e_slime_gown_clean")
	if not w.slime.blobs.is_empty():
		print("118번: 점액이 안 사라짐 ", w.slime.blobs.size())
		ok = false
	# 몸속 물건을 돋보기로 보고, 눌러서 꺼냄 (그때도 점액이 튐)
	w.mag.place_lens_at(st.position + st.px_to_screen("front", Vector2(300, 900)))
	w._sync_lens()
	await _wait(0.4)
	await _snap("53f_slime_lens")
	w.mag.dock()
	w._sync_lens()
	var picked := 0
	for it in p["items"]:
		var pair: Dictionary = CharLib.acc(st.cs, str(it["id"]), str(it["anchor"]))
		if it.get("hidden", false) or not pair.has("front") or str((pair["front"] as Dictionary).get("shows", {}).get("gown", "full")) != "full":
			continue
		if await _show_pick(w, str(it["id"]), str(it["anchor"]), "front", 2.2, "53g_slime_pick_%d" % picked):
			picked += 1
		await _wait(0.5)
		if picked >= 2:
			break
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.5)
	# 연달아 여러 번 누르면 화면이 점액투성이
	for i in 5:
		w.slime.splat(chest + Vector2(randf_range(-20, 20), randf_range(-60, 120)))
		await _wait(0.12)
	await _wait(0.5)
	await _snap("53h_slime_many")
	await _wait(4.5)
	# 물건을 남긴 채 촬영: 다친 자리에서 살구색 점액이 튐 (징계 → 근무 종료 신호는 잠깐 끊어 둠)
	var left := 0
	for it in p["items"]:
		if not it["removed"]:
			left += 1
	if left == 0:
		p["items"][0]["removed"] = false
	var keep_s: Dictionary = Game.s
	Game.s = Game._blank()
	Game.start_day()
	var conns: Array = w.stopped.get_connections()
	for c in conns:
		w.stopped.disconnect(c["callable"])
	await _scan_shots(w, "53i_slime_scan", [2.2, 3.0, 3.6, 4.6])
	await _wait(1.0)
	for c in conns:
		w.stopped.connect(c["callable"])
	Game.s = keep_s
	w.running = true
	w.busy = false
	Game.profile = keep_pf
	return ok


## 114번 변신 여우 (SHOT_ONLY=special5): 다른 환자 모습 → 누르면 연기 → 본모습 → 환복·물건·돋보기는 여느 환자처럼
func _shots_fox(w: Control) -> bool:
	var ok := true
	var st: Control = w.stage
	var keep_pf: Dictionary = Game.profile.duplicate(true)
	w.running = true
	w.mag.dock()
	st._zoom_to(1.0, st.size * 0.5)
	var t114 := CharLib.tag_of("114")
	var p := {}
	# 보기 좋게 어르신(80번)으로 변신한 날을 찾음
	for i in 4000:
		p = _shot_patient(61140 + i, 31, [["glasses_round", "face"], ["necklace", "neck"], ["watch", "wrist_r"], ["anklet", "ankle_l"],
			["navelpierce", "belly"]], "knee", t114)
		if str(p.get("disguise", "")).begins_with("80_"):
			break
	var fake := str(p.get("disguise", ""))
	var fake_name := str(p["name"])
	Game.profile["dex_chars"] = {}
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, 8)
	await _wait(0.5)
	st.say(w._enter_line(), 2.0)
	await _wait(0.3)
	await _snap("49a_fox_disguised")
	if not st.disguised or st.cs.get("tag", "") != fake or not st.hits.get("front_show", []).is_empty():
		print("114번: 변신한 모습이 아님 ", st.cs.get("tag", ""))
		ok = false
	var pen: int = int(Game.s["penalties"])
	var total: int = int(Game.s["total"])
	var chest: Vector2 = st.position + st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest"))
	# 환복하듯 두 번 누름: 첫 번째에 연기가 터지고, 두 번째는 삼켜짐 (잘못된 터치·환복 둘 다 아님)
	await _tap(chest)
	await _wait(0.06)
	await _snap("49b_fox_poof")
	await _tap(chest)
	await _wait(0.12)
	await _snap("49c_fox_poof_swap")
	await _wait(0.5)
	await _snap("49d_fox_smoke_clearing")
	await _wait(0.6)
	await _snap("49e_fox_revealed")
	if st.disguised or DB.disguised(p) or st.cs.get("tag", "") != t114 or str(p["name"]) == fake_name or p.get("changed", false) \
			or int(Game.s["penalties"]) != pen or int(Game.s["total"]) != total or int(p.get("touches", 0)) != 0 or w.p != p:
		print("114번: 누른 뒤 본모습·패널티 상태가 이상함 ", st.cs.get("tag", ""), " ", Game.s["penalties"], " ", p.get("touches", 0))
		ok = false
	if int((Game.profile.get("dex_chars", {}) as Dictionary).get(t114, 0)) != 1 or (Game.profile["dex_chars"] as Dictionary).has(fake):
		print("114번: 도감 등록 오류 ", Game.profile.get("dex_chars", {}))
		ok = false
	if st.hits.get("front_show", []).is_empty():
		print("114번: 본모습에 물건이 안 보임")
		ok = false
	await _wait(1.6)
	# 그 뒤는 여느 환자: 한 번만 누르면 잘못된 터치, 두 번 누르면 환복, 물건은 눌러서 뗌
	w._on_touched("change", -1)
	await _wait(2.4)
	await _snap("49f_fox_gown")
	if not p.get("changed", false):
		ok = false
	if not await _show_pick(w, "glasses_round", "face", "front", 2.4, "49g_fox_face"):
		print("114번: 안경이 안 떼짐")
		ok = false
	await _wait(0.9)
	st._zoom_to(1.0, st.size * 0.5)
	await _wait(0.7)
	st.rotate_step(1)
	await _wait(0.9)
	await _snap("49h_fox_back_gown")
	st.rotate_step(1)
	await _wait(0.9)
	# 변신한 채 이관 버튼·촬영 버튼: 연기가 터지는 동안은 잠기고, 변신한 채 촬영하면 일상복 그대로 촬영한 것과 같음(전신 파괴)
	var p2 := _shot_patient(61149, 31, [["watch", "wrist_r"]], "knee", t114)
	w.p = p2
	w.busy = false
	st.set_patient(p2)
	w.board.set_patient(p2, 8)
	await _wait(0.4)
	var chest2: Vector2 = st.position + st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest"))
	await _tap(chest2)
	await _wait(0.05)
	w._on_scan()
	w._on_refer()
	if st.scan.active or w.busy or w.p != p2:
		print("114번: 연기가 터지는 동안 촬영·이관이 눌림")
		ok = false
	await _wait(1.2)
	var p3 := _shot_patient(61150, 31, [["watch", "wrist_r"]], "knee", t114)
	w.p = p3
	w.busy = false
	st.set_patient(p3)
	w.board.set_patient(p3, 8)
	await _wait(0.4)
	var pen3: int = int(Game.s["penalties"])
	w._on_scan()
	var guard := 0
	while int(Game.s["penalties"]) <= pen3 and guard < 400:
		await _wait(0.05)
		guard += 1
		if guard == 36:
			await _snap("49i_fox_scan_disguised")
	if int(Game.s["penalties"]) <= pen3 or guard >= 400:
		print("114번: 변신한 채 촬영했는데 사고가 아님 ", Game.s["penalties"], " ", guard)
		ok = false
	Game.profile = keep_pf
	return ok


## 멍청이 월드 엔딩을 본 뒤의 이상한 캐릭터 (SHOT_ONLY=friend, 61a~61f, 2026-12-23 사용자): 후드 쓰고 들어와 서면 후드를 벗고 "동지" 인사,
## 촬영 잠김·환복 거부는 그대로, 이관하면 작별 인사. 마지막으로 도감 칸과 상세 보기도 후드 벗은 모습. 저장 파일은 건드리지 않음
func _shots_weird_friend(w: Control) -> bool:
	var keep_seen: Array = (Game.profile.get("seen", []) as Array).duplicate()
	var keep_dc: Dictionary = Game.profile.get("dex_chars", {}).duplicate()
	Game.profile["seen"] = keep_seen + ["dumbworld"]
	var st: Control = w.stage
	Game.s["weird_at"] = int(Game.s["patient_index"])
	Game.s["weird_seen"] = false
	w.time_left = maxf(w.time_left, 120.0)
	w.running = true
	w.paused = false
	w.busy = false
	w._next()
	await _wait(0.6)
	await _snap("61a_friend_walk_in_hood")
	var hood_first: bool = str(st.cs.get("tag", "")) == CharLib.WEIRD_TAG and w.p.get("friend", false)
	var g := 0
	while w.busy and g < 80:
		g += 1
		await _wait(0.1)
	await _wait(0.5)
	await _snap("61b_friend_unhood_flash")
	await _wait(0.6)
	await _snap("61c_friend_greet")
	var greet_ok: bool = str(st.cs.get("tag", "")) == CharLib.WEIRD_UNHOOD_TAG and st.bubble_label.text in DB.WEIRD_FRIEND_GREET
	await _wait(2.6)
	var chest: Vector2 = st.position + st.px_to_screen("front", CharLib.landmark(st.cs, "front", "chest"))
	await _tap(chest)
	await _wait(0.12)
	await _tap(chest)
	await _wait(0.25)
	await _snap("61d_friend_refuse")
	var refuse_ok: bool = float(st.refuse_t) >= 0.0 and st.bubble_label.text in DB.WEIRD_FRIEND_REFUSE and st.outfit() == "street"
	var locks_ok: bool = w.board.scan_btn.disabled and not w.board.refer_btn.disabled
	await _wait(1.5)
	w._on_refer()
	await _wait(0.3)
	await _snap("61e_friend_bye")
	var bye_ok: bool = st.bubble_label.text in DB.WEIRD_FRIEND_BYE
	await _wait(2.5)
	var dc := {}
	for t in _dex_order():
		dc[str(t)] = 1
	Game.profile["dex_chars"] = dc
	_dex(0, _dex_last_page())
	await _wait(0.4)
	await _snap("61f_friend_dex_grid")
	var d: Control = _dex_detail(CharLib.WEIRD_TAG)
	await _wait(2.6)
	await _snap("61g_friend_dex_detail")
	var dex_ok: bool = str(d.stage.cs.get("tag", "")) == CharLib.WEIRD_UNHOOD_TAG
	Game.profile["seen"] = keep_seen
	Game.profile["dex_chars"] = keep_dc
	print("weird friend: hood_first=", hood_first, " greet=", greet_ok, " refuse=", refuse_ok, " locks=", locks_ok, " bye=", bye_ok, " dex=", dex_ok)
	return hood_first and greet_ok and refuse_ok and locks_ok and bye_ok and dex_ok


## 119 못 알아듣는 할아버지 · 120 업보 (SHOT_ONLY=special7, 52a~53j)
func _shots_special7(w: Control) -> bool:
	var ok := true
	var st: Control = w.stage
	w.running = true
	w.mag.dock()
	st._zoom_to(1.0, st.size * 0.5)
	# ---- 119: 환복을 시켜도 붉게 움찔하며 엉뚱한 대답 → 몇 번 만에 환복 → 돌리기도 가끔 못 알아들음
	var t119 := CharLib.tag_of("119")
	var p := {}
	for i in 400:
		p = PatientGen.make(61190 + i, 20, 9, false, t119)
		if int(p["deaf_need"]) == 4 and p["items"].size() >= 2:
			break
	w.p = p
	w.busy = false
	st.set_patient(p)
	w.board.set_patient(p, 9)
	await _wait(0.5)
	st.say(w._enter_line(), 2.0)
	await _wait(0.3)
	await _snap("52a_deaf_street")
	for k in 3:
		w._on_touched("change", -1)
		await _wait(0.12)
		await _snap("52%s_deaf_change_miss%d" % ["bcd"[k], k + 1])
		await _wait(1.0)
	w._on_touched("change", -1)
	await _wait(1.6)
	await _snap("52e_deaf_gown")
	if not p.get("changed", false) or int(Game.s["penalties"]) != 0:
		print("119번: 4번째 시도에 환복이 안 됨")
		ok = false
	st.deaf_turn_miss = false
	for i in 40:
		var y0: float = st.yaw_target
		st.rotate_step(1)
		if st.yaw_target == y0:
			break
		await _wait(0.5)
		st.deaf_turn_miss = false
	await _wait(0.12)
	await _snap("52f_deaf_turn_miss")
	await _wait(0.9)
	if st.facing != "back":
		st.rotate_step(1)
		st.rotate_step(1)
	await _wait(0.9)
	await _snap("52g_deaf_back")
	# ---- 120: 징계 9번일 때만. 붉은 말풍선, 음악 꺼짐, 촬영으로 처치 (패널티·징계 없음)
	Game.s["discipline"] = DB.KARMA_AT
	Game.s["penalties"] = 14
	var pen0 := int(Game.s["penalties"])
	var tk := CharLib.tag_of("120")
	p = PatientGen.make(61200, 20, 9, false, tk)
	w.p = p
	w.busy = false
	Sfx.hush(true)
	st.set_patient(p)
	w.board.set_patient(p, 9)
	w.xmon.set_patient(p)
	w._refresh_hud()
	await _wait(0.5)
	st.say(w._enter_line(), 2.5)
	await _wait(0.3)
	await _snap("53a_karma_street")
	w._on_touched("wrong", -1)
	await _wait(0.3)
	await _snap("53b_karma_touch")
	await _wait(1.9)
	st.rotate_step(1)
	await _wait(0.9)
	await _snap("53c_karma_back")
	st.rotate_step(1)
	await _wait(0.9)
	w._on_touched("change", -1)
	await _wait(1.3)
	await _snap("53d_karma_gown")
	w.mag.place_lens_at(st.position + st.px_to_screen("front", Vector2(423, 800)))
	w._sync_lens()
	await _wait(0.4)
	await _snap("53e_karma_lens")
	w.mag.dock()
	w._sync_lens()
	if int(Game.s["penalties"]) != pen0 or int(Game.s["discipline"]) != DB.KARMA_AT:
		print("120번: 누르기·환복에 패널티")
		ok = false
	var total0 := int(Game.s["total"])
	Game.s["in_patient"] = true
	w._on_scan()
	for k in 5:
		await _wait([2.0, 1.6, 1.6, 1.6, 1.6][k])
		await _snap("53%s_karma_scan%d" % ["fghij"[k], k + 1])
	for i in 80:
		if not st.scan.active:
			break
		await _wait(0.25)
	await _wait(0.3)
	await _snap("53k_karma_after")
	if int(Game.s["penalties"]) != pen0 or int(Game.s["discipline"]) != DB.KARMA_AT or int(Game.s["total"]) != total0 + Game.pay_unit() or not w.running:
		print("120번: 처치 결과 오류 ", Game.s["penalties"], " ", Game.s["discipline"], " ", Game.s["total"] - total0)
		ok = false
	# ---- 그날의 잔해: 다음 환자를 촬영할 때 검사실 바닥에 조각과 핏자국이 그대로 있음. 그 환자도 사고가 나면 그 위에 더 쌓임
	await _wait(2.6)
	if st.scan.pile_count() < 30 or st.scan.stains.size() < 80:
		print("120번: 바닥 잔해가 안 남음 ", st.scan.pile_count(), " ", st.scan.stains.size())
		ok = false
	var q := _shot_patient(4243, 9, [["smartwatch", "wrist_l"]], "wrist", CharLib.tag_of("02"))
	w.p = q
	w.busy = false
	st.set_patient(q)
	w.board.set_patient(q, 9)
	await _wait(0.4)
	Game.s["in_patient"] = true
	Game.s["discipline"] = 3          # 감옥으로 끝나지 않게 (잔해 확인용)
	w._on_scan()
	await _wait(1.3)
	await _snap("53l_next_scan_floor")
	await _wait(2.6)
	await _snap("53m_next_scan_more_debris")
	for i in 80:
		if not st.scan.active:
			break
		await _wait(0.25)
	return ok


## 촬영대에 누운 모습 (SHOT_ONLY=lying, SHOT_CAST=번호들, SHOT_MODES=street,gown,watch): 캐릭터마다 일상복·검사복으로 눕힌 컷, 시계를 놓쳐 손목만 부서지는 컷.
## 누워 있는 동안은 판의 하얀 속이 꺼져 있고, 부서진 뒤에는 떨어진 조각에만 두께가 보여야 함
func _shots_lying(w: Control) -> bool:
	var ok := true
	var st: Control = w.stage
	w.running = true
	w.mag.dock()
	var nums := Array(OS.get_environment("SHOT_CAST").split(",", false))
	if nums.is_empty():
		nums = ["02", "01", "05", "14", "32", "80"]
	# SHOT_MODES=street,gown 처럼 고를 수 있음. street = 일상복 그대로(전신 파괴 직전까지), gown = 검사복(무사 촬영), watch = 시계를 놓침(손목만 부서짐)
	var modes := Array(OS.get_environment("SHOT_MODES").split(",", false))
	if modes.is_empty():
		modes = ["street", "gown", "watch"]
	for num in nums:
		var tag := CharLib.tag_of(str(num))
		if tag == "":
			continue
		for mode in modes:
			var q := _shot_patient(5100 + int(num), 9, [["smartwatch", "wrist_l"]] if mode == "watch" else [], "wrist", tag)
			q["changed"] = mode != "street"
			q.erase("equip")
			w.p = q
			w.busy = false
			st.set_patient(q)
			w.board.set_patient(q, 9)
			st._zoom_to(1.0, st.size * 0.5)
			await _wait(0.5)
			if st.core_front == null or not st.core_front.visible:
				print("누운 모습: 서 있을 때 판의 속이 안 보임 ", num)
				ok = false
			Game.s["in_patient"] = true
			Game.s["discipline"] = 0
			Game.s["penalties"] = 0
			w._on_scan()
			await _wait(1.0)
			if not st.scan.lying() or (st.core_front != null and st.core_front.visible):
				print("누운 모습: 누웠는데 판의 속이 보임 ", num, " ", mode)
				ok = false
			await _snap("70_lying_%s_%s_a" % [num, mode])
			await _wait(1.2)
			await _snap("70_lying_%s_%s_b" % [num, mode])
			if mode == "watch":
				for i in 60:
					if st.scan.triggered:
						break
					await _wait(0.05)
				await _wait(0.12)
				await _snap("70_lying_%s_%s_c" % [num, mode])
				await _wait(0.5)
				await _snap("70_lying_%s_%s_d" % [num, mode])
			for i in 80:
				if not st.scan.active:
					break
				await _wait(0.25)
			await _wait(0.3)
	return ok


func _tap(at: Vector2) -> void:
	get_viewport().warp_mouse(at)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)
		await _wait(0.04)


## 손맛·보기 편하게 (2026-12-13): 물건 반짝이, 콤보 가장자리 빛, 폭발 흔들림, 설정의 색약 모드·글씨 크기·화면 흔들림
func _shots_juice() -> void:
	var keep := {}
	for k in ["cb", "shake", "font_size"]:
		keep[k] = Game.profile.get(k)
	Game.profile["cb"] = false
	Game.profile["shake"] = true
	Game.profile["font_size"] = 1
	UI.apply_palette(false)
	Game.mode = "radio"            # 저장 파일을 건드리지 않도록
	Game.s = Game._blank()
	var w: Control = WorkScreen.new()
	_show(w)
	w.begin(true)
	w.stage.scan_finished.disconnect(w._on_scan_done)
	var st: Control = w.stage
	var tag := str(CharLib.tags()[0])
	var ids := [["necklace", "neck"], ["watch", "wrist_l"], ["ring", "hand_r"], ["glasses", "face"], ["earring", "ear_r"]]
	var p := _shot_patient(4242, 9, ids, "knee", tag)
	w.p = p
	st.set_patient(p)
	w.board.set_patient(p, 8)
	st.walk_in(func(): w.busy = false)
	await _wait(1.6)
	w._on_touched("change", -1)
	await _wait(1.0)
	# 1) 물건을 떼는 순간: 반짝이 + 물건마다 다른 소리
	var names := []
	for i in p["items"].size():
		names.append(Sfx.item_sound_name(p["items"][i]))
	w._on_touched("item", 0)
	await _wait(0.12)
	var sparks_n: int = w.juice.sparks.size()
	await _snap("40a_item_sparkle")
	w._on_touched("item", 1)
	await _wait(0.1)
	await _snap("40b_item_sparkle_2")
	print("INPUT item sparkle: ", sparks_n >= 5, "  sounds=", names)
	# 2) 콤보: 2명 연속부터 가장자리 빛 + HUD 콤보 숫자, 5명째 보너스는 빛줄기
	Game.s["combo"] = 2
	w._combo_toast({"bonus": 0, "combo": 3})
	Game.s["combo"] = 3
	w._refresh_hud()
	await _wait(0.08)
	var glint_on: bool = w.juice.glint > 0.3 and w.l_combo.text == "콤보 3"
	await _snap("40c_combo_glint")
	await _wait(0.6)
	Game.s["combo"] = 5
	w._combo_toast({"bonus": 9900, "combo": 5})
	await _wait(1.12)
	var sweep_on: bool = w.juice.sweep >= 0.0
	await _snap("40d_combo_bonus_sweep")
	print("INPUT combo glint: ", glint_on and sweep_on and w.l_combo.text == "콤보 5")
	await _wait(1.0)
	# 3) 폭발: 화면 전체가 흔들림. 흔들림을 끄면 그대로
	var p2 := _shot_patient(4243, 9, [["smartwatch", "wrist_l"]], "wrist", tag)
	w.p = p2
	st.set_patient(p2)
	w.board.set_patient(p2, 8)
	st.walk_in(func(): w.busy = false)
	await _wait(1.4)
	w._on_touched("change", -1)
	await _wait(0.9)
	w.mag.dock()
	w._set_dim(true)
	st.start_scan(PatientGen.judge_scan(p2))
	var moved := 0.0
	var guard := 0
	var crash_loop := false      # 사고가 나는 동안에만 새 MRI 박동 소리가 켜져 있어야 함
	while st.scan.active and guard < 400:
		guard += 1
		await get_tree().process_frame
		if w.position.length() > moved:
			moved = w.position.length()
			if moved > 3.0 and guard < 399:
				guard = 399
				crash_loop = Sfx.loops.has("mri_scan")
				await _snap("40e_explosion_shake")
	await _wait(1.2)
	var settled: bool = w.position == Vector2.ZERO
	st.clear()
	var loop_off: bool = not Sfx.loops.has("mri_scan")
	w._set_dim(false)
	Game.profile["shake"] = false
	w.juice.impact(1.0)
	w.juice.jolt(0.5)
	st.scan.shake = 1.0
	await get_tree().process_frame
	await get_tree().process_frame
	var still: bool = w.position == Vector2.ZERO and w.juice.flash == 0.0
	Game.profile["shake"] = true
	print("INPUT screen shake: ", moved > 3.0 and settled and still, "  (moved=", moved, " settled=", settled, " still=", still, ")")
	print("INPUT crash scan sound: ", crash_loop and loop_off, "  (on=", crash_loop, " off after=", loop_off, ")")
	# 4) 설정 > 보기 편하게, 색약 모드, 아주 큰 글씨
	var p3 := _shot_patient(4244, 9, ids, "knee", tag)
	w.p = p3
	st.set_patient(p3)
	w.board.set_patient(p3, 8)
	st.walk_in(func(): w.busy = false)
	await _wait(1.4)
	w._set_paused(true)
	w._open_settings()
	w.settings_layer._show_tab(1)
	await _wait(0.3)
	await _snap("41a_settings_access")
	Game.profile["cb"] = true
	UI.apply_palette(true)
	theme = UI.theme()
	UI.restyle(w.settings_layer.ok_btn, "primary")
	w.settings_layer.look_changed.emit()
	w.settings_layer._show_tab(1)
	await _wait(0.3)
	await _snap("41b_settings_colorblind_on")
	w.settings_layer.closed.emit()
	w._set_paused(false)
	w.toast("+%s  촬영 완료" % Game.won(19800), UI.TEAL_D, 3.0)
	await _wait(0.3)
	await _snap("41c_colorblind_good_toast")
	w.toast("%s  잘못된 터치" % Game.won(-19800), UI.RED, 3.0)
	w.time_left = 25.0
	w._refresh_hud()
	await _wait(0.3)
	var cb_ok: bool = w.l_time.text.ends_with("!") and UI.TEAL == UI.CB_GOOD
	await _snap("41d_colorblind_bad_toast")
	Game.profile["cb"] = false
	UI.apply_palette(false)
	theme = UI.theme()
	w._apply_look()
	for lv in [3, 0]:
		Game.profile["font_size"] = lv
		w.board.apply_font()
		st.say(DB.line_for("enter", p3), 3.0)
		w.toast(Lang.f("%s 뺌", ["목걸이"]), UI.MUTED, 3.0)
		await _wait(0.3)
		await _snap("41e_font_%s" % ("huge" if lv == 3 else "small"))
	w._open_manual()
	Game.profile["font_size"] = 3
	w.manual_layer.open(8)
	await _wait(0.3)
	await _snap("41f_manual_huge")
	print("INPUT accessibility: ", cb_ok and UI.fs(20) == 28)
	# 새로 배운 쪽이 맨 위 + NEW (11일차 아침 = 전기 이식기기가 열린 날)
	Game.profile["font_size"] = 1
	w.manual_layer.open(4, 4)
	await _wait(0.3)
	await _snap("41g_manual_new_on_top")
	for k in keep:
		if keep[k] == null:
			Game.profile.erase(k)
		else:
			Game.profile[k] = keep[k]
	Game.save_profile()
	UI.apply_palette(bool(Game.profile.get("cb", false)))
	w.running = false
	Sfx.music("")


## 실제 입력(클릭·더블클릭·끌기·휠·키)이 제대로 먹는지 확인
func _input_test(w: Control) -> void:
	var st: Control = w.stage
	var p: Dictionary = w.p
	var ok := true
	# 1) 액세서리 클릭: 그림 위 = 빠짐, 살짝 옆(보정 범위 밖) = 안 빠짐
	var wi := -1
	for i in p["items"].size():
		if p["items"][i]["id"] == "earring":
			wi = i
	for _i in 40:
		if not w.busy:
			break
		await _wait(0.1)
	var r: Rect2 = st._item_screen_rect(CharLib.acc(st.cs, "earring", "ear_r")["front"], "front")
	await _tap(st.position + r.get_center() + Vector2(-r.size.x * 0.5 - 22.0, 0))
	await _wait(0.5)
	print("INPUT far click keeps item: ", not p["items"][wi]["removed"], "  touches=", p["touches"])
	ok = ok and not p["items"][wi]["removed"]
	# 걸어 들어오는 중이면 자리가 바뀌므로 누르기 직전에 다시 잼 (스크린샷 테스트가 가끔 빗나가던 원인)
	r = st._item_screen_rect(CharLib.acc(st.cs, "earring", "ear_r")["front"], "front")
	await _tap(st.position + r.get_center())
	await _wait(0.2)
	print("INPUT click removes item: ", p["items"][wi]["removed"])
	ok = ok and p["items"][wi]["removed"]
	# 2) 더블클릭 = 환복
	p["touches"] = 0
	var body_at: Vector2 = st.position + st.size * Vector2(0.5, 0.5)
	await _tap(body_at)
	await _tap(body_at)
	await _wait(0.8)
	print("INPUT double click changes clothes: ", p["changed"], "  touches=", p["touches"])
	ok = ok and p["changed"] and int(p["touches"]) == 0
	# 2b) 몸 가장자리 살짝 바깥, 두 번째는 조금 어긋나게 눌러도 환복 (2026-12-10 테스터)
	p["changed"] = false
	st._compose()
	await _wait(0.9)
	var edge_at := Vector2.ZERO
	var gkey: String = st.facing + "_show"
	for dx in range(0, 200, 2):
		var cand: Vector2 = st.position + st.size * Vector2(0.5, 0.55) + Vector2(-dx, 0)
		if not st._opaque(gkey, st._to_pixel(cand - st.position)):
			edge_at = cand + Vector2(-3, 0)
			break
	p["touches"] = 0
	await _tap(edge_at)
	await _tap(edge_at + Vector2(6, 5))
	await _wait(0.8)
	print("INPUT edge double click changes clothes: ", p["changed"], "  touches=", p["touches"])
	ok = ok and p["changed"] and int(p["touches"]) == 0
	# 3) 휠 확대, D 키 회전
	var wh := InputEventMouseButton.new()
	wh.button_index = MOUSE_BUTTON_WHEEL_UP
	wh.pressed = true
	wh.position = body_at
	wh.global_position = body_at
	Input.parse_input_event(wh)
	var wh2 := wh.duplicate()
	wh2.pressed = false
	Input.parse_input_event(wh2)
	await _wait(0.4)
	print("INPUT wheel zoom: ", st.zoom)
	ok = ok and st.zoom > 1.1
	st._zoom_to(1.0, st.size * 0.5)
	var key := InputEventKey.new()
	key.keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	await _wait(0.5)
	print("INPUT D key turns: ", st.facing)
	ok = ok and st.facing == "back"
	# 4) 옆으로 끌어 돌리기 (뒤 -> 앞)
	await _drag(body_at + Vector2(-90, 0), body_at + Vector2(120, 10))
	await _wait(0.6)
	print("INPUT swipe turns: ", st.facing, " yaw=", snapped(st.yaw, 0.01))
	# 5) 돋보기: 끌어 오면 렌즈 켜짐, 제자리 근처에 놓으면 붙음
	var from: Vector2 = w.mag.position + w.mag.size * Vector2(0.85, 0.85)
	await _drag(from, st.position + st.size * 0.5 + Vector2(150, 150))
	await _wait(0.2)
	print("INPUT magnifier out: docked=", w.mag.docked, " lens_on=", st.lens_on)
	ok = ok and not w.mag.docked and st.lens_on
	var handle: Vector2 = w.mag.position + Vector2(300, 240)
	await _drag(handle, w.mag.tray_rect.get_center() + Vector2(30, 40))
	await _wait(0.2)
	print("INPUT magnifier snaps back: docked=", w.mag.docked)
	ok = ok and w.mag.docked
	print("INPUT TEST ", "OK" if ok else "FAIL")


func _drag(a: Vector2, b: Vector2) -> void:
	get_viewport().warp_mouse(a)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = a
	ev.global_position = a
	Input.parse_input_event(ev)
	await _wait(0.05)
	var prev := a
	for i in 8:
		var mm := InputEventMouseMotion.new()
		mm.position = a.lerp(b, (i + 1) / 8.0)
		mm.global_position = mm.position
		mm.relative = mm.position - prev
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		prev = mm.position
		get_viewport().warp_mouse(mm.position)
		Input.parse_input_event(mm)
		await _wait(0.03)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = b
	up.global_position = b
	Input.parse_input_event(up)
	await _wait(0.1)


# ------------------------------------------------------------------ 엑스레이 열람 모니터 (2026-12-14 사용자)

## 조건에 맞는 환자를 시드를 바꿔 가며 찾음 (점검·스크린샷용). 없으면 빈 사전
func _xray_find(day: int, stage: int, want: Callable, from := 1) -> Dictionary:
	for i in 4000:
		var q := PatientGen.make(from * 100003 + i * 7919, day, stage)
		if q.has("xray") and want.call(q):      # 로봇(103번)은 사진이 없음
			return q
	return {}


## 엑스레이 점검: 사진과 정답이 늘 맞는지, 파편 자리, 비율, 모니터 켜기·끄기
func _selftest_xray() -> bool:
	var ok := true
	# 데이터: 파편 사고마다 부위·그림·점 규칙이 다 있어야 함
	var monitor: Control = preload("res://scripts/work/xray_monitor.gd").new()
	for imp in DB.IMPLANTS:
		if imp["kind"] != "foreign":
			continue
		var part := str(DB.XRAY_PARTS.get(imp["anchor"], ""))
		if part == "" or not monitor.FILMS.has(part) or not DB.XRAY_ZONES.has(part) or not DB.XRAY_LABEL.has(part) or not DB.XRAY_DOTS.has(imp["id"]):
			print("엑스레이: 부위 정보 빠짐 ", imp["id"])
			ok = false
	for part in DB.XRAY_ZONES:
		for z in DB.XRAY_ZONES[part]:
			if not Rect2(0, 0, 80, 104).encloses(z):
				print("엑스레이: 파편 자리가 그림 밖 ", part, z)
				ok = false
	for n in ["xray_on", "xray_off"]:
		if not Sfx.streams.has(n):
			ok = false
	if DB.why_for("불필요 이관 (엑스레이 깨끗)") == "" or not ("모니터" in str(DB.BRIEFINGS[DB.STAGE_DAYS[DB.XRAY_STAGE]]["points"][0])):
		print("엑스레이: 오답 노트·브리핑 문구 없음")
		ok = false
	var manual_ok := false
	for pg in DB.MANUAL:
		if int(pg["stage"]) == DB.XRAY_STAGE and "모니터" in str(pg["how"]):
			manual_ok = true
	if not manual_ok:
		print("엑스레이: 매뉴얼에 모니터 설명 없음")
		ok = false
	# 환자: 파편으로 이관해야 하는 환자 = 사진에 점이 있는 환자 (하나도 어긋나면 안 됨)
	var n := 0
	var real := 0
	var clear := 0
	var hidden := 0
	var metal_plain := 0
	var before := 0
	var exam_n := 0
	var exam_clear := 0
	for day in [5, 9, 15, 19, 24]:
		var st := DB.stage_of(day)
		for i in 1500:
			var q := PatientGen.make(day * 77003 + i * 131, day, st)
			if q.get("weird", false) or q.get("robot", false):
				continue
			var x: Dictionary = q.get("xray", {})
			if not x.has("part") or not monitor.FILMS.has(str(x["part"])):
				print("엑스레이: 사진 없음 ", q["char"], " ", day)
				ok = false
				continue
			var frag := false
			for r in q["reasons"]:
				if str(r["why"]) == "몸속 금속 파편":
					frag = true
			var dots: Array = x["dots"]
			if frag != (not dots.is_empty()):
				print("엑스레이: 사진과 정답이 다름 ", q["seed"], " ", q["history"], " ", dots)
				ok = false
			for d in dots:
				var inside := false
				for z in DB.XRAY_ZONES[str(x["part"])]:
					if (z as Rect2).grow(0.5).has_point(Vector2(float(d[0]), float(d[1]))):
						inside = true
				if not inside:
					print("엑스레이: 파편이 자리 밖 ", x)
					ok = false
			if st < DB.XRAY_STAGE:
				if frag or q.get("xray_clear", false) or q.get("xray_hidden", false):
					before += 1
				continue
			# 종합 시험부터는 "이력만 있고 깨끗한" 환자가 일부러 많아서 비율을 따로 셈
			if st >= DB.EXAM_STAGE:
				exam_n += 1
			else:
				n += 1
			if q.get("xray_clear", false):
				if st >= DB.EXAM_STAGE:
					exam_clear += 1
				else:
					clear += 1
				# 사진이 깨끗하면 파편 때문에 이관하지 않음: 다른 이유가 없으면 환복하고 물건만 빼면 촬영 성공
				var foreign_line := false
				for imp in DB.IMPLANTS:
					if imp["kind"] == "foreign":
						for h in q["history"]:
							if str(h).ends_with(str(imp["line"]).get_slice("년", 1)):
								foreign_line = true
				if frag or not foreign_line:
					print("엑스레이: 깨끗한 사진 환자 오류 ", q["history"])
					ok = false
				if q["reasons"].is_empty():
					PatientGen.reveal(q)
					q["changed"] = true
					for it in q["items"]:
						it["removed"] = true
					if not PatientGen.judge_scan(q)["ok"] or q["refer"]:
						ok = false
			elif q.get("xray_hidden", false):
				hidden += 1
				if not q["refer"] or not q.get("job_metal", false) or str(x["part"]) != "eyes" or str(q["reasons"][0]["text"]) in q["history"]:
					print("엑스레이: 숨은 파편 환자 오류 ", q["job"], " ", q["history"])
					ok = false
			elif frag:
				real += 1
			elif q.get("job_metal", false):
				metal_plain += 1
				if str(x["part"]) != "eyes":
					ok = false
	if before > 0:
		print("엑스레이: 열리기 전 날에 파편 환자 ", before)
		ok = false
	var hid_rate := float(hidden) / maxf(1.0, hidden + metal_plain)
	if real < 40 or clear < 0.025 * n or clear > 0.09 * n or hid_rate < 0.12 or hid_rate > 0.4:
		ok = false
	if exam_n == 0 or float(exam_clear) / exam_n <= float(clear) / maxf(1.0, n):
		print("엑스레이: 종합 시험에 깨끗한 사진 함정이 늘지 않음 ", exam_clear, "/", exam_n)
		ok = false
	print("엑스레이: 환자 %d명 가운데 파편 이관 %d, 이력만 있고 깨끗 %d (%.1f%%), 금속 직업 %d명 중 숨은 눈 파편 %d (%.0f%%)" % [
		n, real, clear, 100.0 * clear / maxf(1.0, n), hidden + metal_plain, hidden, 100.0 * hid_rate])
	# 모니터: 잠긴 날엔 안 켜지고, 열린 날엔 켜졌다 꺼짐. 환자가 바뀌면 꺼짐
	var some := _xray_find(9, 5, func(q): return not q["xray"]["dots"].is_empty())
	monitor.set_patient(some)
	monitor.usable = true
	monitor.set_locked(true)
	monitor.open()
	var locked_ok: bool = not monitor.on and not monitor.visible
	monitor.set_locked(false)
	monitor.open()
	var open_ok: bool = monitor.on and monitor.has_dots() and monitor.visible
	monitor.set_patient(some)
	var swap_ok: bool = not monitor.on
	monitor.open()
	monitor.close()
	if not locked_ok or not open_ok or not swap_ok or monitor.on:
		print("엑스레이: 모니터 켜기·끄기 오류 ", locked_ok, open_ok, swap_ok)
		ok = false
	monitor.free()
	# 확인 대상(파편 이력·금속 직업)에만 xray_need 가 붙고, 그 전 단계에는 없음
	var need_ok := true
	for i in 600:
		var q := PatientGen.make(990001 + i * 53, 12, DB.stage_of(12))
		if q.get("weird", false) or q.get("robot", false):
			continue
		var cue: bool = str(q.get("foreign_id", "")) != "" or q.get("job_metal", false)
		if bool(q.get("xray_need", false)) != cue or (not q["xray"]["dots"].is_empty() and not q.get("xray_need", false)):
			need_ok = false
		if PatientGen.make(990001 + i * 53, 5, DB.stage_of(5)).get("xray_need", false):
			need_ok = false
	# 확인 누락 패널티 (DB.XRAY_SKIP_PENALTY): 켜면 안 보고 촬영·이관한 확인 대상이 걸리고, 보면 풀림. 끄면 안 걸림
	var keep_skip: bool = DB.XRAY_SKIP_PENALTY
	var ws: Control = WorkScreen.new()
	ws.p = {"xray_need": true, "vendor": {}}
	DB.XRAY_SKIP_PENALTY = false
	var off_ok: bool = not ws._skipped_check()
	DB.XRAY_SKIP_PENALTY = true
	var on_ok: bool = ws._skipped_check() and ws._skip_word() == "엑스레이 확인"
	ws.p["xray_seen"] = true
	var seen_ok: bool = not ws._skipped_check()
	ws.p = {"xray_need": true, "vendor": {"need": true, "called": false}}
	var vendor_first: bool = ws._skipped_check() and ws._skip_word() == "장비회사 확인"
	ws.p = {"vendor": {}}
	var plain_ok: bool = not ws._skipped_check()
	DB.XRAY_SKIP_PENALTY = keep_skip
	ws.free()
	if not (need_ok and off_ok and on_ok and seen_ok and vendor_first and plain_ok) or DB.why_for(DB.XRAY_SKIP_NOTE) == "":
		print("엑스레이: 확인 누락 규칙 오류 ", [need_ok, off_ok, on_ok, seen_ok, vendor_first, plain_ok])
		ok = false
	# 급여명세서: 사진이 깨끗한 환자를 이관하면 따로 적힘
	var keep_mode := Game.mode
	var keep_s: Dictionary = Game.s
	Game.mode = "radio"
	Game.s = Game._blank()
	Game.finish_patient("unneeded", {"name": "시험", "xray_clear": true})
	if str(Game.s["log"][-1]["missed"][0]) != "불필요 이관 (엑스레이 깨끗)":
		ok = false
	Game.finish_patient("skip_check", {"name": "시험", "skip_note": DB.XRAY_SKIP_NOTE})
	Game.finish_patient("skip_check", {"name": "시험"})
	if str(Game.s["log"][-2]["missed"][0]) != DB.XRAY_SKIP_NOTE or str(Game.s["log"][-1]["missed"][0]) != "장비회사 확인 누락":
		ok = false
	Game.mode = keep_mode
	Game.s = keep_s
	print("엑스레이 열람 모니터 ", ok)
	return ok


## 근무 18일 개편 화면 (SHOT_ONLY=sched): 튜토리얼 · 단축키 · 촬영 중 시계 · 장비 세기 쪽지와 카드 조건 · 급여명세서 · 매뉴얼 · 브리핑 · 해고 자막 · 키 안내
func _shots_sched() -> void:
	var keep_pf: Dictionary = Game.profile.duplicate(true)
	Game.profile["cb"] = false
	Game.profile["font_size"] = 1
	UI.apply_palette(false)
	var press := func(code: int, shift := false):
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = true
		ev.shift_pressed = shift
		Input.parse_input_event(ev)
	# 1) 출근 모드를 처음 시작하면 튜토리얼을 물어봄 → 수락 → 안내 띠가 순서를 알려 줌
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["total"] = 777
	Game.profile["tutorial_asked"] = false
	_maybe_tutorial()
	await _wait(0.4)
	await _snap("60a_tutorial_ask")
	(cur.find_child("TutorialYes", true, false) as Button).pressed.emit()
	await _wait(2.8)
	await _snap("60b_tutorial_coach")
	var w: Control = cur
	var in_tut: bool = Game.tutorial and w.tutorial and w.time_left <= 60.0 and w.coach.visible
	# 잠긴 버튼(이관·콜)은 키로도 안 눌림. 1 = 촬영: 촬영 중에도 근무 시계가 흐름
	press.call(KEY_2)
	press.call(KEY_3)
	await _wait(0.3)
	var locked_ok: bool = not w.stage.scan.active and not w.busy
	var t0: float = w.time_left
	press.call(KEY_1)
	await _wait(1.6)
	var scanning: bool = w.stage.scan.active
	var t1: float = w.time_left
	await _snap("60c_scan_clock")
	print("INPUT hotkeys + scan clock: ", in_tut and locked_ok and scanning and t0 - t1 > 1.0, "  (tutorial=", in_tut, " locked=", locked_ok, " scan=", scanning, " clock ", snappedf(t0 - t1, 0.01), "s)")
	for i in 40:
		if not w.stage.scan.active:
			break
		await _wait(0.5)
	await _wait(1.5)
	await _snap("60d_tutorial_after_scan")
	w.time_left = 0.4
	await _wait(4.5)
	await _snap("60e_tutorial_done")
	print("INPUT tutorial restores game: ", not Game.tutorial and int(Game.s.get("total", 0)) == 777 and cur.find_child("TutorialDone", true, false) != null)
	# 2) 장비 세기·시술 후 대기 (근무 15일차 = 19일차~): 보드판의 오늘 쪽지, 카드의 조건 줄, Tab 으로 서류 넘기기
	Game.mode = "radio"            # 저장 파일을 건드리지 않도록
	Game.s = Game._blank()
	var keep_t: float = PatientGen.machine_t
	PatientGen.machine_t = 3.0
	var w2: Control = WorkScreen.new()
	_show(w2)
	w2.begin(true)
	w2.stage.scan_finished.disconnect(w2._on_scan_done)
	PatientGen.machine_t = 3.0      # begin 이 그날 장비 세기를 다시 뽑으므로 한 번 더 맞춤
	Game.s["tesla"] = 3.0
	var day_t := DB.day_of_workday(15)
	var find := func(why: String) -> Dictionary:
		for i in 4000:
			var q := PatientGen.make(560000 + i * 31, day_t, DB.TESLA_STAGE)
			if q.get("weird", false) or DB.is_special(str(q["char"])) or q["cards"].size() != 1:
				continue
			for r in q["reasons"]:
				if str(r["why"]) == why and q["reasons"].size() == 1:
					return q
		return {}
	var load_p := func(q: Dictionary):
		w2.p = q
		w2.stage.set_patient(q)
		w2.xmon.set_patient(q)
		w2.xmon.set_locked(false)
		w2.board.set_patient(q, DB.TESLA_STAGE)
		Game.s["in_patient"] = true
		w2.busy = false
	await _wait(1.6)
	var qt: Dictionary = find.call(DB.TESLA_WHY)
	load_p.call(qt)
	await _wait(0.5)
	await _snap("61a_tesla_chart")
	var tab0 := str(w2.board.tab)
	press.call(KEY_TAB)
	await _wait(0.3)
	var tab1 := str(w2.board.tab)
	await _snap("61b_tesla_next_tab")
	var hops := 0
	while str(w2.board.tab) != "card" and hops < 6:
		press.call(KEY_TAB)
		await _wait(0.25)
		hops += 1
	await _snap("61c_tesla_card")
	var on_card := str(w2.board.tab)
	press.call(KEY_TAB, true)
	await _wait(0.3)
	var tab_back := str(w2.board.tab)
	print("INPUT tab pages: ", tab1 != tab0 and tab_back != on_card and w2.board.today_l.visible, "  (", tab0, " → ", tab1, " … ", on_card, " ⇤ ", tab_back, ")")
	var qr: Dictionary = find.call(DB.RECENT_WHY)
	load_p.call(qr)
	await _wait(0.5)
	await _snap("61d_recent_chart")
	hops = 0
	while str(w2.board.tab) != "card" and hops < 6:
		press.call(KEY_TAB)
		await _wait(0.25)
		hops += 1
	await _snap("61e_recent_card")
	PatientGen.machine_t = keep_t
	# 3) 급여명세서: 누적 소득 줄이 안 겹침, 뇌물 버튼이 뭔지 설명이 붙음
	Game.mode = "career"
	Game.s = Game._blank()
	Game.s["day"] = 2
	Game.s["total"] = -12000
	Game.s["discipline"] = 2
	Game.end_day()
	_payslip(true)
	await _wait(0.5)
	await _snap("62a_payslip_trainee_minus")
	Game.s = Game._blank()
	Game.s["day"] = 9
	Game.s["total"] = 12345678
	Game.s["discipline"] = 3
	Game.end_day()
	_payslip(true)
	await _wait(0.5)
	await _snap("62b_payslip_bribe")
	var bb: Button = cur.find_child("BribeButton", true, false)
	var bn: Label = cur.find_child("BribeNote", true, false)
	print("INPUT payslip bribe: ", bb != null and bn != null and not bb.disabled and not bb.get_global_rect().intersects(bn.get_global_rect()) \
		and (bn.get_parent() as Control).get_global_rect().grow(-20.0).encloses(bn.get_global_rect()))
	Game.s["day"] = 6
	Game.on_clock_in()
	_weekend_then_begin()
	await _wait(1.0)
	await _snap("62c_sunday")
	# 4) 매뉴얼: 한 줄 요약 먼저, [자세히]로 펼침
	var c := _screen()
	var m := ManualScreen.new()
	c.add_child(m)
	m.open(0, 0)
	await _wait(0.4)
	await _snap("63a_manual_day1")
	m.open(DB.TESLA_STAGE, DB.TESLA_STAGE)
	await _wait(0.4)
	await _snap("63b_manual_tesla")
	m.open(DB.MAX_STAGE, -1)
	await _wait(0.4)
	await _snap("63c_manual_folded")
	# 5) 브리핑 (첫날·새 기믹 날)
	Game.mode = "radio"
	for d in [1, DB.EQUIP_DAY, DB.day_of_workday(15), DB.day_of_workday(18), DB.day_of_workday(19)]:
		_briefing(d)
		await _wait(0.6)
		await _snap("64_briefing_day%02d" % d)
	# 6) 해고·조기 해고 자막: 왜 잘렸는지 금액이 나옴
	Game.s = Game._blank()
	Game.s["total"] = 1234500
	_ending("fired")
	await _wait(7.0)
	await _snap("65a_ending_fired")
	Game.s["total"] = -40200
	_ending("early")
	await _wait(7.0)
	await _snap("65b_ending_early")
	# 7) 설정 창 키 안내
	_title()
	await _wait(0.5)
	_open_settings(cur)
	await _wait(0.3)
	var sp: Control = cur.get_child(cur.get_child_count() - 1)
	sp._show_tab(2)
	await _wait(0.3)
	await _snap("66_settings_keys")
	Game.profile = keep_pf
	Game.save_profile()
	UI.apply_palette(bool(keep_pf.get("cb", false)))


## 엑스레이 열람 모니터 화면 (SHOT_ONLY=xray)
func _shots_xray() -> void:
	var keep_pf: Dictionary = Game.profile.duplicate(true)
	Game.profile["cb"] = false
	Game.profile["font_size"] = 1
	UI.apply_palette(false)
	Game.mode = "radio"            # 저장 파일을 건드리지 않도록
	Game.s = Game._blank()
	var w: Control = WorkScreen.new()
	_show(w)
	w.begin(true)
	w.stage.scan_finished.disconnect(w._on_scan_done)
	var st: Control = w.stage
	var ok := true
	var load_p := func(q: Dictionary, stage_n: int):
		w.p = q
		st.set_patient(q)
		w.xmon.set_patient(q)
		w.xmon.set_locked(stage_n < DB.XRAY_STAGE)
		w.board.set_patient(q, stage_n)
		Game.s["in_patient"] = true
		w.busy = false
	# 1) 잠긴 날(11일차): 책상 위에 아예 안 보이고(2026-12-18 사용자) 그 자리를 눌러도 안 켜짐
	await _wait(1.6)
	load_p.call(PatientGen.make(1101, 11, 4), 4)
	await _wait(0.5)
	var mc: Vector2 = w.xmon.get_global_rect().get_center()
	await _drag(mc, mc)
	await _wait(0.3)
	var locked_ok: bool = not w.xmon.on and not w.xmon.visible
	await _snap("50a_xray_locked_day11")
	# 2) 15일차: 파편 이력이 있는 환자. 책상 위 모니터(꺼짐) → 눌러서 켬
	var shots := [["eyemetal", "50c_xray_eyes"], ["bullet", "50d_xray_thigh"], ["shrapnel", "50e_xray_forearm"], ["buckshot", "50f_xray_back"]]
	var first := true
	for pair in shots:
		var fid := str(pair[0])
		var q := _xray_find(9, 5, func(c): return str(c.get("foreign_id", "")) == fid and not c["xray"]["dots"].is_empty() and not c.get("xray_hidden", false))
		if q.is_empty():
			print("xray shots: 환자 못 찾음 ", fid)
			ok = false
			continue
		load_p.call(q, 5)
		await _wait(0.4)
		if first:
			first = false
			await _snap("50b_xray_docked_day15")
		mc = w.xmon.get_global_rect().get_center()
		await _drag(mc, mc)
		await _wait(0.6)
		ok = ok and w.xmon.on and w.xmon.k >= 1.0
		await _snap(str(pair[1]))
		# 모니터를 다시 누르면 꺼짐
		mc = w.xmon.get_global_rect().get_center()
		await _drag(mc, mc)
		await _wait(0.4)
		ok = ok and not w.xmon.on and w.xmon.k <= 0.0
	print("INPUT xray monitor toggles by click: ", ok and locked_ok)
	# 3) 이력은 있는데 사진이 깨끗한 환자: 촬영이 정답
	var qc := _xray_find(9, 5, func(c): return c.get("xray_clear", false) and c["reasons"].is_empty())
	load_p.call(qc, 5)
	await _wait(0.3)
	mc = w.xmon.get_global_rect().get_center()
	await _drag(mc, mc)
	await _wait(0.6)
	await _snap("50g_xray_clear_history")
	# 다른 곳(차트 종이)을 누르면 꺼짐
	await _drag(Vector2(1000, 400), Vector2(1000, 400))
	await _wait(0.4)
	var away_ok: bool = not w.xmon.on
	print("INPUT xray monitor closes on outside click: ", away_ok)
	# 4) 금속 직업인데 이력엔 없고 사진에만 눈 파편. 사진을 본 채로 [진료과로 이관]을 누르면 꺼지면서 바로 이관
	var qh := _xray_find(9, 5, func(c): return c.get("xray_hidden", false))
	load_p.call(qh, 5)
	await _wait(0.3)
	mc = w.xmon.get_global_rect().get_center()
	await _drag(mc, mc)
	await _wait(0.6)
	await _snap("50h_xray_hidden_metal_job")
	var before_n := int(Game.s["patients_total"])
	var rb: Vector2 = w.board.refer_btn.get_global_rect().get_center()
	await _drag(rb, rb)
	await _wait(0.3)
	var refer_ok: bool = not w.xmon.on and int(Game.s["patients_total"]) == before_n + 1 and str(Game.s["log"][-1]["kind"]) == "refer_ok"
	print("INPUT refer while monitor open: ", refer_ok)
	await _wait(1.6)
	# 확인 누락 패널티: 사진을 안 본 채 이관하면 정답이어도 패널티, 깨끗한 사진 환자를 안 보고 촬영해도 패널티
	var qs := _xray_find(9, 5, func(c): return not c["xray"]["dots"].is_empty() and c["refer"] and not c.get("xray_hidden", false), 5)
	load_p.call(qs, 5)
	await _wait(0.3)
	var pen0 := int(Game.s["penalties"])
	rb = w.board.refer_btn.get_global_rect().get_center()
	await _drag(rb, rb)
	await _wait(0.3)
	var skip_refer: bool = str(Game.s["log"][-1]["kind"]) == "skip_check" and str(Game.s["log"][-1]["missed"][0]) == DB.XRAY_SKIP_NOTE and int(Game.s["penalties"]) == pen0 + 1
	await _snap("50p_xray_skip_refer_toast")
	await _wait(1.6)
	var qn := _xray_find(9, 5, func(c): return c.get("xray_clear", false) and c["reasons"].is_empty(), 7)
	load_p.call(qn, 5)
	qn["changed"] = true
	for it in qn["items"]:
		it["removed"] = true
	w._on_scan_done(PatientGen.judge_scan(qn))
	await _wait(0.3)
	var skip_scan: bool = str(Game.s["log"][-1]["kind"]) == "skip_check" and str(Game.s["log"][-1]["missed"][0]) == DB.XRAY_SKIP_NOTE
	await _wait(1.6)
	# 같은 환자를 사진을 보고 나서 촬영하면 정상 수당
	var qn2 := _xray_find(9, 5, func(c): return c.get("xray_clear", false) and c["reasons"].is_empty(), 9)
	load_p.call(qn2, 5)
	await _wait(0.3)
	mc = w.xmon.get_global_rect().get_center()
	await _drag(mc, mc)
	await _wait(0.5)
	await _drag(mc + Vector2(520, 0), mc + Vector2(520, 0))
	await _wait(0.4)
	qn2["changed"] = true
	for it in qn2["items"]:
		it["removed"] = true
	w._on_scan_done(PatientGen.judge_scan(qn2))
	await _wait(0.3)
	var seen_scan: bool = qn2.get("xray_seen", false) and str(Game.s["log"][-1]["kind"]) == "ok"
	print("INPUT xray skip penalty: ", skip_refer and skip_scan and seen_scan, "  ", [skip_refer, skip_scan, seen_scan])
	ok = ok and skip_refer and skip_scan and seen_scan
	await _wait(1.6)
	# 5) 안경: 파편이 찍힌 환자면 꺼진 모니터가 빛나고, 켜면 점에 청록 테두리
	var qg := _xray_find(9, 5, func(c): return str(c.get("foreign_id", "")) == "buckshot" and not c["xray"]["dots"].is_empty(), 3)
	load_p.call(qg, 5)
	w.xmon.glasses = true
	await _wait(0.5)
	await _snap("50i_xray_glasses_docked")
	w.xmon.open()
	await _wait(0.6)
	await _snap("50j_xray_glasses_open")
	w.xmon.close()
	w.xmon.glasses = false
	# 안경이 책상에 놓여 있을 때 자리: 돋보기 → 모니터 → 안경 (2026-12-14 사용자: 모니터와 안경 자리 바꿈)
	w.desk_glasses.visible = true
	await _wait(0.3)
	await _snap("50o_xray_above_glasses")
	var order_ok: bool = w.xmon.position.y + w.xmon.size.y <= w.desk_glasses.position.y + 4.0 and w.desk_glasses.position.y + w.desk_glasses.size.y <= 466.0
	print("INPUT monitor above glasses: ", order_ok)
	ok = ok and order_ok
	w.desk_glasses.visible = false
	# 6) 이상한 캐릭터: 사진이 잡히지 않음
	var qw := PatientGen.make(1000, 12, 5, true)
	load_p.call(qw, 5)
	await _wait(0.4)
	w.xmon.open()
	await _wait(0.6)
	await _snap("50k_xray_weird_noise")
	w.xmon.close()
	await _wait(0.3)
	# 7) 통화 중 말풍선이 책상 위 모니터를 덮는지, 매뉴얼
	load_p.call(qc, 5)
	w._phone_up()
	await _wait(0.6)
	w._phone_say("장비회사: 그건 기기가 아니라 금속 파편 같은데요. 저희 담당 아닙니다.", UI.MUTED)
	await _wait(0.2)
	await _snap("50l_xray_with_phone")
	w._phone_down()
	await _wait(0.5)
	w.manual_layer.open(5, 5)
	w.manual_layer.visible = true
	await _wait(0.4)
	await _snap("50m_manual_stage5")
	_briefing(int(DB.STAGE_DAYS[DB.XRAY_STAGE]))
	await _wait(0.5)
	await _snap("50n_briefing_day15")
	Game.profile = keep_pf
	print("XRAY SHOTS ", "OK" if ok and locked_ok and away_ok and refer_ok else "FAIL")
