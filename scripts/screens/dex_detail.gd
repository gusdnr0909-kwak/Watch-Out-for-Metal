extends Control
## 도감 캐릭터 상세 보기 (2026-12-18 사용자)
## - 도감 환자 탭에서 이미 만난 캐릭터 칸을 누르면 열림. 왼쪽에 전신, 오른쪽에 이름과 설명.
## - 전신은 근무 화면의 환자와 같은 무대(character_stage.gd 의 showcase): A/D·끌기로 앞뒤, 휠로 확대,
##   몸을 두 번 누르면 일상복 <-> 검사복을 오감. 잘못된 터치·패널티 같은 것은 없음.
## - 몸을 누를 때마다 그 캐릭터의 전용 대사가 말풍선으로 나옴 (2026-12-18 사용자). 한 바퀴 다 듣기 전엔 같은 말을 또 하지 않음.
## - 예외 캐릭터(곽키키·원장·곽소년)는 도감에 나오지 않음 (2026-12-18 사용자).
##   이상한 캐릭터만 맨 끝에 "No.???" 로 있고, 정보는 전부 "???", 옷은 여기서도 안 갈아입음.
## - 112번(나인간)은 근무 화면과 같은 방법으로 거죽을 벗길 수 있음: 검사복 차림의 뒷모습에 돋보기를 대고 지퍼를 끌어내림.
##   벗기면 이름이 읽을 수 없는 글자로 바뀜. 다른 캐릭터로 넘겼다 오면 다시 사람 모습. 기록(alien_seen)은 건드리지 않음.
## - 이전·다음(◀ ▶)을 누르면 근무 화면에서 이관·등장할 때처럼 걸어 나가고 걸어 들어옴.
## - 이름 아래 필수 정보 표(나이·성별·키·몸무게·직업·등장·자주 찍은 영상·만난 횟수), 그 아래 설명.
## - 오른쪽 위: 검색 칸 · 돋보기 버튼 · X. 검색하면 설명에서 그 말이 파랗게 칠해짐.
## - 이스터에그: 돋보기 버튼 자체를 누르면 진짜 돋보기가 버튼에서 툭 떨어져 나옴. 끌어서 검사복 속을 볼 수 있고,
##   버튼 근처에 놓거나 버튼을 다시 누르면 제자리로 돌아감.
## - 설명은 사용자가 직접 씀 (DB.dex_note). 운영자 모드에서는 이 창에서 바로 써서 저장할 수 있음.

signal closed

const Stage := preload("res://scripts/work/character_stage.gd")
const Magnifier := preload("res://scripts/work/magnifier.gd")
const MAG_ICON := preload("res://assets/tools/magnifier_icon_px.png")

const BOX := Rect2(140, 24, 1000, 672)           # 도감 창과 같은 자리·크기
const STAGE_RECT := Rect2(28, 28, 392, 616)      # 창 안, 전신이 서는 칸
const COL_X := 444.0                             # 오른쪽 글 칸의 왼쪽 끝
const COL_W := 528.0
## 설명 칸: 2026-12-18 사용자 "설명창 너무 커. 2/3 로 줄이고 필수 정보를 더 위에" → 높이 430 의 2/3, 위는 정보 표
const NAME_SIZE := 30                              # 이름 글씨. 긴 이름은 검색 칸에 안 닿게 줄임 (2026-12-18 사용자: "이름이 길면 … 겹치더라")
const NAME_MIN := 16
const NAME_W := COL_W - 296.0 - 14.0               # 이름이 쓸 수 있는 너비 (검색 칸 왼쪽까지)
const NOTE_RECT := Rect2(COL_X, 295, COL_W, 287)
const FACTS_Y := 106.0                           # 정보 표의 위 끝
const FACT_H := 42.0                             # 표 한 줄 높이
const FACT_LABEL_W := 104.0                      # 표의 항목 이름 칸 너비
const STEP_OUT := 2.1                            # 이전·다음: 걸어 나가는 빠르기 (근무 화면 이관은 1.2)
const STEP_IN := 1.6                             # 걸어 들어오는 빠르기 (근무 화면 등장은 1.05)
const MAG_REST := Vector2(700, 330)              # 툭 떨어진 돋보기의 렌즈가 놓이는 자리 (창 안)
const HILITE := Color("#3b86c8")                 # 검색된 말을 칠하는 파랑
const EMPTY_NOTE := "아직 적힌 설명이 없습니다."

