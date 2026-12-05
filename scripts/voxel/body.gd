class_name VoxelBody
extends RefCounted
## 환자 정보(성별, 체형, 키, 나이, 머리, 옷)로 3D 복셀 인형을 만듭니다.
## 좌표: x = 환자 왼쪽(+), y = 위, z = 앞(+). 발바닥 가운데가 원점. 1칸 = 3cm.
## 가슴 굴곡은 표현하되 유두는 그리지 않습니다 (확정).

enum Part { NONE, HEAD, NECK, TORSO, ARM_R, ARM_L, HAND_R, HAND_L, LEG_R, LEG_L, FOOT_R, FOOT_L, HAIR, CHEST, EAR }

const SKIN := ["#f6dcc6", "#edc6a3", "#d9a57e", "#b47a55", "#7d5038"]
const HAIR := ["#2b2220", "#4a3226", "#6b4a32", "#a37a4c", "#c9a15b", "#7a2f2a", "#b9b9b9"]
const CLOTH := ["#3f5a7a", "#7a2f3a", "#2f4f46", "#d8d2c4", "#2a2d33", "#c9a25a", "#6b4f7a", "#9fb7c9", "#b65b3c", "#5d6b3f"]
const GOWN := "#a8c7d1"
const GOWN_DOT := "#93b5c1"
## 이상한 캐릭터: 흑백 1비트 (확정). 회색 정장은 흑백 바둑판 디더링으로 표현
const W_WHITE := "#f2f2f2"
const W_BLACK := "#141414"
const UNDERWEAR := ["#eeeeee", "#2a2a2e", "#c7d3e0", "#e3c2cb"]

var p: Dictionary
var W := 37
var D := 25
var H := 76
var OX := 18
var OZ := 12
var grid := PackedByteArray()   # 색 번호 (0 = 빈칸)
var parts := PackedByteArray()
var dist := PackedByteArray()
var near := PackedByteArray()
var colors: Array[Color] = [Color.TRANSPARENT]

var h := 64.0
var sc := 1.0
var y_ankle := 0.0
var y_knee := 0.0
var y_crotch := 0.0
var y_hip := 0.0
var y_waist := 0.0
var y_chest := 0.0
var y_shoulder := 0.0
var y_neck := 0.0
var y_head := 0.0
var head_r := Vector3.ONE
var eye_y := 0
var hip_rx := 5.0
var shoulder_rx := 5.5
var leg_x := 2.5
var elbow_y := 0.0
var wrist := [Vector3.ZERO, Vector3.ZERO]
var elbow := [Vector3.ZERO, Vector3.ZERO]
var shoulder := [Vector3.ZERO, Vector3.ZERO]
var knee_pt := [Vector3.ZERO, Vector3.ZERO]
var ankle_pt := [Vector3.ZERO, Vector3.ZERO]
var belly := 0.0
var face_z := 4
var f_build := 1.0
var build_type := 1     # 0 마름, 1 보통, 2 통통 (성별마다 3종, 확정)
var waist_rx := 4.0
var chest_rx := 5.0
var dz := 2.9
var bsz := 0.0


func _init(patient: Dictionary) -> void:
	p = patient
	_build()


# ------------------------------------------------------------------ 격자

func _i(x: int, y: int, z: int) -> int:
	return (y * D + (z + OZ)) * W + (x + OX)


func inside(x: int, y: int, z: int) -> bool:
	return x >= -OX and x < W - OX and y >= 0 and y < H and z >= -OZ and z < D - OZ


func get_c(x: int, y: int, z: int) -> int:
	if not inside(x, y, z):
		return 0
	return grid[_i(x, y, z)]


func get_part(x: int, y: int, z: int) -> int:
	if not inside(x, y, z):
		return 0
	return parts[_i(x, y, z)]


func _col(hex: String) -> int:
	var c := Color(hex)
	for i in colors.size():
		if colors[i] == c:
			return i
	colors.append(c)
	return colors.size() - 1


func _put(x: int, y: int, z: int, c: int, part: int) -> void:
	if inside(x, y, z):
		var k := _i(x, y, z)
		grid[k] = c
		parts[k] = part


func _ellipsoid(c: Vector3, r: Vector3, col: int, part: int, only_empty := false) -> void:
	for y in range(int(floor(c.y - r.y)), int(ceil(c.y + r.y)) + 1):
		for z in range(int(floor(c.z - r.z)), int(ceil(c.z + r.z)) + 1):
			for x in range(int(floor(c.x - r.x)), int(ceil(c.x + r.x)) + 1):
				var d := Vector3((x - c.x) / r.x, (y + 0.5 - c.y) / r.y, (z - c.z) / r.z)
				if d.length_squared() <= 1.0:
					if only_empty and get_c(x, y, z) != 0:
						continue
					_put(x, y, z, col, part)


