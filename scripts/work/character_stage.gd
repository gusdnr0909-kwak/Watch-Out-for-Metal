extends Control
## 근무 화면 왼쪽: 환자 3D 복셀 인형. 돌리기(8방향), 확대(3단계), 환복, 돋보기, 터치.
## 저해상도로 렌더하고 2배 확대해서 도트 그림처럼 보이게 합니다.

signal touched(kind: String, index: int)   # item / change / wrong / weird

const SHRINK := 2
const L_BODY := 1
const L_CLOTH := 2
const L_OUTER := 4
const L_UNDER := 8
const L_PROTRUDE := 16
const ZOOM_DIST := [4.1, 2.15, 1.2]
const CENTER := Vector3(0, 0.98, 0)

var svc: SubViewportContainer
var vp: SubViewport
var cam: Camera3D
var world: Node3D
var patient_node: Node3D
var spin: Node3D
var overlay: Control
var bubble: PanelContainer
var bubble_label: Label
var bubble_time := 0.0

var p: Dictionary = {}
var body: VoxelBody
var item_nodes := {}
var cloth_node: Node3D = null
var gown_node: Node3D = null
var gown_mat: ShaderMaterial = null
var yaw := 0.0
var yaw_target := 0.0
var zoom := 0
var focus := CENTER
var focus_target := CENTER
var lens_unlocked := false
var lens_on := false
var lens_pos := Vector2.ZERO
var glasses := false
var enabled := true
var walk := 0.0
var walk_dir := 0.0
var walk_target := 0.0
var walk_done: Callable = Callable()
var t := 0.0
var dragging := false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	svc = SubViewportContainer.new()
	svc.stretch = true
	svc.stretch_shrink = SHRINK
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(svc)
	add_child(svc)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.transparent_bg = false
	svc.add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	_build_room()
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(overlay)
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	bubble = PanelContainer.new()
	bubble.add_theme_stylebox_override("panel", UI.box(Color.WHITE, UI.INK, 2, 2))
	bubble_label = UI.label(bubble, "", 18)
	bubble.visible = false
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bubble)


func _build_room() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#d3dee0")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#e8f0f2")
	e.ambient_light_energy = 0.55
	env.environment = e
	world.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, -30, 0)
	key.light_energy = 0.85
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, 150, 0)
	fill.light_energy = 0.35
	world.add_child(fill)
	# 바닥 원판
	var floor_mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.75
	cyl.bottom_radius = 0.75
	cyl.height = 0.04
	cyl.radial_segments = 16
	floor_mi.mesh = cyl
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#b9c7cb")
	floor_mi.material_override = fm
	floor_mi.position = Vector3(0, -0.02, 0)
	world.add_child(floor_mi)
	# 뒷벽 키 재는 눈금
	var wall := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(0.06, 2.1, 0.02)
	wall.mesh = wm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color("#eef3f4")
	wall.material_override = wmat
	wall.position = Vector3(-0.85, 1.05, -0.6)
	world.add_child(wall)
	for i in 21:
		var tick := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.05 if i % 5 == 0 else 0.03, 0.006, 0.01)
		tick.mesh = tm
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = Color("#6b7c84")
		tick.material_override = tmat
		tick.position = Vector3(-0.85 + (0.0 if i % 5 == 0 else 0.01), i * 0.1, -0.585)
		world.add_child(tick)
	cam = Camera3D.new()
	cam.fov = 32
	cam.current = true
	world.add_child(cam)
	_update_cam(true)


# ------------------------------------------------------------------ 환자 만들기

func set_patient(patient: Dictionary) -> void:
	clear()
	p = patient
	body = VoxelBody.new(p)
	patient_node = Node3D.new()
	world.add_child(patient_node)
	spin = Node3D.new()
	patient_node.add_child(spin)
	yaw = 0.0
	yaw_target = 0.0
	zoom = 0
	focus_target = CENTER
	_add_mesh(body.body_cells(), L_BODY, {"kind": "body"}, false)
	var street := body.street_top_cells()
	var bottom := body.street_bottom_cells()
	for k in bottom:
		if not street.has(k):
			street[k] = bottom[k]
	if p.get("weird", false):
		_add_mesh(street, L_CLOTH, {"kind": "weird"}, false)
	else:
		cloth_node = _add_mesh(street, L_CLOTH, {"kind": "street"}, false)
	_rebuild_items()
	_update_cam(true)
	queue_redraw()


func clear() -> void:
	if patient_node:
		patient_node.queue_free()
	patient_node = null
	item_nodes.clear()
	cloth_node = null
	gown_node = null
	gown_mat = null
	lens_on = false
	bubble.visible = false


