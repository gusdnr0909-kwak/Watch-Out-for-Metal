extends Control
## 가이드 매뉴얼. 출근일에 따라 해금된 쪽만 보입니다. 새로 열린 쪽에는 NEW 표시.
## 쪽마다 쉬운 말 한 줄 요약이 먼저 보이고, [자세히]를 누르면 어디·어떻게·놓치면이 펼쳐집니다 (새로 열린 쪽은 펼친 채로).

signal closed

var list: VBoxContainer
var title: Label
var scroll: ScrollContainer


func _init() -> void:
	UI.full(self)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.14, 0.16, 0.65)
	UI.full(dim)
	add_child(dim)
	var box := UI.panel(self, Rect2(140, 40, 1000, 640))
	title = UI.label(box, "가이드 매뉴얼", 28, UI.INK, UI.bold())
	title.position = Vector2(32, 22)
	var sub := UI.label(box, "[게임 단순화] 표시는 실제 지침을 게임용으로 줄인 부분입니다.", 14, UI.MUTED, UI.small())
	sub.position = Vector2(34, 62)
	var sc := ScrollContainer.new()
	sc.position = Vector2(28, 92)
	sc.size = Vector2(944, 470)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	scroll = sc
	list = UI.vbox(sc, 10)
	list.custom_minimum_size = Vector2(920, 0)
	var ok := UI.button(box, "확인", "primary", 22)
	UI.place(ok, Vector2(840, 574), Vector2(130, 48))
	ok.pressed.connect(func(): closed.emit())


## today: 출근 모드의 오늘 일차. "day" 가 붙은 쪽(강화일이 아닌 날짜 이벤트, 2026-12-18 장비 점검 날·기다리다 지친 환자)은
## 출근 모드에서 그날부터만 보이고 그날은 NEW. -2 면 Game 에서 읽고, 방사선사 모드는 -1 (날짜 쪽은 안 보임)
func open(stage: int, new_stage := -1, today := -2) -> void:
	for c in list.get_children():
		c.queue_free()
	if today == -2:
		today = int(Game.s.get("day", 0)) if Game.mode == "career" else -1
	# 새로 배운 것이 맨 위 (2026-12-13 사용자): 가장 최근에 열린 단계부터, 같은 단계 안에서는 원래 순서대로.
	# 날짜 쪽은 그 단계 묶음 맨 앞에 늦은 날부터, 오늘 열린 쪽은 맨 위로
	var pages := []
	for st in range(stage, -1, -1):
		var dated := []
		for pg in DB.MANUAL:
			# 방사선사 모드(today -1)는 "radio" 가 붙은 날짜 쪽만 (30초 퇴장은 방사선사 모드에서 늘 켜짐)
			if int(pg["stage"]) == st and pg.has("day") and (today >= int(pg["day"]) or (today == -1 and pg.get("radio", false))):
				dated.append(pg)
		dated.sort_custom(func(a, b): return int(a["day"]) > int(b["day"]))
		pages.append_array(dated)
		for pg in DB.MANUAL:
			if int(pg["stage"]) == st and not pg.has("day"):
				pages.append(pg)
	var today_pages := pages.filter(func(pg): return pg.has("day") and int(pg["day"]) == today)
	if not today_pages.is_empty():
		pages = today_pages + pages.filter(func(pg): return not today_pages.has(pg))
	scroll.set_deferred("scroll_vertical", 0)
	for page in pages:
		var fresh: bool = (int(page["stage"]) == new_stage and not page.has("day")) or (page.has("day") and int(page["day"]) == today)
		var card := UI.panel(null, Rect2(), Color.WHITE, UI.INK, 2)
		list.add_child(card)
		var head := UI.label(card, page["title"], 20, UI.INK, UI.bold())
		head.position = Vector2(16, 10)
		if fresh:
			var nl := UI.label(card, "NEW", 14, UI.PAPER, UI.bold())
			nl.add_theme_stylebox_override("normal", UI.box(UI.TEAL_D, UI.INK, 2))
			nl.position = Vector2(740, 10)
		# 쉬운 말 한 줄 요약이 먼저 (2026-12-14 사용자: 설명이 너무 복잡하고 어렵다). 어디·어떻게·놓치면은 [자세히]로 펼침
		var fs := UI.fs(15)
		var sfs := UI.fs(17)
		var sum := UI.label(card, _fill(str(page.get("sum", ""))), sfs, UI.TEAL_D, UI.bold())
		sum.position = Vector2(18, 40)
		sum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sum.custom_minimum_size = Vector2(874, 0)
		sum.size = Vector2(874, 0)
		# 줄 수는 어림하지 않고 라벨이 실제로 접힌 높이를 씀 (낱말 단위로 접혀서 글자 폭 어림보다 한 줄 더 나오는 일이 있음)
		var top := 40.0 + maxf(sum.get_minimum_size().y, sfs + 5.0) + 6.0
		var detail := Control.new()
		detail.position = Vector2(0, top)
		detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(detail)
		var rows := [["어디", page["where"]], ["어떻게", page["how"]], ["놓치면", page["miss"]]]
		# 글씨 크기 설정 반영: 긴 줄은 카드 안에서 줄바꿈하고 카드 높이를 그만큼 늘림
		var y := 0.0
		# 항목 이름 칸: 번역한 이름("Se escapar" 등)이 길면 그만큼 넓힘 (한국어는 그대로)
		var kw: float = fs * 4.8
		if Lang.cur() != Lang.DEFAULT:
			for r in rows:
				kw = maxf(kw, UI.small().get_string_size(Lang.t(str(r[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16.0)
		for i in rows.size():
			var txt := _fill(str(rows[i][1]))
			var k := UI.label(detail, rows[i][0], fs, UI.MUTED, UI.small())
			k.position = Vector2(18, y + 2)
			var v := UI.label(detail, txt, fs, UI.INK)
			v.position = Vector2(18 + kw, y)
			v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.custom_minimum_size = Vector2(880.0 - kw, 0)
			v.size = Vector2(880.0 - kw, 0)
			y += maxf(v.get_minimum_size().y, fs + 3.0)
		var open_h := top + y + 12.0
		var shut_h := top + 4.0
		var more := UI.button(card, "", "plain", 14)
		more.focus_mode = Control.FOCUS_NONE
		UI.place(more, Vector2(800, 8), Vector2(96, 28))
		var set_open := func(on: bool):
			detail.visible = on
			more.text = "접기 ▴" if on else "자세히 ▾"
			UI.fit_button(more, 96.0)      # 번역한 글이 길면 글씨를 줄여 버튼 폭 그대로
			more.size = Vector2(96, 28)
			card.custom_minimum_size = Vector2(910, open_h if on else shut_h)
		more.pressed.connect(func():
			set_open.call(not detail.visible)
			Sfx.play("page"))
		set_open.call(fresh)


## 금액 자리를 지금 값으로 채움
func _fill(text: String) -> String:
	return text.replace("{rent1}", Game.won(DB.rent(1))).replace("{rentN}", Game.won(DB.rent(DB.LAST_DAY))).replace("{bribe}", Game.won(DB.BRIBE_COST)) \
			.replace("{rate1}", DB.pay_rate_text(DB.PAY_RATE_START_BP)).replace("{rateN}", DB.pay_rate_text(DB.RADIO_PAY_RATE_BP))