var tags: Array = []          # 볼 수 있는(만난) 캐릭터, 도감 순서
var at := 0
var tag := ""
var p := {}
var talk_deck: Array = []      # 아직 안 한 말 (다 떨어지면 다시 섞음)
var talk_last := ""
var zip_say_ms := 0

var box: Panel
var frame: Panel
var stage: Control
var slime: Control             # 118번: 누를 때마다 튀는 점액 층
var no_label: Label
var name_label: Label
var facts: Control             # 필수 정보 표 (캐릭터가 바뀔 때마다 다시 채움)
var fact_values := {}          # 항목 이름 -> 값 (점검용)
var stepping := false          # 이전·다음: 걸어 나가는 중
var step_to := 0               # 걸어 나간 뒤 보여 줄 칸
var step_dir := 0
var search: LineEdit
var count_label: Label
var mag_btn: Button
var mag_icon: TextureRect
var mag: Control
var popping := false          # 돋보기가 떨어지는 중 (잡을 수 없음)
var pop_tw: Tween = null
var note: RichTextLabel
var page_label: Label
var prev_btn: Button
var next_btn: Button
var editor: TextEdit = null   # 운영자 모드: 설명 쓰는 칸
var edit_btn: Button = null
var cancel_btn: Button = null
var folder_btn: Button = null


## met_tags: 만난 캐릭터 태그(도감 순서), index: 그중 처음 보여 줄 칸
func open(met_tags: Array, index: int) -> void:
	tags = met_tags
	at = clampi(index, 0, maxi(0, tags.size() - 1))
	_build()
	_show_char(1)       # 처음 열 때도 근무 화면처럼 걸어 들어옴
	Sfx.play("page")


