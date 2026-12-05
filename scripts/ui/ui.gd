class_name UI
extends RefCounted
## 도트 스타일의 창백하고 깔끔한 디자인 언어 (확정 방향, 토큰 값은 제안)
## 2px 잉크 테두리, 둥근 모서리 없음, 아래로 각진 그림자, 볼드·색상 강조는 차트에 쓰지 않음.

const PAPER := Color("#f4f7f7")
const WALL := Color("#dce5e6")
const WALL2 := Color("#cfdadc")
const INK := Color("#1e2b31")
const MUTED := Color("#6b7c84")
const LINE := Color("#b9c7cb")
const TEAL := Color("#5fa8a0")
const TEAL_D := Color("#3f8077")
const RED := Color("#d9463b")
const RED_D := Color("#a8322a")
const GLASS := Color("#2de0c8")
const DESK := Color("#c9c2b6")
const BOARD := Color("#b7aa95")

static var _font: Font = null
static var _bold: Font = null
static var _small: Font = null
static var _theme: Theme = null
static var _tex := {}


## 브랜드 그림 (사용자 제공 로고, AI 글라스 도트 재해석)
static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load("res://assets/brand/%s.png" % name)
	return _tex[name]


static func wordmark() -> Texture2D:
	return tex("wordmark")


static func glasses_tex() -> Texture2D:
	return tex("ai_glasses_px")


static func font() -> Font:
	if _font == null:
		_font = load("res://assets/fonts/Galmuri11.ttf")
	return _font


static func bold() -> Font:
	if _bold == null:
		_bold = load("res://assets/fonts/Galmuri11-Bold.ttf")
	return _bold


static func small() -> Font:
	if _small == null:
		_small = load("res://assets/fonts/Galmuri9.ttf")
	return _small


static func box(bg: Color, border := INK, bw := 2, shadow := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	if shadow > 0:
		s.border_width_bottom = bw + shadow
	s.set_corner_radius_all(0)
	s.anti_aliasing = false
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 18
	t.set_color("font_color", "Label", INK)
	_button_styles(t, "Button", PAPER, INK)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_focus_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", MUTED)
	t.set_stylebox("panel", "Panel", box(PAPER, INK, 2, 3))
	t.set_stylebox("panel", "PanelContainer", box(PAPER, INK, 2, 3))
	t.set_stylebox("normal", "LineEdit", box(Color.WHITE, INK, 2))
	t.set_stylebox("focus", "LineEdit", box(Color.WHITE, TEAL_D, 2))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_stylebox("grabber_area", "HSlider", box(TEAL, INK, 2))
	t.set_stylebox("slider", "HSlider", box(WALL2, INK, 2))
	_theme = t
	return t


static func _button_styles(t: Theme, type: String, bg: Color, border: Color) -> void:
	var n := box(bg, border, 2, 3)
	var hv := box(bg.lightened(0.25), border, 2, 3)
	var pr := box(bg.darkened(0.08), border, 2, 0)
	pr.content_margin_top = 9
	var ds := box(bg.darkened(0.1), MUTED, 2, 1)
	t.set_stylebox("normal", type, n)
	t.set_stylebox("hover", type, hv)
	t.set_stylebox("pressed", type, pr)
	t.set_stylebox("disabled", type, ds)
	t.set_stylebox("focus", type, StyleBoxEmpty.new())


static func button(parent: Node, text: String, kind := "plain", size := 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	match kind:
		"primary":
			_style_button(b, TEAL, INK, Color.WHITE)
		"danger":
			_style_button(b, PAPER, RED, RED_D)
		"dark":
			_style_button(b, INK, INK, PAPER)
	b.pressed.connect(func(): Sfx.play("click"))
	if parent:
		parent.add_child(b)
	return b


static func _style_button(b: Button, bg: Color, border: Color, fc: Color) -> void:
	b.add_theme_stylebox_override("normal", box(bg, border, 2, 3))
	b.add_theme_stylebox_override("hover", box(bg.lightened(0.15), border, 2, 3))
	var pr := box(bg.darkened(0.1), border, 2, 0)
	pr.content_margin_top = 9
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("disabled", box(bg.darkened(0.25).lerp(WALL2, 0.6), MUTED, 2, 1))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", MUTED)


static func label(parent: Node, text: String, size := 18, color := INK, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if f:
		l.add_theme_font_override("font", f)
	if parent:
		parent.add_child(l)
	return l


static func panel(parent: Node, rect: Rect2, bg := PAPER, border := INK, shadow := 3) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.add_theme_stylebox_override("panel", box(bg, border, 2, shadow))
	if parent:
		parent.add_child(p)
	return p


static func place(c: Control, pos: Vector2, size := Vector2.ZERO) -> Control:
	c.position = pos
	if size != Vector2.ZERO:
		c.size = size
	return c


static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static func vbox(parent: Node, sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	if parent:
		parent.add_child(v)
	return v


static func hbox(parent: Node, sep := 8) -> HBoxContainer:
	var v := HBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	if parent:
		parent.add_child(v)
	return v


## 화면 바탕: 병원 벽 타일 무늬
static func wall_bg(parent: Node) -> ColorRect:
	var r := ColorRect.new()
	r.color = WALL
	full(r)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	var tex := TextureRect.new()
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in 16:
		img.set_pixel(i, 15, Color(1, 1, 1, 0.35))
		img.set_pixel(15, i, Color(1, 1, 1, 0.35))
	tex.texture = ImageTexture.create_from_image(img)
	tex.stretch_mode = TextureRect.STRETCH_TILE
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full(tex)
	tex.scale = Vector2(2, 2)
	tex.size = Vector2(640, 360)
	parent.add_child(tex)
	return r


## 흐르는 청록 볼드 (안경 치트 전용)
class FlowEffect extends RichTextEffect:
	var bbcode := "flow"

	func _process_custom_fx(c: CharFXTransform) -> bool:
		var t := fmod(c.elapsed_time * 1.6 - c.relative_index * 0.08, 1.0)
		var k := 0.5 + 0.5 * sin(t * TAU)
		c.color = Color("#13a89e").lerp(Color("#9ffff1"), k)
		return true
