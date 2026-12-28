extends Control
## 촬영 연출 (2026-12-09 사용자 지시).
## 촬영을 누르면 환자는 그 자리에 그대로 있고, 뒤에 베드가 생긴 다음 MRI 기계가 위에서 내려옵니다.
## 베드 상판이 환자를 싣고 보어 안으로 들어가 검사 부위가 기계 한가운데(보이지 않는 곳)에 오면 멈춥니다.
## 놓친 금속이 있으면 그 부위에 구멍이 나거나 전체가 박살나고, 판 조각이 3D 로 구르며 떨어집니다.
## 일상복 그대로 들어가면 무조건 전체 박살.
## 2026-12-14 사용자: 촬영 중에도 근무 시계가 흐르고, 빨리 감기(Space·화면 꾹 누르기)는 없앰. 대신 연출 전체가 예전의 1.3배 빠르기.

signal finished(judge: Dictionary)

const MACHINE := preload("res://assets/mri/machine.png")
const BED_BASE := preload("res://assets/mri/bed_base.png")
const BED_TOP := preload("res://assets/mri/bed_top.png")

const MACHINE_LEN := 245.0                       # 기계 길이 (cm): 2026-12-10 사용자가 더 길게 그린 그림(1516px)에 맞춤, 1cm = 6.19px 그대로
const MACHINE_PX := Vector2(994.0, 1516.0)
const BORE_C := Vector2(497.0, 1283.0)           # 보어 입구 타원 중심 (기계 그림 px)
const BORE_R := Vector2(300.0, 138.0)
const CENTER_IN := 30.0                          # 검사 부위가 멈추는 곳: 보어 테두리 너머 보이지 않는 안쪽 (cm)
const BED_TOP_W := 56.0
const BED_BASE_W := 70.0
const SPEED := 64.0                              # 베드 속도 (cm/s): 가장 멀리 들어가는 부위가 5초
const MAX_IN_SEC := 5.0
const SCAN_SPEED := 1.3                        # 연출 빠르기 (예전 = 1.0). 근무 시계와는 무관하게 이 연출만 빨라짐
const GRAV := 620.0

var st: Control                                  # character_stage
var active := false
var phase := ""
var judge := {}
var t := 0.0
var ph_t := 0.0
var events: Array = []
var machine: MeshInstance3D
var bed_base: MeshInstance3D
var bed_top: MeshInstance3D
var mats: Array = []
var arc_top := 0.0                               # 보어 위쪽 테두리의 높이 (cm, 월드)
var arc := Vector4.ZERO
var travel := 0.0
var slide := 0.0
var slide_len := 1.0
var cam_from := Vector2.ZERO
var cam_to := Vector2.ZERO
var cam_goal := Vector2.ZERO                     # 사고가 나면 그 부위로 다가감
var view_goal := 0.0
var view_from := 0.0
var view_to := 0.0
var floor_y := 0.0
var frags: Array = []
var frag_root: Node3D
var fmat := {}
var shake := 0.0
var hitstop := 0.0                               # 폭발 순간 화면이 아주 잠깐 멈춤 (손맛, 실제 시간 초)
var alarm := false
var alarm_beat := 0.0
var knock_t := 0.0
var fx: Array = []                               # 2D 효과 (섬광, 연기)
var triggered := false
var k_scale := 1.0
# 딸려 온 장비 (2026-12-20 사용자): 촬영 장면에서는 베드 옆으로 비켜 서 있고, 철제면 자석에 끌려 보어로 날아가 박힘
const MISSILE_SHIVER := 0.32                     # 날아가기 전에 부르르 떠는 시간
const MISSILE_SEC := 0.4                         # 날아가는 시간 (점점 빨라짐)
var prop_from := 0.0                             # 장비가 서 있던 자리 (x, cm)
var prop_side := 0.0                             # 베드 옆으로 비켜 선 자리
var missile_t := -100.0                          # -100 = 안 날아감. 음수면 떠는 중, 0 부터 날아가는 중
var missile_hit := false
var missile_from := Vector3.ZERO
var missile_to := Vector3.ZERO


# ---- 그날 바닥에 남는 잔해 (2026-12-21 사용자: "하루 동안은 부서진 파편이 MRI 실 바닥에 쌓이도록 부탁")
# 사고로 떨어져 나간 조각과 바닥에 튄 액체(피·점액)는 그 환자가 나간 뒤에도 MRI실 바닥에 남아, 다음 촬영 때마다 그대로 보임.
# 근무 화면은 날마다 새로 만들어지므로 다음 날이면 깨끗함 (2026-12-03 사용자: "다음 날 청소되어 깔끔해짐"). 수치는 Claude 판단.
const LIE_AT := 0.2              # 촬영 시작 뒤 이만큼 지나면(베드가 반쯤 나타남) 누운 것으로 봄: 하얀 속을 숨김
const PILE_PER := 90             # 사고 한 번에 남기는 조각 수 (나머지는 치움: 그리는 양을 줄이려고)
const PILE_BATCH := 8            # 남겨 두는 사고 수 (넘으면 가장 오래된 사고의 조각부터 치움)
const PILE_BIN := 14.0           # 쌓인 높이를 재는 칸 너비 (cm)
const PILE_STEP := 1.3           # 조각 하나가 얹힐 때마다 그 칸이 높아지는 만큼 (cm)
const PILE_MAX_H := 40.0
const PILE_X := 150.0            # 화면 밖으로 날아간 조각은 이 안쪽으로 들여놓음 (cm)
const STAIN_KEEP := 0.22         # 바닥에 튄 방울 가운데 얼룩으로 남는 비율 (다 남기면 조각이 안 보일 만큼 바닥을 덮음)
const STAIN_MAX := 260
const FLOOR_DEPTH := 24.0        # 방울이 떨어지는 바닥의 앞뒤 폭 (cm): 한 줄로 떨어지지 않고 조각이 쌓이는 앞쪽 바닥까지 퍼짐
var pile: Array = []             # [[MeshInstance3D, …], …] 사고마다 한 묶음
var heap := {}                   # x 칸 -> 쌓인 높이 (cm)
var stains: Array = []           # 바닥에 남은 얼룩 {"x": cm, "z": 앞으로 나온 정도 cm, "r": cm, "col": Color}
var pile_on := false

## 무사히 끝나는 촬영의 연출 (2026-12-28 다듬기): 기계 표시등 세 개가 차례로 깜빡이고, 찍는 동안 보어 안이 박동에 맞춰 밝아졌다가,
## 끝나면 표시등이 다 켜지고 보어 테두리에 별이 반짝임. 판정·시간과는 무관하고, 사고가 나면 꺼짐 (경보가 대신함).
const LED_PX := [Vector2(456.0, 880.0), Vector2(497.0, 880.0), Vector2(539.0, 880.0)]      # 기계 그림 속 표시등 중심 (px)
const LED_CELL := 4.0                                  # 표시등 도트 한 칸 (기계 그림 px)
const BORE_DARK := Rect2(212.0, 1154.0, 572.0, 140.0)  # 보어 안쪽 어두운 곳 (기계 그림 px)
const BORE_CELL := 8.0                                 # 기계 그림의 도트 한 칸 (px)
const GLOW_COL := Color("#7fe8dc")
static var _led_tex: ImageTexture
static var _led_off_tex: ImageTexture
static var _bore_tex: ImageTexture
var leds: Array = []             # MeshInstance3D 세 개 (기계의 자식)
var bore_glow: MeshInstance3D
var bore_mat: StandardMaterial3D
var glow_k := 0.0                # 보어 안 빛 (0~1)


func setup(stage: Control) -> void:
	st = stage
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)


