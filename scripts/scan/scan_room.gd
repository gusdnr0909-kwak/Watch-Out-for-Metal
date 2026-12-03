extends Control
## 검사실. 테이블이 보어로 들어가고, 놓친 위험이 있으면 그 부위부터 박살납니다.
## 기본 속도 1.15배, 스페이스바를 누르고 있으면 더 빨라집니다 (확정).
## 검사실에 있는 동안 근무 시계는 멈춥니다 (확정, 시계는 근무 화면이 멈춤).

signal finished(result: Dictionary)

const SHRINK := 3
const BORE_Y := 1.05
const BORE_R := 0.38
const TABLE_TOP := 0.92
const BASE_SPEED := 1.15
const FAST_SPEED := 3.45
const DEBRIS_CAP := 500
const WOUND := ["#7a1f1f", "#8f2a26", "#a8322a", "#5e1717"]

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var table: Node3D
var patient: Node3D
var patient_mi: MeshInstance3D
var debris: Node3D
var alarm_light: OmniLight3D
var flash_light: OmniLight3D
var ring_mat: StandardMaterial3D
var caption: RichTextLabel
var hint: Label
var fade: ColorRect

var p := {}
var body: VoxelBody
var cells := {}
var judge := {}
var t := 0.0
var phase := ""
var table_z := 2.0
var slide_from := 2.0
var slide_to := 0.0
var slide_t := 0.0
var slide_len := 1.0
var frags: Array = []
var shake := 0.0
var events: Array = []
var alarm := false
var alarm_beat := 0.0
var running := false
var triggered := false
var knock_t := 0.0
var cam_base := Vector3(3.5, 2.35, 4.4)
var cam_look := Vector3(-0.35, 0.85, 0.55)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.stretch_shrink = SHRINK
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(svc)
	add_child(svc)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	svc.add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	_build_room()
	# 자막 띠 (스토리와 같은 레터박스 느낌)
	var bar := ColorRect.new()
	bar.color = Color(0.06, 0.08, 0.1, 0.86)
	bar.anchor_left = 0
	bar.anchor_right = 1
	bar.anchor_top = 1
	bar.anchor_bottom = 1
	bar.offset_top = -92
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	caption = RichTextLabel.new()
	caption.bbcode_enabled = true
	caption.fit_content = true
	caption.scroll_active = false
	caption.position = Vector2(40, 14)
	caption.size = Vector2(1200, 70)
	caption.add_theme_font_override("normal_font", UI.font())
	caption.add_theme_font_override("bold_font", UI.bold())
	caption.add_theme_font_size_override("normal_font_size", 22)
	caption.add_theme_font_size_override("bold_font_size", 22)
	caption.add_theme_color_override("default_color", UI.PAPER)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(caption)
	hint = UI.label(self, "검사실   ·   Space 꾹: 빨리 감기", 15, UI.PAPER, UI.small())
	hint.position = Vector2(20, 14)
	var hint_bg := UI.box(Color(0.06, 0.08, 0.1, 0.7), Color(0, 0, 0, 0), 0)
	hint.add_theme_stylebox_override("normal", hint_bg)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	UI.full(fade)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)


# ------------------------------------------------------------------ 방 만들기

