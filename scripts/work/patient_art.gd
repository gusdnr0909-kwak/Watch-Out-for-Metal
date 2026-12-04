class_name PatientArt
extends RefCounted
## 환자 평면 도트 (고해상도, 확정: 평면 + 앞/뒤만).
## 복셀 몸(VoxelBody)의 비율값으로 앞/뒤 그림을 직접 그립니다. 복셀 1칸 = 도트 R칸.
## 그린 뒤 모양마다 안쪽 테두리, 오른쪽 그늘, 왼쪽 빛을 넣어 손으로 찍은 도트처럼 마무리합니다.

const R := 4

var b: VoxelBody
var p: Dictionary
var M: int
var w: int
var h: int
var back := false
var weird := false
var col := PackedByteArray()
var part := PackedInt32Array()
var order := 0
var paint := Color.WHITE
var pat := ""
var lo_y := -1e9
var hi_y := 1e9
var skin_c := Color.WHITE
var hair_c := Color.BLACK
var phase := 0          # 0: 모양 (테두리·그늘 처리 대상), 1: 세부 (그 위에 그대로)
var skip := false
var is_lens := false
var hair_orders: Array[int] = []
var skin_orders := {}
var head_order := -1
var neck_order := -1
# 이음새: 같은 덩어리로 칠할 부위 (어깨-팔, 목-몸통). order -> [key, 이 높이 위만]
var join_of := {}
# 부드러운 테두리: 이 높이 위로는 안쪽 경계선을 연하게 (어깨 앞 삼각근 선). order -> wy_min
var soft_of := {}
# 세부 그림이 이 모양들 위에만 찍히게 (아래 옷 장식이 윗옷 위로 새지 않게)
var mask := {}
var join_target := {}


func _init(body: VoxelBody, margin: int) -> void:
	b = body
	p = body.p
	M = margin
	w = (b.W + M * 2) * R
	h = (b.H + M * 2) * R
	weird = p.get("weird", false)
	skin_c = Color(VoxelBody.W_WHITE) if weird else Color(VoxelBody.SKIN[int(p.get("skin", 1)) % VoxelBody.SKIN.size()])
	hair_c = Color(VoxelBody.W_BLACK) if weird else Color(VoxelBody.HAIR[int(p.get("hair_color", 1)) % VoxelBody.HAIR.size()])


# ------------------------------------------------------------------ 좌표와 기본 도형

func X(x: float) -> float:
	return ((-x if back else x) + b.OX + M + 0.5) * R


func Y(y: float) -> float:
	return (b.H + M - y) * R


func _reset() -> void:
	col = PackedByteArray()
	col.resize(w * h * 4)
	col.fill(0)
	part = PackedInt32Array()
	part.resize(w * h)
	part.fill(0)
	order = 0
	hair_orders.clear()
	skin_orders.clear()
	head_order = -1
	neck_order = -1
	join_of.clear()
	join_target.clear()
	soft_of.clear()


func _begin(c: Color, pattern := "", detail := false) -> void:
	order += 1
	skip = detail != (phase == 1)
	if phase == 0 and not detail and c == skin_c:
		skin_orders[order] = true
	paint = c
	pat = pattern
	lo_y = -1e9
	hi_y = 1e9


func _pattern(x: int, y: int) -> Color:
	var c := paint
	match pat:
		"dots":
			if posmod(y, 6) == 0 and posmod(x + (posmod(y / 6, 2)) * 4, 8) == 0:
				c = Color(VoxelBody.GOWN_DOT).darkened(0.08)
		"denim":
			if posmod(x + y, 4) == 0:
				c = c.lightened(0.07)
		"knit":
			if posmod(y, 4) == 0:
				c = c.darkened(0.12)
			elif posmod(x + (y / 4) * 2, 4) == 0 and posmod(y, 4) == 2:
				c = c.lightened(0.06)
		"checker":
			c = Color(VoxelBody.W_WHITE) if posmod(x + y, 2) == 0 else Color(VoxelBody.W_BLACK)
		"stripe":
			if posmod(y, 8) < 3:
				c = c.lightened(0.55) if c.get_luminance() < 0.55 else c.darkened(0.35)
		"puffer":
			var q := posmod(y, 9)
			if q == 0:
				c = c.darkened(0.22)
			elif q < 3:
				c = c.lightened(0.1)
		"yoke":
			var wy := b.H + M - (y + 0.5) / R
			if wy > b.y_chest + 1.4:
				c = Color("#2c3440")
		"rib":
			if posmod(x, 2) == 0:
				c = c.darkened(0.1)
		"stubble":
			if posmod(x * 7 + y * 3, 5) > 1:
				return Color(0, 0, 0, 0)
	return c


func _px(x: int, y: int) -> void:
	if skip or x < 0 or y < 0 or x >= w or y >= h:
		return
	var wy := b.H + M - (y + 0.5) / R
	if wy < lo_y or wy > hi_y:
		return
	var k := y * w + x
	if phase == 1 and not mask.is_empty() and not mask.has(part[k]):
		return
	var c := _pattern(x, y)
	if c.a <= 0.0:
		return
	col[k * 4] = c.r8
	col[k * 4 + 1] = c.g8
	col[k * 4 + 2] = c.b8
	col[k * 4 + 3] = 255
	if phase == 0:
		part[k] = order


func _span(y: int, x0: float, x1: float) -> void:
	var a := int(round(x0))
	var e := int(round(x1))
	for x in range(max(0, a), min(w, e)):
		_px(x, y)


## 월드(칸) 좌표의 타원
func ellipse(c: Vector2, r: Vector2) -> void:
	var cx := X(c.x)
	var cy := Y(c.y + 0.5)
	var rx := (r.x + 0.5) * R
	var ry := (r.y + 0.5) * R
	for py in range(int(floor(cy - ry)), int(ceil(cy + ry)) + 1):
		var dy := (py + 0.5 - cy) / ry
		if abs(dy) > 1.0:
			continue
		var hw := rx * sqrt(1.0 - dy * dy)
		_span(py, cx - hw, cx + hw)


## 월드 좌표의 굵기가 변하는 막대 (팔다리)
func capsule(a: Vector3, e: Vector3, ra: float, rb: float) -> void:
	var A := Vector2(X(a.x), Y(a.y + 0.5))
	var B := Vector2(X(e.x), Y(e.y + 0.5))
	var RA := (ra + 0.5) * R
	var RB := (rb + 0.5) * R
	var mr: float = max(RA, RB)
	var x0 := int(floor(min(A.x, B.x) - mr))
	var x1 := int(ceil(max(A.x, B.x) + mr))
	var y0 := int(floor(min(A.y, B.y) - mr))
	var y1 := int(ceil(max(A.y, B.y) + mr))
	var ab := B - A
	var l2: float = max(0.0001, ab.length_squared())
	for py in range(y0, y1 + 1):
		for px in range(x0, x1 + 1):
			var P := Vector2(px + 0.5, py + 0.5)
			var t: float = clamp((P - A).dot(ab) / l2, 0.0, 1.0)
			var rr: float = lerp(RA, RB, t)
			if P.distance_squared_to(A + ab * t) <= rr * rr:
				_px(px, py)


## 화면 좌표 사각형 (도트 단위)
func rect(x: float, y: float, rw: float, rh: float) -> void:
	for py in range(int(round(y)), int(round(y + rh))):
		_span(py, x, x + rw)


func dot(x: float, y: float) -> void:
	_px(int(round(x)), int(round(y)))


func line(a: Vector2, e: Vector2) -> void:
	var n := int(max(abs(e.x - a.x), abs(e.y - a.y))) + 1
	for i in n + 1:
		var q := a.lerp(e, float(i) / max(1, n))
		_px(int(floor(q.x)), int(floor(q.y)))


## 이미 칠한 칸만 어둡게 (주름·굴곡 그늘)
func shade_px(x: int, y: int, amt: float) -> void:
	if phase != 1 or x < 0 or y < 0 or x >= w or y >= h:
		return
	var k := y * w + x
	if part[k] == 0:
		return
	var c := Color8(col[k * 4], col[k * 4 + 1], col[k * 4 + 2])
	c = c.darkened(amt) if amt > 0 else c.lightened(-amt)
	col[k * 4] = c.r8
	col[k * 4 + 1] = c.g8
	col[k * 4 + 2] = c.b8


## 월드 좌표 두 점 사이 그늘 선 (주름, 근육선)
func stroke(a: Vector2, e: Vector2, amt: float, skin_only := false) -> void:
	var A := Vector2(X(a.x), Y(a.y))
	var B := Vector2(X(e.x), Y(e.y))
	var n := int(max(abs(B.x - A.x), abs(B.y - A.y))) + 1
	for i in n + 1:
		var q := A.lerp(B, float(i) / n)
		var qx := int(q.x)
		var qy := int(q.y)
		if skin_only and (qx < 0 or qy < 0 or qx >= w or qy >= h or not skin_orders.has(part[qy * w + qx])):
			continue
		shade_px(qx, qy, amt)


# ------------------------------------------------------------------ 몸통 가로 반지름

func _ss(a: float, e: float, t: float) -> float:
	t = clamp(t, 0.0, 1.0)
	return lerp(a, e, t * t * (3.0 - 2.0 * t))


## 지금 칠하는 부위를 key 덩어리에 붙임 (wy_min 위쪽만). 테두리·명암이 이어져 보임
func _join(key: String, wy_min := -1e9) -> void:
	if phase == 0:
		join_of[order] = [key, wy_min]


func _soft(wy_min: float) -> void:
	if phase == 0:
		soft_of[order] = wy_min


func _join_target(key: String) -> void:
	if phase == 0:
		join_target[key] = order


func neck_r() -> float:
	return 1.6 * sqrt(b.f_build) * b.sc


## 겨드랑이 높이: 이 위로는 팔과 몸통이 한 덩어리
func armpit_y() -> float:
	return b.y_shoulder - 4.0 * b.sc


func torso_rx(wy: float) -> float:
	if wy < b.y_crotch:
		return 0.0
	if wy < b.y_hip:
		return _ss(b.hip_rx * 0.9, b.hip_rx, (wy - b.y_crotch) / max(1.0, b.y_hip - b.y_crotch))
	if wy < b.y_waist:
		return _ss(b.hip_rx, b.waist_rx, (wy - b.y_hip) / (b.y_waist - b.y_hip))
	if wy < b.y_chest:
		return _ss(b.waist_rx, b.chest_rx, (wy - b.y_waist) / (b.y_chest - b.y_waist))
	# 몸통 어깨는 삼각근 안쪽(어깨 관절)까지만. 바깥 둥근 어깨는 팔이 앞에서 덮음
	var sj := b.shoulder_rx - 0.9 * b.sc
	var top := b.y_shoulder - 1.9
	if wy < top:
		return _ss(b.chest_rx, sj, (wy - b.y_chest) / (top - b.y_chest))
	# 승모근: 어깨에서 목으로 처지듯 오목하게 올라감
	var u := (wy - top) / (3.8 * b.sc)
	if u >= 1.0:
		return 0.0
	var nr := neck_r() + 0.2
	return nr + (sj - nr) * pow(1.0 - u, 1.5)


## 몸통 (grow: 옷 두께, 칸 단위)
func torso(grow: float, y0: float, y1: float) -> void:
	var top := y1 + grow * 0.6
	for py in range(int(Y(top)), int(Y(y0)) + 1):
		var wy := b.H + M - (py + 0.5) / R
		if wy < y0 or wy > top:
			continue
		var rx: float = torso_rx(wy - grow * 0.6 if wy > b.y_shoulder - 1.9 else wy)
		if rx <= 0.0:
			continue
		rx = (rx + 0.5 + grow) * R
		var cx := X(0)
		_span(py, cx - rx, cx + rx)


## 화면 좌표 원 (반지름 도트)
func _disc(c: Vector2, r: float) -> void:
	for py in range(int(floor(c.y - r)), int(ceil(c.y + r)) + 1):
		var dy := py + 0.5 - c.y
		if abs(dy) > r:
			continue
		var hw := sqrt(r * r - dy * dy)
		_span(py, c.x - hw, c.x + hw)