func reset() -> void:
	if triggered:
		_keep_debris()
	_pile_show(false)
	active = false
	Sfx.loop("mri_scan", false)
	hitstop = 0.0
	phase = ""
	alarm = false
	triggered = false
	missile_t = -100.0
	missile_hit = false
	events.clear()
	fx.clear()
	for n in [machine, bed_base, bed_top, frag_root]:
		if n and is_instance_valid(n):
			n.queue_free()
	for f in frags:
		# 떨어져 나간 조각은 무대에 따로 붙어 있음 (그날의 잔해로 넘긴 조각은 node 가 비어 있음)
		if f["node"] != null and is_instance_valid(f["node"]):
			(f["node"] as Node).queue_free()
	machine = null
	leds.clear()
	bore_glow = null
	bore_mat = null
	glow_k = 0.0
	bed_base = null
	bed_top = null
	frag_root = null
	frags.clear()
	mats.clear()
	fmat.clear()
	if st:
		st.view_override = 0.0
	Engine.time_scale = 1.0
	queue_redraw()


## 사고가 난 촬영을 정리할 때: 떨어져 나간 조각과 바닥에 튄 액체를 그날의 잔해로 넘겨 둠 (다음 촬영부터 바닥에 보임)
func _keep_debris() -> void:
	if st == null or not is_instance_valid(st.world):
		return
	var loose: Array = []
	for f in frags:
		var node = f["node"]
		if is_instance_valid(node) and f["mode"] != "static" and (node as Node).get_parent() == st.world:
			loose.append(f)
	loose.shuffle()
	var batch: Array = []
	for i in loose.size():
		var f: Dictionary = loose[i]
		var node: MeshInstance3D = f["node"]
		f["node"] = null           # 아래 정리에서 지워지지 않게
		if i >= PILE_PER:
			node.queue_free()
			continue
		var x: float = node.position.x
		if absf(x) > PILE_X:
			x = signf(x) * randf_range(PILE_X * 0.5, PILE_X)
		var bin := int(floor(x / PILE_BIN))
		var hgt := float(heap.get(bin, 0.0))
		heap[bin] = minf(PILE_MAX_H, hgt + PILE_STEP)
		node.position = Vector3(x, floor_y + 5.0 + hgt, node.position.z)
		if f["mode"] != "rest":
			# 아직 날아가던 조각은 바닥에 누운 모양으로
			node.quaternion = f["to"] if f.has("to") else Quaternion(Vector3.RIGHT, randf_range(-1.25, 1.25)) * Quaternion(Vector3.FORWARD, randf_range(-PI, PI))
		node.visible = false
		batch.append(node)
	if not batch.is_empty():
		pile.append(batch)
	while pile.size() > PILE_BATCH:
		for n in pile.pop_front():
			if is_instance_valid(n):
				(n as Node).queue_free()
	# 바닥에 튄 액체: 떨어진 자리에 얼룩으로 남음
	for f in fx:
		if f["kind"] != "goo" or randf() >= STAIN_KEEP:
			continue
		var lx: float = _goo_land(f)[0]
		if st.facing == "back":
			lx = -lx
		stains.append({"x": clampf(lx, -PILE_X - 25.0, PILE_X + 25.0), "z": float(f.get("fz", 0.0)), "r": float(f["r"]), "col": f["col"]})
	if stains.size() > STAIN_MAX:
		stains = stains.slice(stains.size() - STAIN_MAX)


## 바닥에 쌓인 그날의 잔해를 보이거나 숨김 (검사실 장면에서만 보임)
func _pile_show(on: bool) -> void:
	if pile_on == on:
		return
	pile_on = on
	for batch in pile:
		for n in batch:
			if is_instance_valid(n):
				(n as Node3D).visible = on


## 그날 쌓인 잔해를 모두 치움 (새 날)
func clear_pile() -> void:
	for batch in pile:
		for n in batch:
			if is_instance_valid(n):
				(n as Node).queue_free()
	pile.clear()
	heap.clear()
	stains.clear()
	pile_on = false


## 남아 있는 조각 수 (점검용)
func pile_count() -> int:
	var n := 0
	for batch in pile:
		n += (batch as Array).size()
	return n


