extends Control
## 보드판 포스트잇 (2026-12-14 사용자): 출근 모드 15~18일에만, 누가 붙여 둔 쪽지가 차트 일부를 가림. 눌러서 떼면 끝.
## 돈·패널티·콤보와 무관하고 잘못된 터치로도 치지 않음. 붙는 때는 출근 때와 촬영을 마친 뒤뿐 (work_screen 이 정함).
## 2026-12-14 사용자: "더 크게, 각도를 좀 달리해서. 등장하게 되면 한번에 컬러별로 2개~3개씩" → 한 번에 색 다른 2~3장 (work_screen 이 붙임)
## 그림: 사용자에게 받을 때까지 임시 사각형. assets/tools/postit.png(흰 종이)를 넣으면 그 그림을 색별로 물들여 씀 (글씨는 게임이 위에 씀).

signal peeled

const SIZE := Vector2(190, 190)
const TEX_PATH := "res://assets/tools/postit.png"
const FONT_SIZE := 18
const TEXT_RECT := Rect2(15, 42, 160, 136)   # 글씨 칸 (위쪽 띠는 접착 부분이라 비움)
## 종이 색: 노랑·분홍·하늘·연두·주황 (한 번에 붙는 쪽지는 서로 다른 색)
const COLORS := [Color("#f4e37c"), Color("#f6aecb"), Color("#a6d6f0"), Color("#bfe6a0"), Color("#f7c57e")]
const INK := Color("#3b3a2c")

var enabled := true      # 일시 정지·촬영 중에는 work_screen 이 끔
var on := false          # 붙어 있는지 (떼는 중이면 false)
var tex: Texture2D
var label: Label
var tw: Tween
var col: Color = COLORS[0]


func _ready() -> void:
	size = SIZE
	pivot_offset = SIZE * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if ResourceLoader.exists(TEX_PATH):
		tex = load(TEX_PATH)
	label = UI.label(self, "", FONT_SIZE, INK, UI.font())
	label.position = TEXT_RECT.position
	label.size = TEXT_RECT.size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _draw() -> void:
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, SIZE), false, col)
		return
	# 임시 그림: 그림자 · 색 종이 · 위쪽 접착 띠 · 오른쪽 아래 살짝 들린 귀퉁이
	draw_rect(Rect2(Vector2(4, 5), SIZE), Color(0, 0, 0, 0.16))
	draw_rect(Rect2(Vector2.ZERO, SIZE), col)
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE.x, 32)), col.darkened(0.07))
	var c := SIZE
	draw_colored_polygon(PackedVector2Array([c - Vector2(28, 0), c - Vector2(0, 28), c]), col.darkened(0.14))
	draw_colored_polygon(PackedVector2Array([c - Vector2(28, 0), c - Vector2(0, 28), c - Vector2(20, 20)]), col.lightened(0.4))


## 쪽지를 붙임. at = 보드판 좌표의 왼쪽 위. animate 면 delay 뒤에 톡 하고 내려앉음
func stick(text: String, at: Vector2, rot: float, color: Color, animate := true, delay := 0.0) -> void:
	if tw:
		tw.kill()
	col = color
	# 번역한 쪽지가 칸보다 넓으면 글씨를 줄임 (한국어는 늘 FONT_SIZE 그대로)
	text = Lang.t(text)
	var fs := FONT_SIZE
	while fs > 11 and UI.font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > TEXT_RECT.size.x:
		fs -= 1
	label.add_theme_font_size_override("font_size", fs)
	label.text = text
	position = at
	rotation = rot
	on = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()
	if animate:
		scale = Vector2(1.12, 1.12)
		modulate.a = 0.0
		tw = create_tween()
		tw.tween_interval(delay)
		tw.set_parallel()
		tw.tween_property(self, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "modulate:a", 1.0, 0.12)
	else:
		scale = Vector2.ONE
		modulate.a = 1.0


## 떼어 냄: 귀퉁이부터 들리며 날아가 사라짐
func peel() -> void:
	if not on:
		return
	on = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Sfx.play("peel")
	if tw:
		tw.kill()
	tw = create_tween().set_parallel()
	tw.tween_property(self, "rotation", rotation + 0.55, 0.28).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "position", position + Vector2(46, -34), 0.28).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", Vector2(0.85, 0.85), 0.28)
	tw.tween_property(self, "modulate:a", 0.0, 0.28).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func(): visible = false)
	peeled.emit()


## 하루가 바뀔 때 등: 연출 없이 바로 치움
func clear() -> void:
	if tw:
		tw.kill()
	on = false
	visible = false


func _gui_input(event: InputEvent) -> void:
	if not on or not enabled:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		peel()