func _capsule(a: Vector3, b: Vector3, ra: float, rb: float, col: int, part: int) -> void:
	var lo: Vector3 = Vector3(min(a.x, b.x), min(a.y, b.y), min(a.z, b.z)) - Vector3.ONE * (max(ra, rb) + 1)
	var hi: Vector3 = Vector3(max(a.x, b.x), max(a.y, b.y), max(a.z, b.z)) + Vector3.ONE * (max(ra, rb) + 1)
	var ab := b - a
	var l2 := ab.length_squared()
	for y in range(int(lo.y), int(hi.y) + 1):
		for z in range(int(lo.z), int(hi.z) + 1):
			for x in range(int(lo.x), int(hi.x) + 1):
				var pt := Vector3(x, y + 0.5, z)
				var t: float = clamp((pt - a).dot(ab) / l2, 0.0, 1.0) if l2 > 0 else 0.0
				var r: float = lerp(ra, rb, t)
				if (a + ab * t).distance_to(pt) <= r:
					_put(x, y, z, col, part)


# ------------------------------------------------------------------ 몸 만들기

func _build() -> void:
	grid.resize(W * D * H)
	parts.resize(W * D * H)
	var sex: String = p.get("sex", "M")
	# 성별마다 체형 3종 (확정): 예전 5단계 값도 3종으로 묶어 읽음
	var raw: int = int(p.get("build", 1))
	var build: int = [0, 1, 2, 1, 2][clamp(raw, 0, 4)]
	build_type = build
	var fem := sex == "F"
	h = clamp(round(float(p.get("height", 170)) / 2.65), 54.0, 72.0)
	sc = h / 64.0
	var f: float = [0.86, 1.0, 1.2][build]
	var sf: float = [0.94, 1.0, 1.06][build]
	belly = ([0.0, 0.0, 1.0][build] if fem else [0.0, 0.0, 1.8][build]) * sc
	f_build = f
	var skin := _col(SKIN[int(p.get("skin", 1)) % SKIN.size()])
	if p.get("weird", false):
		skin = _col(W_WHITE)

	# 5등신 (확정: 모바일에서 확대 없이도 얼굴·손·발이 잘 보이게)
	head_r = Vector3(5.3, 6.4, 5.4) * sc
	y_head = h - head_r.y - 0.5
	y_ankle = 0.04 * h
	y_knee = 0.235 * h
	y_crotch = 0.44 * h
	y_hip = 0.50 * h
	y_waist = 0.57 * h
	y_chest = 0.655 * h
	y_shoulder = 0.745 * h
	y_neck = y_head - head_r.y + 0.3
	elbow_y = y_waist + 0.5

	hip_rx = (5.0 + (0.8 if fem else 0.0)) * f * sc
	waist_rx = (4.4 - (0.5 if fem else 0.0)) * f * sc
	chest_rx = (5.0 - (0.3 if fem else 0.0)) * f * sf * sc
	shoulder_rx = (6.6 - (0.9 if fem else 0.0)) * sf * sqrt(f) * sc
	dz = 2.9 * f * sc
	# 몸통
	for y in range(int(y_crotch), int(y_shoulder) + 2):
		var fy := float(y)
		var rx := 0.0
		var rz := dz
		var cz := 0.0
		if fy < y_hip:
			rx = lerp(hip_rx * 0.9, hip_rx, (fy - y_crotch) / max(1.0, y_hip - y_crotch))
		elif fy < y_waist:
			var t := (fy - y_hip) / (y_waist - y_hip)
			rx = lerp(hip_rx, waist_rx, t)
			cz = belly * 0.6 * sin(t * PI * 0.9)
			rz = dz + belly * 0.6 * sin(t * PI * 0.9)
		elif fy < y_chest:
			var t := (fy - y_waist) / (y_chest - y_waist)
			rx = lerp(waist_rx, chest_rx, t)
			cz = belly * 0.5 * (1.0 - t)
			rz = dz + belly * 0.5 * (1.0 - t)
		elif fy < y_shoulder:
			var t := (fy - y_chest) / (y_shoulder - y_chest)
			rx = lerp(chest_rx, shoulder_rx, t)
			rz = lerp(dz, dz * 0.85, t)
		else:
			rx = shoulder_rx * 0.75
			rz = dz * 0.7
		for z in range(-int(rz) - 2, int(rz) + 3):
			for x in range(-int(rx) - 2, int(rx) + 3):
				var e := pow((x) / rx, 2) + pow((z - cz) / rz, 2)
				if e <= 1.0:
					_put(x, y, z, skin, Part.TORSO)
	# 가슴 굴곡: 성별 + 체형별 (확정). 유두 없음. 브래지어는 아예 없음 (확정, 고증)
	bsz = 0.0
	if fem:
		bsz = (1.3 + 0.35 * build) * sc
	elif build == 2:
		bsz = 0.95 * sc
	if bsz > 0:
		for s in [-1, 1]:
			_ellipsoid(Vector3(s * 1.9 * f * sc, y_chest - 0.5, dz * 0.65), Vector3(bsz, bsz * 0.85, bsz * 0.9), skin, Part.CHEST)
	# 다리
	leg_x = hip_rx * 0.48
	var thigh_r := 2.4 * f * sc
	var calf_r := 1.6 * sqrt(f) * sc
	for i in 2:
		var s := -1 if i == 0 else 1
		var top := Vector3(s * leg_x, y_crotch + 1.5, 0)
		knee_pt[i] = Vector3(s * leg_x * 0.88, y_knee, 0.2)
		ankle_pt[i] = Vector3(s * leg_x * 0.82, y_ankle + 0.5, 0)
		var lp := Part.LEG_R if s < 0 else Part.LEG_L
		_capsule(top, knee_pt[i], thigh_r, calf_r * 1.05, skin, lp)
		_capsule(knee_pt[i], ankle_pt[i], calf_r * 1.05, calf_r * 0.72, skin, lp)
		_ellipsoid(Vector3(s * leg_x * 0.82, 1.0, 1.2), Vector3(1.4, 1.3, 2.3) * sc, skin, Part.FOOT_R if s < 0 else Part.FOOT_L)
	# 팔
	var arm_r := 1.45 * sqrt(f) * sc
	for i in 2:
		var s := -1 if i == 0 else 1
		shoulder[i] = Vector3(s * (shoulder_rx + 0.4), y_shoulder - 1.2, -0.2)
		elbow[i] = Vector3(s * (shoulder_rx + 0.8 + 0.4 * f), elbow_y, -0.4)
		wrist[i] = Vector3(s * (shoulder_rx + 1.0 + 0.4 * f), y_crotch + 1.6, 0.4)
		var ap := Part.ARM_R if s < 0 else Part.ARM_L
		_capsule(shoulder[i], elbow[i], arm_r * 1.05, arm_r * 0.9, skin, ap)
		_capsule(elbow[i], wrist[i], arm_r * 0.9, arm_r * 0.7, skin, ap)
		_ellipsoid(wrist[i] + Vector3(0, -2.3 * sc, 0.1), Vector3(1.0, 2.0, 1.3) * sc, skin, Part.HAND_R if s < 0 else Part.HAND_L)
	# 목, 머리, 귀
	_capsule(Vector3(0, y_shoulder - 1, -0.3), Vector3(0, y_neck + 1.5, 0), 1.6 * sqrt(f) * sc, 1.5 * sc, skin, Part.NECK)
	_ellipsoid(Vector3(0, y_head, 0.2), head_r, skin, Part.HEAD)
	eye_y = int(round(y_head - 0.12 * head_r.y))
	for s in [-1, 1]:
		_ellipsoid(Vector3(s * (head_r.x + 0.3), eye_y - 0.5, 0), Vector3(0.9, 1.7, 0.9) * sc, skin, Part.EAR)
	_face(skin)
	_underwear()
	_hair()
	_distance()


