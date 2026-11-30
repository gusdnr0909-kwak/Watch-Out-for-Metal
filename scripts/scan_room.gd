extends Node3D
## 3D 촬영실. 환자가 복셀 인형으로 변해서 들어오고, 촬영하고, 나갑니다.
## 금속을 놓치면 그 부위를 기점으로 몸이 큐브 조각으로 박살나고, 조각과 얼룩은 방에 계속 남습니다.

const BORE_CENTER := Vector3(0, 1.15, 0)
const DOOR_POS := Vector3(2.3, 0, -1.9)
const SIDE_POS := Vector3(0.8, 0, 2.3)
const TABLE_OUT_Z := 1.75
const TABLE_IN_Z := 0.1
const MAX_DEBRIS := 900

var label_font: Font
var cam: Camera3D
var cam_base: Transform3D
var table_top: Node3D
var ring_mat: StandardMaterial3D
var noise_label: Label3D
var mess: Node3D
var debris: Array = []
var stuck_count := 0
var splat_count := 0
var scanning := false
var shake := 0.0
var walker: Node3D = null
var walk_t := 0.0
var _mat_cache := {}


func _ready() -> void:
	_build()


func _process(delta: float) -> void:
	if cam:
		cam.transform = cam_base
		if shake > 0.0:
			shake = max(0.0, shake - delta * 2.5)
			cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.06
	if walker and is_instance_valid(walker):
		walk_t += delta * 14.0
		var b := walker.get_node("body") as Node3D
		b.position.y = abs(sin(walk_t)) * 0.05


# ------------------------------------------------------------------ 방 만들기

func _mat(c: Color, emit := 0.0) -> StandardMaterial3D:
	var key := "%s_%f" % [c.to_html(), emit]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	_mat_cache[key] = m
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, solid := true, parent: Node = null) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	var holder: Node3D = mi
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(mi)
		sb.add_child(cs)
		holder = sb
	holder.position = pos
	(parent if parent else self).add_child(holder)
	return holder


func _label(text: String, pos: Vector3, px: int, color: Color, parent: Node = null) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = label_font
	l.font_size = px
	l.pixel_size = 0.004
	l.modulate = color
	l.outline_size = 0
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.no_depth_test = true
	l.position = pos
	(parent if parent else self).add_child(l)
	return l