## 뼈대를 따라 굵기가 부드럽게 변하는 팔다리 (월드 좌표 점들, 반지름들)
func sweep(pts: Array, rad: Array, grow := 0.0) -> void:
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var e: Vector2 = pts[i + 1]
		var steps := int(max(2.0, a.distance_to(e) * 4.0))
		for k in steps + (1 if i == pts.size() - 2 else 0):
			var t := float(k) / steps
			var q := a.lerp(e, t)
			var r: float = _ss(rad[i], rad[i + 1], t) + grow
			_disc(Vector2(X(q.x), Y(q.y + 0.5)), (r + 0.5) * R)


func _v2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.y)


## 팔 뼈대: 삼각근 - 이두 - 팔꿈치 - 전완 - 손목
func arm_shape(i: int, upper_only := false, grow := 0.0) -> Array:
	var fem: bool = p.get("sex", "M") == "F"
	var ar := 1.45 * sqrt(b.f_build) * b.sc * (0.9 if fem else 1.0)
	var s: float = -1.0 if i == 0 else 1.0
	var r0 := ar * 1.12
	# 옷 소매는 두께만큼 어깨 꼭대기가 솟지 않게 살짝 내리고 안으로
	var sh := Vector2(s * (b.shoulder_rx - 0.35 * ar - 0.35 * grow), b.y_shoulder - 1.8 - r0 - 0.5 * grow)
	var el := _v2(b.elbow[i])
	var wr := _v2(b.wrist[i])
	var pts := [sh, sh.lerp(el, 0.28), sh.lerp(el, 0.62), el]
	var rad := [r0, ar * 1.08, ar * (0.98 if fem else 1.04), ar * 0.8]
	if not upper_only:
		pts += [el.lerp(wr, 0.28), el.lerp(wr, 0.7), wr]
		rad += [ar * 0.95, ar * 0.76, ar * 0.6]
	return [pts, rad]


## 다리 뼈대: 엉덩이 - 허벅지 - 무릎 위 - 무릎 - 종아리 - 발목
func leg_shape(i: int) -> Array:
	var thigh_r := 2.4 * b.f_build * b.sc
	var calf_r := 1.6 * sqrt(b.f_build) * b.sc
	var s: float = -1.0 if i == 0 else 1.0
	var top := Vector2(s * b.leg_x, b.y_crotch + 1.5)
	var kn := _v2(b.knee_pt[i])
	var an := _v2(b.ankle_pt[i])
	var heel := Vector2(s * b.leg_x * 0.8, 0.9 * b.sc)
	var pts := [top, top.lerp(kn, 0.4), top.lerp(kn, 0.86), kn, kn.lerp(an, 0.3), kn.lerp(an, 0.78), an, heel]
	var rad := [thigh_r * 1.04, thigh_r * 0.9, calf_r * 0.98, calf_r * 1.04, calf_r * 1.14, calf_r * 0.66, calf_r * 0.7, calf_r * 0.78]
	return [pts, rad]


func arms(grow: float, from_y: float) -> void:
	for i in 2:
		lo_y = from_y
		var sh := arm_shape(i, false, grow)
		sweep(sh[0], sh[1], grow)
	lo_y = -1e9


func legs(grow: float, from_y: float, to_y := 1e9) -> void:
	lo_y = from_y
	hi_y = to_y
	for i in 2:
		var sh := leg_shape(i)
		sweep(sh[0], sh[1], grow)
	lo_y = -1e9
	hi_y = 1e9


# ------------------------------------------------------------------ 결과 그림

## lens=true: 검사복을 빼고(돋보기 속) 그림
func render(view_back: bool, lens: bool, items_vis: Dictionary) -> Image:
	back = view_back
	is_lens = lens
	_reset()
	phase = 0
	_draw_all(items_vis)
	_finish()
	phase = 1
	_draw_all(items_vis)
	skip = false
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, col)


func _draw_all(items_vis: Dictionary) -> void:
	order = 0
	mask = {}
	var changed: bool = p.get("changed", false)
	_body()
	if is_lens or not changed:
		_layered(true)
	if changed and not is_lens:
		_gown()
	elif not changed:
		_street_bottom()
		_street_top()
	_layered(false)
	var first := order + 1
	_hair()
	if phase == 0:
		for o in range(first, order + 1):
			hair_orders.append(o)
	_items(items_vis)


# ------------------------------------------------------------------ 몸

func _body() -> void:
	var f := b.f_build
	var sc := b.sc
	# 다리 (뒤에 있는 쪽 먼저)
	var thigh_r := 2.4 * f * sc
	for i in 2:
		_begin(skin_c)
		_join_target("leg%d" % i)
		_join("skin", b.y_crotch - 2.0)     # 골반과 허벅지는 한 덩어리
		var lsh := leg_shape(i)
		sweep(lsh[0], lsh[1])
	# 발 (평상복: 신발, 검사복: 맨발)
	for i in 2:
		_foot(i)
	# 속옷
	_begin(Color(VoxelBody.UNDERWEAR[int(p.get("seed", 0)) % VoxelBody.UNDERWEAR.size()]))
	# (몸통과 함께 아래에서 덧칠)
	var uw := paint
	# 목
	_begin(skin_c)
	neck_order = order
	_join("skin")
	capsule(Vector3(0, b.y_shoulder - 1, 0), Vector3(0, b.y_neck + 1.5, 0), neck_r(), 1.5 * sc)
	# 몸통
	_begin(skin_c)
	_join_target("skin")
	torso(0.0, b.y_crotch - 0.5, b.y_shoulder + 2)
	if is_lens or weird:
		_body_shading()
	# 속옷 (몸통 아래쪽과 허벅지 윗부분)
	_begin(uw)
	_briefs(thigh_r)
	# 팔과 손
	for i in 2:
		_begin(skin_c)
		_soft(armpit_y())
		var ash := arm_shape(i)
		sweep(ash[0], ash[1])
		_joint_marks(i)
		_hand(i)
	# 귀, 머리
	for s in [-1, 1]:
		_begin(skin_c)
		ellipse(Vector2(s * (b.head_r.x + 0.25), b.eye_y - 0.7), Vector2(1.15, 1.9) * sc)
	_begin(skin_c)
	head_order = order
	_head()
	_ear_detail()
	if not back:
		_face()


## 속옷: 골반을 따라 내려오다 다리 쪽으로 파인 모양 (남자는 조금 더 내려옴)
func _briefs(thigh_r: float) -> void:
	var fem: bool = p.get("sex", "M") == "F"
	var top := b.y_hip + (1.2 if fem else 1.5)
	var open_y := b.y_hip - 0.4 if fem else b.y_crotch + 0.4
	var bot := b.y_crotch - (0.9 if fem else 1.6)
	var crotch_w := 1.3 * b.sc if fem else 2.0 * b.sc
	var cx := X(0)
	var brief_order := order
	for py in range(int(Y(top)), int(Y(bot)) + 1):
		var wy := b.H + M - (py + 0.5) / R
		var full: float = max(torso_rx(max(wy, b.y_crotch + 0.01)), b.leg_x + thigh_r) + 0.15
		var hw := full
		if wy < open_y:
			var t: float = clamp((open_y - wy) / (open_y - bot), 0.0, 1.0)
			hw = lerp(full, crotch_w, pow(t, 0.7))
		hw = (hw + 0.5) * R
		_span(py, cx - hw, cx + hw)
	# 허리 고무줄
	_begin(Color(VoxelBody.UNDERWEAR[int(p.get("seed", 0)) % VoxelBody.UNDERWEAR.size()]).darkened(0.18), "", true)
	var tw := (torso_rx(top - 0.6) + 0.1) * R
	mask = {brief_order: true}
	rect(cx - tw, Y(top) + 2, tw * 2, 2)
	mask = {}


## 맨몸 굴곡: 가슴 아래 그늘, 쇄골, 배꼽 (앞만)
func _body_shading() -> void:
	if back:
		# 등 가운데 골
		var cx := X(0)
		for py in range(int(Y(b.y_shoulder - 1)), int(Y(b.y_waist))):
			shade_px(int(cx), py, 0.08)
		return
	_chest_curve()
	if weird:
		return
	# 쇄골
	for s in [-1, 1]:
		var a := Vector2(X(s * 1.2), Y(b.y_shoulder - 0.2))
		var e := Vector2(X(s * (b.shoulder_rx - 1.0)), Y(b.y_shoulder + 0.3))
		var n := int(a.distance_to(e))
		for i in n:
			var q := a.lerp(e, float(i) / n)
			shade_px(int(q.x), int(q.y), 0.1)
	_muscles()
	# 배꼽
	var nx := X(0)
	var ny := Y(b.y_waist - 1.0)
	shade_px(int(nx), int(ny), 0.25)
	shade_px(int(nx), int(ny) + 1, 0.18)


## 맨몸 근육·뱃살 (남자 체형별: 0 마름, 1 보통, 2 통통, 3 근육, 4 비만)
func _muscles() -> void:
	if p.get("sex", "M") == "F":
		return
	var build: int = b.build_type
	var amt := 0.16 if build == 1 else 0.1
	if build == 3:
		amt = 0.22
	# 가슴 근육 아래선
	for s in [-1, 1]:
		var cx: float = s * b.chest_rx * 0.45
		var cy: float = b.y_chest - 0.3
		var rx: float = b.chest_rx * 0.5
		var prev := Vector2(cx + cos(0.08 * PI) * rx * s, cy)
		for k in range(1, 15):
			var ang: float = lerp(0.08 * PI, 0.92 * PI, k / 14.0)
			var q := Vector2(cx + cos(ang) * rx * s, cy - sin(ang) * 1.4)
			stroke(prev, q, amt)
			prev = q
	match build:
		0:
			for s in [-1, 1]:
				for k in 3:
					stroke(Vector2(s * 0.9, b.y_chest - 1.6 - k * 1.0), Vector2(s * b.chest_rx * 0.65, b.y_chest - 1.9 - k * 1.0), 0.07)
		2:
			var bw: float = b.waist_rx * 0.85
			var prev2 := Vector2(-bw, b.y_waist - 0.5)
			for k in range(1, 17):
				var t := k / 16.0
				var q2 := Vector2(lerp(-bw, bw, t), b.y_waist - 0.5 - sin(t * PI) * (1.4 if build == 2 else 2.4))
				stroke(prev2, q2, 0.16)
				prev2 = q2
			for s in [-1, 1]:
				stroke(Vector2(s * (b.waist_rx + 0.2), b.y_waist + 1.5), Vector2(s * (b.waist_rx - 0.4), b.y_waist - 0.5), 0.12)
		3:
			stroke(Vector2(0, b.y_chest - 1.2), Vector2(0, b.y_waist - 1.8), 0.16)
			for yy in [b.y_waist + 1.4, b.y_waist + 0.1, b.y_waist - 1.2]:
				for s in [-1, 1]:
					stroke(Vector2(s * 0.4, yy), Vector2(s * 1.7, yy + 0.2), 0.15)
			for s in [-1, 1]:
				stroke(Vector2(s * b.waist_rx * 0.85, b.y_waist + 1.5), Vector2(s * b.waist_rx * 0.55, b.y_hip + 0.3), 0.15)
				# 어깨 삼각근 경계
				stroke(Vector2(s * (b.shoulder_rx - 0.4), b.y_shoulder - 0.6), Vector2(s * (b.shoulder_rx + 0.6), b.y_shoulder - 3.2), 0.14)


## 옷 주름
func _folds_top(style: int, sleeve: float, hem: float) -> void:
	if weird:
		return
	for i in 2:
		var e: Vector3 = b.elbow[i]
		if sleeve < e.y - 1:
			stroke(Vector2(e.x - 0.7, e.y + 0.7), Vector2(e.x + 0.4, e.y), 0.2)
			stroke(Vector2(e.x - 0.6, e.y - 0.6), Vector2(e.x + 0.5, e.y - 0.1), 0.16)
			var wr: Vector3 = b.wrist[i]
			stroke(Vector2(wr.x - 0.8, wr.y + 1.6), Vector2(wr.x + 0.8, wr.y + 1.4), 0.12)
	for s in [-1, 1]:
		stroke(Vector2(s * (b.chest_rx - 0.2), b.y_chest + 1.4), Vector2(s * (b.chest_rx - 1.8), b.y_chest - 0.8), 0.15)
		stroke(Vector2(s * (b.waist_rx + 0.3), b.y_waist + 0.5), Vector2(s * (b.waist_rx - 0.9), b.y_waist - 0.6), 0.1)
	for k in [-1.0, 0.15, 1.1]:
		var x: float = k * b.waist_rx * 0.45
		stroke(Vector2(x, hem + 0.3), Vector2(x + 0.35, hem + 1.7), 0.13)