func _front_z(x: int, y: int) -> int:
	for z in range(D - OZ - 1, -OZ - 1, -1):
		if get_c(x, y, z) != 0:
			return z
	return 0


func _face(skin: int) -> void:
	var dark := _col("#2a2422")
	var brow := _col(HAIR[int(p.get("hair_color", 1)) % HAIR.size()])
	var skin_c: Color = colors[skin]
	var fem_face: bool = p.get("sex", "M") == "F"
	var mouth := _col(skin_c.darkened(0.32).lerp(Color("#a8524a"), 0.45 if fem_face else 0.2).to_html(false))
	var nose := _col(skin_c.darkened(0.14).to_html(false))
	if p.get("weird", false):
		dark = _col(W_BLACK)
		brow = dark
		mouth = dark
	face_z = _front_z(0, eye_y)
	for s in [-1, 1]:
		var x: int = s * 2
		_put(x, eye_y, _front_z(x, eye_y), dark, Part.HEAD)
		for bx in [s * 2, s * 3]:
			_put(bx, eye_y + 2, _front_z(bx, eye_y + 2), brow, Part.HEAD)
	for mx in (range(-1, 2) if fem_face else range(-1, 1)):
		_put(mx, eye_y - 3, _front_z(mx, eye_y - 3), mouth, Part.HEAD)
	if not p.get("weird", false):
		_put(0, eye_y - 1, _front_z(0, eye_y - 1), nose, Part.HEAD)  # 코 (평면 그림에서는 한 칸 그늘)
	if p.get("sex", "M") == "F" and not p.get("weird", false):
		var blush := _col("#e8a6a0")
		for s in [-1, 1]:
			_put(s * 3, eye_y - 1, _front_z(s * 3, eye_y - 1), blush, Part.HEAD)
	if p.get("weird", false):
		_weird_glasses()
	var beard: int = p.get("beard", 0)
	if beard > 0:
		var bc := _col(HAIR[int(p.get("hair_color", 1)) % HAIR.size()])
		for y in range(eye_y - 5, eye_y - 1):
			for x in range(-3, 4):
				if beard == 1 and y > eye_y - 3:
					continue
				if beard == 2 and abs(x) > 1 and y > eye_y - 4:
					continue
				if beard == 4 and (y != eye_y - 2 or abs(x) > 2):
					continue
				if y == eye_y - 3 and abs(x) <= 1:
					continue
				var fz := _front_z(x, y)
				if get_part(x, y, fz) == Part.HEAD:
					_put(x, y, fz, bc, Part.HEAD)
	if p.get("age_band", 0) >= 3:
		var wr := _col("#c9a58e")
		for s in [-1, 1]:
			_put(s * 3, eye_y, _front_z(s * 3, eye_y), wr, Part.HEAD)