func _add_mesh(cells: Dictionary, layer: int, meta: Dictionary, lens: bool) -> Node3D:
	var holder := StaticBody3D.new()
	holder.collision_layer = layer
	holder.collision_mask = 0
	for k in meta:
		holder.set_meta(k, meta[k])
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMesh.build(cells)
	if lens:
		gown_mat = VoxelMesh.material(true)
		mi.material_override = gown_mat
	else:
		mi.material_override = VoxelMesh.material()
	holder.add_child(mi)
	if mi.mesh.get_surface_count() > 0:
		var cs := CollisionShape3D.new()
		cs.shape = mi.mesh.create_trimesh_shape()
		holder.add_child(cs)
	spin.add_child(holder)
	return holder


func _add_box_item(cells: Dictionary, layer: int, index: int) -> Node3D:
	var holder := StaticBody3D.new()
	holder.collision_layer = layer
	holder.collision_mask = 0
	holder.set_meta("kind", "item")
	holder.set_meta("index", index)
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMesh.build(cells)
	mi.material_override = VoxelMesh.material()
	holder.add_child(mi)
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := -lo
	for c in cells:
		var v := Vector3(c)
		lo = Vector3(min(lo.x, v.x), min(lo.y, v.y), min(lo.z, v.z))
		hi = Vector3(max(hi.x, v.x), max(hi.y, v.y), max(hi.z, v.z))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = (hi - lo + Vector3.ONE * 1.6) * VoxelMesh.S
	cs.shape = bs
	cs.position = (lo + hi) * 0.5 * VoxelMesh.S + Vector3(0, 0.5, 0) * VoxelMesh.S
	holder.add_child(cs)
	holder.set_meta("aabb", AABB(lo * VoxelMesh.S - Vector3(0.5, 0, 0.5) * VoxelMesh.S, (hi - lo + Vector3.ONE) * VoxelMesh.S))
	spin.add_child(holder)
	return holder


func _rebuild_items() -> void:
	for k in item_nodes:
		var arr: Array = item_nodes[k]
		for n in arr:
			if is_instance_valid(n):
				n.queue_free()
	item_nodes.clear()
	var changed: bool = p.get("changed", false)
	var street_cells := {}
	if not changed and cloth_node:
		street_cells = body.street_top_cells()
		street_cells.merge(body.street_bottom_cells())
	var items: Array = p["items"]
	var item_cells := {}
	for i in items.size():
		var it: Dictionary = items[i]
		if it["removed"] or it["kind"] != "item":
			continue
		if it.get("gown_only", false) and not changed:
			continue
		if not changed and it["layer"] == "under":
			continue
		var cells := body.item_cells(it, changed)
		if not changed:
			var hidden := false
			for c in cells:
				if street_cells.has(c):
					hidden = true
					break
			if hidden:
				continue
		item_cells.merge(cells)
		var layer := L_OUTER if it["layer"] == "outer" else L_UNDER
		item_nodes[i] = [_add_box_item(cells, layer, i)]
	if not changed:
		return
	for i in items.size():
		var it: Dictionary = items[i]
		if it["removed"]:
			continue
		if it["kind"] == "bra":
			var cells := body.bra_cells(it)
			for c in item_cells:
				cells.erase(c)
			var n := _add_mesh(cells, L_UNDER, {"kind": "item", "index": i}, false)
			n.set_meta("aabb", _aabb_of(cells))
			item_nodes[i] = [n]
	var skip := item_cells.duplicate()
	for i in items.size():
		var it: Dictionary = items[i]
		if it["kind"] == "bra" and not it["removed"]:
			skip.merge(body.bra_cells(it))
	for i in items.size():
		var it: Dictionary = items[i]
		if it["removed"] or it["kind"] != "layered":
			continue
		var parts := body.layered_cells(it, skip)
		var nodes := []
		var a := _add_mesh(parts[0], L_UNDER, {"kind": "item", "index": i}, false)
		a.set_meta("aabb", _aabb_of(parts[0]))
		nodes.append(a)
		if not parts[1].is_empty():
			var b := _add_mesh(parts[1], L_PROTRUDE, {"kind": "item", "index": i}, false)
			b.set_meta("aabb", _aabb_of(parts[1]))
			nodes.append(b)
		item_nodes[i] = nodes


func _aabb_of(cells: Dictionary) -> AABB:
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := -lo
	for c in cells:
		var v := Vector3(c)
		lo = Vector3(min(lo.x, v.x), min(lo.y, v.y), min(lo.z, v.z))
		hi = Vector3(max(hi.x, v.x), max(hi.y, v.y), max(hi.z, v.z))
	if cells.is_empty():
		return AABB()
	return AABB(lo * VoxelMesh.S - Vector3(0.5, 0, 0.5) * VoxelMesh.S, (hi - lo + Vector3.ONE) * VoxelMesh.S)


