extends Control
## 근무 화면 왼쪽: 환자 평면 도트 그림 (확정: 평면, 돌리기는 앞/뒤만).
## 복셀 몸 데이터(VoxelBody)를 앞/뒤로 정사영해 한 장짜리 도트 그림으로 만듭니다.
## 확대(3단계), 위아래 이동, 환복, 돋보기, 터치.

signal touched(kind: String, index: int)   # item / change / wrong / weird

const M := 6                     # 그림 가장자리 여백(칸)
const SCALES := [8.0, 12.0, 20.0]   # 저해상도 칸 기준 (고해상도 도트로는 2, 3, 5배)
const LENS_R := 92.0   # 돋보기 2배 (확정)
const INK := Color("#26302f")

# 칸마다 붙는 정보: 종류
const K_BODY := 1
const K_STREET := 2
const K_GOWN := 3
const K_WEIRD := 4
const K_ITEM := 5        # 겉 물건 / 삐져나온 옷
const K_UNDER := 6       # 검사복 안쪽 물건·옷 (돋보기로)

var overlay: Control
var bubble: PanelContainer
var bubble_label: Label
var bubble_time := 0.0

var p: Dictionary = {}
var body: VoxelBody
var iw := 0
var ih := 0
## 층별 칸: [{cells: Dictionary(Vector3i->Color), kind, index}]
var layers: Array = []
## 시점별 결과: {"front": {...}, "back": {...}}  각 {img_n, img_l, id_n, id_l, tex}
var views := {}
var art: PatientArt
var tex_cache := {}
var lens_layer: Control
var lens_mat: ShaderMaterial
var item_boxes := {}     # 시점 -> {index: Rect2i}
var cloth_box := {}      # 시점 -> Rect2i
var has_cloth := false

var facing := "front"
var flip := 1.0          # 돌릴 때 가로 폭 (1 -> 0 -> 1)
var flip_dir := 0.0
var yaw := 0.0            # 종이 인형처럼 도는 각도 (0 = 앞, PI = 뒤)
var yaw_target := 0.0
var spinning := false     # 휠버튼 / 드래그로 돌리는 중
var press_pos := Vector2.ZERO
var left_down := false
var left_dragged := false
var zoom := 0
var focus := Vector2.ZERO
var focus_target := Vector2.ZERO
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
var bob := 0.0
var shown := false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	lens_layer = Control.new()
	lens_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(lens_layer)
	lens_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform vec2 center = vec2(0.0);