func _folds_bottom(low: float) -> void:
	if weird:
		return
	for i in 2:
		var kp: Vector3 = b.knee_pt[i]
		if low < kp.y - 1:
			stroke(Vector2(kp.x - 1.0, kp.y + 0.5), Vector2(kp.x + 0.9, kp.y + 0.1), 0.17)
			stroke(Vector2(kp.x - 0.8, kp.y - 0.7), Vector2(kp.x + 0.6, kp.y - 0.4), 0.13)
			var ap: Vector3 = b.ankle_pt[i]
			if low < ap.y + 2:
				stroke(Vector2(ap.x - 0.9, low + 1.2), Vector2(ap.x + 0.5, low + 0.6), 0.14)
	for s in [-1, 1]:
		stroke(Vector2(s * 0.3, b.y_crotch + 0.4), Vector2(s * 1.9, b.y_crotch + 2.3), 0.15)


func _folds_gown(hem: float) -> void:
	for k in [-0.5, 0.05, 0.55]:
		var x: float = k * b.hip_rx
		stroke(Vector2(x, b.y_waist - 0.5), Vector2(x * 1.15, hem + 0.8), 0.09)
	for s in [-1, 1]:
		stroke(Vector2(s * (b.shoulder_rx - 1.0), b.y_shoulder - 0.5), Vector2(s * (b.chest_rx * 0.4), b.y_chest - 1.5), 0.08)
		stroke(Vector2(s * (b.chest_rx + 0.5), b.y_chest + 1.0), Vector2(s * (b.chest_rx - 1.5), b.y_chest - 1.0), 0.12)


## 가슴 굴곡 (성별 + 체형, 확정). 옷 위에도 같은 자리에 그늘을 넣습니다.
func _chest_curve() -> void:
	if back or b.bsz <= 0.0:
		return
	var f := b.f_build
	for s in [-1, 1]:
		var cx: float = X(s * 1.9 * f * b.sc)
		var cy := Y(b.y_chest - 0.5 + 0.5)
		var r := (b.bsz + 0.5) * R
		for i in 24:
			var ang: float = lerp(0.15 * PI, 0.85 * PI, i / 23.0)
			var x := cx + cos(ang) * r * 0.95
			var y := cy + sin(ang) * r * 0.75
			shade_px(int(x), int(y), 0.16)
		# 위쪽 은은한 빛
		for i in 10:
			var ang2: float = lerp(1.25 * PI, 1.75 * PI, i / 9.0)
			shade_px(int(cx + cos(ang2) * r * 0.5), int(cy + sin(ang2) * r * 0.4), -0.06)


# ------------------------------------------------------------------ 얼굴 (앞)

## 얼굴 생김새 (환자마다 고정): 얼굴형, 눈, 눈썹, 코, 입
var look := {}


func _look() -> Dictionary:
	if not look.is_empty():
		return look
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.get("seed", 0)) * 7919 + 17
	var fem: bool = p.get("sex", "M") == "F"
	var age: int = p.get("age_band", 0)
	# 얼굴형 13종 + 사람마다 폭·볼살이 조금씩 다름
	var shapes := ["round", "oval", "long", "square", "heart", "pear", "diamond", "chubby", "angular", "triangle", "horse", "wide", "baby"]
	if fem:
		shapes = ["round", "oval", "oval", "long", "heart", "heart", "square", "diamond", "chubby", "triangle", "baby", "wide"]
	var eyes := ["big", "dot", "smile", "sharp", "sleepy", "sparkle", "droopy", "big"]
	if age >= 2:
		eyes = ["dot", "smile", "sleepy", "sharp", "big", "droopy"]
	if p.get("korean", false):
		# 한국인: 홑꺼풀·가는 눈이 많게
		eyes = ["mono", "mono", "mono2", "mono2", "sleepy", "sharp", "smile", "dot"] if age < 2 else ["mono", "mono2", "sleepy", "smile", "dot", "droopy"]
		if fem and rng.randf() < 0.4:
			eyes = ["big", "sparkle", "mono2", "mono"]
	look = {
		"hw": rng.randf_range(0.88, 1.12),
		"hh": rng.randf_range(0.93, 1.07),
		"cheek": rng.randf_range(0.0, 0.06),
		"fs": [0, 1, 1, 1, 2, 2][rng.randi() % 6],
		"sp": rng.randf_range(0.46, 0.56),
		"bh": rng.randf_range(0.12, 0.26),
		"ny": rng.randf_range(0.2, 0.3),
		"my": rng.randf_range(0.4, 0.48),
		"mw": rng.randi_range(0, 3),
		"shape": shapes[rng.randi() % shapes.size()],
		"eye": eyes[rng.randi() % eyes.size()],
		"brow": ["straight", "arch", "angry", "worry", "bushy"][rng.randi() % 5],
		"nose": ["button", "L", "tri", "round", "pointy", "wide", "hook", "snub", "tiny", "bridge"][rng.randi() % 10],
		"mouth": ["smile", "grin", "open", "smile", "o", "frown", "cat", "smirk", "line", "smile"][rng.randi() % 10],
	}
	if age >= 2 and rng.randf() < 0.5:
		look["nose"] = ["bridge", "wide", "hook", "round"][rng.randi() % 4]
	# 표정이 맞도록 눈썹을 입에 맞춤
	match look["mouth"]:
		"frown":
			look["brow"] = ["angry", "worry"][rng.randi() % 2]
		"teeth", "wavy":
			look["brow"] = "worry"
		"open", "grin":
			if look["brow"] == "angry":
				look["brow"] = "arch"
	if p.get("weird", false):
		look["shape"] = "long"
	return look


## 머리 윤곽: 얼굴형마다 가로 폭이 다르게
func _head() -> void:
	var L := _look()
	var shape: String = L["shape"]
	var cx := X(0)
	var cy := Y(b.y_head + 0.5)
	var rx := (b.head_r.x + 0.5) * R * float(L["hw"])
	var ry := (b.head_r.y + 0.5) * R * float(L["hh"])
	var cheek: float = L["cheek"]
	match shape:
		"long", "horse":
			rx *= 0.87
		"pear", "wide":
			rx *= 1.06
		"baby":
			ry *= 0.95
	for py in range(int(floor(cy - ry)), int(ceil(cy + ry)) + 1):
		var t := (py + 0.5 - cy) / ry          # -1 (정수리) .. 1 (턱)
		if abs(t) > 1.0:
			continue
		var wv := _head_w(shape, t)
		if t > 0.0:
			wv += cheek * exp(-pow((t - 0.32) / 0.22, 2.0))   # 볼살
		_span(py, cx - rx * wv, cx + rx * wv)


## 얼굴형마다 높이 t(-1 정수리..1 턱)에서의 폭 비율
func _head_w(shape: String, t: float) -> float:
	var e: float = sqrt(max(0.0, 1.0 - t * t))
	if t <= 0.0:
		match shape:
			"diamond", "triangle":
				return e * lerp(1.0, 0.84, -t)
			"pear":
				return e * 0.93
		return e
	match shape:
		"oval":
			return e * (1.0 - 0.14 * t)
		"long":
			return e * (1.0 - 0.1 * t)
		"square":
			var q: float = clamp((t - 0.55) / 0.45, 0.0, 1.0)
			return 0.42 if t > 0.97 else max(e, 0.97 - q * q * 0.55)
		"heart":
			return (1.0 - pow(t, 1.5) * 0.78) * (1.0 - t * t * 0.1)
		"pear":
			return max(e, 1.0 - pow(t, 3.0) * 0.62) * (0.96 if t < 0.95 else 0.7)
		"diamond":
			# 광대가 넓고 턱이 뾰족
			return (1.04 - pow(t, 1.15) * 0.86)
		"chubby":
			# 아래로 갈수록 볼이 처지듯 통통, 턱은 둥글게
			return min(1.06, max(e, 1.05 - pow(t, 2.6) * 0.95)) if t < 0.96 else 0.5
		"angular":
			# 곧은 턱선이 비스듬히 내려옴
			return 0.98 if t < 0.42 else lerp(0.98, 0.5, (t - 0.42) / 0.58)
		"triangle":
			return 1.0 - t * 0.78
		"baby":
			return e * (1.0 - 0.22 * clamp((t - 0.5) / 0.5, 0.0, 1.0))
		"horse":
			var q2: float = clamp((t - 0.6) / 0.4, 0.0, 1.0)
			return 0.5 if t > 0.97 else max(e * 0.98, 0.93 - q2 * q2 * 0.45)
		"wide":
			return e * (1.0 - 0.06 * t)
	return e


func face_ey() -> float:
	return Y(b.eye_y + 0.5) + round(b.head_r.y * R * 0.1)


func face_ex() -> float:
	var L := _look()
	var ew: int = 11 + [0, 1, 2, 2][int(L.get("fs", 1))]
	return max(round(b.head_r.x * R * float(L.get("sp", 0.5))), ceil(ew / 2.0) + 2.0)


func _face() -> void:
	var fem: bool = p.get("sex", "M") == "F"
	var age: int = p.get("age_band", 0)
	var hr := b.head_r * R
	var cx := X(0)
	var ey: float = face_ey()              # 눈 가운데 줄 (만화식: 이마 넓게, 눈 낮게)
	var ex: float = face_ex()              # 눈 사이 절반
	if weird:
		_weird_face(cx, ey, ex)
		return
	var L := _look()
	var pal := _face_pal(fem)
	# 사람마다 이목구비 크기·간격이 다름 (fs 0 작게 .. 3 아주 크게)
	var fs: int = L["fs"]
	var eye: Array = stretch(EYES[L["eye"]], [0, 1, 2, 2][fs], [0, 0, 1, 1][fs])
	var ew: int = (eye[0] as String).length()
	var eh: int = eye.size()
	for s in [-1, 1]:
		var x0: float = cx + s * ex - floor(ew / 2.0)
		stamp(eye, x0, ey - floor(eh / 2.0), s > 0, pal)
		if fem and L["eye"] != "smile":
			# 바깥 속눈썹 두 가닥
			var ox: float = x0 - 1 if s < 0 else x0 + ew
			_dpx(ox, ey - 3, pal["K"])
			_dpx(ox + (-1 if s < 0 else 1), ey - 4, pal["K"])
	# 눈썹
	var brow: Array = stretch(BROWS[L["brow"]], [0, 1, 2, 3][fs], 0)
	var bw: int = (brow[0] as String).length()
	for s in [-1, 1]:
		var bx0: float = cx + s * (ex + 1) - floor(bw / 2.0)
		stamp(brow, bx0, ey - floor(eh / 2.0) - round(hr.y * float(L["bh"])), s > 0, pal)
	# 코
	var nose: Array = stretch(NOSES[L["nose"]], 0, [0, 0, 1, 2][fs])
	var nw: int = (nose[0] as String).length()
	var ny: float = ey + round(hr.y * float(L["ny"]))
	stamp(nose, cx - floor(nw / 2.0), ny - nose.size() + 1, false, pal)
	# 입
	var mkey: String = L["mouth"]
	if fem and mkey == "line":
		mkey = "lips"
	var mouth: Array = stretch(MOUTHS[mkey], int(L["mw"]), 0)
	var mw: int = (mouth[0] as String).length()
	var my: float = max(ey + round(hr.y * float(L["my"])), ny + 3)
	stamp(mouth, cx - floor(mw / 2.0), my - 1, false, pal)
	# 볼터치: 점 없이 작은 면으로 (여자·어린 얼굴·웃는 얼굴만)
	if fem or age == 0 or mkey in ["grin", "smile", "open"]:
		var blush: Color = pal["R"]
		for s in [-1, 1]:
			var bxc: float = cx + s * (ex + 2)
			var by: float = ey + floor(eh / 2.0) + 2
			for k in range(-3, 4):
				_dpx(bxc + k, by, blush)
				if abs(k) < 3:
					_dpx(bxc + k, by + 1, blush)
	# 나이 든 얼굴: 팔자 주름만 매끈한 선으로
	if age >= 3:
		for s in [-1, 1]:
			for k in 4:
				_dpx(cx + s * (round(nw / 2.0) + 2 + floor(k * 0.5)), ny + k, pal["S"])
	_beard(cx, ey, my)