func _underwear() -> void:
	var uc := _col(UNDERWEAR[int(p.get("seed", 0)) % UNDERWEAR.size()])
	for y in range(int(y_crotch) - 1, int(y_hip) + 2):
		for z in range(-OZ, D - OZ):
			for x in range(-OX, W - OX):
				var pt := get_part(x, y, z)
				if pt == Part.TORSO or ((pt == Part.LEG_R or pt == Part.LEG_L) and y >= int(y_crotch) - 1):
					grid[_i(x, y, z)] = uc


func _hair() -> void:
	var style: String = p.get("hair", "short")
	var hc := _col(HAIR[int(p.get("hair_color", 1)) % HAIR.size()])
	if p.get("weird", false):
		hc = _col(W_BLACK)
	if style == "bald":
		for y in range(eye_y - 1, eye_y + 2):
			for z in range(-6, 1):
				for x in range(-6, 7):
					_hair_shell(x, y, z, hc, 1.0)
		return
	var thick := 1.0 if style != "curly" else 1.8
	if style == "buzz":
		thick = 0.7
	var cy := y_head
	for y in range(int(cy - head_r.y - 3), int(cy + head_r.y + 3)):
		for z in range(int(-head_r.z - 4), int(head_r.z + 3)):
			for x in range(int(-head_r.x - 4), int(head_r.x + 5)):
				var front := z > 0
				var lim := eye_y + int(round(head_r.y * 0.42)) if front else eye_y - 2
				if style in ["long", "bob", "ponytail", "bun"] and not front:
					lim = eye_y - 3
				if (style == "long" or style == "bob") and abs(x) >= int(head_r.x) and z > -1:
					lim = eye_y - (4 if style == "long" else 3)
				if y < lim:
					continue
				_hair_shell(x, y, z, hc, thick)
	if style == "long":
		for y in range(int(y_shoulder - 5), int(cy)):
			for z in range(int(-head_r.z - 1), -1):
				for x in range(-3, 4):
					if get_c(x, y, z) == 0 and z <= -int(head_r.z * 0.6):
						_put(x, y, z, hc, Part.HAIR)
	elif style == "ponytail":
		_ellipsoid(Vector3(0, cy + 0.5, -head_r.z - 1.0), Vector3(1.3, 1.3, 1.3), hc, Part.HAIR, true)
		_capsule(Vector3(0, cy - 0.5, -head_r.z - 1.5), Vector3(0, cy - 7, -head_r.z - 1.2), 1.1, 0.7, hc, Part.HAIR)
	elif style == "bun":
		_ellipsoid(Vector3(0, cy + head_r.y * 0.8, -2.2), Vector3(1.8, 1.6, 1.8), hc, Part.HAIR, true)
	elif style == "side":
		_ellipsoid(Vector3(-1.5, cy + head_r.y - 0.2, 1.0), Vector3(2.5, 1.2, 2.5), hc, Part.HAIR, true)


func _hair_shell(x: int, y: int, z: int, hc: int, thick: float) -> void:
	if get_c(x, y, z) != 0:
		return
	var d := Vector3(x / (head_r.x + thick), (y + 0.5 - y_head) / (head_r.y + thick), (z - 0.2) / (head_r.z + thick))
	if d.length_squared() <= 1.0:
		_put(x, y, z, hc, Part.HAIR)


## 몸 바깥 2칸까지의 거리와 가장 가까운 부위 (옷 껍질 만들 때 사용)
func _distance() -> void:
	dist.resize(W * D * H)
	near.resize(W * D * H)
	dist.fill(255)
	var q: Array[int] = []
	for k in grid.size():
		if grid[k] != 0:
			dist[k] = 0
			near[k] = parts[k]
			q.append(k)
	var head := 0
	var plane := W * D
	while head < q.size():
		var k: int = q[head]
		head += 1
		var dk: int = dist[k]
		if dk >= 3:
			continue
		var x := k % W
		var zz := (k / W) % D
		var y := k / plane
		var nb := []
		if x > 0: nb.append(k - 1)
		if x < W - 1: nb.append(k + 1)
		if zz > 0: nb.append(k - W)
		if zz < D - 1: nb.append(k + W)
		if y > 0: nb.append(k - plane)
		if y < H - 1: nb.append(k + plane)
		for n in nb:
			if dist[n] > dk + 1:
				dist[n] = dk + 1
				near[n] = near[k]
				q.append(n)