func _sprite(tex: Texture2D, w_cm: float, z: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	var h_cm := w_cm * tex.get_height() / float(tex.get_width())
	q.size = Vector2(w_cm, h_cm)
	mi.mesh = q
	var m := BoardShaders.material(BoardShaders.SPRITE)
	m.set_shader_parameter("tex", tex)
	mi.material_override = m
	mi.position.z = z
	mi.set_meta("h", h_cm)
	mats.append(m)
	return mi


# ------------------------------------------------------------------ 촬영 중 표시등과 보어 안 빛

## 표시등 불빛(그림 속 표시등과 같은 도트 십자 모양)과 보어 안 빛을 기계 그림 위에 얹음. 기계의 자식이라 함께 내려오고 함께 치워짐
func _scan_lights(mpc: float) -> void:
	if _led_tex == null:
		# 8x8 칸: 가운데 6x6 이 그림 속 표시등과 같은 십자 모양. 켜진 것은 밝은 청록에 한 칸 번진 빛, 꺼진 것은 어두운 회청색
		var on_i := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		var off_i := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		for y in 8:
			for x in 8:
				var ix := x - 1
				var iy := y - 1
				var inside := ix >= 0 and ix <= 5 and iy >= 0 and iy <= 5 and not ((ix == 0 or ix == 5) and (iy == 0 or iy == 5))
				var core := ix >= 2 and ix <= 3 and iy >= 2 and iy <= 3
				var corner := (x == 0 or x == 7) and (y == 0 or y == 7)
				if inside:
					on_i.set_pixel(x, y, Color.WHITE if core else Color("#19e6d2"))
					off_i.set_pixel(x, y, Color("#b7c4c6") if core else Color("#5f7f88"))
				elif not corner:
					on_i.set_pixel(x, y, Color(Color("#5ff0e0"), 0.5))
		_led_tex = ImageTexture.create_from_image(on_i)
		_led_off_tex = ImageTexture.create_from_image(off_i)
	if _bore_tex == null:
		# 기계 그림에서 보어 안쪽의 가장 어두운 남색만 골라, 도트 한 칸 단위로 아래쪽(안쪽 바닥)일수록 밝은 세 단 빛을 만듦
		var src := MACHINE.get_image()
		if src.is_compressed():
			src.decompress()
		var cw := int(BORE_DARK.size.x / BORE_CELL)
		var ch := int(ceil(BORE_DARK.size.y / BORE_CELL))
		var bi := Image.create(cw, ch, false, Image.FORMAT_RGBA8)
		for y in ch:
			for x in cw:
				var px := Vector2i(int(BORE_DARK.position.x + (x + 0.5) * BORE_CELL), int(BORE_DARK.position.y + (y + 0.5) * BORE_CELL))
				var c := src.get_pixelv(px.clamp(Vector2i.ZERO, src.get_size() - Vector2i.ONE))
				var dark := c.a > 0.8 and c.r < 0.2 and c.b < 0.4
				var band := [0.35, 0.6, 1.0][clampi(int(float(y) / ch * 3.0), 0, 2)] as float
				bi.set_pixel(x, y, Color(GLOW_COL, band) if dark else Color(0, 0, 0, 0))
		_bore_tex = ImageTexture.create_from_image(bi)
	leds.clear()
	for c in LED_PX:
		var q := _light_quad(_led_off_tex, Vector2(8.0, 8.0) * LED_CELL / mpc, c, mpc, false)
		q.visible = false
		leds.append(q)
	bore_glow = _light_quad(_bore_tex, BORE_DARK.size / mpc, BORE_DARK.get_center(), mpc, true)
	bore_mat = bore_glow.material_override
	bore_glow.visible = false


## 기계 그림의 한 점(px)에 얹는 작은 판
func _light_quad(tex: Texture2D, size_cm: Vector2, at_px: Vector2, mpc: float, add: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size_cm
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mi.material_override = m
	mi.position = Vector3((at_px.x - MACHINE_PX.x * 0.5) / mpc, -(at_px.y - MACHINE_PX.y * 0.5) / mpc, 0.2)
	machine.add_child(mi)
	return mi


func _update_lights(delta: float) -> void:
	if leds.is_empty() or machine == null:
		return
	var on := [false, false, false]
	var want := 0.0
	var show := not triggered and phase in ["in", "scan", "done"]      # 그 밖(내려오는 중·사고·끝)에는 그림 속 표시등 그대로
	if show:
		match phase:
			"in":
				# 베드가 들어가는 동안: 왼쪽부터 하나씩
				on[int(ph_t * 5.0) % 3] = true
			"scan":
				# 찍는 동안: 박동(knock)마다 셋이 함께 켜졌다 꺼지고, 보어 안이 밝아졌다 가라앉음
				var beat := clampf(knock_t / 0.36, 0.0, 1.0)      # 1 = 방금 울림
				on = [beat > 0.45, beat > 0.45, beat > 0.45]
				want = 0.3 + 0.7 * beat * beat
			"done":
				on = [true, true, true]
				want = 0.85
	for i in leds.size():
		var led := leds[i] as MeshInstance3D
		led.visible = show
		(led.material_override as StandardMaterial3D).albedo_texture = _led_tex if on[i] else _led_off_tex
		led.set_meta("on", show and on[i])
	glow_k = want if want > glow_k else maxf(want, glow_k - delta * 3.0)
	bore_glow.visible = glow_k > 0.02
	bore_mat.albedo_color = Color(1, 1, 1, glow_k * 0.5)


## 기계 그림의 한 점(px)이 화면 어디인가 (기계는 환자보다 9cm 뒤에 있어 원근만큼 살짝 안쪽)
func _machine_screen(px: Vector2) -> Vector2:
	var mpc := MACHINE_PX.y / MACHINE_LEN
	var w := Vector2(machine.position.x + (px.x - MACHINE_PX.x * 0.5) / mpc, machine.position.y - (px.y - MACHINE_PX.y * 0.5) / mpc)
	var k: float = st.CAM_DIST / (st.CAM_DIST - machine.position.z)
	return st.size * 0.5 + Vector2(w.x - st.center.x, -(w.y - st.center.y)) * st._px_per_cm() * k


## 촬영 완료: 보어 테두리 둘레에 십자 별 몇 개가 반짝였다 사라짐
func _done_twinkle() -> void:
	if machine == null:
		return
	for i in 5:
		var ang := PI * (0.12 + 0.19 * i) + randf_range(-0.08, 0.08)
		# 보어 테두리(하얀 둥근 턱) 위쪽 반 바퀴를 따라
		var at := BORE_C + Vector2(-cos(ang) * BORE_R.x * 1.12, -sin(ang) * BORE_R.y * 1.45 + 26.0)
		fx.append({"kind": "twinkle", "px": at, "t": -0.04 * i, "life": randf_range(0.4, 0.55), "s": 3.0 if i % 2 == 0 else 4.0})


# ------------------------------------------------------------------ 시작

func run(j: Dictionary) -> void:
	reset()
	judge = j
	active = true
	t = 0.0
	ph_t = 0.0
	phase = "setup"
	slide = 0.0
	var H: float = st.height_cm
	var mpc := MACHINE_PX.y / MACHINE_LEN                  # 기계 그림 px / cm
	arc_top = H + 52.0
	var machine_w := MACHINE_PX.x / mpc
	machine = _sprite(MACHINE, machine_w, -9.0)
	# 그림의 보어 위쪽 테두리가 arc_top 에 오게
	var top_y := arc_top + (BORE_C.y - BORE_R.y) / mpc
	machine.set_meta("rest_y", top_y - MACHINE_LEN * 0.5)
	machine.position = Vector3((MACHINE_PX.x * 0.5 - BORE_C.x) / mpc, top_y - MACHINE_LEN * 0.5 + 420.0, -9.0)
	st.world.add_child(machine)
	_scan_lights(mpc)
	arc = Vector4(0.0, arc_top - BORE_R.y / mpc, BORE_R.x / mpc, BORE_R.y / mpc)
	# 받침: 보어 아래 테두리에 물려 있음
	bed_base = _sprite(BED_BASE, BED_BASE_W, -6.0)
	var base_h: float = bed_base.get_meta("h")
	bed_base.position = Vector3(0, arc_top - 40.0 - base_h * 0.5, -6.0)
	st.world.add_child(bed_base)
	# 이동 상판: 환자와 함께 움직임 (머리맡이 위)
	var top_w: float = max(BED_TOP_W, (H + 18.0) * BED_TOP.get_width() / float(BED_TOP.get_height()))
	bed_top = _sprite(BED_TOP, top_w, -3.0)
	var top_h: float = bed_top.get_meta("h")
	bed_top.position = Vector3(0, H + 9.0 - top_h * 0.5, -3.0)
	st.rig.add_child(bed_top)
	for m in mats:
		m.set_shader_parameter("alpha", 0.0)
	# 검사 부위가 기계 한가운데에 오도록
	# 머리 검사면 머리만 안으로 숨고 나머지는 밖에, 다리 검사면 몸이 다 들어감
	var mid := arc_top + CENTER_IN
	var ex: float = CharLib.anchor_height(st.cs, str(st.p.get("exam_anchor", "belly"))) * H
	travel = max(40.0, mid - ex)
	slide_len = clamp(travel / SPEED, 1.2, MAX_IN_SEC)
	# 카메라: 발끝 아래부터 기계 몸통까지 한눈에
	floor_y = -22.0
	var top_view := arc_top + 184.0
	var bottom_view := floor_y - 30.0
	cam_from = st.center
	view_from = st.view_cm / st.zoom
	cam_to = Vector2(0, (bottom_view + top_view) * 0.5)
	view_to = top_view - bottom_view
	cam_goal = cam_to
	view_goal = view_to
	# 딸려 온 장비는 베드 옆으로 비켜 세움 (베드가 지나갈 길을 막지 않게)
	if st.prop:
		prop_from = st.prop.position.x
		prop_side = maxf(prop_from, top_w * 0.5 + st.prop_size.x * 0.5 + 8.0)
		st.prop.scale = Vector3.ONE
	# 뒤를 보고 있었어도 정면으로 돌아 눕습니다 (2026-12-10 사용자)
	st.yaw_target = round(st.yaw / TAU) * TAU
	st.yaw_vel = 0.0
	st.zoom_target = st.zoom
	st.anchor_on = false
	Sfx.play("door", 0.8)
	_at(0.75, func(): Sfx.play("stamp", 0.6, -2.0))
	# 촬영 소리 (2026-12-13 사용자): 평소에는 원래 소리 그대로, 금속을 놓쳐 사고가 날 촬영에서만 새 MRI 음원
	if (j.get("hits", []) as Array).is_empty():
		_at(0.8, func(): Sfx.play("whine", 0.7, -6.0))
	else:
		_at(0.8, func(): Sfx.play("mri_start"))
	_build_fragments()


## 촬영대에 반듯이 누워 있는 중인가: 베드가 나타난 뒤부터 (뒤를 보고 있었다면 다 돌아누운 뒤부터) 사고 전까지.
## 이 동안은 판의 하얀 속·옆면을 그리지 않음 (character_stage). 부서질 때는 조각마다 두께가 그대로 보임
func lying() -> bool:
	if not active or triggered or st == null:
		return false
	if phase == "setup" and ph_t < LIE_AT:
		return false
	return absf(st.yaw - st.yaw_target) < 0.004


func _at(delay: float, f: Callable) -> void:
	events.append([t + delay, f])
	events.sort_custom(func(a, b): return a[0] < b[0])


func _ease(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)


func _process(delta: float) -> void:
	if not active:
		return
	if st.frozen:
		Engine.time_scale = 1.0
		return
	if hitstop > 0.0:
		hitstop -= delta
		queue_redraw()
		return
	delta *= SCAN_SPEED
	t += delta
	ph_t += delta
	while not events.is_empty() and t >= events[0][0]:
		var ev: Array = events.pop_front()
		(ev[1] as Callable).call()
	if not active:
		# 방금 끝남(_finish → 무대 정리): 아래에서 카메라를 다시 건드리면 다음 환자 화면이 축소된 채 굳음
		return
	match phase:
		"setup":
			# 카메라가 물러나고, 베드가 나타나고, 기계가 위에서 내려옴
			var k: float = clamp(ph_t / 0.55, 0.0, 1.0)
			var e := _ease(k)
			st.center = cam_from.lerp(cam_to, e)
			st.center_target = st.center
			st.view_override = lerp(view_from, view_to, e)
			for m in mats:
				m.set_shader_parameter("alpha", clamp(ph_t / 0.35, 0.0, 1.0))
			if st.prop:
				st.prop.position.x = lerpf(prop_from, prop_side, e)
			var mk: float = clamp((ph_t - 0.25) / 0.5, 0.0, 1.0)
			var me := 1.0 - pow(1.0 - mk, 3.0)
			machine.position.y = float(machine.get_meta("rest_y")) + 420.0 * (1.0 - me)
			if ph_t >= 0.3:
				_pile_show(true)       # 카메라가 물러난 뒤에 바닥의 잔해가 보임
			if mk >= 1.0 and shake < 0.01 and ph_t < 0.8:
				shake = 0.35
			if ph_t >= 0.95:
				_start_slide()
		"in":
			var k2: float = clamp(ph_t / slide_len, 0.0, 1.0)
			slide = travel * _ease(k2)
			st.rig.position = Vector3(0, slide, 0)
			if not triggered and not judge["hits"].is_empty() and _should_trigger(k2):
				_trigger()
			elif k2 >= 1.0:
				_start_scan()
		"scan":
			knock_t -= delta
			if knock_t <= 0:
				knock_t = 0.36
				Sfx.play("knock", 1.0, -4.0)
				shake = max(shake, 0.08)
	_update_frags(delta)
	_update_missile(delta)
	_update_lights(delta)
	if alarm:
		alarm_beat -= delta
		if alarm_beat <= 0:
			alarm_beat = 0.65
			Sfx.play("alarm", 1.0, -6.0)
		for m in mats:
			m.set_shader_parameter("glow", 0.5 + 0.5 * sin(t * 12.0))
	if phase != "setup":
		cam_to = cam_to.lerp(cam_goal, min(1.0, delta * 7.0))
		view_to = lerp(view_to, view_goal, min(1.0, delta * 7.0))
		st.view_override = view_to
	shake = max(0.0, shake - delta * 1.6)
	if not Game.shake_on():
		shake = 0.0          # 설정에서 화면 흔들림을 끔
	if shake > 0.0:
		var off := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 6.0
		st.center = cam_to + off
	elif phase != "setup":
		st.center = cam_to
	for f in fx:
		f["t"] += delta
	fx = fx.filter(func(f): return f["t"] < f["life"])
	queue_redraw()


func _start_slide() -> void:
	phase = "in"
	ph_t = 0.0
	st.view_override = view_to
	st.center = cam_to
	_set_clip(true)


## 보어 위쪽 테두리 너머로 들어간 부분은 보이지 않게
func _set_clip(on: bool) -> void:
	var all := [st.mat_front, st.mat_back]
	for core in [st.core_front, st.core_back]:
		if core:
			all.append(core.get_meta("core_mat"))
			all.append(core.get_meta("wall_mat"))
	all.append(bed_top.material_override)
	all.append_array(st.wing_mat)       # 요정 날개도 보어 안에서는 가려짐
	for k in fmat:
		if str(k).begins_with("s_"):
			all.append(fmat[k])
	for m in all:
		if m:
			m.set_shader_parameter("clip_on", on)
			m.set_shader_parameter("clip_arc", arc)
			m.set_shader_parameter("tunnel_dark", 0.32)


func _should_trigger(k: float) -> bool:
	var h: Dictionary = judge["hits"][0]
	if h["destroy"] == "medical":
		return k >= 1.0
	if h["destroy"] == "missile":
		return k >= 0.18        # 베드가 움직이기 시작하자마자: 철제 장비는 문턱에서부터 끌림
	var y: float = st.height_cm * (0.72 if h["destroy"] in ["whole", "robot", "alien"] else CharLib.anchor_height(st.cs, str(h["anchor"])))
	# 그 부위가 보어 입구에 다다르면 (끝까지 못 미치는 부위는 다 들어간 뒤에)
	return y + slide >= arc_top - 62.0 or k >= 1.0


func _start_scan() -> void:
	phase = "scan"
	ph_t = 0.0
	knock_t = 0.0
	if st.p.get("weird", false):
		_at(0.5, func(): Sfx.play("glitch"))
	_at(1.25, func():
		phase = "done"
		_done_twinkle()
		Sfx.play("beep"))
	_at(1.6, _finish)


func _finish() -> void:
	if not active:
		return
	alarm = false
	Sfx.loop("mri_scan", false)
	Engine.time_scale = 1.0
	phase = "end"
	finished.emit(judge)


# ------------------------------------------------------------------ 사고

func _trigger() -> void:
	triggered = true
	phase = "stopped"
	ph_t = 0.0
	Sfx.loop("mri_scan", true)      # 사고가 나는 동안 기계 박동이 이어짐 (끝나면 _finish 가 끔)
	var hits: Array = judge["hits"]
	_to_fragments()
	var first: Dictionary = hits[0]
	if first["destroy"] == "missile":
		# 장비가 날아가 박히면 그걸로 끝: 다른 놓친 것은 따질 것도 없이 통째로 박살
		_destroy(first)
		_at(0.45, func():
			alarm = true
			alarm_beat = 0.0)
		_at(MISSILE_SHIVER + MISSILE_SEC + 2.7, _finish)
		return
	if not first["destroy"] in ["whole", "medical", "robot", "alien"]:
		# 그 부위가 잘 보이게 다가감
		var lp := _anchor_local(str(first["anchor"]))
		if st.facing == "back":
			lp.x = -lp.x
		cam_goal = Vector2(lp.x * 0.5, lp.y + slide - 6.0)
		view_goal = 200.0
	var n: int = min(hits.size(), 4)
	for i in n:
		var h: Dictionary = hits[i]
		_at(i * 0.38, func(): _destroy(h))
	_at(0.45, func():
		alarm = true
		alarm_beat = 0.0)
	_at(0.38 * n + 2.6, _finish)


func _anchor_local(anchor: String) -> Vector2:
	# 지금 보이는 면 기준 보드 좌표 (cm)
	var v := "front"            # 기계에는 항상 정면(천장을 보고)으로 눕습니다
	var key := anchor
	if not st.cs["landmarks"][v].has(key):
		key = {"head_top": "head", "face": "eyes", "body": "belly", "arm": "arm_upper_r", "hand": "wrist_r"}.get(anchor, "belly")
	var lp: Vector2 = st._px_to_local(v, CharLib.landmark(st.cs, v, key))
	return lp


func _destroy(h: Dictionary) -> void:
	var kind: String = h["destroy"]
	if kind == "missile":
		_missile_start()
		return
	shake = 1.0
	# 손맛: 사고의 세기만큼 화면 전체가 흔들리고(근무 화면이 받음), 큰 폭발은 아주 잠깐 멈췄다 터짐
	st.impact.emit(float({"whole": 1.0, "robot": 1.0, "alien": 1.0, "explode": 0.9, "projectile": 0.55, "burn": 0.35, "medical": 0.3}.get(kind, 0.5)))
	if kind in ["whole", "robot", "alien", "explode"]:
		hitstop = 0.07
		Sfx.play("thud", 1.0, -2.0)
	if kind == "whole":
		_break(Vector2(0, st.height_cm * 0.6), 1.0e6, "blast", 1.0)
		Sfx.play("pixel_break")      # 박살 나는 소리 (2026-12-13 사용자 제공). 낮은 울림은 그대로 얹음
		Sfx.play("boom", 1.0, -7.0)
		Sfx.play("clink", 0.7)
		_flash(Vector2(0, st.height_cm * 0.6), 60.0, Color(1, 1, 1))
		if st.p.get("slime", false):
			_goo(Vector2(0, st.height_cm * 0.55), 150, 1.0, DB.SLIME_COLORS)      # 118번: 통째로 터지면 살구색 점액이 쏟아짐
		if st.p.get("karma", false):
			_blood_burst()
		return
	if kind == "alien":
		# 112번 (2026-12-13 사용자): 사람 거죽을 쓴 채 찍으면 통째로 터지며 조금 밝은 보랏빛 액체가 뿜어져 나옴
		var ac := Vector2(0, st.height_cm * 0.55)
		_break(ac, 1.0e6, "blast", 1.3)
		Sfx.play("pixel_break")
		Sfx.play("boom", 0.85, -5.0)
		Sfx.play("sizzle", 0.6, -6.0)
		_flash(ac, 85.0, Color(DB.ALIEN_COLORS[0]))
		_flash(ac, 38.0, Color(1, 1, 1))
		_goo(ac, 170, 1.0)
		for i in 4:
			_at(0.14 + i * 0.15, func():
				var at := ac + Vector2(randf_range(-22, 22), randf_range(-55, 50))
				Sfx.play("pixel_break", randf_range(1.25, 1.6), -6.0)
				Sfx.play("sizzle", randf_range(0.7, 0.9), -9.0)
				_flash(at, 30.0, Color(DB.ALIEN_COLORS[2]))
				_goo(at, 70, 0.85)
				shake = max(shake, 0.55))
		return
	if kind == "robot":
		# 로봇(103번): 통째로 터지며 나사·톱니가 쏟아짐. 패널티는 없음 (work_screen._on_scan_done)
		var rc := Vector2(0, st.height_cm * 0.55)
		_break(rc, 1.0e6, "blast", 1.5)
		Sfx.play("boom")
		Sfx.play("clink", 0.6)
		_flash(rc, 85.0, Color(1.0, 0.72, 0.3))
		_flash(rc, 40.0, Color(1, 1, 1))
		_smoke(rc, 12)
		st.pop_bits(st._world_to_screen(rc), 16)
		for i in 3:
			_at(0.16 + i * 0.17, func():
				var at := rc + Vector2(randf_range(-28, 28), randf_range(-45, 45))
				Sfx.play("boom", randf_range(1.2, 1.7), -5.0)
				_flash(at, 30.0, Color(1.0, 0.6, 0.25))
				_smoke(at, 4)
				shake = max(shake, 0.6)
				st.pop_bits(st._world_to_screen(at), 9))
		return
	if kind == "medical":
		for k in fmat:
			(fmat[k] as ShaderMaterial).set_shader_parameter("pale", 0.75)
		Sfx.play("buzz")
		shake = 0.4
		return
	var c := _anchor_local(str(h["anchor"]))
	var ks := k_scale
	match kind:
		"projectile":
			_break(c, 12.5 * ks, "magnet", 1.0)
			Sfx.play("clink", 0.8)
			Sfx.play("pixel_break", 1.12, -3.0)
			_flash(c, 16.0 * maxf(ks, 0.5), Color(1, 1, 1))
		"explode":
			_break(c, 17.0 * ks, "blast", 1.5)
			Sfx.play("pixel_break")
			Sfx.play("boom", 1.0, -7.0)
			_flash(c, 34.0 * maxf(ks, 0.5), Color(1.0, 0.82, 0.45))
			_smoke(c, 5)
		"burn":
			_scorch(c, 13.0 * ks)
			Sfx.play("sizzle")
			_flash(c, 14.0 * maxf(ks, 0.5), Color(1.0, 0.6, 0.3))
			_smoke(c, 7)
	if st.p.get("slime", false):
		_goo(c, 54, 0.75, DB.SLIME_COLORS)      # 118번: 다친 자리에서 살구색 점액이 튐


## 120번 업보 (2026-12-21 사용자: "120번은 피 사방으로 터지게끔"): 통째로 터지며 피가 사방으로 뿜어지고, 몸 여기저기서 몇 번 더 터짐.
## 화면에도 튀어 붙음 (근무 화면이 gore 신호를 받아 slime_splat 층에 붉게 뿌림). 양·횟수는 Claude 판단
func _blood_burst() -> void:
	var c := Vector2(0, st.height_cm * 0.55)
	_flash(c, 95.0, Color(DB.KARMA_BLOOD[2]))
	_flash(c, 40.0, Color(1, 1, 1))
	_goo(c, 300, 1.75, DB.KARMA_BLOOD)
	_goo(Vector2(0, st.height_cm * 0.85), 110, 1.3, DB.KARMA_BLOOD)        # 머리(입) 쪽
	Sfx.play("squish", 0.6, 2.0)
	st.gore.emit(1.0)
	for i in 5:
		_at(0.12 + i * 0.14, func():
			var at := c + Vector2(randf_range(-30, 30), randf_range(-70, 70))
			Sfx.play("squish", randf_range(0.5, 0.8), -2.0)
			Sfx.play("pixel_break", randf_range(1.2, 1.5), -7.0)
			_flash(at, 34.0, Color(DB.KARMA_BLOOD[0]))
			_goo(at, 100, 1.35, DB.KARMA_BLOOD)
			shake = max(shake, 0.6)
			st.gore.emit(0.5))


# ------------------------------------------------------------------ 날아가는 장비 (미사일 효과)

func _missile_start() -> void:
	if st.prop == null or not is_instance_valid(st.prop):
		_missile_impact()       # 그림이 없으면 연출 없이 결과만
		return
	missile_t = -MISSILE_SHIVER
	missile_hit = false
	missile_from = st.prop.position
	# 보어 입구 한가운데 조금 아래에 가서 박힘 (환자 조각보다 앞에 보이게 z 를 앞으로)
	missile_to = Vector3(arc.x + 4.0, arc.y - arc.w * 0.55, 8.0)
	shake = max(shake, 0.3)
	Sfx.play("clink", 0.55, -3.0)
	Sfx.play("whine", 1.3, -5.0)


func _update_missile(delta: float) -> void:
	if missile_t <= -99.0 or missile_hit or st.prop == null or not is_instance_valid(st.prop):
		return
	missile_t += delta
	var pr: MeshInstance3D = st.prop
	if missile_t < 0.0:
		# 자석에 끌려 부르르 떨며 기계 쪽으로 기울어짐
		var k0: float = 1.0 + missile_t / MISSILE_SHIVER
		pr.position = missile_from + Vector3(sin(t * 95.0) * 1.6 * k0, 3.0 * k0 * k0, 0.0)
		pr.rotation.z = sin(t * 70.0) * 0.05 * k0 + 0.1 * k0
		return
	var k: float = clampf(missile_t / MISSILE_SEC, 0.0, 1.0)
	var e := k * k * k                        # 갈수록 빨라짐
	pr.position = missile_from.lerp(missile_to, e)
	pr.rotation.z = 0.1 + e * 5.2
	if k >= 1.0:
		missile_hit = true
		pr.rotation.z = 0.85
		_missile_impact()


## 장비가 보어에 박히는 순간: 환자째 통째로 박살
func _missile_impact() -> void:
	missile_hit = true
	shake = 1.0
	hitstop = 0.09
	st.impact.emit(1.0)
	var c := Vector2(0, st.height_cm * 0.6)
	_break(c, 1.0e6, "blast", 1.25)
	Sfx.play("thud", 0.9, -1.0)
	Sfx.play("clink", 0.45, 0.0)
	Sfx.play("pixel_break")
	Sfx.play("boom", 0.9, -5.0)
	# 불꽃은 박힌 자리(보어 입구)에. 효과 좌표는 환자 판 기준이라 베드가 들어간 만큼 빼 줌
	var at := Vector2(missile_to.x, missile_to.y - slide)
	_flash(at, 70.0, Color(1, 1, 1))
	_flash(at, 44.0, Color(1.0, 0.8, 0.4))
	_smoke(at, 9)
	for i in 3:
		_at(0.12 + i * 0.14, func():
			Sfx.play("clink", randf_range(0.6, 0.9), -5.0)
			_flash(at + Vector2(randf_range(-26, 26), randf_range(-18, 18)), 22.0, Color(1.0, 0.85, 0.5))
			shake = max(shake, 0.5))


func _flash(local: Vector2, r_cm: float, col: Color) -> void:
	fx.append({"kind": "flash", "at": local, "r": r_cm, "col": col, "t": 0.0, "life": 0.28})


func _smoke(local: Vector2, n: int) -> void:
	for i in n:
		fx.append({"kind": "smoke", "at": local + Vector2(randf_range(-6, 6), randf_range(-4, 6)), "r": randf_range(5, 10),
			"col": Color(0.25, 0.25, 0.27), "t": -i * 0.08, "life": randf_range(0.9, 1.5), "vx": randf_range(-6, 6)})


## 보랏빛 액체 (112번): 방울이 사방으로 뿜어져 나와 포물선으로 떨어지고, 바닥에 닿으면 납작하게 퍼져 남음
func _goo(local: Vector2, n: int, power: float, colors: Array = DB.ALIEN_COLORS) -> void:
	for i in n:
		var ang := randf_range(-PI, PI)
		var sp := randf_range(60.0, 360.0) * power
		var vel := Vector2(cos(ang) * sp, sin(ang) * sp * 0.75 + randf_range(60.0, 230.0) * power)
		# 대부분은 잔 방울, 열에 둘은 큰 덩어리
		var big := randf() < 0.2
		fx.append({"kind": "goo", "at": local + Vector2(randf_range(-8, 8), randf_range(-14, 14)), "vel": vel * (0.7 if big else 1.0),
			"r": randf_range(6.5, 10.5) if big else randf_range(2.4, 5.6), "col": Color(colors[randi() % colors.size()]),
			"t": -randf_range(0.0, 0.12), "life": randf_range(3.0, 3.8), "fz": randf_range(0.0, FLOOR_DEPTH)})


## 방울이 바닥에 닿는 곳과 때: [x (판 좌표), 닿는 시각]
func _goo_land(f: Dictionary) -> Array:
	var a: Vector2 = f["at"]
	var v: Vector2 = f["vel"]
	var fl: float = floor_y - st.rig.position.y - st.pivot.position.y + 1.0 - float(f.get("fz", 0.0))      # 바닥 (판 좌표)
	# 바닥에 닿는 때: a.y + v.y t - GRAV/2 t² = fl
	var disc: float = v.y * v.y + 2.0 * GRAV * maxf(0.0, a.y - fl)
	var t_hit: float = (v.y + sqrt(disc)) / GRAV
	return [a.x + v.x * t_hit, t_hit]


## 바닥에 납작하게 퍼진 얼룩 한 점 (sp = 화면 자리, r = 화면 px)
func _draw_splat(sp: Vector2, r: float, grow: float, col: Color) -> void:
	var w: float = r * (1.4 + 2.6 * grow)
	var hgt: float = maxf(3.0, r * 0.5)
	draw_rect(Rect2(sp - Vector2(w * 0.5, hgt), Vector2(w, hgt)), col)
	draw_rect(Rect2(sp - Vector2(w * 0.3, hgt * 1.5), Vector2(w * 0.6, hgt * 0.5)), col)


func _draw_goo(f: Dictionary, ppc: float) -> void:
	var tt: float = f["t"]
	var a: Vector2 = f["at"]
	var v: Vector2 = f["vel"]
	var fl: float = floor_y - st.rig.position.y - st.pivot.position.y + 1.0 - float(f.get("fz", 0.0))      # 바닥 (판 좌표)
	var t_hit: float = _goo_land(f)[1]
	var fade: float = 1.0 - smoothstep(0.82, 1.0, tt / float(f["life"]))
	var r: float = float(f["r"]) * ppc
	if tt < t_hit:
		var lp := Vector2(a.x + v.x * tt, a.y + v.y * tt - 0.5 * GRAV * tt * tt)
		if st.facing == "back":
			lp.x = -lp.x
		var sp: Vector2 = st._world_to_screen(lp)
		# 날아가는 방울: 도트 네모 + 꼬리 한 칸
		draw_rect(Rect2(sp - Vector2(r, r) * 0.5, Vector2(r, r)), Color(f["col"], fade))
		var back := Vector2(-v.x, v.y - GRAV * tt).normalized() * r * 0.9
		if st.facing == "back":
			back.x = -back.x
		draw_rect(Rect2(sp + back - Vector2(r, r) * 0.3, Vector2(r, r) * 0.6), Color(f["col"], fade * 0.75))
	else:
		var lx: float = a.x + v.x * t_hit
		if st.facing == "back":
			lx = -lx
		var sp2: Vector2 = st._world_to_screen(Vector2(lx, fl))
		# 사고 장면이 끝나면 그날의 얼룩으로 남으므로(_keep_debris) 바닥에 닿은 뒤에는 흐려지지 않음
		_draw_splat(sp2, r, clampf((tt - t_hit) / 0.12, 0.0, 1.0), Color(f["col"], 1.0))


func _draw() -> void:
	if not active:
		return
	var ppc: float = st._px_per_cm()
	if pile_on:
		# 그날 먼저 난 사고의 얼룩
		var fl: float = floor_y - st.rig.position.y - st.pivot.position.y + 1.0
		for sn in stains:
			_draw_splat(st._world_to_screen(Vector2(float(sn["x"]), fl - float(sn["z"]))), float(sn["r"]) * ppc, 1.0, sn["col"])
	for f in fx:
		var k: float = clamp(f["t"] / f["life"], 0.0, 1.0)
		if f["t"] < 0.0:
			continue
		if f["kind"] == "goo":
			_draw_goo(f, ppc)
			continue
		if f["kind"] == "twinkle":
			if machine:
				var tp := _machine_screen(f["px"]).round()
				var sz: float = f["s"]
				var arm: float = round(1.0 + 3.0 * sin(k * PI)) * sz
				var ta := minf(1.0, sin(k * PI) * 1.8)
				# 기계가 하얘서 흰 별은 안 보임: 청록 십자에 가운데만 하얗게
				var cw := Color(Color("#19c9b8"), ta)
				draw_rect(Rect2(tp - Vector2(arm, sz * 0.5), Vector2(arm * 2.0, sz)), cw)
				draw_rect(Rect2(tp - Vector2(sz * 0.5, arm), Vector2(sz, arm * 2.0)), cw)
				draw_rect(Rect2(tp - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(1, 1, 1, ta))
			continue
		var lp: Vector2 = f["at"]
		if st.facing == "back":
			lp.x = -lp.x
		var sp: Vector2 = st._world_to_screen(lp)
		if f["kind"] == "flash":
			draw_circle(sp, f["r"] * ppc * (0.5 + k), Color(f["col"], 0.85 * (1.0 - k)))
		else:
			sp += Vector2(f["vx"] * k, -42.0 * k) * ppc * 0.4
			# 도트 연기: 네모 덩어리
			var r: float = f["r"] * ppc * (0.5 + 0.7 * k)
			draw_rect(Rect2(sp - Vector2(r, r) * 0.5, Vector2(r, r)).abs(), Color(f["col"], 0.55 * (1.0 - k)))
	if alarm:
		var a := 0.06 + 0.05 * sin(t * 12.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.15, 0.1, a))


# ------------------------------------------------------------------ 판 조각 (3D)

## 판을 조각으로 나눌 금을 미리 그어 둡니다. 맞는 부위 근처는 잘게, 나머지는 크게.
func _build_fragments() -> void:
	frag_root = Node3D.new()
	st.pivot.add_child(frag_root)
	frag_root.visible = false
	var v := "front"            # 기계에는 항상 정면(천장을 보고)으로 눕습니다
	var bb: Array = st.cs["landmarks"][v]["bbox"]
	var a: Vector2 = st._px_to_local(v, Vector2(bb[0], bb[1]))
	var b: Vector2 = st._px_to_local(v, Vector2(bb[2], bb[3]))
	var rect := Rect2(Vector2(min(a.x, b.x), min(a.y, b.y)), (b - a).abs()).grow(1.0)
	var hits: Array = judge["hits"]
	var whole := false
	var focus: Array = []
	for i in min(hits.size(), 4):
		var h: Dictionary = hits[i]
		if h["destroy"] in ["whole", "robot", "alien", "missile"]:
			whole = true
		elif h["destroy"] != "medical":
			focus.append(_anchor_local(str(h["anchor"])))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(st.p.get("seed", 1)) + 77
	var seeds: Array[Vector2] = []
	# 아주 작은 환자(요정, 30cm)는 조각도 작게
	k_scale = 1.0 if st.height_cm >= 80.0 else clampf(st.height_cm / 150.0, 0.2, 1.0)
	var step := (10.0 if whole else 17.0) * k_scale
	var y := rect.position.y + step * 0.5
	var row := 0
	while y < rect.end.y:
		var x := rect.position.x + step * (0.5 if row % 2 == 0 else 1.0)
		while x < rect.end.x:
			seeds.append(Vector2(x, y) + Vector2(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.35, 0.35)) * step)
			x += step
		y += step * 0.9
		row += 1
	for c in focus:
		# 맞는 곳 둘레는 잘게 깨짐
		seeds = seeds.filter(func(s): return (s as Vector2).distance_to(c) > 12.0 * k_scale)
		for i in 16:
			var ang := rng.randf() * TAU
			var rr := sqrt(rng.randf()) * 15.0 * k_scale
			seeds.append(c + Vector2(cos(ang), sin(ang)) * rr)
	var sil: Image = st._silhouette(v, st.outfit())
	_materials()
	for i in seeds.size():
		var poly := _cell(i, seeds, rect)
		if poly.size() < 3:
			continue
		if not _touches(poly, sil, v):
			continue
		var node := _frag_mesh(poly, sil, v)
		frag_root.add_child(node)
		var cen := Vector2.ZERO
		for q in poly:
			cen += q
		cen /= poly.size()
		frags.append({"node": node, "c": cen, "mode": "static", "vel": Vector3.ZERO, "axis": Vector3.UP, "spin": 0.0, "burnt": false, "delay": 0.0})


func _materials() -> void:
	# s_ = 제자리에 남은 조각 (보어 안은 가려짐), d_ = 떨어져 나간 조각
	for pre in ["s_", "d_"]:
		var f := BoardShaders.material(BoardShaders.FACE)
		f.set_shader_parameter("tex", st.tex["front_show"])
		f.set_shader_parameter("mono", 0.0)
		var bk := BoardShaders.material(BoardShaders.FACE)
		bk.set_shader_parameter("tex", st.tex["back_show"])
		bk.set_shader_parameter("mono", 0.0)
		var core := BoardShaders.material(BoardShaders.CORE)
		core.set_shader_parameter("tex", ImageTexture.create_from_image(st._silhouette("front", st.outfit())))
		core.set_shader_parameter("color", Vector3(0.93, 0.94, 0.94))
		var wall := BoardShaders.material(BoardShaders.WALL)
		# 제자리에 남은 조각은 누워 있을 때와 똑같이 하얀 속을 그리지 않음 (윤곽선 밖으로 하얀 점이 다시 돋지 않게).
		# 떨어져 나간 조각(d_)과 깨진 단면(wall)은 두께가 그대로 보임
		core.set_shader_parameter("hide", pre == "s_")
		fmat[pre + "front"] = f
		fmat[pre + "back"] = bk
		fmat[pre + "core"] = core
		fmat[pre + "wall"] = wall
	# 그을린 조각
	for nm in ["front", "back"]:
		var m: ShaderMaterial = (fmat["s_" + nm] as ShaderMaterial).duplicate()
		m.set_shader_parameter("burn", 0.82)
		fmat["s_burn_" + nm] = m


## 보로노이 칸 하나: 큰 네모를 이웃 씨앗과의 수직이등분선으로 잘라 냄
func _cell(i: int, seeds: Array[Vector2], rect: Rect2) -> PackedVector2Array:
	var s := seeds[i]
	var poly := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var order := []
	for j in seeds.size():
		if j != i:
			order.append([s.distance_squared_to(seeds[j]), j])
	order.sort_custom(func(a, b): return a[0] < b[0])
	for k in min(order.size(), 22):
		var o := seeds[order[k][1]]
		var mid := (s + o) * 0.5
		var n := (o - s).normalized()
		var out := PackedVector2Array()
		var cnt := poly.size()
		for q in cnt:
			var a := poly[q]
			var b := poly[(q + 1) % cnt]
			var da := (a - mid).dot(n)
			var db := (b - mid).dot(n)
			if da <= 0.0:
				out.append(a)
			if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
				out.append(a + (b - a) * (da / (da - db)))
		poly = out
		if poly.size() < 3:
			break
	return poly


func _sil_at(sil: Image, v: String, lp: Vector2) -> bool:
	var px: Vector2 = st._local_to_px(v, lp)
	if px.x < 0 or px.y < 0 or px.x >= sil.get_width() or px.y >= sil.get_height():
		return false
	return sil.get_pixel(int(px.x), int(px.y)).a > 0.5


func _touches(poly: PackedVector2Array, sil: Image, v: String) -> bool:
	var cen := Vector2.ZERO
	for q in poly:
		cen += q
	cen /= poly.size()
	if _sil_at(sil, v, cen):
		return true
	for q in poly:
		for f in [0.3, 0.6, 0.9]:
			if _sil_at(sil, v, cen.lerp(q, f)):
				return true
	return false


func _frag_mesh(poly: PackedVector2Array, sil: Image, v: String) -> MeshInstance3D:
	var cen := Vector2.ZERO
	for q in poly:
		cen += q
	cen /= poly.size()
	var h: float = st.THICK * 0.5
	var isz := Vector2(st.img_size)
	var other := "back" if v == "front" else "front"
	var mesh := ArrayMesh.new()
	# 조각의 원점은 자기 중심 (구를 때 중심으로 돎)
	# 0: 지금 보이는 면, 1: 반대 면, 2: 속, 3: 깨진 옆면
	for surf in 3:
		var sf := SurfaceTool.new()
		sf.begin(Mesh.PRIMITIVE_TRIANGLES)
		var zs := [h] if surf == 0 else ([-h] if surf == 1 else [h * 0.55, 0.0, -h * 0.55])
		for z in zs:
			var n := poly.size()
			for i in n:
				var a := poly[i]
				var b := poly[(i + 1) % n]
				var fd := 1.0 if surf != 1 else -1.0
				var tv: String = v if surf != 1 else other
				# 보드 좌표: 뒷면이 보이는 상태라면 보드가 돌아 있으므로 조각의 z 도 그에 맞춤
				var zz: float = z if v == "front" else -z
				var fz: float = fd if v == "front" else -fd
				st.add_tri(sf, Vector3(cen.x - cen.x, 0, zz), Vector3(a.x - cen.x, a.y - cen.y, zz), Vector3(b.x - cen.x, b.y - cen.y, zz),
					_uv(tv, v, cen, isz), _uv(tv, v, a, isz), _uv(tv, v, b, isz), fz)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sf.commit_to_arrays())
	var sw := SurfaceTool.new()
	sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var n2 := poly.size()
	for i in n2:
		var a := poly[i]
		var b := poly[(i + 1) % n2]
		var len := a.distance_to(b)
		var parts: int = max(1, int(ceil(len / 2.0)))
		for k in parts:
			var p0 := a.lerp(b, float(k) / parts)
			var p1 := a.lerp(b, float(k + 1) / parts)
			if not _sil_at(sil, v, (p0 + p1) * 0.5):
				continue
			any = true
			var shade: float = 0.80 + 0.12 * abs((b - a).normalized().x)
			var col := Color(shade, shade + 0.01, shade + 0.015)
			var q := [Vector3(p0.x - cen.x, p0.y - cen.y, h), Vector3(p1.x - cen.x, p1.y - cen.y, h), Vector3(p1.x - cen.x, p1.y - cen.y, -h), Vector3(p0.x - cen.x, p0.y - cen.y, -h)]
			for idx in [0, 1, 2, 0, 2, 3]:
				sw.set_color(col)
				sw.add_vertex(q[idx])
	if any:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sw.commit_to_arrays())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(cen.x, cen.y, 0)
	_apply_mats(mi, "s_", false)
	return mi