## 그림 칸 하나 (세부 단계에서만)
func _dpx(x: float, y: float, c: Color) -> void:
	if phase != 1:
		return
	var xi := int(round(x))
	var yi := int(round(y))
	if xi < 0 or yi < 0 or xi >= w or yi >= h:
		return
	var k := yi * w + xi
	if part[k] == 0:
		return
	col[k * 4] = c.r8
	col[k * 4 + 1] = c.g8
	col[k * 4 + 2] = c.b8


## 템플릿 가운데 열·줄을 반복해 늘림 (도트 느낌 그대로 크게)
func stretch(rows: Array, add_w: int, add_h: int) -> Array:
	var out: Array = []
	for r in rows.size():
		var row: String = rows[r]
		var mid := row.length() / 2
		var nr := row.substr(0, mid) + row[mid].repeat(add_w + 1) + row.substr(mid + 1)
		out.append(nr)
	if add_h > 0:
		var midr := out.size() / 2
		for i in add_h:
			out.insert(midr, out[midr])
	return out


## 손으로 찍은 도트 템플릿 찍기. 글자마다 팔레트 색, '.'은 그대로
func stamp(rows: Array, x0: float, y0: float, mirror: bool, pal: Dictionary) -> void:
	for r in rows.size():
		var row: String = rows[r]
		var n := row.length()
		for c in n:
			var ch := row[c]
			if ch == ".":
				continue
			if not pal.has(ch):
				continue
			var xx: float = x0 + ((n - 1 - c) if mirror else c)
			_dpx(xx, y0 + r, pal[ch])


func _face_pal(fem: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.get("seed", 0)) * 131 + 7
	var irises := [Color("#3b2518"), Color("#4a2e1c"), Color("#5c3a22"), Color("#2c2220"), Color("#6b4a2a")]
	var iris: Color = irises[rng.randi() % irises.size()]
	var ink := Color("#1e1414")
	var lip := skin_c.darkened(0.12).lerp(Color("#c25a58"), 0.6 if fem else 0.22)
	var brow := hair_c.darkened(0.25) if hair_c.get_luminance() > 0.25 else hair_c.darkened(0.1)
	if hair_c.get_luminance() > 0.6:
		brow = hair_c.darkened(0.35)
	return {
		"K": ink,
		"k": ink.lerp(skin_c, 0.45),
		"W": Color("#f7f4ee"),
		"w": Color("#cfd6e0"),
		"I": iris,
		"i": iris.darkened(0.35),
		"j": iris.lightened(0.35),
		"P": Color("#120c0c"),
		"H": Color("#ffffff"),
		"S": skin_c.darkened(0.2).lerp(Color(0.5, 0.22, 0.28), 0.18),
		"s": skin_c.lightened(0.16).lerp(Color(1, 0.95, 0.85), 0.15),
		"N": skin_c.darkened(0.34).lerp(Color(0.5, 0.22, 0.28), 0.18),
		"n": skin_c.darkened(0.5).lerp(Color(0.35, 0.12, 0.14), 0.25),
		"B": brow,
		"b": brow.lerp(skin_c, 0.45),
		"D": skin_c.darkened(0.58).lerp(Color("#5a1e22"), 0.45),
		"L": lip,
		"l": lip.lightened(0.25),
		"T": Color("#f3efe6"),
		"O": Color("#8e3a40"),
		"G": Color("#d86a72"),
		"R": skin_c.lerp(Color("#e8737a"), 0.42),
	}


## ---- 손으로 찍은 얼굴 부품 (0열 = 바깥쪽) ----
const EYES := {
	"big": [
		"....SSSSS..",
		"..KKKKKKKK.",
		".KKiiiiiiKK",
		"..WiPPPHiW.",
		"..WIPPPPIW.",
		"..WIIPPIIW.",
		"..wjjIIjjw.",
		"...kjjjjk..",
		"....kkkk...",
	],
	"dot": [
		"...........",
		"...........",
		"....KKK....",
		"...KPPPK...",
		"...KPHPK...",
		"...KPPPK...",
		"....KKK....",
		"...........",
		"...........",
	],
	"smile": [
		"...........",
		"...........",
		"...KKKKK...",
		"..KK...KK..",
		".KK.....KK.",
		"K.........K",
		"...........",
		"...........",
		"...........",
	],
	"sharp": [
		"K..........",
		".KK........",
		"..KKKKKKK..",
		"..KiiiiiKKK",
		"..WiPPHiW.K",
		"..wIPPPIw..",
		"...kkkkkk..",
		"...........",
		"...........",
	],
	"sleepy": [
		"...........",
		"...SSSSSSS.",
		"...........",
		".KKKKKKKKK.",
		"K.KiiiiiiK.",
		"..WIPPPHIW.",
		"..wjIPPIjw.",
		"...kkkkkk..",
		"...........",
	],
	"sparkle": [
		"...SSSSSS..",
		".KKKKKKKKK.",
		"K.KiiiiiiKK",
		"..WiHHPPiW.",
		"..WiHPPPIW.",
		"..WIPPPjIW.",
		"..wjIIjHjw.",
		"...kjjjjk..",
		"....kkkk...",
	],
	"mono": [
		"...........",
		"...........",
		"..KKKKKKK..",
		".KKiiiiiKK.",
		"K.WiPPHiWk.",
		"..wIPPPIw..",
		"...kkkkk...",
		"...........",
		"...........",
	],
	"mono2": [
		"...........",
		"K..........",
		".KKKKKKKK..",
		"..KiiiiiKKK",
		"..WIPPHIW..",
		"...wjjjw...",
		"....kkk....",
		"...........",
		"...........",
	],
	"droopy": [
		"....SSSS...",
		"....KKKKKK.",
		"...KiiiiiKK",
		"..KWiPPHiW.",
		".KWIPPPPI..",
		"K.wjIIIjw..",
		"...kkkkk...",
		"...........",
		"...........",
	],
}

const BROWS := {
	"straight": [
		"bBBBBBBBb",
		"BBBBBBBBB",
		".........",
	],
	"arch": [
		"...bBBb..",
		".bBb..bBb",
		"Bb.......",
	],
	"angry": [
		"BBb......",
		".bBBBb...",
		"....bBBBB",
	],
	"worry": [
		"....bBBBB",
		".bBBBb...",
		"BBb......",
	],
	"bushy": [
		"bBBBBBBb.",
		"BBBBBBBBB",
		".b.b.b.b.",
	],
}

const NOSES := {
	"button": [
		".....",
		".....",
		"..s..",
		".NsN.",
		"..nn.",
	],
	"L": [
		"..N..",
		"..N..",
		"..N..",
		"..NN.",
		"...n.",
	],
	"tri": [
		".....",
		"..N..",
		".NN..",
		"NNNn.",
		".....",
	],
	"round": [
		".....",
		"..s..",
		".sNs.",
		"NnNnN",
		".....",
	],
	"pointy": [
		".....",
		"..N..",
		"..N..",
		".N.N.",
		".....",
	],
	"wide": [
		".....",
		"..N..",
		"..N..",
		"nNsNn",
		".N.N.",
	],
	"hook": [
		"..N..",
		"...N.",
		"...N.",
		"..NN.",
		".n...",
	],
	"snub": [
		".....",
		".....",
		"..s..",
		".s.s.",
		".n.n.",
	],
	"tiny": [
		".....",
		".....",
		".....",
		"..NN.",
		".....",
	],
	"bridge": [
		"..sN.",
		"..sN.",
		"..sN.",
		".nNNn",
		".....",
	],
}
const MOUTHS := {
	"line": [
		"...........",
		"N.DDDDDDD.N",
		"...LLLLL...",
		"....SSS....",
	],
	"lips": [
		"..LLL.LLL..",
		".DDDDDDDDD.",
		"..LLlLLLL..",
		"...LLLLL...",
		"....SSS....",
	],
	"smile": [
		"D.........D",
		".D.......D.",
		"..DDDDDDD..",
		"....LLL....",
	],
	"grin": [
		"D.........D",
		".DDDDDDDDD.",
		".DTTTTTTTD.",
		"..DOOOOOD..",
		"...DDDDD...",
	],
	"o": [
		"...LLL...",
		"..DDDDD..",
		"..DOOOD..",
		"..DDDDD..",
		"...LLL...",
	],
	"frown": [
		"...........",
		"..DDDDDDD..",
		".D.......D.",
		"D.........D",
	],
	"cat": [
		"D...D...D",
		".DDD.DDD.",
		"...LLL...",
	],
	"smirk": [
		".........DD",
		"..DDDDDDD..",
		"....LLL....",
	],
	"open": [
		".DDDDDDDDD.",
		".DTTTTTTTD.",
		"..DOOOOOD..",
		"..DOGGGOD..",
		"...DGGGD...",
		"....DDD....",
	],
	"teeth": [
		".DDDDDDDDD.",
		"DTTDTTDTTD.",
		".DDDDDDDDD.",
		"...........",
	],
	"wavy": [
		"...........",
		".DD...DD...",
		"D..DDD..DD.",
		"..........D",
	],
}


## 귀 안쪽 굴곡 (앞: 안쪽 그늘, 뒤: 귓바퀴 선)
func _ear_detail() -> void:
	for s in [-1, 1]:
		var ecx := X(s * (b.head_r.x + 0.2))
		var ecy := Y(b.eye_y - 0.5 + 0.5)
		var side: float = sign(ecx - X(0))
		for k in 7:
			shade_px(int(ecx - side * 1 + side * (1 if k in [0, 6] else 0)), int(ecy - 3 + k), 0.18)


func _beard(cx: float, ey: float, my: float) -> void:
	var beard: int = p.get("beard", 0)
	if beard <= 0:
		return
	var hr := b.head_r * R
	var bc := hair_c.darkened(0.05)
	var hcy := Y(b.y_head + 0.5)
	match beard:
		1:  # 턱수염 (거뭇거뭇)
			_begin(skin_c.lerp(bc, 0.32), "", true)
			for py in range(int(my + 3), int(hcy + hr.y + 2)):
				var dy := (py + 0.5 - hcy) / (hr.y + 2)
				if abs(dy) > 1.0:
					continue
				var hw: float = (hr.x + 1) * sqrt(1.0 - dy * dy) * 0.85
				_span(py, cx - hw, cx + hw)
		2:  # 염소수염 + 콧수염
			_begin(bc, "", true)
			rect(cx - 5, my - 3, 10, 2)
			rect(cx - 3, my + 3, 6, 6)
			dot(cx - 2, my + 9)
			dot(cx + 1, my + 9)
		3:  # 덥수룩한 수염
			_begin(bc, "", true)
			for py in range(int(ey + round(hr.y * 0.2)), int(hcy + hr.y + 5)):
				var dy := (py + 0.5 - hcy) / (hr.y + 4)
				if abs(dy) > 1.0:
					continue
				var hw: float = (hr.x + 1.5) * sqrt(1.0 - dy * dy)
				_span(py, cx - hw, cx + hw)
			_begin(Color("#5a2a26"), "", true)
			rect(cx - 4, my, 8, 1)
			_begin(bc.darkened(0.25), "", true)
			for k in 9:
				dot(cx - 8 + k * 2, hcy + hr.y + 2 - (k % 2) * 2)
				dot(cx - 9 + k * 2, my + 4 + (k % 3))
		4:  # 콧수염만
			_begin(bc, "", true)
			rect(cx - 6, my - 3, 12, 2)
			dot(cx - 7, my - 1)
			dot(cx + 6, my - 1)
			_begin(bc.lightened(0.15), "", true)
			rect(cx - 4, my - 3, 3, 1)


## 손: 벙어리장갑 모양 + 엄지와 손가락 사이 선
## 팔꿈치 안쪽 주름, 삼각근 경계, 무릎 (맨살에만)
func _joint_marks(i: int) -> void:
	if phase != 1 or weird:
		return
	var s: float = -1.0 if i == 0 else 1.0
	var el := _v2(b.elbow[i])
	var sc := b.sc
	if not back:
		stroke(el + Vector2(-s * 0.1, 0.5) * sc, el + Vector2(-s * 0.7, -0.1) * sc, 0.13, true)
	else:
		stroke(el + Vector2(s * 0.2, 0.2) * sc, el + Vector2(s * 0.7, -0.3) * sc, 0.1, true)
	# 무릎
	var kn := _v2(b.knee_pt[i])
	if not back:
		stroke(kn + Vector2(-0.75, 0.7) * sc, kn + Vector2(-0.55, -0.5) * sc, 0.1, true)
		stroke(kn + Vector2(0.75, 0.7) * sc, kn + Vector2(0.55, -0.5) * sc, 0.1, true)
		stroke(kn + Vector2(-0.4, -0.9) * sc, kn + Vector2(0.4, -0.9) * sc, 0.08, true)
	else:
		stroke(kn + Vector2(-0.7, 0.1) * sc, kn + Vector2(0.7, 0.1) * sc, 0.14, true)