func _build() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.11, 0.13, 0.55)
	add_child(dim)
	UI.full(dim)
	box = UI.panel(self, BOX, Color.WHITE)
	# 왼쪽: 전신 (근무 화면과 같은 바탕, 키 재는 줄자는 없음)
	frame = UI.panel(box, STAGE_RECT, Stage.BG, UI.INK, 0)
	frame.clip_contents = true
	stage = Stage.new()
	stage.showcase = true
	stage.position = Vector2(2, 2)
	stage.size = STAGE_RECT.size - Vector2(4, 4)
	frame.add_child(stage)
	stage.touched.connect(_on_touched)
	stage.zipper.connect(_on_zipper)
	# 116번: 옷을 바꿀 때 연기와 함께 통나무와 오감 / 118번: 누를 때마다 점액이 튐 (근무 화면과 같은 연출)
	stage.ninja.connect(func(_kind: String):
		Sfx.play("poof", 1.0, -1.0)
		Sfx.play("boing", 0.7, -6.0))
	slime = preload("res://scripts/work/slime_splat.gd").new()
	slime.z_index = 5
	add_child(slime)
	stage.poked.connect(func(at: Vector2):
		slime.splat(slime.get_global_transform().affine_inverse() * (stage.get_global_transform() * at))
		Sfx.play("squish", randf_range(0.85, 1.2), -2.0))
	# 오른쪽 위: 번호 · 이름 · 한 줄 정보
	no_label = UI.label(box, "", 14, UI.MUTED, UI.small())
	no_label.position = Vector2(COL_X + 2, 30)
	name_label = UI.label(box, "", NAME_SIZE, UI.INK, UI.bold())
	name_label.position = Vector2(COL_X, 56)
	name_label.clip_text = true
	facts = Control.new()
	facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(facts, Vector2(COL_X, FACTS_Y), Vector2(COL_W, FACT_H * 4))
	box.add_child(facts)
	# 검색 칸 · 돋보기 버튼 · X
	var close_btn := UI.button(box, "✕", "plain", 18)
	UI.place(close_btn, Vector2(COL_X + COL_W - 40, 24), Vector2(40, 40))
	close_btn.pressed.connect(close)
	mag_btn = UI.button(box, "", "plain", 18)
	UI.place(mag_btn, Vector2(COL_X + COL_W - 88, 24), Vector2(40, 40))
	mag_btn.pressed.connect(_on_mag_btn)
	mag_icon = TextureRect.new()
	# 버튼 속 그림은 아주 단순한 12x12 도트 (2배로 또렷하게). 눌러서 떨어지는 진짜 돋보기는 그대로
	mag_icon.texture = MAG_ICON
	mag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mag_icon.stretch_mode = TextureRect.STRETCH_SCALE
	mag_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mag_icon.position = Vector2(8, 8)
	mag_icon.size = Vector2(24, 24)
	mag_btn.add_child(mag_icon)
	search = LineEdit.new()
	search.placeholder_text = "설명에서 찾기"
	search.max_length = 30
	search.add_theme_font_size_override("font_size", 16)
	search.add_theme_color_override("font_placeholder_color", UI.LINE)
	search.add_theme_color_override("selection_color", Color(HILITE, 0.35))
	UI.place(search, Vector2(COL_X + COL_W - 296, 24), Vector2(200, 40))
	box.add_child(search)
	search.text_changed.connect(func(_t): _refresh_note(true))
	count_label = UI.label(box, "", 13, UI.MUTED, UI.small())
	count_label.position = Vector2(COL_X + COL_W - 296, 68)
	count_label.size = Vector2(200, 16)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 설명 (종이 한 장)
	var paper := UI.panel(box, NOTE_RECT, UI.PAPER, UI.LINE, 0)
	note = RichTextLabel.new()
	note.bbcode_enabled = true
	note.scroll_active = true
	note.selection_enabled = false
	note.add_theme_font_size_override("normal_font_size", UI.fs(17))
	note.add_theme_constant_override("line_separation", 7)
	note.add_theme_color_override("default_color", UI.INK)
	UI.place(note, Vector2(18, 14), NOTE_RECT.size - Vector2(30, 28))
	paper.add_child(note)
	# 아래: 이전 · 쪽수 · 다음
	prev_btn = UI.button(box, "◀", "plain", 18)
	UI.place(prev_btn, Vector2(COL_X, 600), Vector2(50, 44))
	prev_btn.pressed.connect(_step.bind(-1))
	page_label = UI.label(box, "", 15, UI.MUTED, UI.small())
	page_label.position = Vector2(COL_X + 54, 613)
	page_label.size = Vector2(84, 18)
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	next_btn = UI.button(box, "▶", "plain", 18)
	UI.place(next_btn, Vector2(COL_X + 142, 600), Vector2(50, 44))
	next_btn.pressed.connect(_step.bind(1))
	if Game.operator:
		_build_editor(paper)
	# 돋보기: 창 전체 좌표에 둠 (렌즈가 화면 밖으로 못 나가게). 버튼을 누르기 전에는 안 보임
	mag = Magnifier.new()
	mag.tray_rect = Rect2(BOX.position + mag_btn.position, mag_btn.size)
	add_child(mag)
	mag.visible = false
	mag.docked_changed.connect(_on_mag_docked)


## 운영자 모드: 설명을 이 창에서 바로 씀. user://dex_notes.json 에 저장 (게임에 든 글보다 먼저 보임)
func _build_editor(paper: Control) -> void:
	editor = TextEdit.new()
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	editor.add_theme_font_size_override("font_size", UI.fs(17))
	editor.add_theme_constant_override("line_spacing", 7)
	editor.add_theme_color_override("font_color", UI.INK)
	editor.add_theme_color_override("caret_color", UI.INK)
	editor.add_theme_color_override("selection_color", Color(HILITE, 0.35))
	editor.add_theme_color_override("font_placeholder_color", UI.LINE)
	editor.add_theme_stylebox_override("normal", UI.box(Color.WHITE, UI.TEAL_D, 2))
	editor.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	editor.placeholder_text = "이 캐릭터의 설명을 적어 주세요."
	UI.place(editor, Vector2.ZERO, NOTE_RECT.size)
	editor.visible = false
	paper.add_child(editor)
	edit_btn = UI.button(box, "설명 쓰기", "plain", 16)
	UI.place(edit_btn, Vector2(COL_X + COL_W - 130, 600), Vector2(130, 44))
	edit_btn.pressed.connect(_on_edit_btn)
	cancel_btn = UI.button(box, "취소", "plain", 16)
	UI.place(cancel_btn, Vector2(COL_X + COL_W - 220, 600), Vector2(82, 44))
	cancel_btn.pressed.connect(_end_edit.bind(false))
	cancel_btn.visible = false
	folder_btn = UI.button(box, "저장 폴더", "plain", 14)
	folder_btn.tooltip_text = "운영자용: 쓴 설명이 저장되는 dex_notes.json 이 있는 폴더를 엽니다"
	UI.place(folder_btn, Vector2(COL_X + COL_W - 234, 600), Vector2(96, 44))
	folder_btn.pressed.connect(func(): OS.shell_open(OS.get_user_data_dir()))