func _build() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.07, 0.11)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.75, 0.85)
	e.ambient_light_energy = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_energy = 0.65
	sun.shadow_enabled = true
	add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.5, 3.2, 1.8)
	lamp.omni_range = 9.0
	lamp.light_color = Color(0.85, 0.92, 1.0)
	lamp.light_energy = 0.5
	add_child(lamp)

	# 바닥(체크 타일)
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.set_pixel(0, 0, Color("#7d8a95"))
	img.set_pixel(1, 1, Color("#7d8a95"))
	img.set_pixel(1, 0, Color("#6c7884"))
	img.set_pixel(0, 1, Color("#6c7884"))
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = ImageTexture.create_from_image(img)
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	floor_mat.uv1_scale = Vector3(12, 12, 1)
	floor_mat.roughness = 0.6
	_box(Vector3(12, 0.2, 12), Vector3(0, -0.1, 0), _mat(Color("#6c7884")))
	var floor_vis := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	floor_vis.mesh = pm
	floor_vis.material_override = floor_mat
	floor_vis.position = Vector3(0, 0.001, 0)
	add_child(floor_vis)

	var wall := _mat(Color("#6f93a6"))
	_box(Vector3(12, 4, 0.2), Vector3(0, 2, -2.5), wall)
	_box(Vector3(0.2, 4, 12), Vector3(-3.4, 2, 0), wall)
	_box(Vector3(12, 0.3, 0.22), Vector3(0, 0.15, -2.48), _mat(Color("#5c7d8e")), false)
	_box(Vector3(0.22, 0.3, 12), Vector3(-3.38, 0.15, 0), _mat(Color("#5c7d8e")), false)

	# 문
	_box(Vector3(1.1, 2.2, 0.08), Vector3(DOOR_POS.x, 1.1, -2.38), _mat(Color("#e0c27a")), false)
	_box(Vector3(0.95, 2.05, 0.1), Vector3(DOOR_POS.x, 1.05, -2.36), _mat(Color("#a6865a")), false)
	_label("탈의실", Vector3(DOOR_POS.x, 2.4, -2.37), 48, Color("#ffffff"))
	_label("! 자기장 구역 · 금속 반입 금지 !", Vector3(-0.6, 3.0, -2.38), 56, Color("#ffde59"))

	# MRI 본체 (구멍 뚫린 상자)
	var csg := CSGCombiner3D.new()
	csg.use_collision = true
	var housing := CSGBox3D.new()
	housing.size = Vector3(2.5, 2.4, 1.3)
	housing.material = _mat(Color("#f4f6f8"))
	var hole := CSGCylinder3D.new()
	hole.radius = 0.38
	hole.height = 1.6
	hole.sides = 24
	hole.rotation_degrees = Vector3(90, 0, 0)
	hole.operation = CSGShape3D.OPERATION_SUBTRACTION
	hole.material = _mat(Color("#c9d2da"))
	csg.add_child(housing)
	csg.add_child(hole)
	csg.position = Vector3(0, BORE_CENTER.y, 0)
	add_child(csg)
	_box(Vector3(2.52, 0.18, 1.32), Vector3(0, 0.3, 0), _mat(Color("#2f6fd6")), false)
	_label("MRI 3T", Vector3(-0.85, 2.05, 0.66), 64, Color("#2f6fd6"))

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.38
	tm.outer_radius = 0.46
	tm.rings = 24
	ring.mesh = tm
	ring_mat = StandardMaterial3D.new()
	ring_mat.albedo_color = Color("#64d2ff")
	ring_mat.emission_enabled = true
	ring_mat.emission = Color("#64d2ff")
	ring_mat.emission_energy_multiplier = 0.8
	ring.material_override = ring_mat
	ring.rotation_degrees = Vector3(90, 0, 0)
	ring.position = Vector3(0, BORE_CENTER.y, 0.66)
	add_child(ring)

	# 검사대
	_box(Vector3(0.7, 0.78, 2.0), Vector3(0, 0.39, 1.75), _mat(Color("#9aa7b1")))
	table_top = Node3D.new()
	table_top.position = Vector3(0, 0.84, TABLE_OUT_Z)
	add_child(table_top)
	_box(Vector3(0.62, 0.06, 2.2), Vector3.ZERO, _mat(Color("#e9eef2")), true, table_top)
	_box(Vector3(0.5, 0.02, 0.5), Vector3(0, 0.035, -0.75), _mat(Color("#8fd0e0")), false, table_top)

	# 소품: 수납장, 화분
	_box(Vector3(0.6, 1.4, 0.5), Vector3(-2.9, 0.7, -1.9), _mat(Color("#cfd6dc")))
	_box(Vector3(0.3, 0.35, 0.3), Vector3(3.2, 0.175, -2.0), _mat(Color("#b5714a")))
	_box(Vector3(0.45, 0.5, 0.45), Vector3(3.2, 0.6, -2.0), _mat(Color("#4f9e5a")), false)

	noise_label = _label("", BORE_CENTER + Vector3(0, 1.45, 0.7), 96, Color("#ffffff"))
	noise_label.outline_size = 12
	noise_label.outline_modulate = Color(0.05, 0.07, 0.11)
	noise_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED

	mess = Node3D.new()
	add_child(mess)

	cam = Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.position = Vector3(4.6, 3.1, 5.2)
	cam.look_at(Vector3(0.2, 0.9, 0.5))
	cam_base = cam.transform


func dirt_percent() -> int:
	return int(min(100.0, splat_count * 1.2 + debris.size() * 0.06 + stuck_count * 2.0))


func clean_all() -> void:
	for c in mess.get_children():
		c.queue_free()
	debris.clear()
	splat_count = 0
	stuck_count = 0


# ------------------------------------------------------------------ 촬영 연출

func _say(text: String, pos: Vector3, color := Color.WHITE) -> void:
	noise_label.text = text
	noise_label.position = pos
	noise_label.modulate = color


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _make_patient(img: Image) -> Node3D:
	var p := Node3D.new()
	var body := Node3D.new()
	body.name = "body"
	var mmi := Voxel.build(img)
	mmi.name = "mesh"
	body.add_child(mmi)
	p.add_child(body)
	add_child(p)
	return p