func _mat(hex: String, emit := 0.0, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = rough
	if emit > 0:
		m.emission_enabled = true
		m.emission = Color(hex)
		m.emission_energy_multiplier = emit
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, hex: String, emit := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(hex, emit)
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_room() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#8e9a9e")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#e6eef0")
	e.ambient_light_energy = 0.16
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 1.6
	env.environment = e
	world.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-55, 25, 0)
	key.light_energy = 0.32
	key.shadow_enabled = true
	world.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(1.5, 2.9, 2.0)
	fill.omni_range = 7.0
	fill.light_energy = 0.12
	fill.light_color = Color("#eaf6f8")
	world.add_child(fill)
	alarm_light = OmniLight3D.new()
	alarm_light.position = Vector3(0.4, 2.7, 1.2)
	alarm_light.omni_range = 9.0
	alarm_light.light_color = Color("#ff3b2f")
	alarm_light.light_energy = 0.0
	world.add_child(alarm_light)
	flash_light = OmniLight3D.new()
	flash_light.omni_range = 4.0
	flash_light.light_color = Color("#ffd27a")
	flash_light.light_energy = 0.0
	world.add_child(flash_light)

	# 바닥: 창백한 타일 + 위험 구역(Zone IV) 노란 선
	_box(world, Vector3(9, 0.1, 9), Vector3(0, -0.05, 0.4), "#b7c1c3")
	for i in range(-7, 8):
		_box(world, Vector3(9, 0.004, 0.012), Vector3(0, 0.002, 0.4 + i * 0.6), "#9fabae")
		_box(world, Vector3(0.012, 0.004, 9), Vector3(i * 0.6, 0.002, 0.4), "#9fabae")
	for side in [-1, 1]:
		_box(world, Vector3(0.06, 0.006, 4.6), Vector3(side * 1.75, 0.004, 0.9), "#c9a23e")
	_box(world, Vector3(3.56, 0.006, 0.06), Vector3(0, 0.004, -1.4), "#c9a23e")
	_box(world, Vector3(3.56, 0.006, 0.06), Vector3(0, 0.004, 3.2), "#c9a23e")
	# 벽
	_box(world, Vector3(9, 3.4, 0.1), Vector3(0, 1.7, -2.4), "#aebbbf")
	_box(world, Vector3(0.1, 3.4, 9), Vector3(-3.3, 1.7, 0.4), "#a5b3b7")
	_box(world, Vector3(9, 0.12, 0.12), Vector3(0, 0.06, -2.33), "#9aa8ad")
	_box(world, Vector3(0.12, 0.12, 9), Vector3(-3.23, 0.06, 0.4), "#9aa8ad")
	# 조정실 창 (어두운 유리 + 철망 무늬)
	_box(world, Vector3(0.06, 1.0, 2.2), Vector3(-3.24, 1.55, 0.9), "#9aa3ad")
	_box(world, Vector3(0.07, 0.86, 2.06), Vector3(-3.22, 1.55, 0.9), "#2d434c")
	for i in 7:
		_box(world, Vector3(0.075, 0.86, 0.01), Vector3(-3.21, 1.55, -0.1 + i * 0.33), "#3c5761")
	_box(world, Vector3(0.075, 0.2, 0.5), Vector3(-3.21, 1.25, 1.3), "#5fa8a0", 0.6)   # 모니터 빛
	# 구리 차폐문
	_box(world, Vector3(1.3, 2.3, 0.08), Vector3(2.0, 1.15, -2.33), "#9a5f2a")
	_box(world, Vector3(1.1, 2.15, 0.09), Vector3(2.0, 1.08, -2.32), "#b5763f")
	_box(world, Vector3(0.06, 0.4, 0.06), Vector3(1.6, 1.1, -2.26), "#6b4a32")
	_box(world, Vector3(0.6, 0.18, 0.02), Vector3(2.0, 2.0, -2.27), "#d9463b")       # 경고판
	_box(world, Vector3(0.5, 0.06, 0.025), Vector3(2.0, 2.0, -2.26), "#f4f7f7")

	# 자석 본체 (CSG): 둥근 하우징 - 보어
	var magnet := CSGCombiner3D.new()
	world.add_child(magnet)
	var shell := CSGCylinder3D.new()
	shell.radius = 1.08
	shell.height = 1.7
	shell.sides = 28
	shell.rotation_degrees = Vector3(90, 0, 0)
	shell.position = Vector3(0, BORE_Y, 0)
	shell.material = _mat("#c9d1d3", 0.0, 0.5)
	magnet.add_child(shell)
	var base := CSGBox3D.new()
	base.size = Vector3(2.0, 0.5, 1.6)
	base.position = Vector3(0, 0.25, 0)
	base.material = _mat("#b4bec1")
	magnet.add_child(base)
	var cover := CSGCylinder3D.new()
	cover.radius = 0.98
	cover.height = 0.16
	cover.sides = 28
	cover.rotation_degrees = Vector3(90, 0, 0)
	cover.position = Vector3(0, BORE_Y, 0.9)
	cover.material = _mat("#d3dadc", 0.0, 0.45)
	magnet.add_child(cover)
	var bore := CSGCylinder3D.new()
	bore.operation = CSGShape3D.OPERATION_SUBTRACTION
	bore.radius = BORE_R
	bore.height = 3.0
	bore.sides = 24
	bore.rotation_degrees = Vector3(90, 0, 0)
	bore.position = Vector3(0, BORE_Y, 0)
	bore.material = _mat("#c9d3d7")
	magnet.add_child(bore)
	# 보어 입구 청록 링 (빛)
	var ring := CSGTorus3D.new()
	ring.inner_radius = BORE_R + 0.02
	ring.outer_radius = BORE_R + 0.07
	ring.sides = 24
	ring.ring_sides = 6
	ring.rotation_degrees = Vector3(90, 0, 0)
	ring.position = Vector3(0, BORE_Y, 0.985)
	ring_mat = _mat("#3fd0c0", 1.4)
	ring.material = ring_mat
	world.add_child(ring)
	# 앞판 패널과 표시등
	_box(world, Vector3(0.34, 0.12, 0.03), Vector3(0.55, BORE_Y + 0.62, 0.985), "#2d434c")
	_box(world, Vector3(0.05, 0.05, 0.035), Vector3(0.45, BORE_Y + 0.62, 0.99), "#5fd16a", 0.8)
	_box(world, Vector3(0.18, 0.04, 0.035), Vector3(0.6, BORE_Y + 0.62, 0.99), "#5fa8a0", 0.5)
	_box(world, Vector3(1.2, 0.04, 0.02), Vector3(0, 0.62, 0.985), "#5fa8a0")
	# 테이블 받침
	_box(world, Vector3(0.62, 0.7, 1.7), Vector3(0, 0.35, 2.05), "#bfc8ca")
	_box(world, Vector3(0.66, 0.06, 1.74), Vector3(0, 0.03, 2.05), "#9aa8ad")
	_box(world, Vector3(0.56, 0.12, 1.74), Vector3(0, 0.76, 2.05), "#cfd8da")
	# 움직이는 상판 (환자가 눕는 곳)
	table = Node3D.new()
	world.add_child(table)
	_box(table, Vector3(0.54, 0.06, 2.3), Vector3(0, TABLE_TOP - 0.06, 0), "#cdd5d7")
	_box(table, Vector3(0.5, 0.04, 2.24), Vector3(0, TABLE_TOP - 0.01, 0), "#3f5a7a")
	# 머리 코일 받침
	_box(table, Vector3(0.36, 0.08, 0.3), Vector3(0, TABLE_TOP + 0.02, -1.0), "#cfd8da")
	debris = Node3D.new()
	world.add_child(debris)
	cam = Camera3D.new()
	cam.fov = 38
	cam.current = true
	world.add_child(cam)
	cam.position = cam_base
	cam.look_at(cam_look, Vector3.UP)
	_set_table(2.0)