func close() -> void:
	closed.emit()


# ------------------------------------------------------------------ 캐릭터 한 명 보여 주기

## 이전(-1)·다음(+1). 무대에 서 있던 캐릭터는 근무 화면에서 이관될 때처럼 걸어 나가고(다음 = 오른쪽, 이전 = 왼쪽),
## 새 캐릭터가 반대쪽에서 걸어 들어옴. 걸어 나가는 중에 또 누르면 기다리지 않고 바로 넘어감 (빨리 넘겨 볼 수 있게)
func _step(dir: int) -> void:
	if tags.size() < 2:
		return
	_end_edit(false)
	Sfx.play("page")
	if stepping:
		stage.walk_done = Callable()
		stepping = false
		at = posmod(step_to + dir, tags.size())
		_show_char(dir)
		return
	step_to = posmod(at + dir, tags.size())
	step_dir = dir
	if not (stage.visible and stage.shown):
		at = step_to
		_show_char(dir)
		return
	stepping = true
	stage.walk_out(false, _step_arrive)
	stage.walk_target = 1.05 * dir
	stage.walk_dir = STEP_OUT * dir


func _step_arrive() -> void:
	stepping = false
	at = step_to
	_show_char(step_dir)


## enter: 0 = 그 자리에 서 있음, +1 = 왼쪽에서 걸어 들어옴 (근무 화면의 등장), -1 = 오른쪽에서
func _show_char(enter := 0) -> void:
	tag = str(tags[at]) if at < tags.size() else ""
	talk_deck.clear()
	talk_last = ""
	var met := int(Game.profile.get("dex_chars", {}).get(tag, 0))
	var rows := []          # [[항목, 값], …]
	p = PatientGen.showcase(tag)
	if p.get("weird", false) and Game.weird_friend():
		# 멍청이 월드 엔딩을 본 뒤로는 도감도 후드 벗은 모습, 말도 "동지"에게 (2026-12-23 사용자)
		p["friend"] = true
		p["unhooded"] = true
	stage.visible = not p.is_empty()
	if p.is_empty():
		stage.clear()
		_set_name("?")
	else:
		stage.set_patient(p)
		if stage.height_cm < 80.0:
			# 아주 작은 캐릭터(요정)는 처음부터 가까이서
			stage.zoom = 3.0
			stage.zoom_target = 3.0
			stage.center = stage._clamp_center(Vector2(0.0, stage.lift + stage.height_cm * 0.5), 3.0)
			stage.center_target = stage.center
			stage._apply_camera()
		if enter != 0:
			stage.walk_in(Callable())
			stage.walk = -1.0 * enter
			stage.walk_dir = STEP_IN * enter
		_set_name(str(p.get("name", "?")))
		if p.get("weird", false):
			# 이상한 캐릭터: 알려진 것이 없음
			for k in ["나이", "성별", "키", "몸무게", "직업", "등장", "자주 찍은 영상"]:
				rows.append([k, "???"])
		else:
			var age := DB.age_label(p)
			var sex := DB.sex_label(p)
			var top: Array = Game.dex_top_exam(tag)
			var job := str(p.get("job", ""))
			rows = [["나이", Lang.f("%s세", [age]) if age.is_valid_int() else age], ["성별", {"여": "여성", "남": "남성"}.get(sex, sex)],
				["키", "%dcm" % int(p["height"])], ["몸무게", "%dkg" % int(p["weight"])],
				["직업", Lang.t2(job, "직업") if job != "" else "-"], ["등장", DB.dex_appears(tag)],
				["자주 찍은 영상", "%s (%d번)" % [top[0], top[1]] if int(top[1]) > 0 else "아직 기록 없음"]]
	rows.append(["만난 횟수", "%d번" % met])
	_fill_facts(rows)
	no_label.text = DB.WEIRD_DEX_NO if tag == CharLib.WEIRD_TAG else "No.%03d" % int(tag.get_slice("_", 0))
	page_label.text = "%d / %d" % [at + 1, tags.size()]
	prev_btn.disabled = tags.size() < 2
	next_btn.disabled = tags.size() < 2
	_refresh_note(true)