## 조각 꼭짓점의 그림 좌표. tv = 그 면에 붙은 그림(앞/뒤), v = 조각을 자를 때 기준이 된 면
func _uv(tv: String, v: String, lp: Vector2, isz: Vector2) -> Vector2:
	var q := lp
	if tv != v:
		# 같은 보드의 반대 면: 보드 좌표는 그대로, 그림만 뒤집혀 붙어 있음
		pass
	return (st._local_to_px(tv, q) as Vector2) / isz


func _apply_mats(mi: MeshInstance3D, pre: String, burnt: bool) -> void:
	var v := "front"            # 기계에는 항상 정면(천장을 보고)으로 눕습니다
	var other := "back" if v == "front" else "front"
	var n := mi.mesh.get_surface_count()
	var bpre := (pre + "burn_") if (burnt and pre == "s_") else pre
	mi.set_surface_override_material(0, fmat[bpre + v])
	mi.set_surface_override_material(1, fmat[bpre + other])
	mi.set_surface_override_material(2, fmat[pre + "core"])
	if n > 3:
		mi.set_surface_override_material(3, fmat[pre + "wall"])


## 통짜 보드를 조각 묶음으로 바꿉니다 (겉보기는 그대로)
func _to_fragments() -> void:
	if frag_root == null:
		return
	frag_root.visible = true
	st.face_front.visible = false
	st.face_back.visible = false
	st.core_front.visible = false
	st.core_back.visible = false
	st.core_front = null
	st.core_back = null
	for w in st.wing:
		if is_instance_valid(w):
			w.visible = false        # 요정 날개는 몸이 부서질 때 함께 사라짐
	_set_clip(true)
	for k in ["s_front", "s_back", "s_burn_front", "s_burn_back"]:
		(fmat[k] as ShaderMaterial).set_shader_parameter("clip_on", true)
		(fmat[k] as ShaderMaterial).set_shader_parameter("clip_arc", arc)
		(fmat[k] as ShaderMaterial).set_shader_parameter("tunnel_dark", 0.32)