func _set_table(z: float) -> void:
	table_z = z
	table.position = Vector3(0, 0, z)


## 하루가 시작될 때 잔해를 치웁니다. 파괴된 검사실은 다음 날이면 청소가 끝나 깔끔해짐 (확정)
func clear_debris() -> void:
	for c in debris.get_children():
		c.queue_free()
	frags.clear()


# ------------------------------------------------------------------ 실행

func run(patient_data: Dictionary) -> void:
	p = patient_data
	judge = PatientGen.judge_scan(p)
	visible = true
	running = true
	triggered = false
	alarm = false
	alarm_light.light_energy = 0.0
	flash_light.light_energy = 0.0
	t = 0.0
	events.clear()
	caption.text = ""
	_build_patient()
	_set_table(2.0)
	var ex: Array = body.anchor(p.get("exam_anchor", "body"))
	var ey: float = (ex[0] as Vector3).y
	slide_from = 2.0
	slide_to = clamp(ey * VoxelMesh.S - 1.0, -0.75, 1.05)
	slide_len = max(1.2, abs(slide_from - slide_to) / 0.55)
	slide_t = 0.0
	phase = "in"
	ring_mat.emission = Color("#3fd0c0")
	Engine.time_scale = BASE_SPEED
	fade.color.a = 1.0
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 0.0, 0.35)
	Sfx.play("door", 0.8)
	_at(0.35, func(): Sfx.play("whine", 0.7, -6.0))
	if p.get("weird", false):
		_at(0.6, func(): Sfx.play("glitch"))
		caption.text = "촬영을 시작합니다. ...정말로?"
	else:
		caption.text = "%s 님, %s MRI 촬영을 시작합니다." % [p["name"], p["exam"]]


