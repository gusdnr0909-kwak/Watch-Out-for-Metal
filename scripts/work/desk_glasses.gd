extends Control
## 안경 치트 (2026-12-10 사용자: "안경집은 필요 없고, 그냥 안경을 돋보기처럼 위치에 놓는 식으로. 테두리 처리").
## 돋보기 아래, 책상 위 제자리에 AI 글라스가 놓여 있음. 누르면 쓰고(책상엔 자국만), 자국을 다시 누르면 벗어 내려놓음.
## 그림은 사용자 디자인을 도트로 재해석한 assets/brand/ai_glasses_px.png 에 진한 외곽선을 둘러 책상 위 물건처럼 보이게 함.
## 멍청이 월드 엔딩 뒤 출근 모드에서만 보임 (방사선사 모드엔 없음, 확정).

signal toggled(on: bool)

const SCALE := 2.0
const OUTLINE := Color("#2e1920")     # 캐릭터·액세서리 외곽선과 같은 색
const GLOW := Color("#9ffff1")

var worn := false
var anim := -1.0          # 쓰고 벗는 움직임 (0 → 1)
var t := 0.0
var tex: Texture2D        # 외곽선을 두른 그림
var img: Image            # 클릭 판정용


func _ready() -> void:
	tex = _outlined(UI.glasses_tex())
	img = tex.get_image()
	size = tex.get_size() * SCALE + Vector2(8, 8)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## 그림 둘레에 1도트 진한 외곽선 (돋보기처럼 책상 위에서 또렷하게)
static func _outlined(src: Texture2D) -> Texture2D:
	var a := src.get_image()
	if a.is_compressed():
		a.decompress()
	a.convert(Image.FORMAT_RGBA8)
	var w := a.get_width() + 2
	var h := a.get_height() + 2
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var sx := x - 1
			var sy := y - 1
			if sx >= 0 and sy >= 0 and sx < a.get_width() and sy < a.get_height() and a.get_pixel(sx, sy).a > 0.5:
				out.set_pixel(x, y, a.get_pixel(sx, sy))
				continue
			var near := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var qx: int = sx + d.x
				var qy: int = sy + d.y
				if qx >= 0 and qy >= 0 and qx < a.get_width() and qy < a.get_height() and a.get_pixel(qx, qy).a > 0.5:
					near = true
					break
			if near:
				out.set_pixel(x, y, OUTLINE)
	return ImageTexture.create_from_image(out)


func set_worn(on: bool, animate := true) -> void:
	worn = on
	anim = 0.0 if animate else -1.0
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var press: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if press:
		accept_event()
		toggled.emit(not worn)


## 그림이 있는 곳(또는 쓰고 있을 때 남은 자국)만 눌림
func _has_point(point: Vector2) -> bool:
	var p := (point - Vector2(4, 4)) / SCALE
	if p.x < -2 or p.y < -2 or p.x >= img.get_width() + 2 or p.y >= img.get_height() + 2:
		return false
	for d in [Vector2.ZERO, Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
		var q: Vector2 = (p + d).floor()
		if q.x >= 0 and q.y >= 0 and q.x < img.get_width() and q.y < img.get_height() and img.get_pixelv(Vector2i(q)).a > 0.5:
			return true
	return false


func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	if anim >= 0.0:
		anim += delta / 0.35
		if anim >= 1.0:
			anim = -1.0
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2(4, 4), tex.get_size() * SCALE)
	# 책상 위 그림자 (돋보기와 같은 느낌)
	var shadow := Color(0.15, 0.1, 0.06, 0.22 if not worn else 0.12)
	draw_texture_rect(tex, Rect2(r.position + Vector2(3, 4), r.size), false, shadow)
	var k := 1.0
	if anim >= 0.0:
		k = anim if not worn else 1.0 - anim
	elif worn:
		k = 0.0
	if k <= 0.0:
		return
	# 쓸 때는 위로 떠오르며 사라지고, 벗으면 내려앉음
	var lift := (1.0 - k) * 26.0
	var rr := Rect2(r.position - Vector2(0, lift), r.size)
	draw_texture_rect(tex, rr, false, Color(1, 1, 1, k))
	# 렌즈 위로 흐르는 청록 빛
	if not worn and anim < 0.0:
		var sweep := fmod(t * 0.7, 1.8) - 0.4
		for i in 3:
			var x := rr.position.x + rr.size.x * (sweep + i * 0.035)
			if x > rr.position.x + 8 and x < rr.end.x - 8:
				draw_rect(Rect2(x, rr.position.y + 10, 3, rr.size.y - 20), Color(GLOW, 0.45 - i * 0.13))