func _hand(i: int) -> void:
	var sc := b.sc
	var wr: Vector3 = b.wrist[i]
	var c := Vector2(wr.x, wr.y - 2.7 * sc)
	_begin(skin_c)
	ellipse(c, Vector2(1.55, 2.7) * sc)
	var hx := X(c.x)
	var hy := Y(c.y + 0.5)
	var rx := (1.55 * sc + 0.5) * R
	var ry := (2.7 * sc + 0.5) * R
	var inn: float = sign(X(0) - hx)       # 몸 안쪽 방향
	if weird:
		_begin(Color(VoxelBody.W_BLACK), "", true)
		for k in 3:
			rect(hx - 3 + k * 3, hy + ry * 0.35, 1, ry * 0.45)
		return
	var ln := skin_c.darkened(0.3)
	if not back:
		# 엄지: 안쪽 위에서 앞으로 굽은 선
		_begin(ln, "", true)
		for k in 8:
			dot(hx + inn * (rx * 0.15 + k * 0.35), hy - ry * 0.35 + k)
		dot(hx + inn * rx * 0.55, hy + 0.5)
		_begin(skin_c.lightened(0.1), "", true)
		rect(hx + inn * rx * 0.35 - 1, hy - ry * 0.2, 2, 4)
	# 손가락 사이
	_begin(ln, "", true)
	for k in 3:
		var fx: float = hx + (k - 1) * 4.0 - inn * 1.0
		rect(fx, hy + ry * 0.3, 1, ry * 0.55)
	# 손톱 / 마디
	_begin(skin_c.lightened(0.16) if not back else skin_c.darkened(0.12), "", true)
	for k in 4:
		dot(hx + (k - 1.5) * 4.0 - inn, hy + ry * 0.82 - (2 if back else 0))


## 발: 평상복이면 신발(밑창·코·끈), 검사복이면 맨발(발가락·발톱)
func _foot(i: int) -> void:
	var sc := b.sc
	var s: float = -1 if i == 0 else 1
	var fx := X(s * b.leg_x * 0.8)
	var ground := Y(0) - 1
	var fw := (2.25 * sc + 0.5) * R          # 반폭 (손발 크게, 확정)
	var fh := (1.3 * sc + 0.5) * R * 1.6       # 높이
	var inn: float = sign(X(0) - fx)
	var bare: bool = p.get("changed", false)
	if weird:
		_begin(Color(VoxelBody.W_BLACK))
		ellipse(Vector2(s * b.leg_x * 0.8, 0.9), Vector2(1.7, 1.0) * sc)
		return
	if bare:
		_begin(skin_c)
		_join("leg%d" % i)
		# 발등 (발목에서 발끝으로 넓어짐)
		for py in range(int(ground - fh), int(ground) + 1):
			var t: float = (py - (ground - fh)) / fh
			var hw: float = lerp(fw * 0.55, fw, sqrt(clamp(t, 0.0, 1.0)))
			_span(py, fx - hw + inn * 1.0, fx + hw + inn * 1.0)
		if back:
			_begin(skin_c.darkened(0.12), "", true)
			rect(fx - fw * 0.4, ground - 2, fw * 0.8, 2)
			return
		# 발가락 5개 (엄지발가락이 안쪽, 가장 큼)
		var ln := skin_c.darkened(0.3)
		_begin(ln, "", true)
		var toe_w := fw * 2.0 / 5.0
		for k in range(1, 5):
			rect(fx - fw + inn * 1.0 + k * toe_w, ground - 4, 1, 4)
		_begin(skin_c.lightened(0.22), "", true)
		for k in 5:
			var tx: float = fx - fw + inn * 1.0 + k * toe_w + toe_w * 0.5
			rect(tx - 1, ground - 3, 2 if k != (0 if inn < 0 else 4) else 3, 1)
		_begin(skin_c.darkened(0.12), "", true)
		rect(fx - fw * 0.3, ground - fh * 0.6, fw * 0.6, 1)
		return
	var palette := [Color("#3a3f44"), Color("#e9ecee"), Color("#6b4a32"), Color("#2a2d33"), Color("#7a2f3a"), Color("#c9ced3")]
	var sc_c: Color = palette[int(p.get("seed", 0)) % palette.size()]
	var sole := Color("#f2f2ee") if sc_c.get_luminance() < 0.5 else Color("#55606a")
	_begin(sc_c)
	for py in range(int(ground - fh - 2), int(ground) + 1):
		var t: float = (py - (ground - fh - 2)) / (fh + 2)
		var hw: float = lerp(fw * 0.6, fw + 1, sqrt(clamp(t, 0.0, 1.0)))
		_span(py, fx - hw + inn * 1.0, fx + hw + inn * 1.0)
	_begin(sole, "", true)
	rect(fx - fw - 1 + inn, ground - 2, fw * 2 + 2, 2)
	if back:
		_begin(sc_c.darkened(0.25), "", true)
		rect(fx - 2 + inn, ground - fh, 4, fh - 2)
		return
	_begin(sc_c.lightened(0.25) if sc_c.get_luminance() < 0.5 else sc_c.darkened(0.15), "", true)
	for k in 3:
		rect(fx - 3 + inn, ground - fh + 1 + k * 2, 6, 1)
	_begin(sc_c.lightened(0.15), "", true)
	rect(fx - fw * 0.6 + inn, ground - 5, 3, 1)


## 이상한 캐릭터: 흑백, 둥근 테 (AI 글라스지만 알아보기 힘들게), 렌즈 속 눈은 안 보임
func _weird_face(cx: float, ey: float, ex: float) -> void:
	var k := Color(VoxelBody.W_BLACK)
	var hr := b.head_r * R
	for s in [-1, 1]:
		var c := Vector2(cx + s * ex, ey)
		_begin(k, "", true)
		for i in 56:
			var a: float = TAU * i / 56.0
			_px(int(floor(c.x + cos(a) * 5.5)), int(floor(c.y + sin(a) * 5.0)))
		# 안경다리
		var tx: float = c.x + s * 6.0
		rect(tx if s > 0 else tx - 4, ey - 2, 5, 1)
		# 눈썹
		rect(c.x - 4, ey - round(hr.y * 0.3), 8, 2)
	_begin(k, "", true)
	rect(cx - 3, ey - 2, 6, 1)                                  # 가운데 다리
	rect(cx - 4, ey + round(hr.y * 0.55), 8, 1)                 # 입

# ------------------------------------------------------------------ 머리카락

func _hair() -> void:
	var style: String = p.get("hair", "short")
	var hc := hair_c
	var hr := b.head_r
	var cy := b.y_head
	var thick := 0.9
	if style == "curly":
		thick = 1.7
	elif style == "buzz":
		thick = 0.35
	var tex := "" if weird else "hair"
	if style == "bald":
		_begin(hc)
		_hair_cap(hr, 0.6, b.eye_y + 0.25 * hr.y, b.eye_y - 0.25 * hr.y, true)
		return
	# 긴 머리 뒤판 (앞에서는 어깨 위로 흘러내림)
	if style == "long":
		_begin(hc)
		if back:
			rect(X(0) - (hr.x + 0.9) * R, Y(cy), (hr.x * 2 + 1.8) * R, (cy - (b.y_shoulder - 6)) * R)
		else:
			for s in [-1, 1]:
				capsule(Vector3(s * (hr.x - 0.1), b.eye_y + 0.15 * hr.y, 0), Vector3(s * (hr.x + 0.9), b.y_shoulder - 3, 0), 1.3, 0.7)
	if style == "bob":
		_begin(hc)
		var bot := b.eye_y - 0.62 * hr.y
		if back:
			ellipse(Vector2(0, cy - 1.0), Vector2(hr.x + 1.0, hr.y + 0.8))
		else:
			for s in [-1, 1]:
				capsule(Vector3(s * (hr.x - 0.2), cy, 0), Vector3(s * (hr.x + 0.1), bot, 0), 1.2, 1.1)
	_begin(hc)
	var front_line := b.eye_y + 0.42 * hr.y
	var side_line := b.eye_y - (0.08 if style in ["long", "bob", "ponytail", "bun", "curly"] else -0.08) * hr.y
	if back:
		front_line = b.eye_y - (0.45 if style in ["long", "bob", "ponytail", "bun"] else 0.35) * hr.y
		side_line = front_line
	_hair_cap(Vector3(hr.x + thick, hr.y + thick, hr.z), 0.0, front_line, side_line, false, style)
	# 앞머리 모양
	if not back:
		if style == "side":
			_begin(hc)
			capsule(Vector3(-hr.x * 0.6, cy + hr.y - 0.5, 0), Vector3(hr.x * 0.5, b.eye_y + 0.42 * hr.y, 0), 1.6, 0.9)
		elif style in ["long", "bob"]:
			_begin(hc)
			capsule(Vector3(-0.5, cy + hr.y - 0.3, 0), Vector3(-hr.x + 0.8, b.eye_y + 0.25 * hr.y, 0), 1.2, 0.9)
	if style == "ponytail":
		if back:
			_begin(hc)
			ellipse(Vector2(0, cy + 0.6), Vector2(1.2, 1.2))
			capsule(Vector3(0, cy - 0.5, 0), Vector3(0.3, cy - 1.4 * hr.y, 0), 1.5, 0.9)
			_begin(Color("#c94f4f") if not weird else Color(VoxelBody.W_WHITE), "", true)
			rect(X(0) - 4, Y(cy + 0.2), 8, 3)
	elif style == "bun":
		# 정수리 위로 솟은 똥머리 (앞에서는 뒤에 숨었다가 위로 빼꼼)
		_begin(hc)
		ellipse(Vector2(0, cy + hr.y + thick + (0.6 if back else 1.1)), Vector2(2.0, 1.7))
	if style == "curly":
		# 곱슬: 가장자리 동글동글
		_begin(hc)
		for i in 14:
			var a: float = PI * (0.05 + 0.9 * i / 13.0)
			var c := Vector2(cos(a) * (hr.x + thick), sin(a) * (hr.y + thick) * 0.95)
			ellipse(Vector2(c.x, cy + c.y), Vector2(1.0, 1.0))


## 앞머리 끝 모양 (월드 칸 단위로 lim 에 더함. 음수 = 더 내려옴): 만화식 뾰족한 다발
func _bang(dx: float, style: String) -> float:
	var P := 2.6 * b.sc * R                  # 다발 하나 폭 (도트)
	var A := 1.3 * b.sc                      # 다발 길이
	match style:
		"buzz", "bald":
			return 0.0
		"curly":
			var q: float = fposmod(dx, P * 0.7) / (P * 0.7) * 2.0 - 1.0
			return A * 0.5 * (q * q - 0.5)
		"side":
			# 한쪽으로 쓸어 넘긴 톱니
			var q2: float = fposmod(dx + P * 0.3, P) / P
			return A * (q2 - 0.5) * 1.2
		"long", "bob":
			# 가지런한 앞머리에 살짝 갈라진 다발
			var q3: float = abs(fposmod(dx, P * 1.2) / (P * 1.2) * 2.0 - 1.0)
			return A * 0.45 * (q3 - 0.5)
	var q4: float = abs(fposmod(dx + P * 0.5, P) / P * 2.0 - 1.0)   # 0 = 다발 끝
	return A * (q4 - 0.55)


