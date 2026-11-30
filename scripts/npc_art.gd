class_name NpcArt
extends RefCounted
## NPC 한 명을 32x64 로우레조 픽셀 이미지로 그립니다.
## 같은 이미지를 2D 화면(확대)과 3D 촬영실(복셀)에서 같이 씁니다.

const W := 32
const H := 64

const OUTLINE := Color(0.07, 0.06, 0.1)
const EYE := Color(0.1, 0.09, 0.14)
const SILVER := Color(0.8, 0.83, 0.88)
const GOLD := Color(1.0, 0.8, 0.25)

## 클릭 판정 영역(픽셀 좌표). 겹치면 작은 영역이 우선.
const ITEM_RECTS := {
	"hairpin": [Rect2i(15, 2, 6, 4)],
	"earrings": [Rect2i(9, 11, 3, 4), Rect2i(20, 11, 3, 4)],
	"necklace": [Rect2i(12, 17, 8, 6)],
	"glasses": [Rect2i(11, 7, 10, 5)],
	"clothing_metal": [Rect2i(13, 19, 5, 17)],
	"watch": [Rect2i(5, 33, 5, 4)],
	"phone": [Rect2i(18, 38, 5, 7)],
	"keys": [Rect2i(10, 38, 4, 5)],
	"belt": [Rect2i(12, 35, 8, 4)],
	"anklet": [Rect2i(9, 54, 7, 3)],
	"piercing": [Rect2i(15, 11, 4, 3)],
	"hearing_aid": [Rect2i(20, 6, 4, 4)],
	"patch": [Rect2i(5, 27, 5, 5)],
	"insulin_pump": [Rect2i(19, 31, 5, 5)],
}


static func item_origin(id: String) -> Vector2i:
	var r: Rect2i = ITEM_RECTS[id][0]
	return r.position + r.size / 2


static func render(npc: Dictionary) -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	if npc.is_empty():
		return img
	var skin: Color = npc.skin
	var skin_d := skin.darkened(0.18)
	var hair: Color = npc.hair_color
	var top: Color = npc.top_color
	var top_style: int = npc.top_style
	var pants: Color = npc.pants_color
	var shoes: Color = npc.shoe_color
	var hair_style: int = npc.hair_style

	if top_style == 3:
		top = Color(0.62, 0.8, 0.82)  # 검사복

	# 긴 머리 뒷부분
	if hair_style == 1:
		_r(img, 10, 4, 12, 17, hair.darkened(0.15))

	# 다리
	_r(img, 9, 36, 14, 18, pants)
	_r(img, 9, 36, 1, 18, pants.darkened(0.2))
	_r(img, 22, 36, 1, 18, pants.darkened(0.2))
	_r(img, 18, 37, 1, 4, pants.darkened(0.15))  # 주머니 선
	_r(img, 13, 37, 1, 4, pants.darkened(0.15))
	_clear(img, 15, 42, 2, 12)
	# 발목, 신발
	_r(img, 10, 54, 5, 2, skin)
	_r(img, 17, 54, 5, 2, skin)
	_r(img, 9, 56, 6, 3, shoes)
	_r(img, 17, 56, 6, 3, shoes)
	_r(img, 9, 58, 6, 1, shoes.darkened(0.3))
	_r(img, 17, 58, 6, 1, shoes.darkened(0.3))

	# 팔
	var short_sleeve := top_style == 0 or top_style == 3
	var sleeve_end := 25 if short_sleeve else 35
	_r(img, 6, 18, 3, sleeve_end - 17, top.darkened(0.1))
	_r(img, 23, 18, 3, sleeve_end - 17, top.darkened(0.1))
	if short_sleeve:
		_r(img, 6, 26, 3, 10, skin)
		_r(img, 23, 26, 3, 10, skin)
	_r(img, 6, 36, 3, 3, skin)
	_r(img, 23, 36, 3, 3, skin)
	_r(img, 6, 38, 3, 1, skin_d)
	_r(img, 23, 38, 3, 1, skin_d)

	# 몸통
	_r(img, 9, 18, 14, 18, top)
	_r(img, 9, 18, 1, 18, top.darkened(0.15))
	_r(img, 22, 18, 1, 18, top.darkened(0.15))
	_r(img, 10, 35, 12, 1, top.darkened(0.12))
	match top_style:
		1:  # 셔츠
			_r(img, 13, 18, 6, 2, Color(0.95, 0.95, 0.92))
			_r(img, 16, 20, 1, 16, top.darkened(0.12))
		2:  # 후드
			_r(img, 11, 17, 10, 2, top.darkened(0.25))
			_r(img, 11, 29, 10, 4, top.darkened(0.1))
			_r(img, 12, 19, 1, 4, Color(0.9, 0.9, 0.9))
			_r(img, 19, 19, 1, 4, Color(0.9, 0.9, 0.9))
		3:  # 검사복 무늬
			for y in range(20, 35, 4):
				for x in range(11, 22, 4):
					_r(img, x, y, 1, 1, top.lightened(0.35))
			_r(img, 13, 18, 6, 1, top.darkened(0.2))

	# 목, 머리
	_r(img, 14, 16, 4, 2, skin_d)
	_r(img, 11, 4, 10, 12, skin)
	_r(img, 11, 15, 10, 1, skin_d)
	_r(img, 10, 9, 1, 3, skin_d)
	_r(img, 21, 9, 1, 3, skin_d)

	match hair_style:
		0:
			_r(img, 10, 2, 12, 4, hair)
			_r(img, 10, 6, 1, 3, hair)
			_r(img, 21, 6, 1, 3, hair)
			_r(img, 11, 6, 4, 1, hair)
		1:
			_r(img, 10, 2, 12, 4, hair)
			_r(img, 10, 6, 1, 12, hair)
			_r(img, 21, 6, 1, 12, hair)
			_r(img, 11, 6, 3, 1, hair)
			_r(img, 18, 6, 3, 1, hair)
		2:
			_r(img, 10, 2, 12, 4, hair)
			_r(img, 10, 6, 1, 3, hair)
			_r(img, 21, 6, 1, 3, hair)
			_r(img, 13, 0, 6, 2, hair)
		3:
			_r(img, 13, 5, 2, 1, skin.lightened(0.3))
			_r(img, 10, 7, 1, 2, hair)
			_r(img, 21, 7, 1, 2, hair)
	if hair_style != 3:
		_r(img, 12, 3, 3, 1, hair.lightened(0.2))

	# 얼굴
	_r(img, 12, 8, 2, 1, hair.darkened(0.3))
	_r(img, 18, 8, 2, 1, hair.darkened(0.3))
	_r(img, 13, 9, 1, 2, EYE)
	_r(img, 18, 9, 1, 2, EYE)
	_r(img, 16, 11, 1, 1, skin_d)
	_r(img, 15, 13, 2, 1, skin.darkened(0.35))
	_r(img, 12, 12, 1, 1, skin.lerp(Color(1, 0.4, 0.4), 0.25))
	_r(img, 19, 12, 1, 1, skin.lerp(Color(1, 0.4, 0.4), 0.25))

	for id in npc.items:
		_draw_item(img, id, top_style)

	return _outline(img)