func _at(delay: float, f: Callable) -> void:
	events.append([t + delay, f])
	events.sort_custom(func(a, b): return a[0] < b[0])


func _finish() -> void:
	phase = "out_done"
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.3)
	tw.tween_callback(func():
		running = false
		visible = false
		alarm = false
		Engine.time_scale = 1.0
		if patient:
			patient.queue_free()
			patient = null
		finished.emit(judge))


func _process(delta: float) -> void:
	if not running:
		return
	Engine.time_scale = FAST_SPEED if Input.is_key_pressed(KEY_SPACE) else BASE_SPEED
	t += delta
	while not events.is_empty() and t >= events[0][0]:
		var ev: Array = events.pop_front()
		(ev[1] as Callable).call()
	match phase:
		"in":
			slide_t += delta
			var k: float = clamp(slide_t / slide_len, 0.0, 1.0)
			var e: float = k * k * (3.0 - 2.0 * k)
			_set_table(lerp(slide_from, slide_to, e))
			if not judge["hits"].is_empty() and not p.get("weird", false):
				if _should_trigger(k):
					_trigger()
			if k >= 1.0 and phase == "in":
				_start_scan()
		"scan":
			knock_t -= delta
			if knock_t <= 0:
				knock_t = 0.42
				Sfx.play("knock", 1.0, -4.0)
			ring_mat.emission_energy_multiplier = 1.0 + 0.9 * abs(sin(t * 9.0))
		"back":
			slide_t += delta
			var k2: float = clamp(slide_t / 1.3, 0.0, 1.0)
			var e2: float = k2 * k2 * (3.0 - 2.0 * k2)
			_set_table(lerp(slide_to, 2.0, e2))
			if k2 >= 1.0:
				phase = "wait"
				_at(0.7, _finish)
	_update_frags(delta)
	if alarm:
		alarm_beat -= delta
		alarm_light.light_energy = 2.2 * (0.5 + 0.5 * sin(t * 12.0))
		ring_mat.emission = Color("#ff3b2f")
		if alarm_beat <= 0:
			alarm_beat = 0.65
			Sfx.play("alarm", 1.0, -6.0)
	flash_light.light_energy = max(0.0, flash_light.light_energy - delta * 14.0)
	shake = max(0.0, shake - delta * 1.8)
	var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.08
	cam.position = cam_base + off
	cam.look_at(cam_look + off * 0.5, Vector3.UP)


func _should_trigger(k: float) -> bool:
	if triggered:
		return false
	var h: Dictionary = judge["hits"][0]
	if h["destroy"] == "medical":
		return k >= 0.98
	var a: Array = body.anchor(h["anchor"])
	var lz: float = 1.0 - (a[0] as Vector3).y * VoxelMesh.S
	return (k > 0.12 and table_z + lz <= 1.35) or k >= 0.7