## c 둘레 r 안의 조각을 떼어 날립니다. mode: magnet(기계 쪽으로 끌려감) / blast(사방으로)
func _break(c: Vector2, r: float, mode: String, power: float) -> void:
	for f in frags:
		if f["mode"] != "static":
			continue
		var fc: Vector2 = f["c"]
		var d := fc.distance_to(c)
		if d > r:
			continue
		var node: MeshInstance3D = f["node"]
		var gt := node.global_transform
		frag_root.remove_child(node)
		st.world.add_child(node)
		node.global_transform = gt
		_apply_mats(node, "d_", false)
		var out := (fc - c)
		if st.facing == "back":
			out.x = -out.x
		var dirv := out.normalized() if out.length() > 0.5 else Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
		var sp := randf_range(70.0, 190.0) * power
		var vel := Vector3(dirv.x * sp, dirv.y * sp * 0.8, randf_range(20.0, 110.0) * power)
		if mode == "magnet":
			vel.y += randf_range(140.0, 260.0)      # 자석이 낚아챔
		elif r > 1000.0:
			vel = Vector3(dirv.x * sp * 0.8 + randf_range(-40, 40), randf_range(-40.0, 260.0), randf_range(10.0, 120.0))
			f["delay"] = clamp((st.height_cm - fc.y) / st.height_cm, 0.0, 1.0) * 0.22
		f["vel"] = vel
		f["axis"] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-0.6, 0.6)).normalized()
		f["spin"] = randf_range(4.0, 13.0) * (1.0 if randf() < 0.5 else -1.0)
		f["mode"] = "fly"
		f["rest_tilt"] = randf_range(-1.25, 1.25)
		f["rest_face"] = randf() < 0.5