func _shell(d_want: int, accept: Callable) -> Dictionary:
	var out := {}
	var plane := W * D
	for k in dist.size():
		if dist[k] != d_want:
			continue
		var x := k % W - OX
		var z := (k / W) % D - OZ
		var y := k / plane
		if accept.call(x, y, z, near[k]):
			out[Vector3i(x, y, z)] = true
	return out


# ------------------------------------------------------------------ 겉모습 묶음

func body_cells() -> Dictionary:
	var out := {}
	var plane := W * D
	for k in grid.size():
		var c := grid[k]
		if c == 0:
			continue
		var x := k % W - OX
		var z := (k / W) % D - OZ
		var y := k / plane
		# 속은 빼고 겉만 (보이지 않는 칸 생략)
		if dist_any_empty(x, y, z):
			out[Vector3i(x, y, z)] = colors[c]
	return out


func dist_any_empty(x: int, y: int, z: int) -> bool:
	return get_c(x + 1, y, z) == 0 or get_c(x - 1, y, z) == 0 or get_c(x, y + 1, z) == 0 or get_c(x, y - 1, z) == 0 or get_c(x, y, z + 1) == 0 or get_c(x, y, z - 1) == 0


func _is_arm(pt: int) -> bool:
	return pt == Part.ARM_R or pt == Part.ARM_L


func _is_leg(pt: int) -> bool:
	return pt == Part.LEG_R or pt == Part.LEG_L


func _is_torso(pt: int) -> bool:
	return pt == Part.TORSO or pt == Part.CHEST


## 이상한 캐릭터의 둥근 안경. AI 글라스와 같은 물건이지만 흑백이라 알아보기 어렵게 (확정: 스포 방지)
func _weird_glasses() -> void:
	# 둥근 테 두 개 (렌즈 안은 하얗게 비어 눈이 안 보임), 가운데 다리, 양옆 안경다리
	var k := _col(W_BLACK)
	var wh := _col(W_WHITE)
	for s in [-1, 1]:
		var cx: int = s * 2
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var x: int = cx + dx
				var y: int = eye_y + dy
				var c := wh if (dx == 0 and dy == 0) else k
				if abs(dx) == 1 and abs(dy) == 1:
					c = k
				_put(x, y, _front_z(x, y), c, Part.HEAD)
		var tx: int = s * 4
		_put(tx, eye_y, _front_z(tx, eye_y), k, Part.HEAD)
	_put(0, eye_y, _front_z(0, eye_y), k, Part.HEAD)


## 흑백 1비트 정장: 바둑판 디더링(회색), 앞섶은 흰 셔츠와 검은 넥타이
func _weird_suit(cells: Dictionary, top: bool) -> Dictionary:
	var out := {}
	var wh := Color(W_WHITE)
	var bk := Color(W_BLACK)
	for c in cells:
		var col := wh if posmod(c.x + c.y, 2) == 0 else bk
		if top and c.z > 0 and abs(c.x) <= 1 and c.y >= y_chest - 3:
			col = bk if c.x == 0 else wh
		out[c] = col
	return out


func _paint(cells: Dictionary, hex: String, pattern := "") -> Dictionary:
	var out := {}
	var base := Color(hex)
	for c in cells:
		var col := base
		if pattern == "dots" and (c.x + c.y * 2 + c.z) % 5 == 0:
			col = Color(GOWN_DOT)
		elif pattern == "stripe" and c.y % 3 == 0:
			col = base.darkened(0.12)
		elif pattern == "denim" and (c.x + c.y) % 4 == 0:
			col = base.lightened(0.08)
		out[c] = col
	return out


## 평상복 상의. 스타일 0 반팔 1 긴팔 2 셔츠 3 후드 4 정장 5 니트 6 민소매 7 작업복
func street_top_cells() -> Dictionary:
	var style: int = p.get("top", 0)
	if p.get("job", "") == "간호사":
		style = 0
	var sleeve := 99.0
	match style:
		0, 11:
			sleeve = elbow_y + 2
		6:
			sleeve = y_shoulder + 5
		_:
			sleeve = y_crotch + 2.5
	var hem := y_hip - 0.5
	var col: String = CLOTH[int(p.get("top_color", 0)) % CLOTH.size()]
	if style == 4:
		col = "#2a2d33"
	if p.get("job", "") == "간호사":
		col = "#5f9ea0"
	if p.get("weird", false):
		col = "#4a4a4a"
	var cells := _shell(1, func(x, y, z, pt):
		if _is_torso(pt):
			return y >= hem and y <= y_shoulder + 1
		if _is_arm(pt):
			return y >= sleeve
		if pt == Part.NECK and (style == 3 or style == 2):
			return y <= y_shoulder + 2 and z < 2
		return false)
	if p.get("weird", false):
		return _weird_suit(cells, true)
	return _paint(cells, col, "stripe" if style == 5 else "")