func _start_scan() -> void:
	if p.get("weird", false):
		phase = "scan"
		knock_t = 0.0
		_at(1.6, func():
			phase = "back"
			slide_t = 0.0
			caption.text = "촬영은 끝났어. 그런데 넌 무엇을 봤지?")
		return
	if not judge["hits"].is_empty():
		if not triggered:
			_trigger()
		return
	phase = "scan"
	knock_t = 0.0
	caption.text = "촬영 중...  (덜컹덜컹)"
	_at(2.4, func():
		phase = "back"
		slide_t = 0.0
		ring_mat.emission_energy_multiplier = 1.4
		Sfx.play("beep")
		caption.text = "촬영 완료. 이상 없음.  [b]+%s[/b]" % Game.won(Game.pay_unit()))


func _trigger() -> void:
	triggered = true
	phase = "stopped"
	var hits: Array = judge["hits"]
	var lines := []
	for i in min(hits.size(), 4):
		var h: Dictionary = hits[i]
		_at(i * 0.4, func(): _destroy(h))
		if h["destroy"] == "medical":
			lines.append("%s → 의료 사고" % h["name"])
		else:
			var part: String = DB.PART_NAME.get(DB.ANCHOR_PART.get(h["anchor"], "body"), "몸")
			lines.append("%s → %s 파괴" % [h["name"], part])
	_at(0.5, func():
		alarm = true
		alarm_beat = 0.0
		caption.text = "[b]사고![/b]   " + "   ·   ".join(lines))
	_at(3.6, _finish)


# ------------------------------------------------------------------ 환자 모형

func _build_patient() -> void:
	if patient:
		patient.queue_free()
	body = VoxelBody.new(p)
	cells = {}
	var plane := body.W * body.D
	for k in body.grid.size():
		var c := body.grid[k]
		if c == 0:
			continue
		var x := k % body.W - body.OX
		var z := (k / body.W) % body.D - body.OZ
		var y := k / plane
		if body.dist_any_empty(x, y, z):
			cells[Vector3i(x, y, z)] = body.colors[c]
	if p.get("weird", false) or not p.get("changed", false):
		cells.merge(body.street_top_cells(), true)
		cells.merge(body.street_bottom_cells(), true)
	else:
		var skip := {}
		for it in p["items"]:
			if it["removed"]:
				continue
			if it["kind"] == "item":
				var ic := body.item_cells(it, true)
				skip.merge(ic)
				cells.merge(ic, true)
		for it in p["items"]:
			if not it["removed"] and it["kind"] == "layered":
				var parts: Array = body.layered_cells(it, skip)
				cells.merge(parts[0], true)
				cells.merge(parts[1], true)
		cells.merge(body.gown_cells(), true)
		for it in p["items"]:
			if not it["removed"] and it["kind"] == "item" and it["layer"] == "outer":
				cells.merge(body.item_cells(it, true), true)
	var minz := 0
	for c in cells:
		minz = min(minz, (c as Vector3i).z)
	patient = Node3D.new()
	patient.rotation_degrees = Vector3(-90, 0, 0)
	patient.position = Vector3(0, TABLE_TOP + 0.01 + (-minz) * VoxelMesh.S, 1.05)
	table.add_child(patient)
	patient_mi = MeshInstance3D.new()
	patient_mi.material_override = VoxelMesh.material(false, p.get("weird", false))
	patient.add_child(patient_mi)
	_rebuild()


func _rebuild() -> void:
	patient_mi.mesh = VoxelMesh.build(cells)


func _hit_center(anchor_name: String) -> Vector3:
	var a: Array = body.anchor(anchor_name)
	var base: Vector3 = a[0]
	var n: Vector3 = a[1]
	var s := body.surface(base, n, 1, true)
	return Vector3(s) - n * 1.5


func _to_world(local_cell: Vector3) -> Vector3:
	return patient.global_transform * (local_cell * VoxelMesh.S)


