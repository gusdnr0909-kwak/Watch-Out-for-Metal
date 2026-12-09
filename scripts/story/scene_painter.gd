extends Control
## 스토리 컷 한 장을 코드로 그리는 임시 도트 그림 (320x137 논리 픽셀, 4배 확대).
## 최종 일러스트가 나오면 같은 장면 키로 이미지를 바꿔 끼우면 됩니다.

const PX := 4.0
const LW := 320
const LH := 137

const HERO := {"skin": "#edc6a3", "hair": "#2b2220", "top": "#5fa8a0", "bottom": "#3f8077", "style": "short"}
const DIRECTOR := {"skin": "#e0b590", "hair": "#b9b9b9", "top": "#2a2d33", "bottom": "#2a2d33", "style": "bald", "coat": "#f4f7f7", "s": 1.12}
const RIVAL := {"skin": "#f0cfb3", "hair": "#4a3226", "top": "#3f5a7a", "bottom": "#2a2d33", "style": "side", "tie": "#d9463b"}
## 이상한 캐릭터: 흑백 1비트, 회색 정장(디더링), 흑백 둥근 안경 (확정)
const WEIRD := {"skin": "#f2f2f2", "hair": "#141414", "top": "#f2f2f2", "bottom": "#f2f2f2", "style": "side", "face": "weird", "dither": true, "tie": "#141414", "round_glasses": true}
const POLICE := {"skin": "#d9a57e", "hair": "#2b2220", "top": "#24344d", "bottom": "#24344d", "style": "cap"}
const MOM := {"skin": "#edc6a3", "hair": "#4a3226", "top": "#b65b3c", "bottom": "#5d6b3f", "style": "perm"}

var key := ""
var t := 0.0
var glasses_hero := false


func show_scene(k: String) -> void:
	key = k
	t = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	t += delta
	if key in ["party", "glasses_on", "glasses_hand", "arrest", "weird_street", "weird_smile", "ghost", "news", "walk_night"]:
		queue_redraw()


# ------------------------------------------------------------------ 기본 붓

func r(x: float, y: float, w: float, h: float, col) -> void:
	var c: Color = Color(col) if col is String else col
	draw_rect(Rect2(round(x) * PX, round(y) * PX, max(1.0, round(w)) * PX, max(1.0, round(h)) * PX), c)


