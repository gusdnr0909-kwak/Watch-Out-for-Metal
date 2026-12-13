extends Control
## 가이드 매뉴얼. 출근일에 따라 해금된 쪽만 보입니다. 새로 열린 쪽에는 NEW 표시.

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


func open(stage: int, new_stage := -1) -> void:
	for c in list.get_children():
		c.queue_free()
	# 새로 배운 것이 맨 위 (2026-12-13 사용자): 가장 최근에 열린 단계부터, 같은 단계 안에서는 원래 순서대로
	var pages := []
	for st in range(stage, -1, -1):
		for pg in DB.MANUAL:
			if int(pg["stage"]) == st:
				pages.append(pg)
	scroll.set_deferred("scroll_vertical", 0)
	for page in pages:
		var card := UI.panel(null, Rect2(), Color.WHITE, UI.INK, 2)
		card.custom_minimum_size = Vector2(910, 96)
		list.add_child(card)
		var head := UI.label(card, page["title"], 20, UI.INK, UI.bold())
		head.position = Vector2(16, 10)
		if int(page["stage"]) == new_stage:
			var nl := UI.label(card, "NEW", 14, UI.PAPER, UI.bold())
			nl.add_theme_stylebox_override("normal", UI.box(UI.TEAL_D, UI.INK, 2))
			nl.position = Vector2(830, 10)
		var rows := [["어디", page["where"]], ["어떻게", page["how"]], ["놓치면", page["miss"]]]
		# 글씨 크기 설정 반영: 긴 줄은 카드 안에서 줄바꿈하고 카드 높이를 그만큼 늘림
		var fs := UI.fs(15)
		var y := 38.0
		for i in rows.size():
			var k := UI.label(card, rows[i][0], fs, UI.MUTED, UI.small())
			k.position = Vector2(18, y + 2)
			var v := UI.label(card, rows[i][1], fs, UI.INK)
			v.position = Vector2(18 + fs * 4.8, y)
			v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.custom_minimum_size = Vector2(880.0 - fs * 4.8, 0)
			v.size = Vector2(880.0 - fs * 4.8, 0)
			var lines := maxi(1, int(ceil(UI.font().get_string_size(str(rows[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / (870.0 - fs * 4.8))))
			y += lines * (fs + 3.0)
		card.custom_minimum_size = Vector2(910, maxf(100.0, y + 12.0))