func _destroy(h: Dictionary) -> void:
	if patient == null:
		return
	var kind: String = h["destroy"]
	if kind == "medical":
		_medical()
		return
	var c := _hit_center(h["anchor"])
	var wp := _to_world(c)
	shake = 1.0
	match kind:
		"projectile":
			_rip(c, 4.2, "magnet")
			Sfx.play("clink", 0.8)
			Sfx.play("boom", 1.6, -6.0)
			_burst(wp, Color("#a8322a"), 36, 1.6, 4.0, 0.9)
		"explode":
			_rip(c, 6.0, "blast")
			Sfx.play("boom")
			flash_light.position = wp + Vector3(0, 0.2, 0)
			flash_light.light_energy = 8.0
			_burst(wp, Color("#ffb347"), 50, 3.2, 3.0, 0.6)
			_burst(wp, Color("#a8322a"), 40, 2.4, 6.0, 1.0)
			_smoke(wp)
		"burn":
			_burn(c, 5.0)
			Sfx.play("sizzle")
			_burst(wp, Color("#ff8a3d"), 24, 1.0, -0.5, 0.8)
			_smoke(wp)


## 그 부위를 뜯어내 파편으로 만듭니다. mode: magnet(보어로 빨려 들어감) / blast(사방으로 튐)
func _rip(center: Vector3, r: float, mode: String) -> void:
	var chunk := {}
	for c in cells.keys():
		if Vector3(c).distance_to(center) <= r:
			chunk[c] = cells[c]
			cells.erase(c)
	# 구멍 안쪽 (빈 속을 붉게 막음)
	var lo := Vector3i(floori(center.x - r - 2), floori(center.y - r - 2), floori(center.z - r - 2))
	var hi := Vector3i(ceili(center.x + r + 2), ceili(center.y + r + 2), ceili(center.z + r + 2))
	var n := 0
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var v := Vector3i(x, y, z)
				if cells.has(v) or chunk.has(v) or body.get_c(x, y, z) == 0:
					continue
				var d := Vector3(v).distance_to(center)
				if d > r and d <= r + 1.5:
					cells[v] = Color(WOUND[n % WOUND.size()])
					n += 1
	_rebuild()
	# 파편 (3x3x3 덩어리)
	var blocks := {}
	for c in chunk:
		var key := Vector3i(floori(c.x / 3.0), floori(c.y / 3.0), floori(c.z / 3.0))
		if not blocks.has(key):
			blocks[key] = {}
		blocks[key][c] = chunk[c]
	var basis := patient.global_transform.basis
	for key in blocks:
		var group: Dictionary = blocks[key]
		var bc := Vector3i(key.x * 3 + 1, key.y * 3 + 1, key.z * 3 + 1)
		var rel := {}
		for c in group:
			var col: Color = group[c]
			if randf() < 0.25:
				col = col.lerp(Color(WOUND[0]), 0.6)
			rel[c - bc] = col
		var mi := MeshInstance3D.new()
		mi.mesh = VoxelMesh.build(rel)
		mi.material_override = VoxelMesh.material()
		debris.add_child(mi)
		mi.global_transform = Transform3D(basis, _to_world(Vector3(bc)))
		var out_dir := (_to_world(Vector3(bc)) - _to_world(center)).normalized()
		var f := {"node": mi, "mode": mode, "stuck": false,
			"spin": Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))}
		if mode == "magnet":
			var ang := randf() * TAU
			f["target"] = Vector3(cos(ang) * (BORE_R - 0.05), BORE_Y + sin(ang) * (BORE_R - 0.05), randf_range(-0.35, 0.25))
			f["vel"] = out_dir * randf_range(0.2, 0.8) + Vector3(0, 0.6, 0)
		else:
			f["vel"] = (out_dir + Vector3(0, 0.7, 0)).normalized() * randf_range(2.2, 4.8)
		frags.append(f)
	while frags.size() > DEBRIS_CAP:
		var old: Dictionary = frags.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()


