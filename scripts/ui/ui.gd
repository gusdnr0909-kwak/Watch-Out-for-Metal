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
## 좋은 일(청록)·나쁜 일(빨강) 한 쌍. 색약 모드(설정 > 보기 편하게)에서는 파랑·주황으로 바뀜 → apply_palette()
const TEAL_BASE := Color("#5fa8a0")
const TEAL_D_BASE := Color("#3f8077")
const RED_BASE := Color("#d9463b")
const RED_D_BASE := Color("#a8322a")
## 색약 모드: 적록 색약(1·2형)·청황 색약(3형) 모두 구별되는 파랑·주황 (Okabe-Ito 색상표 계열)
const CB_GOOD := Color("#3b86c8")
const CB_GOOD_D := Color("#1f5f9e")
const CB_BAD := Color("#e0730a")
const CB_BAD_D := Color("#a85200")
static var TEAL := TEAL_BASE
static var TEAL_D := TEAL_D_BASE
static var RED := RED_BASE
static var RED_D := RED_D_BASE
static var cb := false          # 색약 모드가 켜져 있는지 (색 말고 기호도 같이 붙일 때 봄)
## 글씨 크기 단계별 배율 (설정 > 보기 편하게): 작게 / 보통 / 크게 / 아주 크게. 말풍선·알림·매뉴얼에 적용
const TEXT_SCALE := [0.9, 1.0, 1.2, 1.4]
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


## 글꼴은 지금 언어에 맞는 것으로 (한국어 · 라틴 · 키릴은 Galmuri, 일본어 · 중국어 · 태국어는 그 나라 글꼴) → Lang.ui_font()
static func font() -> Font:
	if _font == null:
		_font = Lang.ui_font("regular")
	return _font


static func bold() -> Font:
	if _bold == null:
		_bold = Lang.ui_font("bold")
	return _bold


static func small() -> Font:
	if _small == null:
		_small = Lang.ui_font("small")
	return _small


## 언어가 바뀜: 글꼴과 테마를 새로 고름. 이미 만든 화면은 다시 그려야 바뀜
static func reset_fonts() -> void:
	_font = null
	_bold = null
	_small = null
	_theme = null


## 설정의 색약 모드를 색에 반영. 이미 만들어진 화면은 다시 그려야 바뀜 (타이틀·근무 화면이 알아서 다시 칠함)
static func apply_palette(on: bool) -> void:
	cb = on
	TEAL = CB_GOOD if on else TEAL_BASE
	TEAL_D = CB_GOOD_D if on else TEAL_D_BASE
	RED = CB_BAD if on else RED_BASE
	RED_D = CB_BAD_D if on else RED_D_BASE
	_theme = null


## 색약 모드에서만 알림 앞에 붙는 기호: 색이 아니라 모양으로도 좋음·나쁨을 알 수 있게
static func mark(good: bool) -> String:
	if not cb:
		return ""
	return "○ " if good else "✕ "


## 글씨 크기 설정을 반영한 크기 (말풍선·알림 등 읽는 글씨용)
static func fs(n: int) -> int:
	var lv := clampi(int(Game.profile.get("font_size", 1)), 0, TEXT_SCALE.size() - 1)
	return int(round(n * float(TEXT_SCALE[lv])))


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
	restyle(b, kind)
	b.pressed.connect(func(): Sfx.play("click"))
	if parent:
		parent.add_child(b)
	return b


## 버튼 색을 종류대로 칠함. 색약 모드를 바꾼 뒤 이미 만든 버튼을 다시 칠할 때도 씀
static func restyle(b: Button, kind: String) -> void:
	match kind:
		"primary":
			_style_button(b, TEAL, INK, Color.WHITE)
		"danger":
			_style_button(b, PAPER, RED, RED_D)
		"dark":
			_style_button(b, INK, INK, PAPER)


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