## 머리 모자 모양: 위쪽 반타원 중 front_line(가운데) / side_line(양옆) 위만
func _hair_cap(r: Vector3, _pad: float, front_line: float, side_line: float, ring_only: bool, style := "") -> void:
	var cx := X(0)
	var cy := Y(b.y_head + 0.5)
	var rx := (r.x + 0.5) * R
	var ry := (r.y + 0.5) * R
	for py in range(int(cy - ry), int(cy + ry) + 1):
		var dy := (py + 0.5 - cy) / ry
		if abs(dy) > 1.0:
			continue
		var hw := rx * sqrt(1.0 - dy * dy)
		var wy := b.H + M - (py + 0.5) / R
		for px in range(int(cx - hw), int(cx + hw) + 1):
			var ax: float = abs(px + 0.5 - cx) / R
			var t: float = clamp((ax - (b.head_r.x * 0.45)) / (b.head_r.x * 0.55), 0.0, 1.0)
			var lim: float = lerp(front_line, side_line, t)
			# 앞머리 끝은 살짝 들쭉날쭉
			if not back:
				lim += _bang(px + 0.5 - cx, style) * (1.0 - t * 0.6)
			if ring_only and ax < b.head_r.x - 0.6:
				continue
			if wy >= lim:
				_px(px, py)


# ------------------------------------------------------------------ 옷

func _shirt_color() -> Color:
	var style: int = p.get("top", 0)
	var c := Color(VoxelBody.CLOTH[int(p.get("top_color", 0)) % VoxelBody.CLOTH.size()])
	if style == 4:
		c = Color("#2a2d33")
	elif style == 13:
		var hike := ["#c0392b", "#2e86c1", "#d35400", "#7d3c98", "#16a085", "#c2185b"]
		c = Color(hike[int(p.get("top_color", 0)) % hike.size()])
	if p.get("job", "") == "간호사":
		c = Color("#5f9ea0")
	return c


func _street_top() -> void:
	mask = {}
	var style: int = p.get("top", 0)
	var nurse: bool = p.get("job", "") == "간호사"
	if nurse:
		style = 0
	var c := _shirt_color()
	var pattern: String = {5: "knit", 8: "stripe", 10: "puffer", 13: "yoke"}.get(style, "")
	if weird:
		pattern = "checker"
	var sleeve := b.y_crotch + 2.5
	if style in [0, 11]:
		sleeve = b.elbow_y + 2
	elif style == 6:
		sleeve = b.y_shoulder + 5
	var hem := b.y_hip - 0.5
	var gw := 0.9                      # 옷 두께
	if style == 10:
		gw = 1.6
		hem = b.y_crotch + 0.3
	elif style == 13:
		gw = 1.1
	# 후드는 등 뒤에
	if style == 3 and back:
		_begin(c.darkened(0.08))
		ellipse(Vector2(0, b.y_shoulder + 0.5), Vector2(3.2, 2.6) * b.sc)
	var tops := {}
	if gw == 0.9:
		gw = 0.7
	_begin(c, pattern)
	tops[order] = true
	torso(gw, hem, b.y_shoulder + 2)
	# 소매는 몸통 위에: 어깨가 가슴 앞으로 둥글게 나옴
	for i in 2:
		_begin(c, pattern)
		tops[order] = true
		_soft(armpit_y())
		lo_y = sleeve
		var ash := arm_shape(i, false, gw)
		sweep(ash[0], ash[1], gw)
		lo_y = -1e9
	_folds_top(style, sleeve, hem)
	mask = tops
	_top_extra(style, c, sleeve, hem, gw)
	mask = {}
	if back:
		_begin(c.darkened(0.2), "", true)
		rect(X(0) - 6, Y(b.y_shoulder + 1.2), 12, 1)
		if style == 3:
			_begin(c.darkened(0.08))
			ellipse(Vector2(0, b.y_shoulder + 0.8), Vector2(3.0, 2.0) * b.sc)
		return
	var cx := X(0)
	var ny := Y(b.y_shoulder + 1.0)
	match style:
		0, 1, 5, 6, 8:
			# 둥근 목
			_begin(skin_c, "", true)
			ellipse(Vector2(0, b.y_shoulder + 0.6), Vector2(1.6, 1.0) * b.sc)
			if nurse:
				_begin(skin_c, "", true)
				for i in 8:
					rect(cx - 7 + i, ny + 2 + i, 14 - i * 2, 1)
		2:
			# 셔츠: 깃, 단추
			_begin(c.lightened(0.15), "", true)
			for s in [-1, 1]:
				for i in 6:
					rect(cx + (i if s > 0 else -i - 2), ny + i, 2, 1)
			_begin(c.darkened(0.25), "", true)
			rect(cx, ny + 6, 1, (b.y_shoulder + 1 - b.y_hip) * R - 6)
			for i in range(int(ny + 10), int(Y(b.y_hip)), 9):
				_begin(Color("#eeeeea"), "", true)
				dot(cx - 1, i)
		3:
			# 후드: 목 둘레 + 끈 + 주머니
			_begin(c.darkened(0.12), "", true)
			ellipse(Vector2(0, b.y_shoulder + 0.4), Vector2(2.4, 1.2) * b.sc)
			_begin(Color("#e8e6df"), "", true)
			rect(cx - 4, ny + 4, 1, 12)
			rect(cx + 3, ny + 4, 1, 10)
			_begin(c.darkened(0.15), "", true)
			var py := Y(b.y_waist - 0.5)
			rect(cx - 12, py, 24, 1)
			rect(cx - 12, py, 1, 10)
			rect(cx + 11, py, 1, 10)
		4:
			# 정장: 흰 셔츠, 넥타이, 깃
			var shirt := Color(VoxelBody.W_WHITE) if weird else Color("#e9ecee")
			var tie := Color(VoxelBody.W_BLACK) if weird else Color("#7a2f3a")
			_begin(shirt, "", true)
			for i in 26:
				var hw: float = 6.0 - i * 0.22
				if hw < 1:
					break
				rect(cx - hw, ny + i, hw * 2, 1)
			_begin(tie, "", true)
			rect(cx - 1, ny + 2, 3, 3)
			for i in 20:
				var tw: float = 1.5 + min(i, 14) * 0.12
				rect(cx - tw + 0.5, ny + 5 + i, tw * 2, 1)
			if not weird:
				_begin(c.darkened(0.35), "", true)
				for i in 22:
					dot(cx - 6 + i * 0.25, ny + i)
					dot(cx + 6 - i * 0.25, ny + i)
				_begin(Color("#c9ced3"), "", true)
				dot(cx - 2, Y(b.y_waist + 1))
				dot(cx - 2, Y(b.y_waist - 1))
		7:
			# 작업복: 지퍼, 가슴 주머니
			_begin(skin_c, "", true)
			ellipse(Vector2(0, b.y_shoulder + 0.6), Vector2(1.4, 0.8) * b.sc)
			_begin(Color("#b9bfc4"), "", true)
			rect(cx, ny + 2, 1, (b.y_shoulder + 1 - b.y_hip) * R - 2)
			_begin(c.darkened(0.18), "", true)
			for s in [-1, 1]:
				var px: float = cx + s * 9 - 4
				rect(px, Y(b.y_chest + 1), 8, 1)
				rect(px, Y(b.y_chest + 1), 1, 7)
				rect(px + 7, Y(b.y_chest + 1), 1, 7)
				rect(px, Y(b.y_chest + 1) + 7, 8, 1)


## 새 상의 디자인: 9 가디건 10 패딩 11 카라티 12 맨투맨 13 등산복
func _top_extra(style: int, c: Color, sleeve: float, hem: float, gw: float) -> void:
	if weird or style < 9:
		return
	var cx := X(0)
	var ny := Y(b.y_shoulder + 1.0)
	var hy := Y(hem)
	# 소매 끝 시보리
	if style in [10, 12, 13] and sleeve < b.elbow_y:
		_begin(c.darkened(0.2), "rib", true)
		for i in 2:
			var wr: Vector3 = b.wrist[i]
			var cr := (1.45 * sqrt(b.f_build) * b.sc * 0.6 + gw + 0.5) * R
			rect(X(wr.x) - cr, Y(sleeve) - 4, cr * 2, 4)
	if back:
		if style in [10, 13]:
			_begin(c.darkened(0.15), "", true)
			rect(cx - (neck_r() + 1.2) * R, Y(b.y_shoulder + 2.6), (neck_r() + 1.2) * 2 * R, 5)
		return
	match style:
		9:
			# 가디건: 앞이 트여 안의 티가 보이고, 단추
			var inner := Color("#eeeae2") if c.get_luminance() < 0.6 else Color("#3a4048")
			_begin(inner, "", true)
			for py in range(int(ny), int(hy) - 1):
				var t: float = clamp(float(py - ny) / 26.0, 0.0, 1.0)
				var hw: float = lerp(6.0, 3.0, t)
				rect(cx - hw, py, hw * 2, 1)
			_begin(c.darkened(0.25), "", true)
			for py in range(int(ny) + 2, int(hy) - 1):
				var t2: float = clamp(float(py - ny) / 26.0, 0.0, 1.0)
				dot(cx - lerp(6.0, 3.0, t2) - 1, py)
				dot(cx + lerp(6.0, 3.0, t2), py)
			_begin(Color("#e8dcc0"), "", true)
			for py in range(int(ny) + 10, int(hy) - 3, 8):
				rect(cx + 4, py, 2, 2)
		10:
			# 패딩: 높은 깃, 지퍼
			_begin(c.darkened(0.12))
			rect(cx - (neck_r() + 1.3) * R, Y(b.y_shoulder + 3.2), (neck_r() + 1.3) * 2 * R, (2.4) * R)
			_begin(Color("#c9ced3"), "", true)
			rect(cx, Y(b.y_shoulder + 3.0), 1, hy - Y(b.y_shoulder + 3.0))
			rect(cx - 1, Y(b.y_shoulder + 3.0) + 2, 3, 3)
		11:
			# 카라티: 깃 두 쪽, 단추 두 개
			_begin(skin_c, "", true)
			ellipse(Vector2(0, b.y_shoulder + 0.6), Vector2(1.2, 0.7) * b.sc)
			_begin(c.lightened(0.18), "", true)
			for s in [-1, 1]:
				for i in 6:
					rect(cx + (i if s > 0 else -i - 3), ny + i, 3, 1)
			_begin(c.darkened(0.22), "", true)
			rect(cx, ny + 5, 1, 12)
			_begin(Color("#eeeeea"), "", true)
			dot(cx - 1, ny + 8)
			dot(cx - 1, ny + 13)
		12:
			# 맨투맨: 목 시보리, 가슴 프린트, 밑단 시보리
			_begin(c.darkened(0.15), "rib", true)
			ellipse(Vector2(0, b.y_shoulder + 0.6), Vector2(1.9, 1.2) * b.sc)
			_begin(skin_c, "", true)
			ellipse(Vector2(0, b.y_shoulder + 0.7), Vector2(1.4, 0.8) * b.sc)
			var pc := Color("#f2efe6") if c.get_luminance() < 0.55 else Color("#2a2d33")
			_begin(pc, "", true)
			var py0 := Y(b.y_chest + 0.6)
			rect(cx - 10, py0, 20, 2)
			for k in 5:
				rect(cx - 9 + k * 4, py0 + 4, 3, 2)
			_begin(c.darkened(0.15), "rib", true)
			var tw := (torso_rx(hem + 0.5) + gw + 0.5) * R
			rect(cx - tw, hy - 4, tw * 2, 4)
		13:
			# 등산복: 어깨 배색, 높은 깃, 지퍼, 가슴 지퍼 주머니
			_begin(Color("#2c3440"))
			rect(cx - (neck_r() + 1.0) * R, Y(b.y_shoulder + 2.9), (neck_r() + 1.0) * 2 * R, 2.0 * R)
			_begin(Color("#dfe3e6"), "", true)
			rect(cx, Y(b.y_shoulder + 2.7), 1, hy - Y(b.y_shoulder + 2.7))
			_begin(c.darkened(0.3), "", true)
			rect(cx + 6, Y(b.y_chest - 0.2), 10, 1)
			_begin(Color("#f2efe6"), "", true)
			rect(cx - 13, Y(b.y_chest - 0.6), 5, 2)