func _burn(center: Vector3, r: float) -> void:
	for c in cells.keys():
		var d := Vector3(c).distance_to(center)
		if d <= r:
			var k: float = d / r
			var col := Color("#1c1714").lerp(Color("#5a3424"), k)
			if randf() < 0.12:
				col = Color("#ff7a2e")
			cells[c] = col
	_rebuild()


func _medical() -> void:
	for c in cells.keys():
		cells[c] = (cells[c] as Color).lerp(Color("#93a3a9"), 0.55)
	_rebuild()
	Sfx.play("buzz")
	shake = 0.4


func _update_frags(delta: float) -> void:
	for f in frags:
		if f["stuck"]:
			continue
		var node: Node3D = f["node"]
		if not is_instance_valid(node):
			f["stuck"] = true
			continue
		var vel: Vector3 = f["vel"]
		if f["mode"] == "magnet":
			var to: Vector3 = f["target"] - node.global_position
			var dist := to.length()
			vel += to.normalized() * delta * (14.0 + 6.0 / (dist + 0.05))
			vel *= 0.985
			if dist < 0.06:
				node.global_position = f["target"]
				f["stuck"] = true
				Sfx.play("clink", randf_range(0.9, 1.4), -10.0)
				continue
		else:
			vel.y -= 9.8 * delta
			if node.global_position.y <= 0.04 and vel.y < 0:
				vel.y *= -0.3
				vel.x *= 0.6
				vel.z *= 0.6
				f["spin"] *= 0.5
				if vel.length() < 0.25:
					node.global_position.y = 0.04
					f["stuck"] = true
					continue
		f["vel"] = vel
		node.global_position += vel * delta
		var sp: Vector3 = f["spin"]
		node.rotate_x(sp.x * delta)
		node.rotate_y(sp.y * delta)
		node.rotate_z(sp.z * delta)


static var _px_mesh: BoxMesh = null


func _burst(pos: Vector3, col: Color, amount: int, speed: float, gravity: float, life: float) -> void:
	if _px_mesh == null:
		_px_mesh = BoxMesh.new()
		_px_mesh.size = Vector3(0.03, 0.03, 0.03)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_px_mesh.material = m
	var ps := CPUParticles3D.new()
	ps.mesh = _px_mesh
	ps.amount = amount
	ps.one_shot = true
	ps.explosiveness = 0.95
	ps.lifetime = life
	ps.direction = Vector3(0, 1, 0)
	ps.spread = 180.0
	ps.initial_velocity_min = speed * 0.5
	ps.initial_velocity_max = speed
	ps.gravity = Vector3(0, -gravity, 0)
	ps.color = col
	ps.scale_amount_min = 0.6
	ps.scale_amount_max = 1.3
	world.add_child(ps)
	ps.global_position = pos
	ps.emitting = true
	get_tree().create_timer(life + 1.0).timeout.connect(ps.queue_free)


func _smoke(pos: Vector3) -> void:
	var ps := CPUParticles3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = m
	ps.mesh = bm
	ps.amount = 26
	ps.lifetime = 2.2
	ps.one_shot = true
	ps.explosiveness = 0.4
	ps.direction = Vector3(0, 1, 0)
	ps.spread = 25.0
	ps.initial_velocity_min = 0.3
	ps.initial_velocity_max = 0.7
	ps.gravity = Vector3(0, 0.2, 0)
	ps.scale_amount_min = 0.8
	ps.scale_amount_max = 2.2
	var g := Gradient.new()
	g.set_color(0, Color(0.45, 0.47, 0.5, 0.8))
	g.set_color(1, Color(0.7, 0.72, 0.75, 0.0))
	ps.color_ramp = g
	world.add_child(ps)
	ps.global_position = pos
	ps.emitting = true
	get_tree().create_timer(3.5).timeout.connect(ps.queue_free)
