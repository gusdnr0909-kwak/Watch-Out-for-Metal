class_name SkipHint
extends HBoxContainer
## 넘기기·건너뛰기 표시. 어느 화면에서나 오른쪽 아래 같은 자리에 같은 모양으로 놓임
## (2026-12-14 사용자: 스킵 표시는 항상 같은 곳에 일관되게)
##   "건너뛰기 ▶▶"  장면 전체를 넘김. 누를 수 있음
##   "Space ▶"      다음 장으로 (Space·클릭). 뒤에 "2/4" 같은 쪽수가 붙기도 함
## 순서는 언제나 건너뛰기가 왼쪽, Space 가 맨 오른쪽.

signal skip_pressed

const RIGHT := 1256.0       # 표시의 오른쪽 끝
const BOTTOM := 708.0       # 표시의 아래 끝
const H := 26.0
const W := 420.0
const SKIP_TEXT := "건너뛰기 ▶▶"
const NEXT_TEXT := "Space ▶"
const BG := Color("#1e2b31")
const EDGE := Color("#6b7c84")
const INK_C := Color("#dfe7e9")

var skip_btn: Button
var next_box: PanelContainer
var next_l: Label


## parent 위에 표시를 놓음. 처음엔 둘 다 숨김
static func add_to(parent: Node) -> SkipHint:
	var h := SkipHint.new()
	parent.add_child(h)
	return h


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 8)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(RIGHT - W, BOTTOM - H)
	size = Vector2(W, H)
	z_index = 20
	skip_btn = Button.new()
	skip_btn.text = SKIP_TEXT
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.add_theme_font_override("font", UI.small())
	skip_btn.add_theme_font_size_override("font_size", 15)
	skip_btn.add_theme_stylebox_override("normal", _chip(BG, EDGE))
	skip_btn.add_theme_stylebox_override("hover", _chip(BG.lightened(0.12), INK_C))
	skip_btn.add_theme_stylebox_override("pressed", _chip(BG.lightened(0.2), INK_C))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		skip_btn.add_theme_color_override(k, INK_C)
	skip_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	skip_btn.pressed.connect(func():
		Sfx.play("click")
		skip_pressed.emit())
	skip_btn.visible = false
	add_child(skip_btn)
	next_box = PanelContainer.new()
	next_box.add_theme_stylebox_override("panel", _chip(BG, EDGE))
	next_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	next_box.visible = false
	add_child(next_box)
	next_l = UI.label(next_box, NEXT_TEXT, 15, INK_C, UI.small())
	next_l.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _chip(bg: Color, edge: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(0)
	s.anti_aliasing = false
	s.content_margin_left = 9
	s.content_margin_right = 9
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	return s


## "건너뛰기 ▶▶" 를 보이거나 숨김
func show_skip(on: bool) -> SkipHint:
	skip_btn.visible = on
	return self


## "Space ▶" 를 보이거나 숨김. count 는 "2/4" 같은 쪽수
func show_next(on: bool, count := "") -> SkipHint:
	next_box.visible = on
	next_l.text = NEXT_TEXT if count == "" else "%s  %s" % [NEXT_TEXT, count]
	return self