func _street_bottom() -> void:
	var style: int = p.get("bottom", 0)
	var fem: bool = p.get("sex", "M") == "F"
	var c := Color(VoxelBody.CLOTH[(int(p.get("bottom_color", 0)) + 3) % VoxelBody.CLOTH.size()])
	var pattern := ""
	if style == 0:
		c = Color("#3e5674")
		pattern = "denim"
	if weird:
		pattern = "checker"
	var low := b.y_ankle + 1.5
	if style == 2:
		low = b.y_knee + 3
	elif style == 3 and fem:
		low = b.y_knee - 1
	elif style == 6 and fem:
		low = b.y_ankle + 3
	if style == 4:
		c = Color(["#5b6066", "#2a2d33", "#3f5a7a", "#6b5a4a"][int(p.get("bottom_color", 0)) % 4])
	if style in [3, 6] and fem and not weird:
		# 치마
		_begin(c)
		var top := b.y_hip - 0.5
		for py in range(int(Y(top)), int(Y(low)) + 1):
			var wy := b.H + M - (py + 0.5) / R
			var t: float = (top - wy) / max(1.0, top - low)
			var rx: float = (torso_rx(max(wy, b.y_crotch)) + 1.2 + t * 1.6) * R
			if wy < b.y_crotch:
				rx = (b.hip_rx + 1.2 + t * 1.6) * R
			_span(py, X(0) - rx, X(0) + rx)
		_begin(c.darkened(0.15), "", true)
		for s in [-2, -1, 1, 2]:
			for i in range(int(Y(b.y_crotch)), int(Y(low))):
				var tt: float = float(i - Y(b.y_crotch)) / max(1.0, Y(low) - Y(b.y_crotch))
				dot(X(0) + s * (5 + tt * 4), i)
		return
	var lg := 1.6 if style == 5 else 0.8
	_begin(c, pattern)
	var pants := {order: true}
	_join("pants", b.y_crotch - 2.0)
	legs(lg, low, b.y_crotch + 3)
	_begin(c, pattern)
	pants[order] = true
	_join_target("pants")
	torso(0.9, b.y_crotch - 1, b.y_hip - 0.5)
	mask = pants
	_folds_bottom(low)
	if not weird:
		if style == 4:
			# 조거: 발목 시보리, 허리 끈
			_begin(c.darkened(0.18), "rib", true)
			for i in 2:
				var an: Vector2 = _v2(b.ankle_pt[i])
				var aw := (1.6 * sqrt(b.f_build) * b.sc * 0.7 + lg + 0.6) * R
				rect(X(an.x) - aw, Y(low) - 4, aw * 2, 5)
			if not back:
				_begin(Color("#eeeeea"), "", true)
				rect(X(0) - 2, Y(b.y_hip - 0.7), 1, 7)
				rect(X(0) + 2, Y(b.y_hip - 0.7), 1, 6)
		elif style == 6:
			# 건빵바지: 허벅지 옆 주머니
			_begin(c.darkened(0.18), "", true)
			for i in 2:
				var s: float = -1.0 if i == 0 else 1.0
				var px := X(s * (b.leg_x + 1.6)) - 5
				var py := Y(b.y_crotch - 2.5)
				rect(px, py, 10, 1)
				rect(px, py, 1, 11)
				rect(px + 9, py, 1, 11)
				rect(px, py + 10, 10, 1)
				rect(px, py + 3, 10, 1)
	# 허리띠 줄, 가랑이 솔기
	_begin(c.darkened(0.3), "", true)
	rect(X(0) - (b.hip_rx + 1.2) * R, Y(b.y_hip - 0.5), (b.hip_rx * 2 + 2.4) * R, 1)
	if not weird:
		rect(X(0), Y(b.y_hip - 0.5), 1, (b.y_hip - b.y_crotch) * R)
		if style == 0 and not back:
			_begin(Color("#c9a25a"), "", true)
			for s in [-1, 1]:
				for i in 6:
					dot(X(s * (b.hip_rx - 1.5)) - s * i, Y(b.y_hip - 1.0) + i * 0.7)
		if style == 1:
			_begin(c.darkened(0.12), "", true)
			for i in 2:
				var s: float = -1 if i == 0 else 1
				var a := Vector2(X(s * b.leg_x), Y(b.y_crotch))
				var e := Vector2(X(b.ankle_pt[i].x), Y(low))
				line(a, e)


func _gown() -> void:
	mask = {}
	var c := Color(VoxelBody.GOWN)
	var sleeve := b.sleeve_y()
	var hem := b.gown_hem_y()
	_begin(c, "dots")
	torso(1.6, b.y_crotch - 1, b.y_shoulder + 2)
	# 아랫단: 다리 둘을 한 번에 덮는 원피스
	for py in range(int(Y(b.y_crotch)), int(Y(hem)) + 1):
		var wy := b.H + M - (py + 0.5) / R
		var t: float = (b.y_crotch - wy) / max(1.0, b.y_crotch - hem)
		var rx: float = (b.hip_rx * 0.95 + 1.6 + t * 0.6) * R
		_span(py, X(0) - rx, X(0) + rx)
	for i in 2:
		_begin(c, "dots")
		_soft(armpit_y())
		lo_y = sleeve
		var ash := arm_shape(i, true, 1.2)
		sweep(ash[0], ash[1], 1.2)
		lo_y = -1e9
	_folds_gown(hem)
	_begin(c.darkened(0.22), "", true)
	rect(X(0) - (b.hip_rx * 0.95 + 2.2) * R, Y(hem) - 1, (b.hip_rx * 1.9 + 4.4) * R, 1)
	if back:
		# 등 여밈과 끈
		_begin(c.darkened(0.2), "", true)
		rect(X(0), Y(b.y_shoulder + 1.5), 1, (b.y_shoulder + 1.5 - hem) * R)
		_begin(Color("#e9eef0"), "", true)
		for yy in [b.y_shoulder - 1, b.y_waist]:
			rect(X(0) - 4, Y(yy), 9, 1)
			dot(X(0) - 4, Y(yy) + 1)
			dot(X(0) + 4, Y(yy) + 1)
		return
	# V넥
	_begin(skin_c, "", true)
	var cx := X(0)
	var ny := Y(b.y_shoulder + 1.5)
	for i in 9:
		rect(cx - 5 + i * 0.55, ny + i, 10 - i * 1.1, 1)
	_begin(c.darkened(0.2), "", true)
	for i in 9:
		dot(cx - 6 + i * 0.6, ny + i)
		dot(cx + 5 - i * 0.6, ny + i)


## 겹쳐 입은 옷 (inner=true: 검사복 속 부분만, false: 삐져나온 부분만)
func _layered(inner: bool) -> void:
	if not p.get("changed", false):
		return
	var items: Array = p["items"]
	var s_y := b.sleeve_y()
	var hem := b.gown_hem_y()
	for i in items.size():
		var it: Dictionary = items[i]
		if it["removed"] or it["kind"] != "layered":
			continue
		var c := Color(it["color"])
		var top: bool = it.get("top", true)
		if top:
			var from := b.y_crotch + 2.5 if it.get("sleeve", "") == "long" else b.elbow_y + 3
			_begin(c)
			if inner:
				torso(0.9, b.y_hip - 1, b.y_shoulder + 2)
				_begin(c)
				arms(0.9, max(from, s_y))
			else:
				if from < s_y:
					lo_y = from
					hi_y = s_y
					for k in 2:
						var ash := arm_shape(k, false, 0.9)
						sweep(ash[0], ash[1], 0.9)
					lo_y = -1e9
					hi_y = 1e9
		else:
			var from2 := b.y_ankle + 1.5 if it.get("leg", "") == "long" else b.y_crotch - 4
			_begin(c)
			if inner:
				torso(0.9, b.y_crotch - 1, b.y_hip + 0.5)
				_begin(c)
				legs(0.9, max(from2, hem), b.y_crotch + 3)
			elif from2 < hem:
				legs(0.9, from2, hem)


# ------------------------------------------------------------------ 물건 (도트 아이콘)

## items_vis: {index: Rect2i (저해상도 칸 사각형)}
func _items(items_vis: Dictionary) -> void:
	var items: Array = p["items"]
	for i in items_vis:
		var it: Dictionary = items[i]
		if it["kind"] != "item":
			continue
		var r: Rect2i = items_vis[i]
		var rr := Rect2(Vector2(r.position) * R, Vector2(r.size + Vector2i.ONE) * R)
		_icon(it, rr)


func _icon(it: Dictionary, r: Rect2) -> void:
	var c := Color(it["color"])
	var dk := c.darkened(0.4)
	var lt := c.lightened(0.35)
	var ctr := r.get_center()
	var shape: String = it["shape"]
	match shape:
		"stud":
			_begin(dk, "", true)
			rect(ctr.x - 2, ctr.y - 2, 4, 4)
			_begin(c, "", true)
			rect(ctr.x - 1, ctr.y - 1, 2, 2)
			_begin(lt, "", true)
			dot(ctr.x - 1, ctr.y - 1)
		"hoop":
			_begin(c, "", true)
			for k in 24:
				var a: float = TAU * k / 24.0
				_px(int(ctr.x + cos(a) * 3.0), int(ctr.y + 1 + sin(a) * 3.5))
			_begin(lt, "", true)
			dot(ctr.x - 2, ctr.y)
		"pin", "clip":
			_begin(dk, "", true)
			rect(ctr.x - 5, ctr.y - 2, 10, 4 if shape == "clip" else 3)
			_begin(c, "", true)
			rect(ctr.x - 4, ctr.y - 1, 8, 2 if shape == "clip" else 1)
			_begin(lt, "", true)
			dot(ctr.x - 4, ctr.y - 1)
		"device", "phone":
			var sz := Vector2(7, 11) if shape == "device" else Vector2(8, 14)
			_begin(dk, "", true)
			rect(ctr.x - sz.x * 0.5, ctr.y - sz.y * 0.5, sz.x, sz.y)
			_begin(c if shape == "device" else Color("#1d2328"), "", true)
			rect(ctr.x - sz.x * 0.5 + 1, ctr.y - sz.y * 0.5 + 1, sz.x - 2, sz.y - 2)
			_begin(Color("#5fe0a0") if shape == "device" else Color("#3a4752"), "", true)
			dot(ctr.x + 1, ctr.y - sz.y * 0.5 + 2)
		"patch", "disc":
			_begin(dk, "", true)
			if shape == "disc":
				for py in range(-4, 5):
					var hw: float = sqrt(max(0.0, 16.0 - py * py))
					_span(int(ctr.y + py), ctr.x - hw, ctr.x + hw)
				_begin(c, "", true)
				for py in range(-3, 4):
					var hw2: float = sqrt(max(0.0, 9.0 - py * py))
					_span(int(ctr.y + py), ctr.x - hw2, ctr.x + hw2)
			else:
				rect(ctr.x - 6, ctr.y - 6, 12, 12)
				_begin(c, "", true)
				rect(ctr.x - 5, ctr.y - 5, 10, 10)
				_begin(lt, "", true)
				rect(ctr.x - 2, ctr.y - 2, 4, 4)
		"tattoo":
			_begin(c, "", true)
			for k in 10:
				var a: float = TAU * k / 10.0
				dot(ctr.x + cos(a) * 5, ctr.y + sin(a) * 6)
			rect(ctr.x - 1, ctr.y - 4, 2, 8)
		"lashes":
			_begin(c, "", true)
			for s in [-1, 1]:
				var ex: float = X(0) + s * face_ex()
				var ey := face_ey()
				rect(ex - 4, ey - 4, 8, 1)
				dot(ex + s * 4, ey - 5)
				dot(ex + s * 2, ey - 5)
		"glasses":
			if back:
				_begin(c, "", true)
				for s in [-1, 1]:
					rect(X(s * (b.head_r.x + 0.4)) - 1, Y(b.eye_y + 1.2), 2, 3)
				return
			_begin(c, "", true)
			var ey := face_ey()
			for s in [-1, 1]:
				var ex: float = X(0) + s * face_ex()
				rect(ex - 7, ey - 6, 15, 1)
				rect(ex - 7, ey + 5, 15, 1)
				rect(ex - 7, ey - 6, 1, 12)
				rect(ex + 7, ey - 6, 1, 12)
				rect(X(0) + s * (b.head_r.x + 0.2) * R - (1 if s < 0 else 0), ey - 4, 2, 1)
			rect(X(0) - 3, ey - 4, 6, 1)
			_begin(Color(1, 1, 1), "", true)
			for s in [-1, 1]:
				dot(X(0) + s * face_ex() - 5, ey - 4)
		"headband":
			_begin(c, "", true)
			var cy := Y(b.y_head + 0.5)
			var rx := (b.head_r.x + 1.4) * R
			var ry := (b.head_r.y + 1.4) * R
			for k in 60:
				var a: float = PI * (1.12 + 0.76 * k / 59.0)
				for t in 3:
					_px(int(X(0) + cos(a) * (rx - t)), int(cy + sin(a) * (ry - t) + 3))
		"band", "watch":
			_begin(dk, "", true)
			rect(r.position.x, ctr.y - 2, r.size.x, 4)
			_begin(c, "", true)
			rect(r.position.x + 1, ctr.y - 1, r.size.x - 2, 2)
			if shape == "watch":
				_begin(dk, "", true)
				rect(ctr.x - 3, ctr.y - 3, 6, 6)
				_begin(Color("#1b2026") if it["id"] == "smartwatch" else Color("#f0f0e8"), "", true)
				rect(ctr.x - 2, ctr.y - 2, 4, 4)
				_begin(lt, "", true)
				dot(ctr.x - 2, ctr.y - 2)
		"ring":
			_begin(c, "", true)
			rect(ctr.x - 2, ctr.y + 2, 4, 2)
			_begin(lt, "", true)
			dot(ctr.x - 2, ctr.y + 2)
		"chain", "pendant":
			_begin(c, "", true)
			var nl := Vector2(X(-1.6 * b.sc), Y(b.y_neck - 0.5))
			var nr := Vector2(X(1.6 * b.sc), Y(b.y_neck - 0.5))
			var lowp := Vector2(X(0), Y(b.y_shoulder - 0.8))
			for k in 30:
				var t: float = k / 29.0
				var q := nl.lerp(lowp, t).lerp(lowp.lerp(nr, t), t)
				if k % 2 == 0 or shape == "pendant":
					_px(int(q.x), int(q.y))
			if not back and shape == "pendant":
				_begin(dk, "", true)
				rect(lowp.x - 2, lowp.y, 5, 6)
				_begin(c, "", true)
				rect(lowp.x - 1, lowp.y + 1, 3, 4)
				_begin(lt, "", true)
				dot(lowp.x - 1, lowp.y + 1)
		_:
			_begin(dk, "", true)
			rect(ctr.x - 3, ctr.y - 3, 6, 6)
			_begin(c, "", true)
			rect(ctr.x - 2, ctr.y - 2, 4, 4)