## 평상복 하의. 0 청바지 1 슬랙스 2 반바지 3 치마(여)/면바지
func street_bottom_cells() -> Dictionary:
	var style: int = p.get("bottom", 0)
	var low := y_ankle + 1.5
	var fem: bool = p.get("sex", "M") == "F"
	if style == 2:
		low = y_knee + 3
	elif style == 3 and fem:
		low = y_knee - 1
	elif style == 6 and fem:
		low = y_ankle + 3
	var col: String = CLOTH[(int(p.get("bottom_color", 0)) + 3) % CLOTH.size()]
	if style == 0:
		col = "#3e5674"
	if p.get("weird", false):
		col = "#4a4a4a"
	var cells := _shell(1, func(x, y, z, pt):
		if _is_torso(pt):
			return y >= y_crotch - 1 and y < y_hip - 0.5
		if _is_leg(pt):
			return y >= low
		return false)
	if style in [3, 6] and fem:
		# 치마: 다리 사이도 채움
		for y in range(int(low), int(y_crotch)):
			for x in range(-int(hip_rx) - 1, int(hip_rx) + 2):
				for z in range(-3, 4):
					var k := Vector3i(x, y, z)
					if get_c(x, y, z) == 0 and abs(x) <= hip_rx * (0.8 + 0.25 * (y_crotch - y) / (y_crotch - low)) and abs(z) <= 3:
						if abs(x) >= hip_rx * (0.7 + 0.25 * (y_crotch - y) / (y_crotch - low)) - 0.5 or abs(z) >= 2:
							cells[k] = true
	if p.get("weird", false):
		return _weird_suit(cells, false)
	return _paint(cells, col, "denim" if style == 0 else "")


## 검사복: 2칸 바깥 껍질 (속에 1칸짜리 겹쳐 입은 옷, 패치가 숨음)
func gown_cells() -> Dictionary:
	var sleeve := y_shoulder - 5.5 * sc
	var hem := y_knee - 1
	var cells := _shell(2, func(x, y, z, pt):
		if _is_torso(pt):
			return y >= y_crotch - 1 and y <= y_shoulder + 1
		if _is_arm(pt):
			return y >= sleeve
		if _is_leg(pt):
			return y >= hem
		return false)
	# 다리 사이 막기 (원피스형 가운 아래쪽)
	for y in range(int(hem), int(y_crotch)):
		for x in range(-int(leg_x) - 1, int(leg_x) + 2):
			for z in [-3, 3]:
				if get_c(x, y, z) == 0 and dist[_i(x, y, z)] >= 2:
					cells[Vector3i(x, y, z)] = true
	return _paint(cells, GOWN, "dots")


func sleeve_y() -> float:
	return y_shoulder - 5.5 * sc


func gown_hem_y() -> float:
	return y_knee - 1


## 겹쳐 입은 옷: [안쪽 칸들, 삐져나온 칸들]
func layered_cells(it: Dictionary, skip: Dictionary) -> Array:
	var top: bool = it.get("top", true)
	var long_sleeve: bool = it.get("sleeve", "") == "long"
	var long_leg: bool = it.get("leg", "") == "long"
	var cells := _shell(1, func(x, y, z, pt):
		if top:
			if _is_torso(pt):
				return y >= y_hip - 1 and y <= y_shoulder + 1
			if _is_arm(pt):
				return y >= (y_crotch + 2.5 if long_sleeve else elbow_y + 3)
			return false
		if _is_torso(pt):
			return y >= y_crotch - 1 and y < y_hip + 0.5
		if _is_leg(pt):
			return y >= (y_ankle + 1.5 if long_leg else y_crotch - 4)
		return false)
	var inner := {}
	var outer := {}
	var col := Color(it["color"])
	var s_y := sleeve_y()
	var hem := gown_hem_y()
	for c in cells:
		if skip.has(c):
			continue
		var pt: int = near[_i(c.x, c.y, c.z)]
		var out: bool = (_is_arm(pt) and c.y < s_y) or (_is_leg(pt) and c.y < hem)
		if out:
			outer[c] = col
		else:
			inner[c] = col
	return [inner, outer]


# ------------------------------------------------------------------ 기준점