## 체크 상자. 기본 테마는 켰을 때 글자가 하얗게 떠서, 상자 그림과 글자 색을 상태마다 같게 맞춤
static func checkbox(parent: Node, text: String, size := 15) -> CheckBox:
	var ck := CheckBox.new()
	ck.text = text
	ck.focus_mode = Control.FOCUS_NONE
	ck.add_theme_font_size_override("font_size", size)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		ck.add_theme_color_override(k, INK)
	var st := box(PAPER, INK, 2, 2)
	for k in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		ck.add_theme_stylebox_override(k, st)
	ck.add_theme_icon_override("unchecked", _check_icon(false))
	ck.add_theme_icon_override("checked", _check_icon(true))
	ck.add_theme_constant_override("h_separation", 8)
	if parent:
		parent.add_child(ck)
	return ck


static func _check_icon(on: bool) -> ImageTexture:
	var n := 18
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	im.fill(INK)
	im.fill_rect(Rect2i(2, 2, n - 4, n - 4), TEAL if on else Color.WHITE)
	if on:
		# 도트 체크 표시 (2px 굵기)
		for pt in [[4, 9], [5, 10], [6, 11], [7, 12], [8, 11], [9, 10], [10, 9], [11, 8], [12, 7], [13, 6]]:
			im.fill_rect(Rect2i(pt[0], pt[1] - 2, 2, 3), Color.WHITE)
	return ImageTexture.create_from_image(im)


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
		if c is Button:
			fit_button(c, size.x)
		c.size = size
	return c


## 번역한 글이 버튼 폭(w)보다 길면 들어갈 때까지 글씨를 줄임 (한국어에서는 아무것도 안 함).
## Godot 버튼은 글보다 작아질 수 없어서, 그냥 두면 버튼이 옆으로 늘어나 옆 버튼을 덮음
static func fit_button(b: Button, w: float) -> void:
	if Lang.cur() == Lang.DEFAULT or b.text == "":
		return
	var f: Font = font()
	var fs: int = b.get_theme_font_size("font_size")
	var text := Lang.t(b.text)
	var room := w - 24.0
	while fs > 10 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	b.add_theme_font_size_override("font_size", fs)
	b.clip_text = true


## 번역한 글이 한 줄 폭(w)에 들어갈 때까지 글씨를 줄임 (한국어에서는 아무것도 안 함). 그래도 넘치면 잘라 보여 줌
static func fit_label(l: Label, w: float, min_fs := 9) -> void:
	if Lang.cur() == Lang.DEFAULT or l.text == "":
		return
	var f: Font = l.get_theme_font("font") if l.has_theme_font_override("font") else font()
	var size0: int = l.get_theme_font_size("font_size")
	var n := size0
	var text := Lang.t(l.text)
	l.clip_text = true      # 먼저 켜야 함: 꺼져 있으면 글자 폭보다 칸을 좁힐 수 없음
	while n > min_fs and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x > w:
		n -= 1
	if n != size0:
		l.add_theme_font_size_override("font_size", n)
		l.position.y += floorf((size0 - n) * 0.5)      # 줄어든 만큼 아래로: 옆 글과 밑줄이 맞게
	l.size.x = w


## 여러 줄로 접히는 글: 번역한 글이 칸(w × h)에 들어갈 때까지 글씨를 줄임 (한국어에서는 아무것도 안 함)
static func fit_wrapped(l: Label, w: float, h: float, min_fs := 8) -> void:
	if Lang.cur() == Lang.DEFAULT or l.text == "":
		return
	var f: Font = l.get_theme_font("font") if l.has_theme_font_override("font") else font()
	var n: int = l.get_theme_font_size("font_size")
	var text := Lang.t(l.text)
	l.size.x = w
	# 글꼴로 잰 높이와 글자 칸이 스스로 잰 높이 가운데 큰 쪽이 들어갈 때까지 (둘이 줄을 나누는 자리가 조금 다름)
	while n > min_fs and maxf(f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, n).y, l.get_minimum_size().y) > h:
		n -= 1
		l.add_theme_font_size_override("font_size", n)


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
