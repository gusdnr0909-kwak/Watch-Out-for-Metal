extends Control
## 책상 위 도구 자리 자국 (2026-12-23 사용자: "셋다 동일한 실루엣 테두리가 있어야 해요").
## 돋보기 · 찬 물수건 · 엑스레이 모니터가 놓이는 자리마다, 그 도구 모양 그대로 살짝 파인 자국을 같은 방식으로 그립니다.
## 도구보다 GROW 픽셀 크게 두르고, 바깥 RIM 픽셀은 조금 더 진하게. 아래쪽 턱에 걸린 빛과 파인 안쪽 두 겹 (예전 돋보기 자국과 같은 느낌).
## 크기는 화면 픽셀 기준이라 도구마다 책상 위 크기가 달라도 테두리 굵기는 똑같습니다.
## 도구를 집어 가도 자국은 남아서 돌려놓을 자리를 알려 줍니다. 그날 안 나오는 도구는 자국도 없습니다.

const GROW := 3          # 도구 둘레로 넓힌 폭 (화면 픽셀)
const RIM := 2           # 그중 더 진한 바깥 테두리 폭
const PAD := GROW + 2
const LIGHT := Color(1, 1, 1, 0.5)               # 아래쪽 턱에 걸린 빛
const DARK := Color(0.2, 0.15, 0.1, 0.34)        # 파인 안쪽
const LIGHT_OFS := Vector2(1.5, 2.0)

var marks := {}          # 이름 → {tex, pos}  (pos = 도구가 놓인 자리의 왼쪽 위, 부모 좌표)
var _cache := {}         # 이름 → 만들어 둔 자국 그림 (도구 크기가 같으면 다시 안 만듦)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## mask: 책상 위 크기 그대로의 도구 그림(알파만 봄). 같은 이름이면 자리만 바꿈
func set_mark(tool: String, mask: Image, at: Vector2, shown: bool) -> void:
	if not shown or mask == null:
		marks.erase(tool)
		queue_redraw()
		return
	var key := "%s:%dx%d" % [tool, mask.get_width(), mask.get_height()]
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(_make(mask))
	marks[tool] = {"tex": _cache[key], "pos": at - Vector2(PAD, PAD)}
	queue_redraw()


## 그림 원본(어떤 크기든)을 책상 위 크기로 줄인 알파 그림
static func mask_of(src: Image, dock_size: Vector2) -> Image:
	var a := src.duplicate() as Image
	if a.is_compressed():
		a.decompress()
	a.convert(Image.FORMAT_RGBA8)
	a.resize(maxi(1, roundi(dock_size.x)), maxi(1, roundi(dock_size.y)), Image.INTERPOLATE_BILINEAR)
	return a


static func _make(mask: Image) -> Image:
	var w := mask.get_width() + PAD * 2
	var h := mask.get_height() + PAD * 2
	var on := PackedByteArray()
	on.resize(w * h)
	for y in mask.get_height():
		for x in mask.get_width():
			if mask.get_pixel(x, y).a > 0.08:
				on[(y + PAD) * w + x + PAD] = 1
	var shape := _grow(on, w, h, GROW)
	var inner := _shrink(shape, w, h, RIM)
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for i in w * h:
		if shape[i] == 0:
			continue
		var a := 1.0 if inner[i] == 0 else 110.0 / 255.0      # 테두리는 진하게, 안쪽은 옅게
		out.set_pixel(i % w, i / w, Color(1, 1, 1, a))
	return out


## 네모 모양으로 r 픽셀 넓힘 (가로 → 세로 두 번)
static func _grow(src: PackedByteArray, w: int, h: int, r: int) -> PackedByteArray:
	return _pass(_pass(src, w, h, r, true, true), w, h, r, false, true)


static func _shrink(src: PackedByteArray, w: int, h: int, r: int) -> PackedByteArray:
	return _pass(_pass(src, w, h, r, true, false), w, h, r, false, false)


static func _pass(src: PackedByteArray, w: int, h: int, r: int, horiz: bool, grow: bool) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * h)
	for y in h:
		for x in w:
			var v := 0 if grow else 1
			for d in range(-r, r + 1):
				var xx := x + d if horiz else x
				var yy := y if horiz else y + d
				var s := 0
				if xx >= 0 and yy >= 0 and xx < w and yy < h:
					s = src[yy * w + xx]
				if grow and s == 1:
					v = 1
					break
				if not grow and s == 0:
					v = 0
					break
			out[y * w + x] = v
	return out


func _draw() -> void:
	for m in marks.values():
		var tex: Texture2D = m["tex"]
		var r := Rect2(m["pos"], tex.get_size())
		draw_texture_rect(tex, Rect2(r.position + LIGHT_OFS, r.size), false, LIGHT)
		draw_texture_rect(tex, r, false, DARK)