## 검사복으로 환복 (최초 1회 필수: 확정)
func change_clothes() -> void:
	p["changed"] = true
	if cloth_node:
		cloth_node.queue_free()
		cloth_node = null
	gown_node = _add_mesh(body.gown_cells(), L_CLOTH, {"kind": "gown"}, true)
	_rebuild_items()
	queue_redraw()


func remove_item(index: int) -> void:
	p["items"][index]["removed"] = true
	if item_nodes.has(index):
		for n in item_nodes[index]:
			if is_instance_valid(n):
				n.queue_free()
		item_nodes.erase(index)
	if p["items"][index]["kind"] == "bra" or p["items"][index]["kind"] == "layered":
		_rebuild_items()


# ------------------------------------------------------------------ 입력

func _gui_input(event: InputEvent) -> void:
	if not enabled or patient_node == null or walk_dir != 0.0:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed and lens_unlocked:
				lens_on = true
				lens_pos = mb.position
				Sfx.play("tick", 0.8)
			elif not mb.pressed:
				lens_on = false
			_update_lens()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_click(mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_in(mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_out()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			dragging = mb.pressed
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if lens_on:
			lens_pos = mm.position
			_update_lens()
		if dragging:
			yaw -= mm.relative.x * 0.012
			yaw_target = yaw


func rotate_step(dir: int) -> void:
	yaw_target = round((yaw_target + dir * PI / 4.0) / (PI / 4.0)) * (PI / 4.0)
	Sfx.play("tick", 1.3)


func zoom_in(at: Vector2) -> void:
	if zoom >= 2:
		return
	var hit := _ray(at, L_BODY | L_CLOTH | L_OUTER | L_PROTRUDE)
	zoom += 1
	if not hit.is_empty():
		var pos: Vector3 = hit["position"]
		focus_target = Vector3(pos.x, pos.y, 0)
	Sfx.play("tick", 1.6)


func zoom_out() -> void:
	if zoom <= 0:
		return
	zoom -= 1
	if zoom == 0:
		focus_target = CENTER
	Sfx.play("tick", 1.1)


func pan(dy: float) -> void:
	focus_target.y = clamp(focus_target.y + dy, 0.05, 2.0)


func _update_lens() -> void:
	if gown_mat:
		gown_mat.set_shader_parameter("lens_on", lens_on)
		gown_mat.set_shader_parameter("lens_center", lens_pos / SHRINK)
		gown_mat.set_shader_parameter("lens_radius", 46.0 / SHRINK)
	overlay.queue_redraw()


func _ray(at: Vector2, mask: int) -> Dictionary:
	var vpos := at / SHRINK
	var from := cam.project_ray_origin(vpos)
	var dir := cam.project_ray_normal(vpos)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 20.0, mask)
	var space := vp.world_3d.direct_space_state
	return space.intersect_ray(q)


func _click(at: Vector2) -> void:
	var in_lens := lens_on and at.distance_to(lens_pos) <= 46.0
	var mask := L_BODY | L_OUTER | L_PROTRUDE
	if in_lens:
		mask |= L_UNDER
	else:
		mask |= L_CLOTH
	var hit := _ray(at, mask)
	if hit.is_empty():
		return
	var col: Object = hit["collider"]
	var kind: String = col.get_meta("kind", "body")
	if p.get("weird", false):
		touched.emit("weird", -1)
		return
	match kind:
		"item":
			touched.emit("item", int(col.get_meta("index")))
		"street":
			touched.emit("change", -1)
		_:
			touched.emit("wrong", -1)


# ------------------------------------------------------------------ 움직임

func walk_in(done: Callable) -> void:
	if patient_node == null:
		return
	walk = -2.2
	walk_target = 0.0
	walk_dir = 1.0
	walk_done = done
	patient_node.position.x = walk


func walk_out(angry: bool, done: Callable) -> void:
	if patient_node == null:
		done.call()
		return
	walk_target = -2.6 if angry else 2.4
	walk_dir = -2.4 if angry else 1.2
	walk_done = done
	yaw_target = -PI / 2 if angry else PI / 2
	lens_on = false
	_update_lens()


func say(text: String, sec := 1.8) -> void:
	bubble_label.text = text
	var long := text.length() > 18
	bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if long else TextServer.AUTOWRAP_OFF
	bubble_label.custom_minimum_size = Vector2(380 if long else 0, 0)
	bubble.custom_minimum_size = Vector2.ZERO
	bubble.size = Vector2.ZERO
	bubble.visible = true
	bubble.reset_size()
	bubble_time = sec


func _process(delta: float) -> void:
	t += delta
	yaw = lerp_angle(yaw, yaw_target, min(1.0, delta * 10.0))
	if spin:
		spin.rotation.y = yaw
	focus = focus.lerp(focus_target, min(1.0, delta * 8.0))
	_update_cam(false)
	if patient_node and walk_dir != 0.0:
		walk += walk_dir * delta
		var arrived := (walk_dir > 0 and walk >= walk_target) or (walk_dir < 0 and walk <= walk_target)
		if arrived:
			walk = walk_target
			walk_dir = 0.0
			if walk_done.is_valid():
				var cb := walk_done
				walk_done = Callable()
				cb.call()
		patient_node.position.x = walk
		spin.position.y = abs(sin(t * 14.0)) * 0.03
	elif spin:
		spin.position.y = 0.0
	if patient_node and p.get("weird", false):
		spin.position.x = (0.02 if int(t * 7.0) % 5 == 0 else 0.0)
	if bubble.visible:
		bubble_time -= delta
		if bubble_time <= 0:
			bubble.visible = false
		elif patient_node:
			var head := patient_node.global_position + Vector3(0, body.y_head * VoxelMesh.S + 0.25, 0)
			if not cam.is_position_behind(head):
				var sp := cam.unproject_position(head) * SHRINK
				bubble.position = (sp - Vector2(bubble.size.x * 0.5, bubble.size.y + 6)).clamp(Vector2(8, 8), size - bubble.size - Vector2(8, 8))
	if glasses or lens_on:
		overlay.queue_redraw()


func _update_cam(snap: bool) -> void:
	if cam == null:
		return
	var d: float = ZOOM_DIST[zoom]
	var target := cam.position
	var want := focus + Vector3(0, 0.12 if zoom == 0 else 0.0, d)
	if snap:
		cam.position = want
	else:
		cam.position = target.lerp(want, 0.25)
	cam.look_at(focus + Vector3(0, 0.0, 0), Vector3.UP)


# ------------------------------------------------------------------ 안경 테두리, 돋보기 원

func _draw_overlay() -> void:
	if lens_on:
		overlay.draw_arc(lens_pos, 46.0, 0, TAU, 40, UI.INK, 3.0)
		overlay.draw_arc(lens_pos, 49.0, 0, TAU, 40, Color(1, 1, 1, 0.8), 2.0)
		var hdl := lens_pos + Vector2(33, 33)
		overlay.draw_line(hdl, hdl + Vector2(26, 26), UI.INK, 7.0)
	if not glasses or patient_node == null or p.get("weird", false):
		return
	var rects: Array[Rect2] = []
	if not p.get("changed", false) and cloth_node:
		rects.append(_screen_rect(AABB(Vector3(-0.3, 0.7, -0.15), Vector3(0.6, 0.9, 0.3))))
	for i in item_nodes:
		var arr: Array = item_nodes[i]
		for n in arr:
			if is_instance_valid(n) and n.has_meta("aabb"):
				rects.append(_screen_rect(n.get_meta("aabb")))
	var dash := 6.0
	var off := fmod(t * 30.0, dash * 2)
	for r in rects:
		if r.size.x <= 0:
			continue
		var rr := r.grow(4)
		overlay.draw_rect(rr, Color(0.18, 0.88, 0.78, 0.18 + 0.1 * sin(t * 5.0)), true)
		_dashed_rect(rr, dash, off)


func _dashed_rect(r: Rect2, dash: float, off: float) -> void:
	var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	var c1 := Color("#2de0c8")
	var c2 := Color("#ffffff")
	for i in 4:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var len := a.distance_to(b)
		var dirv := (b - a) / max(0.001, len)
		var s := -off
		var k := 0
		while s < len:
			var s0: float = max(0.0, s)
			var s1: float = min(len, s + dash)
			if s1 > s0:
				overlay.draw_line(a + dirv * s0, a + dirv * s1, c1 if k % 2 == 0 else c2, 3.0)
			s += dash
			k += 1


func _screen_rect(box: AABB) -> Rect2:
	var xf := spin.global_transform
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for i in 8:
		var c := box.get_endpoint(i)
		var w := xf * c
		if cam.is_position_behind(w):
			continue
		var sp := cam.unproject_position(w) * SHRINK
		lo = Vector2(min(lo.x, sp.x), min(lo.y, sp.y))
		hi = Vector2(max(hi.x, sp.x), max(hi.y, sp.y))
	if hi.x < lo.x:
		return Rect2()
	return Rect2(lo, hi - lo)


## 화면 좌표 -> 머리 위치 (말풍선 등)
func head_screen() -> Vector2:
	if patient_node == null:
		return size * 0.5
	var head := patient_node.global_position + Vector3(0, body.y_head * VoxelMesh.S, 0)
	return cam.unproject_position(head) * SHRINK