# ------------------------------------------------------------------ 마무리: 테두리, 그늘, 빛

## 손그림 도트식 마무리:
## - 모양마다 가장자리까지 거리로 입체 명암 4단계 (빛은 왼쪽 위)
## - 그늘은 푸른/보랏빛, 살은 붉은빛으로 색을 기울이고, 단계 경계는 바둑판 디더링
## - 바깥 테두리는 빛 쪽이 옅고 그늘 쪽이 짙게 (셀아웃)
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


func _finish() -> void:
	var src := col.duplicate()
	var hair_set := {}
	var curly: bool = p.get("hair", "") == "curly"
	for o in hair_orders:
		hair_set[o] = true
	# 이음새: 어깨 위 팔·목은 몸통과 한 덩어리로 (테두리 없이, 명암 이어서)
	var sid := part.duplicate()
	var jt := {}
	for o in join_of:
		var jo: Array = join_of[o]
		if join_target.has(jo[0]):
			jt[o] = [join_target[jo[0]], jo[1]]
	if not jt.is_empty():
		for y in h:
			var wy := b.H + M - (y + 0.5) / R
			for x in w:
				var k := y * w + x
				if jt.has(part[k]) and wy >= jt[part[k]][1]:
					sid[k] = jt[part[k]][0]
	var rs := _runs(sid)
	var rp := _runs(part)
	var dl: PackedInt32Array = rs[0]
	var dr: PackedInt32Array = rs[1]
	var du: PackedInt32Array = rs[2]
	var dd: PackedInt32Array = rs[3]
	var cool := Color(0.24, 0.22, 0.46)
	var warm_sh := Color(0.5, 0.2, 0.26)
	var warm_hi := Color(1.0, 0.95, 0.82)
	for y in h:
		for x in w:
			var k := y * w + x
			var me := part[k]
			if me == 0:
				continue
			var c := Color8(src[k * 4], src[k * 4 + 1], src[k * 4 + 2])
			var out := c
			if weird:
				var eo := false
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + o.x
					var ny: int = y + o.y
					if nx < 0 or ny < 0 or nx >= w or ny >= h or part[ny * w + nx] == 0:
						eo = true
				if eo:
					out = Color(VoxelBody.W_BLACK)
				col[k * 4] = out.r8
				col[k * 4 + 1] = out.g8
				col[k * 4 + 2] = out.b8
				continue
			# 테두리
			var empty_lit := false
			var empty_dark := false
			var edge_in := false
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + o.x
				var ny: int = y + o.y
				var nk := -1
				if nx >= 0 and ny >= 0 and nx < w and ny < h:
					nk = ny * w + nx
				if nk < 0 or part[nk] == 0:
					if o.x < 0 or o.y < 0:
						empty_lit = true
					else:
						empty_dark = true
				elif part[nk] < me and sid[nk] != sid[k]:
					edge_in = true
			var is_skin := skin_orders.has(me)
			var shc: Color = warm_sh if is_skin else cool
			# 겨드랑이에서 위로 갈수록 팔 안쪽 선이 옅어지다 어깨에서는 사라짐
			var soft_t := 0.0
			if edge_in and soft_of.has(me):
				var wys := b.H + M - (y + 0.5) / R
				soft_t = clamp((wys - soft_of[me]) / (2.2 * b.sc), 0.0, 1.0)
				if soft_t >= 0.7:
					edge_in = false
			if empty_dark:
				out = c.darkened(0.82).lerp(Color("#120e10"), 0.45)
			elif empty_lit:
				out = c.darkened(0.7).lerp(Color("#1a1418"), 0.3)
			elif edge_in:
				out = c.darkened(lerp(0.55, 0.2, soft_t / 0.7)).lerp(shc, 0.22)
			else:
				# 입체 명암
				var r := float(min(dr[k], 10))
				var vu := _vu(du[k], dd[k])
				var bright := _bright(dl[k], dr[k], du[k], dd[k])
				if jt.has(me):
					# 겨드랑이 아래는 팔 따로, 위로 갈수록 몸통 명암으로 이어짐
					var wy2 := b.H + M - (y + 0.5) / R
					var tj: float = clamp((wy2 - jt[me][1]) / (2.5 * b.sc), 0.0, 1.0)
					bright = lerp(_bright(rp[0][k], rp[1][k], rp[2][k], rp[3][k]), bright, tj)
				var is_hair := hair_set.has(me)
				if me == head_order:
					# 얼굴: 점·얼룩 없이 평평하게, 오른쪽 가장자리만 한 단 그늘
					out = c.darkened(0.1).lerp(shc, 0.08) if bright < 0.28 else c
				elif not is_hair:
					bright += (BAYER[(y % 4) * 4 + (x % 4)] / 16.0 - 0.5) * 0.16
				if me == head_order:
					pass
				elif bright > 0.86:
					out = c.lightened(0.12).lerp(warm_hi, 0.1)
				elif bright > 0.42:
					out = c
				elif bright > 0.16:
					out = c.darkened(0.15).lerp(shc, 0.1)
				else:
					out = c.darkened(0.3).lerp(shc, 0.18)
				if is_hair:
					out = _hair_px(x, y, c, out, bright, shc, curly)
			col[k * 4] = out.r8
			col[k * 4 + 1] = out.g8
			col[k * 4 + 2] = out.b8
	_cast_shadows()


## 머리카락: 정수리에서 흘러내리는 긴 결 + 앞쪽 윤기 띠 (점 무늬 없이)
func _hair_px(x: int, y: int, c: Color, out: Color, bright: float, shc: Color, curly: bool) -> Color:
	var warm_hi := Color(1.0, 0.95, 0.82)
	var style: String = p.get("hair", "short")
	var part_off := 0.0
	if style == "side" and not back:
		part_off = -b.head_r.x * 0.35 * R
	var crown := Vector2(X(0) + part_off, Y(b.y_head + b.head_r.y * (0.8 if not back else 0.55)))
	var d := Vector2(x + 0.5, y + 0.5) - crown
	var rad := d.length()
	if curly:
		# 파마: 가로로 구불구불한 물결 줄
		var wv := fposmod(y + 2.2 * sin(x * 0.55) + (x / 9) * 2, 5.0)
		if wv < 1.0:
			return out.darkened(0.2).lerp(shc, 0.1)
		if wv < 2.0 and bright > 0.4:
			return out.lightened(0.1).lerp(warm_hi, 0.06)
		return out
	var ang := atan2(d.x, max(d.y, 0.0) + 3.0)
	# 결: 정수리에서 퍼지는 가는 선, 다발마다 길이가 달라 끊김이 자연스럽게
	var sv := fposmod(ang * 10.0 / PI + rad * 0.012, 1.0)
	var lane := int(floor(ang * 10.0 / PI + rad * 0.012))
	var start := 4.0 + posmod(lane * 7, 5) * 3.0
	if sv < 0.1 and rad > start:
		out = out.darkened(0.17).lerp(shc, 0.1)
	elif sv > 0.5 and sv < 0.56 and rad > start + 6.0 and bright < 0.5:
		out = out.darkened(0.1)
	# 윤기: 띠 대신 빛 쪽(왼쪽 위) 몇몇 결에만 짧은 밝은 줄
	if d.x < 0 and posmod(lane, 3) == 1 and sv > 0.28 and sv < 0.42 and rad > start + 3.0 and rad < start + 15.0 and bright > 0.35:
		out = c.lightened(0.16).lerp(warm_hi, 0.08)
	return out


func _runs(arr: PackedInt32Array) -> Array:
	var n := w * h
	var dl := PackedInt32Array()
	var dr := PackedInt32Array()
	var du := PackedInt32Array()
	var dd := PackedInt32Array()
	dl.resize(n)
	dr.resize(n)
	du.resize(n)
	dd.resize(n)
	for y in h:
		var run := 0
		for x in w:
			var k := y * w + x
			run = run + 1 if x > 0 and arr[k] == arr[k - 1] else 0
			dl[k] = run
		run = 0
		for x in range(w - 1, -1, -1):
			var k := y * w + x
			run = run + 1 if x < w - 1 and arr[k] == arr[k + 1] else 0
			dr[k] = run
	for x in w:
		var run2 := 0
		for y in h:
			var k := y * w + x
			run2 = run2 + 1 if y > 0 and arr[k] == arr[k - w] else 0
			du[k] = run2
		run2 = 0
		for y in range(h - 1, -1, -1):
			var k := y * w + x
			run2 = run2 + 1 if y < h - 1 and arr[k] == arr[k + w] else 0
			dd[k] = run2
	return [dl, dr, du, dd]


func _vu(du: int, dd: int) -> float:
	var u := float(min(du, 8))
	var d := float(min(dd, 8))
	return (u - d) / (u + d + 1.0)


## 가장자리까지 거리로 정하는 입체 밝기 (왼쪽 위에서 빛)
func _bright(dl: int, dr: int, du: int, dd: int) -> float:
	var l := float(min(dl, 10))
	var r := float(min(dr, 10))
	var hu := (l - r) / (l + r + 1.0)
	var bright := 0.6 - 0.42 * hu - 0.2 * _vu(du, dd)
	if r <= 1.0:
		bright -= 0.12
	return bright


## 앞머리가 이마에, 턱이 목에 드리우는 그림자
func _cast_shadows() -> void:
	if weird or phase != 0:
		return
	var hair_set := {}
	for o in hair_orders:
		hair_set[o] = true
	var sh := Color(0.42, 0.16, 0.22)
	for y in range(1, h):
		for x in w:
			var k := y * w + x
			var me := part[k]
			var amt := 0.0
			if me == head_order and not back:
				for d in range(1, 4):
					if y - d >= 0 and hair_set.has(part[k - d * w]):
						amt = 0.1 if d <= 2 else 0.0
						break
			elif me == neck_order:
				for d in range(1, R + 3):
					if y - d >= 0 and part[k - d * w] == head_order:
						amt = 0.2 if d <= 2 else 0.1
						break
			if amt <= 0.0:
				continue
			var c := Color8(col[k * 4], col[k * 4 + 1], col[k * 4 + 2])
			var out := c.darkened(amt).lerp(sh, amt * 0.5)
			col[k * 4] = out.r8
			col[k * 4 + 1] = out.g8
			col[k * 4 + 2] = out.b8