## 기준점(칸 좌표, 실수)과 바깥 방향
func anchor(name: String) -> Array:
	var r := Vector3.LEFT     # 환자 오른쪽 = -x
	match name:
		"head_top": return [Vector3(0, y_head, 0.5), Vector3.UP]
		"hair_back": return [Vector3(0, y_head - 0.5, 0), Vector3.BACK * -1]
		"hair_side_r": return [Vector3(0, y_head + 1.5, 0.5), Vector3(-1, 0.25, 0).normalized()]
		"hair_side_l": return [Vector3(0, y_head + 1.5, 0.5), Vector3(1, 0.25, 0).normalized()]
		"ear_r": return [Vector3(-head_r.x, eye_y - 1.5, 0), Vector3.LEFT]
		"ear_l": return [Vector3(head_r.x, eye_y - 1.5, 0), Vector3.RIGHT]
		"ear_back_r": return [Vector3(-head_r.x + 0.5, eye_y - 0.5, -1.5), Vector3(-0.6, 0, -1).normalized()]
		"ear_back_l": return [Vector3(head_r.x - 0.5, eye_y - 0.5, -1.5), Vector3(0.6, 0, -1).normalized()]
		"brow": return [Vector3(2, eye_y + 2, 0), Vector3.BACK]
		"nose": return [Vector3(0.5, eye_y - 1, 0), Vector3.BACK]
		"eyes", "face": return [Vector3(0, eye_y, 0), Vector3.BACK]
		"lip": return [Vector3(1, eye_y - 3, 0), Vector3.BACK]
		"neck": return [Vector3(0, y_neck - 0.5, 0), Vector3.BACK]
		"chest": return [Vector3(0, y_chest, 0), Vector3.BACK]
		"belly": return [Vector3(0, y_waist - 1, 0), Vector3.BACK]
		"back_upper": return [Vector3(0, y_chest + 1, 0), Vector3.FORWARD]
		"spine": return [Vector3(0, y_waist, 0), Vector3.FORWARD]
		"arm_upper_r": return [(shoulder[0] + elbow[0]) * 0.5 + Vector3(0, -0.5, 0), Vector3.LEFT]
		"arm_upper_l": return [(shoulder[1] + elbow[1]) * 0.5 + Vector3(0, -0.5, 0), Vector3.RIGHT]
		"forearm_r": return [(elbow[0] + wrist[0]) * 0.5, Vector3(-0.3, 0, 1).normalized()]
		"forearm_l": return [(elbow[1] + wrist[1]) * 0.5, Vector3(0.3, 0, 1).normalized()]
		"wrist_r": return [wrist[0] + Vector3(0, 0.6, 0), Vector3.LEFT]
		"wrist_l": return [wrist[1] + Vector3(0, 0.6, 0), Vector3.RIGHT]
		"hand_r": return [wrist[0] + Vector3(0, -3.0 * sc, 0.3), Vector3(-0.3, 0, 1).normalized()]
		"hand_l": return [wrist[1] + Vector3(0, -3.0 * sc, 0.3), Vector3(0.3, 0, 1).normalized()]
		"hip_r": return [Vector3(-hip_rx * 0.7, y_hip - 2, 0.5), Vector3(-1, 0, 0.4).normalized()]
		"hip_l": return [Vector3(hip_rx * 0.7, y_hip - 2, 0.5), Vector3(1, 0, 0.4).normalized()]
		"ankle_r": return [ankle_pt[0] + Vector3(0, 1.5, 0), Vector3.LEFT]
		"ankle_l": return [ankle_pt[1] + Vector3(0, 1.5, 0), Vector3.RIGHT]
		"thigh": return [Vector3(-leg_x, lerp(y_knee, y_crotch, 0.6), 0), Vector3.BACK]
		"knee": return [knee_pt[1], Vector3.BACK]
		"head": return [Vector3(0, y_head + 1, 0), Vector3.UP]
		"body": return [Vector3(0, y_chest, 0), Vector3.BACK]
	return [Vector3(0, y_chest, 0), r]


## 기준점에서 바깥으로 나가며 첫 빈칸 (min_dist: 몸에서 몇 칸 떨어진 곳까지 나갈지)
func surface(base: Vector3, n: Vector3, min_dist := 1, include_hair := true) -> Vector3i:
	var pt := base
	var last := Vector3i(int(round(base.x)), int(floor(base.y)), int(round(base.z)))
	for i in 40:
		pt += n * 0.5
		var c := Vector3i(int(round(pt.x)), int(floor(pt.y)), int(round(pt.z)))
		if not inside(c.x, c.y, c.z):
			return last
		var filled := get_c(c.x, c.y, c.z) != 0
		if filled and not include_hair and get_part(c.x, c.y, c.z) == Part.HAIR:
			filled = false
		if not filled:
			var dd: int = dist[_i(c.x, c.y, c.z)]
			if not include_hair:
				dd = min_dist
			if dd >= min_dist:
				return c
		last = c
	return last


func ring_at(part_ids: Array, y: int, d := 1) -> Dictionary:
	var out := {}
	for z in range(-OZ, D - OZ):
		for x in range(-OX, W - OX):
			for yy in [y]:
				if not inside(x, yy, z):
					continue
				var k := _i(x, yy, z)
				if dist[k] == d and near[k] in part_ids:
					out[Vector3i(x, yy, z)] = true
	return out