uniform float radius = 46.0;
varying vec2 lp;
void vertex() {
	lp = VERTEX;
}
void fragment() {
	if (distance(lp, center) > radius) {
		discard;
	}
}
"""
	lens_mat.shader = sh
	lens_layer.material = lens_mat
	lens_layer.visible = false
	lens_layer.draw.connect(_draw_lens_layer)
	add_child(lens_layer)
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


# ------------------------------------------------------------------ 환자 만들기

func set_patient(patient: Dictionary) -> void:
	clear()
	p = patient
	body = VoxelBody.new(p)
	iw = body.W + M * 2
	ih = body.H + M * 2
	facing = "front"
	flip = 1.0
	flip_dir = 0.0
	yaw = 0.0
	yaw_target = 0.0
	spinning = false
	left_down = false
	walk = 0.0
	walk_dir = 0.0
	walk_done = Callable()
	zoom = 0
	focus_target = _home()
	focus = focus_target
	shown = true
	_rebuild()


func clear() -> void:
	shown = false
	layers.clear()
	views.clear()
	lens_on = false
	if bubble:
		bubble.visible = false
	queue_redraw()


func _home() -> Vector2:
	# 몸 전체가 보이는 기준: 그림 가운데, 발이 바닥 근처
	return Vector2(iw * 0.5, M + body.H - body.h * 0.52)


func _rebuild() -> void:
	layers.clear()
	var changed: bool = p.get("changed", false)
	var weird: bool = p.get("weird", false)
	layers.append({"cells": body.body_cells(), "kind": K_BODY, "index": -1})
	var street := {}
	if not changed:
		street = body.street_top_cells()
		street.merge(body.street_bottom_cells())
		layers.append({"cells": street, "kind": K_WEIRD if weird else K_STREET, "index": -1})
	else:
		layers.append({"cells": body.gown_cells(), "kind": K_GOWN, "index": -1})
	has_cloth = not changed and not weird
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
				if street.has(c):
					hidden = true
					break
			if hidden:
				continue
		item_cells.merge(cells)
		var k := K_ITEM if it["layer"] == "outer" else K_UNDER
		layers.append({"cells": cells, "kind": k, "index": i})
	if changed:
		var skip := item_cells.duplicate()
		for i in items.size():
			var it: Dictionary = items[i]
			if it["removed"] or it["kind"] != "layered":
				continue
			var parts := body.layered_cells(it, skip)
			layers.append({"cells": parts[0], "kind": K_UNDER, "index": i})
			if not parts[1].is_empty():
				layers.append({"cells": parts[1], "kind": K_ITEM, "index": i})
	for v in ["front", "back"]:
		views[v] = _project(v)
	art = PatientArt.new(body, M)
	tex_cache.clear()
	_compose()


## 정사영: 칸마다 가장 앞(또는 뒤)의 칸이 보입니다. 층 우선순위는 뒤에 쌓인 층이 이깁니다.
func _project(view: String) -> Dictionary:
	var n := iw * ih
	var depth_n := PackedInt32Array()
	var depth_l := PackedInt32Array()
	depth_n.resize(n)
	depth_l.resize(n)
	depth_n.fill(-100000)
	depth_l.fill(-100000)
	var col_n: Array[Color] = []
	var col_l: Array[Color] = []
	col_n.resize(n)
	col_l.resize(n)
	var id_n := PackedInt32Array()
	var id_l := PackedInt32Array()
	id_n.resize(n)
	id_l.resize(n)
	var back := view == "back"
	for li in layers.size():
		var L: Dictionary = layers[li]
		var kind: int = L["kind"]
		var cells: Dictionary = L["cells"]
		var code := li + 1
		for c in cells:
			var v: Vector3i = c
			var px := v.x + body.OX + M
			if back:
				px = (body.W - 1 - (v.x + body.OX)) + M
			var py := (body.H - 1 - v.y) + M
			if px < 0 or py < 0 or px >= iw or py >= ih:
				continue
			var k := py * iw + px
			var d := -v.z if back else v.z
			d = d * 4 + (1 if kind >= K_GOWN else 0)   # 같은 깊이면 옷·물건이 위로
			var col = cells[c]
			var cc: Color = col if col is Color else Color.WHITE
			if d >= depth_n[k]:
				depth_n[k] = d
				col_n[k] = cc
				id_n[k] = code
			if kind != K_GOWN and d >= depth_l[k]:
				depth_l[k] = d
				col_l[k] = cc
				id_l[k] = code
	var boxes := {}
	var boxes_n := {}
	var boxes_l := {}
	var cbox := Rect2i()
	var has_c := false
	for k in n:
		var pt := Vector2i(k % iw, k / iw)
		for pass_i in 2:
			var code: int = id_n[k] if pass_i == 0 else id_l[k]
			if code == 0:
				continue
			var L: Dictionary = layers[code - 1]
			var kind: int = L["kind"]
			if kind == K_ITEM or kind == K_UNDER:
				var idx: int = L["index"]
				var bx: Dictionary = boxes_n if pass_i == 0 else boxes_l
				bx[idx] = (bx[idx] as Rect2i).expand(pt) if bx.has(idx) else Rect2i(pt, Vector2i.ZERO)
				if pass_i == 0 or kind == K_UNDER:
					boxes[idx] = (boxes[idx] as Rect2i).expand(pt) if boxes.has(idx) else Rect2i(pt, Vector2i.ZERO)
			elif kind == K_STREET and pass_i == 0:
				cbox = cbox.expand(pt) if has_c else Rect2i(pt, Vector2i.ZERO)
				has_c = true
	return {"id_n": id_n, "id_l": id_l, "boxes": boxes, "boxes_n": boxes_n, "boxes_l": boxes_l, "cloth": cbox}


## 고해상도 그림은 필요할 때 한 번만 그립니다 (앞/뒤, 검사복 있음/돋보기 속)
func _tex(view: String, lens: bool) -> ImageTexture:
	var key := view + ("_l" if lens else "_n")
	if not tex_cache.has(key):
		var V: Dictionary = views[view]
		var img := art.render(view == "back", lens, V["boxes_l"] if lens else V["boxes_n"])
		tex_cache[key] = ImageTexture.create_from_image(img)
	return tex_cache[key]


func _compose() -> void:
	if views.is_empty():
		return
	_update_lens_layer()
	queue_redraw()


func _scale() -> float:
	return SCALES[zoom]


## 그림 왼쪽 위의 화면 좌표 (확대·이동·걸어오기 반영)
func _origin() -> Vector2:
	var sc := _scale()
	var c := Vector2(size.x * 0.5, size.y * (0.5 if zoom == 0 else 0.45))
	var o := c - focus * sc
	o.x += walk * size.x
	o.y -= bob
	return o.round()


func _to_pixel(at: Vector2) -> Vector2i:
	var sc := _scale()
	var org := _origin()
	var w := iw * sc
	var lx: float = (at.x - org.x - w * 0.5) / max(0.05, flip) + w * 0.5
	return Vector2i(floor(lx / sc), floor((at.y - org.y) / sc))


## 검사복으로 환복 (최초 1회 필수: 확정)
func change_clothes() -> void:
	p["changed"] = true
	_rebuild()


func remove_item(index: int) -> void:
	p["items"][index]["removed"] = true
	_rebuild()


# ------------------------------------------------------------------ 그리기

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#d3dee0"))
	if not shown or views.is_empty():
		return
	var tex := _tex(facing, false)
	var sc := _scale()
	var org := _origin()
	# 키 재는 눈금 (10cm마다, 칸 = 3cm)
	var foot_y := org.y + (M + body.H) * sc
	var rx := org.x - 8.0 * sc - walk * size.x
	var cm := sc / 3.0
	draw_rect(Rect2(rx - 6, foot_y - 200 * cm, 12, 200 * cm), Color("#eef3f4"))
	for i in 21:
		var yy := foot_y - i * 10 * cm
		var wlen := 10.0 if i % 5 == 0 else 5.0
		draw_rect(Rect2(rx - 6, yy - 1, wlen, 2), Color("#6b7c84"))
	# 바닥 그림자
	var cx := org.x + iw * sc * 0.5
	draw_set_transform(Vector2(cx, foot_y - 1.0 * sc), 0, Vector2(1, 0.22))
	draw_circle(Vector2.ZERO, body.W * 0.42 * sc, Color(0.42, 0.5, 0.53, 0.35))
	draw_set_transform(Vector2.ZERO)
	# 몸 (돌릴 때 가로로 접었다 펴기)
	var w := iw * sc * flip
	var k: float = lerp(0.72, 1.0, flip)      # 옆으로 누울수록 살짝 어둡게 (종이 인형 느낌)
	draw_texture_rect(tex, _body_rect(), false, Color(k, k, k))
	lens_layer.queue_redraw()


func _body_rect() -> Rect2:
	var sc := _scale()
	var org := _origin()
	var cx := org.x + iw * sc * 0.5
	var w := iw * sc * flip
	return Rect2(Vector2(cx - w * 0.5, org.y), Vector2(w, ih * sc))


## 돋보기: 검사복 없는 그림을 원 안에만 (셰이더로 잘라냄)
func _update_lens_layer() -> void:
	if lens_mat == null:
		return
	var on: bool = lens_on and p.get("changed", false) and shown
	lens_mat.set_shader_parameter("center", lens_pos)
	lens_mat.set_shader_parameter("radius", LENS_R)
	lens_layer.visible = on
	lens_layer.queue_redraw()


func _draw_lens_layer() -> void:
	if not lens_layer.visible or views.is_empty():
		return
	lens_layer.draw_rect(Rect2(lens_pos - Vector2(LENS_R, LENS_R), Vector2(LENS_R, LENS_R) * 2), Color("#d3dee0"))
	lens_layer.draw_texture_rect(_tex(facing, true), _body_rect(), false)


# ------------------------------------------------------------------ 입력

func _gui_input(event: InputEvent) -> void:
	if not enabled or not shown or walk_dir != 0.0:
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
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			# 짧게 누르면 터치, 끌면 돌리기 (앱에서는 손가락 드래그)
			if mb.pressed:
				left_down = true
				left_dragged = false
				press_pos = mb.position
			elif left_down:
				left_down = false
				if left_dragged:
					_end_spin()
				else:
					_click(mb.position)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				spinning = true
			else:
				_end_spin()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_in(mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_out()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if lens_on:
			lens_pos = mm.position
			_update_lens()
		if left_down and not left_dragged and mm.position.distance_to(press_pos) > 10.0:
			left_dragged = true
			spinning = true
		if spinning:
			yaw += mm.relative.x * 0.011
			yaw_target = yaw


func _end_spin() -> void:
	spinning = false
	# 손을 떼면 가까운 앞/뒤로 부드럽게 돌아옴
	yaw_target = round(yaw / PI) * PI


## A/D: 반 바퀴 돌리기 (앞 <-> 뒤)
func rotate_step(dir: int) -> void:
	if not shown:
		return
	yaw_target = round(yaw_target / PI) * PI + dir * PI
	Sfx.play("tick", 1.3)


func zoom_in(at: Vector2) -> void:
	if zoom >= 2 or not shown:
		return
	var px := _to_pixel(at)
	zoom += 1
	focus_target = Vector2(clamp(px.x, 0, iw), clamp(px.y, 0, ih)) + Vector2(0.5, 0.5)
	focus = focus_target
	_compose()
	Sfx.play("tick", 1.6)


func zoom_out() -> void:
	if zoom <= 0:
		return
	zoom -= 1
	if zoom == 0:
		focus_target = _home()
	focus = focus_target
	_compose()
	Sfx.play("tick", 1.1)


func pan(dy: float) -> void:
	if not shown:
		return
	focus_target.y = clamp(focus_target.y - dy / VoxelMesh.S, M, ih - M)


func _update_lens() -> void:
	_compose()
	overlay.queue_redraw()


func _click(at: Vector2) -> void:
	var px := _to_pixel(at)
	if px.x < 0 or px.y < 0 or px.x >= iw or px.y >= ih:
		return
	var V: Dictionary = views[facing]
	var k := px.y * iw + px.x
	var in_lens: bool = lens_on and at.distance_to(lens_pos) <= LENS_R and p.get("changed", false)
	var code: int = (V["id_l"] if in_lens else V["id_n"])[k]
	if code == 0:
		return
	if p.get("weird", false):
		touched.emit("weird", -1)
		return
	var L: Dictionary = layers[code - 1]
	match int(L["kind"]):
		K_ITEM, K_UNDER:
			touched.emit("item", int(L["index"]))
		K_STREET:
			touched.emit("change", -1)
		_:
			touched.emit("wrong", -1)


# ------------------------------------------------------------------ 움직임

func walk_in(done: Callable) -> void:
	if not shown:
		return
	walk = -0.9
	walk_target = 0.0
	walk_dir = 1.6
	walk_done = done


func walk_out(angry: bool, done: Callable) -> void:
	if not shown:
		done.call()
		return
	walk_target = -1.0 if angry else 1.0
	walk_dir = -2.2 if angry else 1.3
	walk_done = done
	yaw = 0.0
	yaw_target = 0.0
	if facing != "front":
		facing = "front"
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
	var moved := false
	if not spinning and abs(yaw - yaw_target) > 0.001:
		yaw = lerp(yaw, yaw_target, min(1.0, delta * 9.0))
		if abs(yaw - yaw_target) < 0.002:
			yaw = yaw_target
	var nf: float = abs(cos(yaw))
	var nface := "front" if cos(yaw) >= 0.0 else "back"
	if abs(nf - flip) > 0.0001 or nface != facing:
		flip = max(nf, 0.04)
		if nface != facing:
			facing = nface
			_compose()
		moved = true
	if focus.distance_to(focus_target) > 0.01:
		focus = focus.lerp(focus_target, min(1.0, delta * 10.0))
		moved = true
	if shown and walk_dir != 0.0:
		walk += walk_dir * delta * 0.6
		var arrived := (walk_dir > 0 and walk >= walk_target) or (walk_dir < 0 and walk <= walk_target)
		bob = abs(sin(t * 14.0)) * 6.0
		if arrived:
			walk = walk_target
			walk_dir = 0.0
			bob = 0.0
			if walk_done.is_valid():
				var cb := walk_done
				walk_done = Callable()
				cb.call()
		moved = true
	if shown and p.get("weird", false):
		var jit := 3.0 if int(t * 7.0) % 5 == 0 else 0.0
		if jit != bob:
			bob = jit
			moved = true
	if moved:
		queue_redraw()
		if lens_on:
			_compose()
	if bubble.visible:
		bubble_time -= delta
		if bubble_time <= 0:
			bubble.visible = false
		elif shown:
			var sp := head_screen() - Vector2(0, body.head_r.y * _scale() + 10)
			bubble.position = (sp - Vector2(bubble.size.x * 0.5, bubble.size.y + 6)).clamp(Vector2(8, 8), size - bubble.size - Vector2(8, 8))
	if glasses or lens_on:
		overlay.queue_redraw()


# ------------------------------------------------------------------ 안경 테두리, 돋보기 원

func _draw_overlay() -> void:
	if lens_on:
		overlay.draw_arc(lens_pos, LENS_R, 0, TAU, 40, UI.INK, 3.0)
		overlay.draw_arc(lens_pos, LENS_R + 3, 0, TAU, 40, Color(1, 1, 1, 0.8), 2.0)
		var hdl := lens_pos + Vector2(66, 66)
		overlay.draw_line(hdl, hdl + Vector2(40, 40), UI.INK, 9.0)
	if not glasses or not shown or p.get("weird", false) or flip < 0.99 or views.is_empty():
		return
	var V: Dictionary = views[facing]
	var rects: Array[Rect2] = []
	if has_cloth:
		rects.append(_screen_rect(V["cloth"]))
	var boxes: Dictionary = V["boxes"]
	for i in boxes:
		rects.append(_screen_rect(boxes[i]))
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
		var dirv: Vector2 = (b - a) / max(0.001, len)
		var s := -off
		var k := 0
		while s < len:
			var s0: float = max(0.0, s)
			var s1: float = min(len, s + dash)
			if s1 > s0:
				overlay.draw_line(a + dirv * s0, a + dirv * s1, c1 if k % 2 == 0 else c2, 3.0)
			s += dash
			k += 1


func _screen_rect(r: Rect2i) -> Rect2:
	var sc := _scale()
	var org := _origin()
	return Rect2(org + Vector2(r.position) * sc, Vector2(r.size + Vector2i.ONE) * sc)


## 머리 위치의 화면 좌표 (말풍선 등)
func head_screen() -> Vector2:
	if not shown:
		return size * 0.5
	var sc := _scale()
	var org := _origin()
	return org + Vector2(iw * 0.5, M + body.H - 1 - body.y_head) * sc