func txt(x: float, y: float, s: String, size := 20, col = "#1e2b31", bold := true) -> void:
	var c: Color = Color(col) if col is String else col
	draw_string(UI.bold() if bold else UI.font(), Vector2(x * PX, y * PX), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func sky(top: String, bottom: String, horizon := 100) -> void:
	var a := Color(top)
	var b := Color(bottom)
	var bands := 8
	for i in bands:
		r(0, horizon * i / float(bands), LW, horizon / float(bands) + 1, a.lerp(b, i / float(bands - 1)))


func ground(y: int, col: String, line := "") -> void:
	r(0, y, LW, LH - y, col)
	if line != "":
		r(0, y, LW, 1, line)


func room(wall: String, floor_col: String, floor_y := 104) -> void:
	r(0, 0, LW, floor_y, wall)
	r(0, floor_y, LW, LH - floor_y, floor_col)
	r(0, floor_y, LW, 1, Color(floor_col).darkened(0.2))
	r(0, floor_y - 4, LW, 4, Color(wall).darkened(0.12))


func window(x: int, y: int, w: int, h: int, inside: String, frame := "#f4f7f7") -> void:
	r(x - 2, y - 2, w + 4, h + 4, frame)
	r(x, y, w, h, inside)
	r(x + w / 2, y, 1, h, frame)


func stars(n: int, maxy: int, seed_v := 3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for i in n:
		r(rng.randi_range(0, LW), rng.randi_range(0, maxy), 1, 1, Color(1, 1, 1, 0.5 + 0.5 * sin(t * 3.0 + i)))


func moon(x: int, y: int) -> void:
	r(x - 4, y - 6, 8, 12, "#f3efd8")
	r(x - 6, y - 4, 12, 8, "#f3efd8")
	r(x - 1, y - 3, 3, 3, "#ddd6b8")


func lamp(x: int, gy: int) -> void:
	r(x, gy - 62, 2, 62, "#3c4a50")
	r(x - 6, gy - 64, 10, 3, "#3c4a50")
	r(x - 5, gy - 61, 8, 2, "#ffe9a8")
	draw_rect(Rect2((x - 26) * PX, (gy - 59) * PX, 52 * PX, 59 * PX), Color(1, 0.93, 0.65, 0.08))


func bench(x: int, gy: int) -> void:
	r(x, gy - 14, 60, 3, "#8a6a48")
	r(x, gy - 24, 60, 3, "#8a6a48")
	r(x + 4, gy - 11, 3, 11, "#3c4a50")
	r(x + 53, gy - 11, 3, 11, "#3c4a50")
	r(x + 4, gy - 24, 2, 10, "#3c4a50")
	r(x + 54, gy - 24, 2, 10, "#3c4a50")


func desk(x: int, gy: int, w := 70, col := "#b7aa95") -> void:
	r(x, gy - 26, w, 4, col)
	r(x + 3, gy - 22, 4, 22, Color(col).darkened(0.3))
	r(x + w - 7, gy - 22, 4, 22, Color(col).darkened(0.3))


func skyline(y: int, col: String, seed_v := 7, lit := true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var x := 0
	while x < LW:
		var w := rng.randi_range(14, 30)
		var h := rng.randi_range(18, 60)
		r(x, y - h, w - 2, h, col)
		if lit:
			for wy in range(y - h + 4, y - 3, 6):
				for wx in range(x + 3, x + w - 4, 5):
					if rng.randf() < 0.35:
						r(wx, wy, 2, 2, "#ffe9a8")
		x += w
	r(0, y, LW, LH - y, Color(col).darkened(0.3))


func mri(x: int, gy: int, s := 1.0) -> void:
	var w := 70 * s
	var h := 64 * s
	r(x, gy - h, w, h, "#eef2f3")
	r(x, gy - h, w, 3, "#dfe6e8")
	r(x + w * 0.5 - 15 * s, gy - h * 0.62, 30 * s, 30 * s, "#9fb0b6")
	r(x + w * 0.5 - 12 * s, gy - h * 0.62 + 3 * s, 24 * s, 24 * s, "#c9d3d7")
	r(x + w * 0.5 - 17 * s, gy - h * 0.62 - 2 * s, 34 * s, 2, "#3fd0c0")
	r(x + w * 0.5 - 18 * s, gy - 18 * s, 36 * s, 4 * s, "#3f5a7a")
	r(x + w * 0.5 - 12 * s, gy - 14 * s, 24 * s, 14 * s, "#dfe6e8")


func bubble(x: int, y: int, s: String, size := 18, w := 0) -> void:
	var ww: int = w if w > 0 else int(s.length() * size / PX * 0.95 + 6)
	r(x, y, ww, 9 + size / PX, "#ffffff")
	r(x, y, ww, 1, "#1e2b31")
	r(x, y + 8 + size / PX, ww, 1, "#1e2b31")
	r(x, y, 1, 9 + size / PX, "#1e2b31")
	r(x + ww - 1, y, 1, 9 + size / PX, "#1e2b31")
	r(x + 6, y + 9 + size / PX, 3, 3, "#ffffff")
	txt(x + 3, y + 4 + size / PX, s, size)


func phone_big(x: int, y: int, lines: Array, typing := "") -> void:
	r(x - 2, y - 2, 84, 124, "#1e2b31")
	r(x, y, 80, 120, "#f4f7f7")
	r(x, y, 80, 10, "#3f8077")
	txt(x + 4, y + 8, "메신저", 14, "#f4f7f7")
	var yy := y + 16
	for ln in lines:
		var mine: bool = ln[0] == ">"
		var s: String = ln.substr(1)
		var w: int = min(72, int(s.length() * 3.6) + 6)
		var xx := x + 78 - w if mine else x + 3
		r(xx, yy, w, 12, "#9fe0d6" if mine else "#ffffff")
		r(xx, yy + 11, w, 1, "#b9c7cb")
		txt(xx + 2, yy + 9, s, 14, "#1e2b31", false)
		yy += 16
	if typing != "":
		r(x + 2, y + 104, 76, 12, "#ffffff")
		r(x + 2, y + 104, 76, 1, "#b9c7cb")
		var cursor := "|" if int(t * 2) % 2 == 0 else ""
		txt(x + 4, y + 113, typing + cursor, 14, "#1e2b31", false)


## 사람 한 명. o: skin hair top bottom style coat tie s pose face glasses hold alpha
func person(x: float, gy: float, o: Dictionary) -> void:
	var s: float = o.get("s", 1.0)
	var a: float = o.get("alpha", 1.0)
	var pose: String = o.get("pose", "stand")
	var face: String = o.get("face", "neutral")
	var skin := Color(o.get("skin", "#edc6a3"))
	skin.a = a
	var hair := Color(o.get("hair", "#2b2220"))
	hair.a = a
	var top := Color(o.get("top", "#5fa8a0"))
	top.a = a
	var bottom := Color(o.get("bottom", "#3f8077"))
	bottom.a = a
	var ink := Color(0.12, 0.17, 0.19, a)
	var top_y := gy - 44 * s
	if pose == "sit":
		top_y = gy - 34 * s
	elif pose == "squat":
		top_y = gy - 26 * s
	elif pose == "slump":
		top_y = gy - 41 * s
	var P := func(dx: float, dy: float, w: float, h: float, c: Color) -> void:
		r(x + dx * s, top_y + dy * s, w * s, h * s, c)
	# 다리
	match pose:
		"sit":
			P.call(-5, 28, 13, 4, bottom)
			P.call(5, 28, 4, 10, bottom)
			P.call(-4, 28, 4, 4, bottom)
			P.call(5, 37, 6, 2, ink)
		"squat":
			P.call(-6, 18, 12, 5, bottom)
			P.call(-6, 21, 4, 5, bottom)
			P.call(2, 21, 4, 5, bottom)
		"kick":
			P.call(-5, 28, 4, 16, bottom)
			P.call(1, 26, 16, 4, bottom)
			P.call(16, 25, 3, 6, ink)
			P.call(-5, 42, 5, 2, ink)
		"fly":
			P.call(-8, 26, 4, 14, bottom)
			P.call(2, 28, 4, 12, bottom)
		_:
			P.call(-5, 28, 4, 16, bottom)
			P.call(1, 28, 4, 16, bottom)
			P.call(-5, 42, 4, 2, ink)
			P.call(1, 42, 4, 2, ink)
	# 몸통
	var ty := 12.0 if pose != "squat" else 4.0
	P.call(-6, ty, 12, 17, top)
	if o.has("coat"):
		var coat := Color(o["coat"])
		coat.a = a
		P.call(-7, ty, 4, 20, coat)
		P.call(3, ty, 4, 20, coat)
	if o.get("dither", false):
		var bk := Color(0.08, 0.08, 0.08, a)
		for dy in range(int(ty), int(ty) + 17):
			for dx in range(-6, 6):
				if (dx + dy) % 2 != 0 and not (abs(dx) <= 1 and dy < ty + 9):
					P.call(dx, dy, 1, 1, bk)
		if pose == "stand" or pose == "slump":
			for dy in range(28, 44):
				for dx in [-5, -4, -3, -2, 1, 2, 3, 4]:
					if (dx + dy) % 2 != 0:
						P.call(dx, dy, 1, 1, bk)
	if o.has("tie"):
		var tie := Color(o["tie"])
		tie.a = a
		P.call(-1, ty + 1, 2, 9, tie)
	# 팔
	var arm := Color(o["coat"]) if o.has("coat") else top
	arm.a = a
	match pose:
		"arms_up":
			P.call(-10, ty - 10, 3, 13, arm)
			P.call(7, ty - 10, 3, 13, arm)
			P.call(-10, ty - 13, 3, 3, skin)
			P.call(7, ty - 13, 3, 3, skin)
		"point":
			P.call(-9, ty + 1, 3, 13, arm)
			P.call(6, ty + 1, 13, 3, arm)
			P.call(19, ty + 1, 3, 3, skin)
		"head_hold", "squat":
			P.call(-9, ty - 6, 3, 9, arm)
			P.call(6, ty - 6, 3, 9, arm)
			P.call(-8, ty - 9, 3, 3, skin)
			P.call(5, ty - 9, 3, 3, skin)
		"fly":
			P.call(-12, ty - 4, 4, 10, arm)
			P.call(8, ty - 6, 4, 10, arm)
		_:
			P.call(-9, ty + 1, 3, 13, arm)
			P.call(6, ty + 1, 3, 13, arm)
			P.call(-9, ty + 13, 3, 3, skin)
			P.call(6, ty + 13, 3, 3, skin)
	# 목, 머리
	var hy := ty - 12.0
	if pose == "slump":
		hy += 2
	P.call(-1, hy + 10, 2, 2, skin)
	P.call(-5, hy, 10, 10, skin)
	match o.get("style", "short"):
		"short":
			P.call(-5, hy - 1, 10, 3, hair)
			P.call(-5, hy + 2, 1, 3, hair)
			P.call(4, hy + 2, 1, 3, hair)
		"side":
			P.call(-5, hy - 1, 10, 3, hair)
			P.call(-5, hy + 2, 6, 1, hair)
			P.call(-5, hy + 2, 1, 4, hair)
			P.call(4, hy + 2, 1, 3, hair)
		"long":
			P.call(-6, hy - 1, 12, 3, hair)
			P.call(-6, hy + 2, 2, 12, hair)
			P.call(4, hy + 2, 2, 12, hair)
		"perm":
			P.call(-6, hy - 2, 12, 4, hair)
			P.call(-7, hy + 1, 3, 6, hair)
			P.call(4, hy + 1, 3, 6, hair)
		"bald":
			P.call(-5, hy + 3, 1, 3, hair)
			P.call(4, hy + 3, 1, 3, hair)
		"grey":
			P.call(-5, hy - 1, 10, 3, Color(0.75, 0.75, 0.75, a))
		"cap":
			P.call(-6, hy - 2, 12, 4, hair)
			P.call(-6, hy + 1, 13, 1, ink)
	# 얼굴
	var ey := hy + 4
	match face:
		"weird":
			P.call(-3, ey, 2, 1, ink)
			P.call(2, ey, 2, 1, ink)
			P.call(-2, ey + 3, 5, 1, ink)
			P.call(2, ey + 2, 1, 1, ink)
		"closed", "cry":
			P.call(-3, ey + 1, 2, 1, ink)
			P.call(2, ey + 1, 2, 1, ink)
		_:
			P.call(-3, ey, 1, 2, ink)
			P.call(2, ey, 1, 2, ink)
	match face:
		"smile":
			P.call(-2, ey + 3, 4, 1, ink)
			P.call(-3, ey + 2, 1, 1, ink)
			P.call(2, ey + 2, 1, 1, ink)
		"sad", "cry":
			P.call(-2, ey + 4, 4, 1, ink)
			P.call(-3, ey + 5, 1, 1, ink)
			P.call(2, ey + 5, 1, 1, ink)
		"angry":
			P.call(-4, ey - 2, 3, 1, ink)
			P.call(1, ey - 2, 3, 1, ink)
			P.call(-2, ey + 4, 4, 1, ink)
		"shout":
			P.call(-2, ey + 3, 4, 3, ink)
		"weird":
			pass
		_:
			P.call(-1, ey + 4, 3, 1, ink)
	if face == "cry":
		P.call(-3, ey + 2, 1, 3, Color("#6fc3e8"))
		P.call(3, ey + 2, 1, 3, Color("#6fc3e8"))
	if o.get("round_glasses", false):
		# 흑백 둥근 안경: AI 글라스와 같은 물건이지만 알아보기 어렵게 (스포 방지)
		for sx in [-3, 2]:
			P.call(sx - 1, ey - 1, 3, 1, ink)
			P.call(sx - 1, ey + 1, 3, 1, ink)
			P.call(sx - 2, ey, 1, 1, ink)
			P.call(sx + 2, ey, 1, 1, ink)
		P.call(0, ey - 1, 1, 1, ink)
	if o.get("glasses", false):
		# AI 글라스: 청록 둥근 테 + 하얀 렌즈, 흐르는 빛
		var frame := Color("#4f968f")
		frame.a = a
		var gc := Color("#f4f7f7").lerp(Color("#9ffff1"), 0.5 + 0.5 * sin(t * 5.0))
		P.call(-5, ey - 2, 5, 4, frame)
		P.call(1, ey - 2, 5, 4, frame)
		P.call(0, ey - 1, 1, 1, frame)
		P.call(-4, ey - 1, 3, 2, gc)
		P.call(2, ey - 1, 3, 2, gc)
	# 손에 든 것
	var hx := 8.0
	var hyy := ty + 12
	match o.get("hold", ""):
		"beer":
			P.call(hx, hyy - 3, 3, 5, Color("#c9ced3"))
			P.call(hx, hyy - 3, 3, 1, Color("#5fa8a0"))
		"glass":
			P.call(hx, hyy - 5, 3, 3, Color("#7a1f3a"))
			P.call(hx + 1, hyy - 2, 1, 3, Color("#dfe6e8"))
		"paper":
			P.call(hx - 2, hyy - 6, 8, 10, Color("#ffffff"))
			P.call(hx - 1, hyy - 4, 6, 1, Color("#b9c7cb"))
			P.call(hx - 1, hyy - 2, 6, 1, Color("#b9c7cb"))
		"card":
			P.call(hx - 1, hyy - 4, 6, 4, Color("#ffffff"))
			P.call(hx, hyy - 3, 2, 2, Color("#5fa8a0"))
		"phone":
			P.call(hx, hyy - 4, 3, 5, Color("#1e2b31"))
		"plaque":
			P.call(-6, ty + 4, 12, 10, Color("#c9a25a"))
			P.call(-4, ty + 6, 8, 6, Color("#8a6a48"))
		"noodle":
			P.call(hx - 1, hyy - 3, 6, 4, Color("#d9463b"))
			P.call(hx, hyy - 4, 4, 1, Color("#f3efd8"))


# ------------------------------------------------------------------ 장면

func _draw() -> void:
	draw_rect(Rect2(0, 0, LW * PX, LH * PX), Color("#1e2b31"))
	var hero := HERO.duplicate()
	if glasses_hero:
		hero["glasses"] = true
	match key:
		"news":
			room("#2d434c", "#24343b", 110)
			r(100, 18, 120, 74, "#1e2b31")
			r(104, 22, 112, 62, "#9fb7c9")
			r(104, 22, 112, 62, Color(1, 1, 1, 0.05 + 0.05 * sin(t * 20.0)))
			person(160, 84, {"skin": "#edc6a3", "top": "#2a2d33", "tie": "#d9463b", "style": "side", "s": 1.0})
			r(104, 70, 112, 14, "#d9463b")
			txt(106, 80, "속보  AI 대리시험 적발 · 면허 3만건 무효 논란", 16, "#ffffff")
			r(150, 92, 20, 12, "#1e2b31")
			r(60, 108, 200, 22, "#3f5a7a")
			r(60, 104, 200, 6, "#4b6a8f")
			person(160, 130, {"skin": "#2b2220", "hair": "#1e1e1e", "top": "#1e2b31", "bottom": "#1e2b31", "s": 0.9, "pose": "sit"})
		"lobby_fake":
			room("#dce5e6", "#c9d3d5")
			r(20, 14, 280, 16, "#3f8077")
			txt(26, 26, "AI 인증 완료  ·  실적 1위 병원  ·  자격 확인 끝", 20, "#f4f7f7")
			for i in 5:
				var px := 40 + i * 58
				person(px, 104, {"skin": "#edc6a3", "coat": "#f4f7f7", "top": "#9fb7c9", "bottom": "#3f5a7a", "style": ["short", "long", "side", "perm", "short"][i], "face": "smile"})
				r(px + 4, 64, 6, 4, "#2de0c8")
				txt(px - 2, 50, "?", 22, "#d9463b")
		"director_graph":
			room("#e3e9ea", "#b7aa95")
			r(150, 14, 150, 82, "#f4f7f7")
			r(150, 14, 150, 2, "#1e2b31")
			for i in 6:
				var bh := 10 + i * 11
				r(162 + i * 22, 90 - bh, 14, bh, "#5fa8a0" if i < 5 else "#d9463b")
			txt(160, 28, "실적 = 보상", 24)
			person(100, 110, DIRECTOR.merged({"pose": "point", "face": "smile"}))
		"gate":
			sky("#9fd0e8", "#e8f4f8", 100)
			r(60, 20, 200, 84, "#e3e9ea")
			r(60, 20, 200, 4, "#b9c7cb")
			for gx in range(72, 250, 24):
				for gy in range(32, 80, 16):
					r(gx, gy, 12, 9, "#9fb7c9")
			r(140, 74, 40, 30, "#3f5a7a")
			r(118, 8, 84, 14, "#d9463b")
			txt(130, 19, "실적 병원", 22, "#ffffff")
			ground(104, "#c9c2b6", "#9aa8ad")
			person(160, 130, hero.merged({"hold": "card", "face": "smile", "s": 1.1}))
		"podium":
			room("#2d434c", "#3c4a50", 96)
			r(70, 10, 180, 14, "#c9a25a")
			txt(96, 21, "올해의 방사선사", 24, "#1e2b31")
			draw_rect(Rect2(110 * PX, 0, 100 * PX, 96 * PX), Color(1, 0.95, 0.7, 0.12))
			person(160, 90, hero.merged({"face": "smile", "s": 1.1}))
			r(146, 70, 28, 26, "#8a6a48")
			for i in 12:
				r(8 + i * 26, 112, 18, 16, "#1e2b31")
				r(10 + i * 26, 106, 14, 8, "#24343b")
		"office_plate":
			room("#e3e9ea", "#b7aa95")
			window(210, 18, 80, 50, "#9fd0e8")
			desk(90, 120, 110)
			person(140, 112, hero.merged({"pose": "sit", "face": "smile", "coat": "#f4f7f7"}))
			r(118, 88, 40, 8, "#c9a25a")
			txt(124, 95, "파트장", 18, "#1e2b31")
			r(168, 82, 22, 12, "#2d434c")
		"home_family":
			sky("#ffd9a8", "#fff3e0", 96)
			r(70, 40, 180, 64, "#f4f7f7")
			r(60, 30, 200, 12, "#7a2f2a")
			window(90, 54, 30, 24, "#ffe9a8")
			window(200, 54, 30, 24, "#ffe9a8")
			r(146, 66, 26, 38, "#8a6a48")
			ground(104, "#9cc58a", "#7aa86a")
			person(120, 128, hero.merged({"face": "smile"}))
			person(150, 128, {"skin": "#f0cfb3", "hair": "#6b4a32", "top": "#e3c2cb", "bottom": "#3f5a7a", "style": "long", "face": "smile"})
			person(178, 128, {"skin": "#f0cfb3", "hair": "#2b2220", "top": "#e0b84a", "bottom": "#3f5a7a", "s": 0.6, "face": "smile", "pose": "arms_up"})
		"mentor":
			room("#dce5e6", "#c9d3d5")
			mri(210, 104, 1.1)
			r(30, 16, 100, 56, "#f4f7f7")
			r(30, 16, 100, 2, "#1e2b31")
			txt(36, 32, "Zone IV", 18, "#d9463b")
			txt(36, 48, "금속 = 의심", 18)
			person(150, 116, hero.merged({"coat": "#f4f7f7", "pose": "point", "face": "smile"}))
			person(60, 130, {"top": "#9fb7c9", "bottom": "#3f5a7a", "style": "long", "s": 0.9})
			person(92, 130, {"top": "#9fb7c9", "bottom": "#3f5a7a", "style": "short", "s": 0.9, "hair": "#6b4a32"})
		"party":
			room("#24182c", "#3a2a40")
			for i in 6:
				var c := Color.from_hsv(fmod(t * 0.3 + i / 6.0, 1.0), 0.6, 1.0, 0.25)
				draw_rect(Rect2((20 + i * 50) * PX, 0, 24 * PX, 100 * PX), c)
			desk(40, 124, 240, "#2a2d33")
			for i in 7:
				r(60 + i * 30, 86, 4, 12, "#2f4f46")
				r(61, 84, 2, 3, "#2f4f46")
			person(160, 120, hero.merged({"top": "#2a2d33", "bottom": "#2a2d33", "tie": "#c9a25a", "hold": "glass", "face": "smile", "s": 1.15}))
		"blank_face":
			r(0, 0, LW, LH, "#2d434c")
			person(160, 190, hero.merged({"s": 3.0, "top": "#2a2d33", "bottom": "#2a2d33"}))
		"ocean_view":
			r(0, 0, LW, LH, "#1e2b31")
			window(30, 10, 260, 90, "#14324a", "#9aa3ad")
			r(30, 66, 260, 34, "#0e2233")
			moon(230, 30)
			for i in 12:
				r(40 + i * 20, 72 + (i % 3) * 6, 8, 1, "#9fb7c9")
			person(160, 132, hero.merged({"top": "#f4f7f7", "bottom": "#2a2d33", "hold": "glass", "face": "closed"}))
		"lawsuits":
			room("#dfe6e7", "#9aa3ad")
			r(30, 86, 260, 12, "#f4f7f7")
			r(30, 98, 260, 6, "#c9d3d5")
			for i in 9:
				r(70 + (i % 3) * 2, 84 - i * 4, 60, 4, "#ffffff")
				r(70 + (i % 3) * 2, 84 - i * 4, 60, 1, "#b9c7cb")
			txt(80, 50, "고소장", 22, "#d9463b")
			r(190, 72, 6, 6, "#7a1f3a")
			r(192, 78, 2, 8, "#dfe6e8")
			r(220, 60, 6, 26, "#2f4f46")
		"board_fist":
			room("#dce5e6", "#c9d3d5")
			r(40, 12, 140, 76, "#f4f7f7")
			r(40, 12, 140, 2, "#1e2b31")
			txt(48, 28, "승진 발표", 22)
			txt(48, 44, "· 파트장  나", 18, "#3f8077")
			txt(48, 58, "· 대리   ○○○", 18, "#6b7c84")
			person(220, 120, hero.merged({"pose": "arms_up", "face": "smile"}))
		"friends":
			sky("#ffe9c8", "#fff7ea", 100)
			ground(100, "#e3e9ea")
			for i in 4:
				person(80 + i * 50, 128, {"skin": ["#edc6a3", "#f0cfb3", "#d9a57e", "#edc6a3"][i], "top": ["#5fa8a0", "#e3c2cb", "#e0b84a", "#9fb7c9"][i], "bottom": "#3f5a7a", "style": ["short", "long", "perm", "side"][i], "pose": "arms_up", "face": "smile"})
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			for i in 40:
				r(rng.randi_range(0, LW), fmod(rng.randi_range(0, 100) + t * 20.0, 100.0), 2, 2, Color.from_hsv(rng.randf(), 0.6, 1.0))
		"plaque":
			room("#e3e9ea", "#c9d3d5")
			person(160, 150, hero.merged({"s": 2.2, "hold": "plaque", "face": "smile"}))
			txt(142, 92, "감사패", 22, "#1e2b31")
		"beach":
			sky("#6fc3e8", "#d8f1fa", 70)
			r(250, 16, 16, 16, "#ffe9a8")
			r(0, 70, LW, 20, "#3a8fc0")
			ground(90, "#f0dcae")
			r(40, 40, 4, 50, "#8a6a48")
			r(26, 36, 32, 6, "#5d8a3f")
			person(160, 124, hero.merged({"top": "#e0b84a", "bottom": "#3a8fc0", "pose": "sit", "hold": "beer", "face": "smile"}))
		"board_rival":
			room("#dce5e6", "#c9d3d5")
			r(30, 12, 130, 60, "#f4f7f7")
			txt(38, 30, "승진 발표", 22)
			txt(38, 48, "· 파트장  라이벌", 18, "#3f8077")
			person(210, 120, RIVAL.merged({"pose": "arms_up", "face": "smile"}))
			person(260, 120, hero.merged({"pose": "slump", "face": "sad"}))
		"dark_room":
			room("#1e2b31", "#24343b")
			window(220, 20, 50, 40, "#2d434c", "#3c4a50")
			moon(246, 34)
			draw_rect(Rect2(150 * PX, 60 * PX, 120 * PX, 60 * PX), Color(0.7, 0.8, 1.0, 0.06))
			r(110, 96, 100, 12, "#3f5a7a")
			person(160, 120, hero.merged({"pose": "sit", "face": "closed", "top": "#3c4a50", "bottom": "#2a2d33"}))
		"phone_comfort":
			r(0, 0, LW, LH, "#cfdadc")
			phone_big(120, 8, ["괜찮아! 다음엔 된다", "치킨 쏠게 ㅋㅋ", "엄마: 밥은 먹었니?", ">고마워 다들"])
		"mirror_tie":
			room("#e8eef0", "#c9d3d5")
			r(110, 10, 100, 100, "#9aa3ad")
			r(114, 14, 92, 92, "#d8e8ee")
			person(160, 120, hero.merged({"top": "#f4f7f7", "bottom": "#2a2d33", "tie": "#3f5a7a", "face": "smile", "s": 1.2}))
			window(20, 20, 50, 40, "#ffe9a8")
		"scolded":
			room("#e3e9ea", "#b7aa95")
			person(110, 118, DIRECTOR.merged({"face": "angry", "pose": "point", "s": 1.4}))
			bubble(40, 8, "이게 실적이야?!", 20)
			person(220, 118, hero.merged({"pose": "slump", "face": "sad", "s": 0.9}))
			txt(232, 64, "...", 22)
		"chicken":
			room("#2d434c", "#3c4a50")
			desk(80, 124, 160, "#8a6a48")
			r(150, 70, 50, 30, "#1e2b31")
			r(152, 72, 46, 26, "#d9463b")
			r(170, 80, 8, 10, "#ffffff")
			r(100, 90, 24, 8, "#e0b84a")
			r(102, 86, 8, 5, "#b65b3c")
			person(240, 130, hero.merged({"pose": "sit", "face": "neutral", "top": "#3c4a50", "hold": "phone"}))
			bubble(212, 30, "엄마: 요즘 잘 지내니?", 16)
		"phone_tears":
			r(0, 0, LW, LH, "#2d434c")
			phone_big(120, 8, ["엄마: 요즘 잘 지내니?"], "그만두고 싶")
			for i in 6:
				r(110 + i * 20, fmod(t * 40.0 + i * 23, 137.0), 2, 4, "#6fc3e8")
		"phone_resolve":
			r(0, 0, LW, LH, "#cfdadc")
			phone_big(120, 8, ["엄마: 요즘 잘 지내니?", ">엄마 나 할 수 있어!", ">명절에 내려갈게", "엄마: 그래 우리 딸 아들"])
		"rival_up":
			sky("#9fd0e8", "#e8f4f8", 110)
			for i in 6:
				r(40 + i * 40, 110 - (i + 1) * 14, 30, (i + 1) * 14, "#5fa8a0")
			person(255, 26, RIVAL.merged({"pose": "arms_up", "face": "smile", "s": 0.9}))
			ground(110, "#c9d3d5")
			person(30, 130, hero.merged({"s": 0.6, "face": "sad"}))
		"director_talk":
			room("#e3e9ea", "#b7aa95")
			desk(110, 122, 100)
			person(130, 112, DIRECTOR.merged({"pose": "sit", "face": "neutral"}))
			person(230, 122, hero.merged({"face": "sad"}))
			bubble(70, 10, "다른 직장을 찾아보는 게...", 18)
		"bench_resume":
			sky("#f0b87a", "#fbe3c4", 100)
			skyline(100, "#b48a6a", 3, false)
			ground(110, "#9cb08a")
			bench(130, 126)
			person(160, 126, hero.merged({"pose": "sit", "hold": "paper", "face": "sad", "top": "#f4f7f7", "bottom": "#2a2d33"}))
			txt(172, 92, "이력서", 14)
		"weird_street", "weird_visit":
			if key == "weird_street":
				sky("#0e1a22", "#24343b", 104)
				stars(30, 60)
				skyline(104, "#18262e", 9)
				lamp(90, 128)
				ground(112, "#2d3a40")
				person(160, 128, WEIRD.merged({"s": 1.2}))
			else:
				room("#9aa8ad", "#7d8a8f")
				r(0, 60, LW, 6, "#6b7c84")
				r(150, 0, 4, 104, "#c9d3d5")
				draw_rect(Rect2(154 * PX, 0, 166 * PX, 104 * PX), Color(0.8, 0.95, 1.0, 0.15))
				person(100, 124, hero.merged({"top": "#e0b84a", "bottom": "#e0b84a", "pose": "sit", "face": "sad", "hold": "phone"}))
				person(220, 124, WEIRD.merged({"pose": "sit", "hold": "phone"}))
			bubble(178, 20 if key == "weird_street" else 10, "한심한 놈.", 18)
		"arrest":
			sky("#0e1a22", "#24343b", 104)
			skyline(104, "#18262e", 4)
			ground(108, "#2d3a40")
			var blink := int(t * 4) % 2 == 0
			r(30, 84, 70, 22, "#f4f7f7")
			r(50, 78, 30, 8, "#d9463b" if blink else "#3a6fd9")
			draw_rect(Rect2(0, 0, LW * PX, 104 * PX), Color(1, 0.2, 0.2, 0.08) if blink else Color(0.2, 0.3, 1, 0.08))
			person(170, 128, POLICE)
			person(200, 128, hero.merged({"face": "sad", "pose": "slump"}))
			person(230, 128, POLICE)
		"leaving":
			room("#dce5e6", "#c9d3d5")
			for i in 3:
				person(40 + i * 30, 120, {"top": "#9fb7c9", "bottom": "#3f5a7a", "coat": "#f4f7f7", "pose": "arms_up", "style": ["short", "long", "side"][i]})
			for i in 3:
				person(200 + i * 34, 120, {"top": ["#e3c2cb", "#e0b84a", "#5d6b3f"][i], "bottom": "#2a2d33", "skin": "#4a3226", "hair": "#2b2220", "face": "closed", "alpha": 0.7})
			txt(196, 40, "→  →  →", 22, "#6b7c84")
		"cell":
			room("#6b7c84", "#4f5d63")
			r(100, 90, 120, 10, "#9aa3ad")
			person(160, 116, hero.merged({"top": "#e0b84a", "bottom": "#e0b84a", "pose": "sit", "face": "sad"}))
			for i in 14:
				r(10 + i * 22, 0, 4, 120, "#2a2d33")
			r(0, 20, LW, 4, "#2a2d33")
		"kicked", "kicked_glasses":
			room("#e3e9ea", "#b7aa95")
			r(230, 20, 60, 84, "#3f5a7a")
			r(236, 26, 48, 78, "#14324a")
			person(140, 110, DIRECTOR.merged({"pose": "kick", "face": "angry", "s": 1.3}))
			var hk := hero.merged({"pose": "fly", "face": "shout"})
			if key == "kicked_glasses":
				hk["glasses"] = true
			person(220, 90, hk)
			txt(196, 40, "퍽!", 26, "#d9463b")
		"walk_night":
			sky("#0e1a22", "#1e2b31", 104)
			skyline(104, "#18262e", 11)
			ground(108, "#24343b")
			for i in 50:
				var rx := fmod(i * 37.0 + t * 30.0, 320.0)
				r(rx, fmod(i * 53.0 + t * 160.0, 137.0), 1, 4, Color(0.7, 0.8, 0.9, 0.5))
			person(150, 128, hero.merged({"pose": "slump", "face": "sad", "top": "#f4f7f7", "bottom": "#2a2d33"}))
		"bench_beer", "bench_beer_glasses":
			sky("#0e1a22", "#24343b", 104)
			stars(40, 70)
			moon(270, 24)
			ground(110, "#2d3a40")
			lamp(90, 126)
			bench(130, 126)
			var hb := hero.merged({"pose": "sit", "hold": "beer", "face": "sad", "top": "#f4f7f7", "bottom": "#2a2d33"})
			if key == "bench_beer_glasses":
				hb["glasses"] = true
			person(160, 126, hb)
			for i in 3:
				r(200 + i * 8, 122, 3, 4, "#c9ced3")
		"shout":
			sky("#0e1a22", "#24343b", 104)
			skyline(104, "#18262e", 12)
			ground(110, "#2d3a40")
			person(160, 132, hero.merged({"pose": "arms_up", "face": "shout", "glasses": true, "s": 1.4, "top": "#f4f7f7", "bottom": "#2a2d33"}))
			txt(220, 40, "젠장!", 30, "#f4f7f7")
		"aging":
			room("#c9c2b6", "#9aa3ad")
			for i in 10:
				var cx := 20 + i * 30 + sin(t + i) * 3
				r(cx, 10 + (i % 3) * 14, 16, 12, "#ffffff")
				txt(cx + 2, 20 + (i % 3) * 14, str(2027 + i), 12, "#6b7c84", false)
			person(160, 126, hero.merged({"style": "grey", "pose": "slump", "face": "sad", "top": "#9aa3ad"}))
		"ward_bed":
			room("#dce5e6", "#c9d3d5")
			r(100, 84, 130, 14, "#f4f7f7")
			r(100, 98, 4, 20, "#9aa3ad")
			r(226, 98, 4, 20, "#9aa3ad")
			r(100, 70, 6, 16, "#9aa3ad")
			person(160, 110, hero.merged({"pose": "sit", "top": "#a8c7d1", "bottom": "#a8c7d1", "hold": "noodle", "face": "neutral", "style": "grey"}))
		"endless_line":
			room("#dce5e6", "#c9d3d5")
			mri(10, 104, 0.9)
			for i in 9:
				person(110 + i * 24, 120, {"top": "#a8c7d1", "bottom": "#a8c7d1", "s": 0.7, "style": ["short", "long", "perm"][i % 3], "skin": ["#edc6a3", "#d9a57e", "#f0cfb3"][i % 3]})
			person(86, 120, hero.merged({"style": "grey", "face": "closed", "s": 0.8}))
		"ghost":
			room("#4f5d63", "#3c4a50")
			for i in 4:
				r(20 + i * 80, 30, 40, 50, "#3c4a50")
			person(160, 110 + sin(t * 2.0) * 3, hero.merged({"alpha": 0.45, "style": "grey", "face": "closed", "top": "#a8c7d1", "bottom": "#a8c7d1"}))
			person(60, 126, {"top": "#9fb7c9", "bottom": "#3f5a7a", "coat": "#f4f7f7"})
			person(84, 126, {"top": "#9fb7c9", "bottom": "#3f5a7a", "style": "long"})
			bubble(30, 40, "저기 또...", 16)
		"smoking_area":
			sky("#0e1a22", "#24343b", 70)
			r(0, 30, LW, 80, "#6b7c84")
			for by in range(34, 110, 8):
				r(0, by, LW, 1, "#5c6b72")
			ground(110, "#3c4a50")
			r(240, 86, 14, 24, "#9aa3ad")
			r(238, 84, 18, 3, "#6b7c84")
			person(150, 128, hero.merged({"pose": "squat", "face": "closed", "top": "#f4f7f7", "bottom": "#2a2d33"}))
		"weird_smile":
			r(0, 0, LW, LH, "#0e1a22")
			person(160, 200, WEIRD.merged({"s": 3.2}))
		"glasses_hand":
			r(0, 0, LW, LH, "#0e1a22")
			# 흑백 1비트 손 (이상한 캐릭터)
			for yy in range(96, 137):
				for xx in range(96, 132):
					r(xx, yy, 1, 1, "#141414" if (xx + yy) % 2 == 0 else "#f2f2f2")
			r(128, 72, 48, 30, "#141414")
			r(130, 74, 44, 26, "#f2f2f2")
			for fi in 4:
				r(132 + fi * 11, 66, 9, 10, "#141414")
				r(133 + fi * 11, 67, 7, 9, "#f2f2f2")
			r(126, 100, 12, 37, "#141414")
			# AI 글라스 (사용자 디자인을 도트로 재해석한 그림)
			var gt := UI.glasses_tex()
			var gs := gt.get_size() * 1.6
			var gp := Vector2(160 - gs.x * 0.5, 30)
			draw_texture_rect(gt, Rect2(gp * PX, gs * PX), false)
			var sweep := fmod(t * 0.9, 1.5) - 0.25
			for i in 3:
				var sx := gp.x + gs.x * (sweep + i * 0.025)
				if sx > gp.x + 3 and sx < gp.x + gs.x - 3:
					r(sx, gp.y + 5, 2, gs.y - 10, Color(0.62, 1.0, 0.95, 0.5 - i * 0.14))
		"glasses_on":
			r(0, 0, LW, LH, "#0e1a22")
			person(160, 210, hero.merged({"s": 3.4, "glasses": true, "face": "neutral", "top": "#f4f7f7"}))
			var flow := Color("#13a89e").lerp(Color("#9ffff1"), 0.5 + 0.5 * sin(t * 6.0))
			for i in 20:
				r(fmod(i * 17.0 + t * 60.0, 320.0), (i * 29) % 137, 1, 1, flow)
		_:
			room("#dce5e6", "#c9d3d5")
			person(160, 120, hero)