## 물건 하나의 복셀 묶음
func item_cells(it: Dictionary, gown_on: bool) -> Dictionary:
	var a := anchor(it["anchor"])
	var base: Vector3 = a[0]
	var n: Vector3 = a[1]
	var col := Color(it["color"])
	var cells := {}
	var shape: String = it["shape"]
	var under: bool = it["layer"] == "under"
	var md := 1
	var anc: String = it["anchor"]
	if it.get("gown_only", false) or (gown_on and not under and anc.begins_with("hip")):
		md = 3
	var c := surface(base, n, md, not under)
	var t1 := Vector3i(1, 0, 0) if abs(n.x) < 0.7 else Vector3i(0, 0, 1)
	var up := Vector3i(0, 1, 0)
	match shape:
		"stud":
			cells[c] = col
		"hoop":
			cells[c] = col
			cells[c - up] = col
			cells[c - up * 2 + t1] = col
		"pin":
			cells[c] = col
			cells[c + t1] = col
			cells[c - t1] = col
		"clip":
			for dy in 2:
				for dx in range(-1, 2):
					cells[c + up * dy + Vector3i(dx, 0, 0)] = col
		"device":
			for dy in range(-1, 2):
				cells[c + up * dy] = col
				cells[c + up * dy + t1] = col.darkened(0.15)
		"phone":
			for dy in range(-2, 2):
				cells[c + up * dy] = col
				cells[c + up * dy + Vector3i(0, 0, -1)] = col
		"patch":
			for dy in range(-1, 2):
				for dt in range(-1, 2):
					cells[c + up * dy + t1 * dt] = col
		"disc":
			for dy in range(0, 2):
				for dt in range(0, 2):
					cells[c + up * dy + t1 * dt] = col
		"tattoo":
			for dy in range(-2, 2):
				for dt in range(-1, 2):
					if (dy + dt) % 3 != 2:
						cells[c + up * dy + t1 * dt] = col
		"lashes":
			for s in [-1, 1]:
				for dx in [1, 2]:
					var x: int = s * dx
					var fz := _front_z(x, eye_y + 1)
					cells[Vector3i(x, eye_y + 1, fz + 1)] = col
		"glasses":
			var fz := face_z + 1
			for x in range(-4, 5):
				if x != 0:
					cells[Vector3i(x, eye_y + 1, fz)] = col
				if abs(x) != 2 and x != 0:
					cells[Vector3i(x, eye_y - 1, fz)] = col
			for x in [-4, -1, 1, 4]:
				cells[Vector3i(x, eye_y, fz)] = col
			cells[Vector3i(0, eye_y, fz)] = col
			for s in [-1, 1]:
				var sx := int(head_r.x) + 1
				for z in range(-1, fz):
					cells[Vector3i(s * sx, eye_y + 1, z)] = col
		"headband":
			for x in range(-4, 5):
				var top := 0
				for y in range(H - 1, 0, -1):
					if get_c(x, y, 1) != 0:
						top = y
						break
				cells[Vector3i(x, top + 1, 1)] = col
		"band", "watch":
			var arm_parts := []
			if anc.ends_with("_r"):
				arm_parts = [Part.ARM_R, Part.HAND_R, Part.LEG_R, Part.FOOT_R]
			else:
				arm_parts = [Part.ARM_L, Part.HAND_L, Part.LEG_L, Part.FOOT_L]
			var ring := ring_at(arm_parts, int(base.y), 1)
			for k in ring:
				cells[k] = col
			if shape == "watch":
				var face := surface(base, Vector3.BACK, 1)
				cells[face] = col.lightened(0.3)
				cells[face + up] = col
				cells[face + Vector3i(0, 0, 1)] = Color("#1b2026") if it["id"] == "smartwatch" else Color("#f0f0e8")
		"ring":
			var hand_parts := [Part.HAND_R] if anc.ends_with("_r") else [Part.HAND_L]
			var ring := ring_at(hand_parts, int(base.y), 1)
			for k in ring:
				cells[k] = col
			if ring.is_empty():
				cells[c] = col
		"chain", "pendant":
			var ring := ring_at([Part.NECK], int(base.y), 1)
			for k in ring:
				cells[k] = col
			var front := surface(Vector3(0, y_shoulder + 0.5, 0), Vector3.BACK, 1)
			cells[front] = col
			if shape == "pendant":
				cells[front - up] = col
				cells[front - up * 2] = col
				cells[front - up + t1] = col
				cells[front - up - t1] = col
		_:
			cells[c] = col
	return cells


## 파괴 연출의 기점 (칸 좌표)
func blast_point(anchor_name: String) -> Vector3:
	var a := anchor(anchor_name)
	return a[0]