## 이름: 너비에 안 들어가면 글씨를 줄여서 검색 칸과 겹치지 않게 함 (아래 끝은 같은 높이)
func _set_name(text: String) -> void:
	text = Lang.person(text)      # 지금 언어의 이름으로 (폭을 그 글로 재야 함)
	var f := UI.bold()
	var fs := NAME_SIZE
	while fs > NAME_MIN and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > NAME_W:
		fs -= 1
	name_label.text = text
	name_label.add_theme_font_size_override("font_size", fs)
	name_label.position = Vector2(COL_X, 56 + (NAME_SIZE - fs))
	name_label.size = Vector2(NAME_W, 0)
	name_label.reset_size()
	name_label.size.x = NAME_W


## 필수 정보 표: 두 칸씩, 차트처럼 항목 이름(옅은 바탕) + 값
func _fill_facts(rows: Array) -> void:
	for c in facts.get_children():
		c.queue_free()
	fact_values.clear()
	var half := COL_W * 0.5
	for i in rows.size():
		var cell := Vector2((i % 2) * half, (i / 2) * (FACT_H - 2.0))
		var w := half + 2.0 if i % 2 == 0 else half      # 가운데 선이 겹쳐 한 줄로 보이게
		var kp := UI.panel(facts, Rect2(cell, Vector2(FACT_LABEL_W, FACT_H)), Color("#eef3f4"), UI.LINE, 0)
		var kl := UI.label(kp, str(rows[i][0]), 13, UI.MUTED, UI.small())
		kl.position = Vector2(10, 0)
		kl.size = Vector2(FACT_LABEL_W - 14, FACT_H)
		kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var vp := UI.panel(facts, Rect2(cell + Vector2(FACT_LABEL_W - 2.0, 0), Vector2(w - FACT_LABEL_W + 2.0, FACT_H)), Color.WHITE, UI.LINE, 0)
		var vl := UI.label(vp, str(rows[i][1]), 15, UI.INK)
		vl.position = Vector2(10, 0)
		vl.size = Vector2(w - FACT_LABEL_W - 16.0, FACT_H)
		vl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		vl.clip_text = true
		fact_values[str(rows[i][0])] = str(rows[i][1])


## 설명 글과 검색 칠하기. jump = 찾은 첫 자리가 보이게 글을 내림
func _refresh_note(jump := false) -> void:
	var text := Lang.exact(DB.dex_note(tag))      # 설명 글은 통째로 번역된 것만 바꿔 보여 줌 (직접 쓴 글을 조각내어 바꾸지 않게 자동 번역은 끔)
	var q := search.text.strip_edges()
	note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if text == "":
		note.text = "[color=#%s]%s[/color]" % [UI.MUTED.to_html(false), Lang.t(EMPTY_NOTE)]
		count_label.text = ""
		return
	var found: Array = DB.find_all(text, q)
	note.text = DB.highlight_bbcode(text, q, HILITE)
	count_label.text = "" if q == "" else ("%d곳" % found.size() if not found.is_empty() else "없음")
	if jump:
		var first := int(found[0][0]) if not found.is_empty() else 0
		_scroll_note.call_deferred(first)


func _scroll_note(ch: int) -> void:
	if not is_instance_valid(note):
		return
	if ch <= 0:
		note.scroll_to_line(0)
		return
	# 찾은 말이 든 줄의 한 줄 위부터 보이게
	note.scroll_to_line(maxi(0, note.get_character_line(ch) - 1))