## 화상: 그 둘레가 검게 그을리고 몇 조각이 떨어짐
func _scorch(c: Vector2, r: float) -> void:
	for f in frags:
		if f["mode"] != "static":
			continue
		if (f["c"] as Vector2).distance_to(c) <= r:
			f["burnt"] = true
			_apply_mats(f["node"], "s_", true)
	_break(c, r * 0.45, "blast", 0.5)


func _update_frags(delta: float) -> void:
	for f in frags:
		var mode: String = f["mode"]
		if mode == "static" or mode == "rest":
			continue
		if f["delay"] > 0.0:
			f["delay"] -= delta
			continue
		var node: Node3D = f["node"]
		if not is_instance_valid(node):
			f["mode"] = "rest"
			continue
		var vel: Vector3 = f["vel"]
		if mode == "fly":
			vel.y -= GRAV * delta
			vel.x *= 1.0 - 0.4 * delta
			node.position += vel * delta
			node.position.z = clamp(node.position.z, 4.0, 90.0)
			node.rotate(f["axis"], f["spin"] * delta)
			if node.position.y < floor_y + 5.0 and vel.y < 0.0:
				node.position.y = floor_y + 5.0
				if abs(vel.y) > 90.0:
					vel.y = -vel.y * 0.3
					vel.x *= 0.6
					f["spin"] *= 0.55
					Sfx.play("clink", randf_range(0.7, 1.3), -14.0)
				else:
					f["mode"] = "settle"
					f["st"] = 0.0
					f["from"] = node.quaternion
					# 바닥에 쌓인 모양: 앞·뒤·옆이 저마다 보이게 기울어 눕음
					var q := Quaternion(Vector3.UP, 0.0 if f["rest_face"] else PI) * Quaternion(Vector3.RIGHT, f["rest_tilt"]) * Quaternion(Vector3.FORWARD, randf_range(-PI, PI))
					f["to"] = q
			f["vel"] = vel
		elif mode == "settle":
			f["st"] += delta / 0.22
			var k: float = min(1.0, f["st"])
			node.quaternion = (f["from"] as Quaternion).slerp(f["to"], k)
			if k >= 1.0:
				f["mode"] = "rest"
