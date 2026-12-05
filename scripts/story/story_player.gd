extends Control
## 스토리 컷 재생: 와이드 도트 그림 1컷씩, 위아래 검은 레터박스, 아래 레터박스에 자막 (확정).
## 스페이스바(또는 클릭)로 다음 컷. 한 번 본 장면은 건너뛰기 가능 (확정).

signal finished

const PainterScript := preload("res://scripts/story/scene_painter.gd")

var painter: Control
var title_l: Label
var sub: Label
var hint: Label
var skip_btn: Button
var cuts: Array = []
var idx := 0
var shown := 0.0
var full_text := ""
var done := false


func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color("#0b0f12")
	UI.full(bg)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	painter = PainterScript.new()
	painter.position = Vector2(0, 86)
	painter.size = Vector2(1280, 548)
	painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(painter)
	title_l = UI.label(self, "", 18, Color("#9aa8ad"), UI.small())
	title_l.position = Vector2(32, 32)
	sub = UI.label(self, "", 24, Color("#f4f7f7"))
	sub.position = Vector2(80, 646)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(1120, 0)
	sub.size = Vector2(1120, 60)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint = UI.label(self, "Space ▶", 14, Color("#6b7c84"), UI.small())
	hint.position = Vector2(1140, 692)
	skip_btn = UI.button(self, "건너뛰기", "dark", 15)
	UI.place(skip_btn, Vector2(1140, 26), Vector2(116, 34))
	skip_btn.pressed.connect(_finish)


## raw: [{scene,text}] 또는 [[scene, text]]
func play(raw: Array, title := "", can_skip := false, glasses_hero := false) -> void:
	cuts.clear()
	for c in raw:
		if c is Dictionary:
			cuts.append([c["scene"], c["text"]])
		else:
			cuts.append(c)
	title_l.text = title
	skip_btn.visible = can_skip
	painter.glasses_hero = glasses_hero
	idx = -1
	done = false
	_next()


func _next() -> void:
	idx += 1
	if idx >= cuts.size():
		_finish()
		return
	painter.show_scene(cuts[idx][0])
	full_text = cuts[idx][1]
	shown = 0.0
	sub.text = ""
	painter.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(painter, "modulate:a", 1.0, 0.35)
	Sfx.play("page", 0.8)
	hint.text = "Space ▶  %d/%d" % [idx + 1, cuts.size()]


func _finish() -> void:
	if done:
		return
	done = true
	finished.emit()


func _advance() -> void:
	if done:
		return
	if shown < full_text.length():
		shown = full_text.length()
		sub.text = full_text
	else:
		_next()


func _process(delta: float) -> void:
	if done or full_text == "":
		return
	if shown < full_text.length():
		var before := int(shown)
		shown += delta * 28.0
		sub.text = full_text.substr(0, int(shown))
		if int(shown) != before and int(shown) % 3 == 0:
			Sfx.play("tick", 1.6, -16.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or done:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				_advance()
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if skip_btn.visible:
					_finish()
					get_viewport().set_input_as_handled()