static func _draw_item(img: Image, id: String, top_style: int) -> void:
	match id:
		"hairpin":
			_r(img, 16, 3, 4, 1, SILVER)
			_r(img, 19, 4, 1, 1, SILVER)
		"earrings":
			_r(img, 10, 12, 1, 2, GOLD)
			_r(img, 21, 12, 1, 2, GOLD)
		"necklace":
			for p in [Vector2i(13, 18), Vector2i(14, 19), Vector2i(15, 20), Vector2i(16, 20), Vector2i(17, 19), Vector2i(18, 18)]:
				_r(img, p.x, p.y, 1, 1, GOLD)
			_r(img, 15, 21, 2, 1, Color(0.6, 0.85, 1.0))
		"glasses":
			var f := Color(0.35, 0.36, 0.42)
			_r(img, 12, 8, 3, 1, f)
			_r(img, 12, 10, 3, 1, f)
			_r(img, 12, 9, 1, 1, f)
			_r(img, 14, 9, 1, 1, f)
			_r(img, 17, 8, 3, 1, f)
			_r(img, 17, 10, 3, 1, f)
			_r(img, 17, 9, 1, 1, f)
			_r(img, 19, 9, 1, 1, f)
			_r(img, 15, 9, 2, 1, f)
		"clothing_metal":
			if top_style == 2:
				_r(img, 15, 19, 1, 17, SILVER)
				_r(img, 16, 24, 1, 2, SILVER)
			else:
				for y in [23, 27, 31]:
					_r(img, 15, y, 2, 1, SILVER)
		"watch":
			_r(img, 6, 34, 3, 2, Color(0.15, 0.15, 0.18))
			_r(img, 7, 34, 1, 1, Color(0.3, 0.9, 1.0))
		"phone":
			_r(img, 19, 39, 3, 5, Color(0.12, 0.12, 0.15))
			_r(img, 20, 40, 1, 2, Color(0.4, 0.7, 1.0))
		"keys":
			_r(img, 11, 39, 1, 1, SILVER)
			_r(img, 11, 40, 2, 1, GOLD)
			_r(img, 12, 41, 1, 1, SILVER)
		"belt":
			_r(img, 9, 36, 14, 1, Color(0.3, 0.2, 0.12))
			_r(img, 14, 36, 4, 2, SILVER)
		"anklet":
			_r(img, 10, 55, 5, 1, GOLD)
		"piercing":
			_r(img, 17, 12, 1, 1, SILVER)
		"hearing_aid":
			_r(img, 21, 7, 2, 2, Color(0.78, 0.72, 0.62))
		"patch":
			_r(img, 6, 28, 3, 3, Color(0.92, 0.88, 0.78))
			_r(img, 7, 29, 1, 1, Color(0.7, 0.66, 0.58))
		"insulin_pump":
			_r(img, 20, 32, 3, 3, Color(0.3, 0.35, 0.42))
			_r(img, 21, 32, 1, 1, Color(0.5, 1.0, 0.6))


static func _outline(src: Image) -> Image:
	var out := src.duplicate() as Image
	for y in H:
		for x in W:
			if src.get_pixel(x, y).a > 0.5:
				continue
			var near := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < W and ny < H and src.get_pixel(nx, ny).a > 0.5:
					near = true
					break
			if near:
				out.set_pixel(x, y, OUTLINE)
	return out


static func _r(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), c)


static func _clear(img: Image, x: int, y: int, w: int, h: int) -> void:
	img.fill_rect(Rect2i(x, y, w, h), Color(0, 0, 0, 0))