## accident 가 비어 있으면 정상 촬영. 끝나면 돌아옵니다.
func run_scan(npc: Dictionary, accident: Dictionary) -> void:
	scanning = true
	var img := NpcArt.render(npc)
	var p := _make_patient(img)
	p.position = DOOR_POS
	var body: Node3D = p.get_node("body")
	body.scale = Vector3(1, 1, 0.02)

	# 1) 납작한 도트 -> 뿅! 3D
	_say("뿅! 3D 변환!", DOOR_POS + Vector3(0, 2.3, 0.3), Color("#ffde59"))
	var tw := create_tween()
	tw.tween_property(body, "scale", Vector3.ONE, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await tw.finished

	# 2) 검사대로 걸어감
	_say("", Vector3.ZERO)
	walker = p
	tw = create_tween()
	tw.tween_property(p, "position", SIDE_POS, 1.3)
	await tw.finished
	walker = null
	body.position = Vector3.ZERO

	# 3) 검사대에 눕기
	p.reparent(table_top, true)
	tw = create_tween().set_parallel(true)
	tw.tween_property(p, "position", Vector3(0, 0.03 + Voxel.DEPTH * 0.5, 0.95), 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "rotation", Vector3(-PI / 2.0, 0, 0), 0.5)
	await tw.finished

	# 4) 기계 속으로
	tw = create_tween()
	tw.tween_property(table_top, "position:z", TABLE_IN_Z, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var survived := true
	if not accident.is_empty():
		await _wait(0.75)
		tw.pause()
		survived = await _accident(p, img, accident)
		tw.play()
	await tw.finished

	# 5) 촬영 (위잉~ 쿵쿵쿵)
	var sounds := ["위이이잉~", "쿵! 쿵! 쿵!", "삐- 삐- 삐-", "드르르르륵", "쿵쿵쿵쿵!", "위잉~"]
	for i in sounds.size():
		_say(sounds[i], BORE_CENTER + Vector3(0, 1.45, 0.7))
		ring_mat.emission_energy_multiplier = 3.0 if i % 2 == 0 else 1.0
		shake = max(shake, 0.12)
		await _wait(0.4)
	ring_mat.emission_energy_multiplier = 0.8
	_say("촬영 완료!" if survived else "...촬영 불가", BORE_CENTER + Vector3(0, 1.45, 0.7), Color("#7bd88f") if survived else Color("#ff7b72"))

	# 6) 밖으로
	tw = create_tween()
	tw.tween_property(table_top, "position:z", TABLE_OUT_Z, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	_say("", Vector3.ZERO)
	if survived and is_instance_valid(p):
		p.reparent(self, true)
		tw = create_tween().set_parallel(true)
		tw.tween_property(p, "position", SIDE_POS, 0.5)
		tw.tween_property(p, "rotation", Vector3.ZERO, 0.5)
		await tw.finished
		walker = p
		tw = create_tween()
		tw.tween_property(p, "position", DOOR_POS, 1.2)
		await tw.finished
		walker = null
		tw = create_tween()
		tw.tween_property(p.get_node("body"), "scale", Vector3(1, 1, 0.02), 0.25)
		await tw.finished
		p.queue_free()
	scanning = false


## 사고! 반환값: 환자가 (조금 부서진 채로라도) 살아서 나가는지
func _accident(p: Node3D, img: Image, accident: Dictionary) -> bool:
	var origin: Vector2i = accident.origin
	var body: Node3D = p.get_node("body")
	var xform := body.global_transform
	var item_world := xform * Voxel.pixel_to_local(origin.x, origin.y)
	shake = 1.0
	ring_mat.emission = Color("#ff5050")
	ring_mat.emission_energy_multiplier = 4.0
	var kind: String = accident.kind
	if kind == "heat":
		_say("앗 뜨거! 지지직", item_world + Vector3(0, 0.9, 0.3), Color("#ffb347"))
		var remain := _shatter(xform, img, origin, 8.0, 2.5, item_world)
		var old := body.get_node("mesh")
		body.remove_child(old)
		old.queue_free()
		var mmi := Voxel.build(remain)
		mmi.name = "mesh"
		body.add_child(mmi)
		_splats(5, item_world, true)
		await _wait(1.0)
		ring_mat.emission = Color("#64d2ff")
		return true
	_say("쾅!!! 철커덩!" if kind == "projectile" else "파지직!!! 펑!", item_world + Vector3(0, 0.9, 0.3), Color("#ff5050"))
	_fly_item(item_world)
	_shatter(xform, img, origin, -1.0, 6.5, item_world)
	p.queue_free()
	_splats(16, item_world, false)
	await _wait(1.8)
	ring_mat.emission = Color("#64d2ff")
	return false


## 원점 근처(radius<0 이면 전부) 픽셀을 4x4 덩어리로 떼어 물리 조각으로 날립니다. 남은 이미지를 돌려줍니다.
func _shatter(xform: Transform3D, img: Image, origin: Vector2i, radius: float, force: float, origin_world: Vector3) -> Image:
	var remain := img.duplicate() as Image
	var groups := {}
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			if radius > 0.0 and Vector2(x, y).distance_to(Vector2(origin)) > radius:
				continue
			var key := Vector2i(x / 4, y / 4)
			if not groups.has(key):
				groups[key] = []
			groups[key].append([x, y, c])
			remain.set_pixel(x, y, Color(0, 0, 0, 0))
	for key in groups:
		var k: Vector2i = key
		var center_local := Voxel.pixel_to_local(k.x * 4 + 1.5, k.y * 4 + 1.5)
		var rb := RigidBody3D.new()
		rb.mass = 0.2
		rb.add_child(Voxel.build_cells(groups[key], center_local))
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(Voxel.S * 4, Voxel.S * 4, Voxel.DEPTH)
		cs.shape = bs
		rb.add_child(cs)
		mess.add_child(rb)
		rb.global_transform = xform * Transform3D(Basis(), center_local)
		var away := rb.global_position - origin_world
		var d := away.length()
		var dir := away.normalized() if d > 0.001 else Vector3.UP
		var v := dir * force / (1.0 + d * 2.0)
		v += Vector3(randf_range(-1, 1), randf_range(0.6, 2.0), randf_range(-0.6, 1.4)) * force * 0.25
		rb.linear_velocity = v
		rb.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
		debris.append(rb)
		get_tree().create_timer(5.0).timeout.connect(_freeze.bind(rb))
	while debris.size() > MAX_DEBRIS:
		var old = debris.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	return remain


func _freeze(rb) -> void:
	if is_instance_valid(rb):
		rb.freeze = true


## 금속 물건이 자석으로 슝! 날아가서 보어 안쪽에 붙습니다. (실제로도 강자성 물체는 이렇게 붙어버립니다)
func _fly_item(from: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.07, 0.07)
	mi.mesh = bm
	mi.material_override = _mat(Color("#d8dde6"), 0.4)
	mess.add_child(mi)
	mi.global_position = from
	var a := randf() * TAU
	var target := BORE_CENTER + Vector3(cos(a) * 0.33, sin(a) * 0.33, randf_range(-0.4, 0.5))
	var tw := create_tween()
	tw.tween_property(mi, "global_position", target, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	stuck_count += 1


func _splats(n: int, near: Vector3, scorch: bool) -> void:
	for i in n:
		var r := randf_range(0.08, 0.32)
		var c := Color(0.12, 0.1, 0.1) if scorch else Color(randf_range(0.5, 0.75), 0.05, 0.08)
		var a := randf() * TAU
		var dist := randf_range(0.2, 2.4)
		var pos := Vector3(clamp(near.x + cos(a) * dist, -3.2, 4.0), 0.004 + splat_count * 0.00002, clamp(near.z + sin(a) * dist, -2.3, 4.5))
		var s := _box(Vector3(r, 0.004, r * randf_range(0.6, 1.4)), pos, _mat(c), false, mess)
		s.rotation.y = randf() * TAU
		splat_count += 1
	# 기계 앞면에도 튐
	for i in int(n / 3.0):
		var r := randf_range(0.06, 0.2)
		var pos := Vector3(randf_range(-1.15, 1.15), randf_range(0.2, 2.3), 0.652 + splat_count * 0.00002)
		if Vector2(pos.x, pos.y - BORE_CENTER.y).length() < 0.5:
			continue
		var c := Color(0.12, 0.1, 0.1) if scorch else Color(randf_range(0.5, 0.75), 0.05, 0.08)
		_box(Vector3(r, r, 0.004), pos, _mat(c), false, mess)
		splat_count += 1