## 다음에 할 말: 전용 대사를 섞어 두고 하나씩 꺼냄. 새로 섞었을 때 방금 한 말이 바로 또 나오지 않게 함
func _next_talk() -> String:
	if talk_deck.is_empty():
		# 거죽을 벗은 112번은 본모습일 때 하던 말
		talk_deck = (DB.ALIEN_ENTER_LINES + DB.ALIEN_REVEAL_LINES) if p.get("alien", false) else DB.dex_talk_lines("weird_friend" if p.get("friend", false) else tag)
		talk_deck.shuffle()
		if talk_deck.size() > 1 and str(talk_deck[-1]) == talk_last:
			talk_deck.push_front(talk_deck.pop_back())
	if talk_deck.is_empty():
		return ""
	talk_last = str(talk_deck.pop_back())
	return talk_last


func _on_touched(kind: String, _index: int) -> void:
	match kind:
		"talk":
			# 누를 때마다 그 캐릭터가 하던 말
			var line := _next_talk()
			if line != "":
				Sfx.voice(float(p.get("voice", 1.0)), 3)
				stage.say(line, 2.0)
		"change":
			stage.toggle_clothes()
			if not DB.special(tag).get("ninja", false):
				Sfx.play("change_gown")
			# 검사복으로 갈아입을 땐 환복할 때 하던 말
			var cl: Array = DB.char_lines(tag, "change")
			if stage.outfit() == "gown" and not cl.is_empty():
				stage.say(str(cl[randi() % cl.size()]), 2.0)
		"weird":
			# 이상한 캐릭터: 누를 때마다 말만 겁니다
			if p.get("friend", false):
				Sfx.voice(float(p.get("voice", 1.0)), 4)
			else:
				Sfx.play("glitch")
			stage.say(_next_talk(), 2.4)
		"weird_change":
			# 옷은 여기서도 끝까지 안 갈아입음 (붉게 반짝)
			Sfx.play("glitch")
			Sfx.play("buzz")
			var refuse: Array = DB.WEIRD_FRIEND_REFUSE if p.get("friend", false) else DB.WEIRD_REFUSE
			stage.say(str(refuse[randi() % refuse.size()]), 2.2)


## 112번 지퍼 (근무 화면과 같은 소리·말). 여기서는 기록에 남기지 않음
func _on_zipper(kind: String) -> void:
	match kind:
		"pull":
			if Time.get_ticks_msec() - zip_say_ms > 2600:
				zip_say_ms = Time.get_ticks_msec()
				stage.say(DB.ZIP_TOUCH_LINES[randi() % DB.ZIP_TOUCH_LINES.size()], 1.6)
		"open":
			Sfx.play("change_gown", 0.8)
			Sfx.voice(float(p.get("voice", 1.0)) * 1.5, 4)
		"revealed":
			p["name"] = DB.ALIEN_NAME
			p["voice"] = 1.85
			_set_name(DB.ALIEN_NAME)
			talk_deck.clear()
			Sfx.play("glitch", 1.3, -6.0)
			Sfx.play("sparkle", 0.8, -3.0)
			var who := p
			get_tree().create_timer(0.7).timeout.connect(func():
				if is_instance_valid(stage) and is_same(who, p):
					stage.say(DB.ALIEN_REVEAL_LINES[randi() % DB.ALIEN_REVEAL_LINES.size()], 2.4)
					Sfx.voice(1.85, 5))


# ------------------------------------------------------------------ 돋보기 이스터에그

func _on_mag_btn() -> void:
	if popping:
		return
	if mag.visible:
		_mag_back()
	else:
		_mag_pop()


## 버튼 속 돋보기 그림이 진짜 돋보기가 되어 툭 떨어짐: 작게 튀어나와 커지면서 아래로 떨어져 두어 번 튐
func _mag_pop() -> void:
	popping = true
	mag_icon.visible = false
	var from: Vector2 = BOX.position + mag_btn.position + mag_btn.size * 0.5
	var to: Vector2 = BOX.position + MAG_REST - Magnifier.LENS_C
	mag.place_lens_at(from)
	mag.visible = true
	mag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mag.pivot_offset = Magnifier.LENS_C
	mag.scale = Vector2.ONE * 0.1
	mag.rotation = -0.9
	Sfx.play("logo_pop", 1.25, -4.0)
	var tw := create_tween()
	pop_tw = tw
	tw.set_parallel(true)
	tw.tween_property(mag, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(mag, "position:x", to.x, 0.62).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(mag, "position:y", to.y, 0.62).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(mag, "rotation", 0.0, 0.62).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(Sfx.play.bind("thud", 1.5, -5.0)).set_delay(0.23)      # 바닥에 처음 닿는 순간
	tw.tween_callback(Sfx.play.bind("tick", 0.7, -6.0)).set_delay(0.45)
	tw.chain().tween_callback(func():
		popping = false
		mag.position = mag.position.round()
		mag.mouse_filter = Control.MOUSE_FILTER_STOP)


func _mag_back() -> void:
	mag.dock()      # docked_changed(true) → _on_mag_docked 가 숨김
	Sfx.play("tick", 1.4)


func _on_mag_docked(is_docked: bool) -> void:
	if is_docked:
		mag.visible = false
		mag_icon.visible = true


## 돋보기 위치를 무대의 렌즈로 전달 (검사복 차림일 때만 속이 보임: 무대가 알아서 가림)
func _sync_lens() -> void:
	var sp: Vector2 = BOX.position + STAGE_RECT.position + stage.position
	var lp: Vector2 = mag.lens_center() - sp
	var want: bool = mag.visible and not mag.docked and not popping and stage.visible \
		and Rect2(Vector2.ZERO, stage.size).grow(40.0).has_point(lp)
	if want != stage.lens_on or (want and lp != stage.lens_pos):
		stage.lens_on = want
		stage.lens_pos = lp
		stage._update_lens()


# ------------------------------------------------------------------ 운영자 모드: 설명 쓰기

func _on_edit_btn() -> void:
	if editor.visible:
		_end_edit(true)
		return
	editor.text = DB.dex_note(tag)
	editor.visible = true
	editor.grab_focus()
	editor.set_caret_line(editor.get_line_count() - 1)
	editor.set_caret_column(editor.get_line(editor.get_line_count() - 1).length())
	edit_btn.text = "저장"
	UI.restyle(edit_btn, "primary")
	cancel_btn.visible = true
	folder_btn.visible = false


func _end_edit(save: bool) -> void:
	if editor == null or not editor.visible:
		return
	if save:
		if DB.set_dex_note(tag, editor.text):
			Sfx.play("save")
		else:
			Sfx.play("buzz")
	editor.visible = false
	editor.release_focus()
	edit_btn.text = "설명 쓰기"
	edit_btn.remove_theme_stylebox_override("normal")
	edit_btn.remove_theme_stylebox_override("hover")
	edit_btn.remove_theme_stylebox_override("pressed")
	edit_btn.remove_theme_stylebox_override("disabled")
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		edit_btn.remove_theme_color_override(k)
	cancel_btn.visible = false
	folder_btn.visible = true
	_refresh_note(true)


# ------------------------------------------------------------------ 입력

func _typing() -> bool:
	return search.has_focus() or (editor != null and editor.has_focus())


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		# ESC: 쓰던 글 취소 → 검색 지우기 → 창 닫기 순서
		get_viewport().set_input_as_handled()
		if editor != null and editor.visible:
			_end_edit(false)
		elif search.text != "" or search.has_focus():
			search.text = ""
			search.release_focus()
			_refresh_note(true)
		else:
			close()
	elif event is InputEventMouseButton and event.pressed and search.has_focus():
		# 검색 칸 밖을 누르면 글자 입력을 끝냄 (A/D 가 다시 캐릭터를 돌리게)
		if not search.get_global_rect().has_point((event as InputEventMouseButton).global_position):
			search.release_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or _typing() or not stage.visible:
		return
	match (event as InputEventKey).keycode:
		KEY_A, KEY_LEFT:
			stage.rotate_step(-1)
		KEY_D, KEY_RIGHT:
			stage.rotate_step(1)
		KEY_Q:
			stage.zoom_out()
		KEY_E:
			stage.zoom_in(stage.size * 0.5)


func _process(delta: float) -> void:
	if stage == null:
		return
	_sync_lens()
	if stage.visible and not _typing():
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			stage.pan(delta * 0.9)
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			stage.pan(-delta * 0.9)
