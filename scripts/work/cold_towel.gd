extends Control
## 찬 물수건 도구 (2026-12-19 사용자: "찬 물수건으로 작업하자", "찬 물수건으로 닦아서 문신이 반딱반딱해지게").
## 가운데 칸(돋보기 아래, 엑스레이 모니터 위. 2026-12-23 사용자) 책상 위에 접혀 놓여 있다가, 꾹 눌러 끌어다 문신 위에 놓으면 닦아 줍니다.
## 문신은 그대로 남고, 젖어서 반질반질 빛나는 모습으로 바뀝니다 (character_stage.cool_item).
## 검사복 속 문신은 돋보기를 그 자리에 대 둔 채, 렌즈 안으로 끌어다 놓습니다.
## 문신이 아닌 곳에 놓으면 아무 일 없이 제자리로 돌아옵니다 (패널티 없음).
## 문신 기믹이 열리는 날(DB.TOWEL_STAGE)까지는 책상에 보이지 않습니다.
## 그림: 코드로 그린 도트 (CELL 픽셀 한 칸). assets/tools/cold_towel.png 를 넣으면 그 그림을 씁니다.

signal dropped(at: Vector2)     # 부모(근무 화면) 좌표, 물수건 가운데

const TEX_PATH := "res://assets/tools/cold_towel.png"
const GRID := Vector2i(24, 15)
const DOCK_CELL := 3.5
const DRAG_CELL := 6.0
const BACK_SEC := 0.18
const BODY := Color("#e3f1f6")
const STRIPE := Color("#8fc7dc")
const SHADE := Color("#b6d6e2")
const EDGE := Color("#5f97ad")
const FOLD := Color("#c9e3ec")
const DROP := Color("#ffffff")
const FROST := Color("#d9f6ff")

var dock_pos := Vector2.ZERO    # 책상 위 제자리 (부모 좌표, 왼쪽 위)
var locked := true
var usable := false             # 근무 중이고 환자가 있을 때만 집을 수 있음 (근무 화면이 매 프레임 알려 줌)
var dragging := false
var cell := DOCK_CELL
var tex: Texture2D
var tw: Tween
var t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	if ResourceLoader.exists(TEX_PATH):
		tex = load(TEX_PATH)
	dock(true)


## 문신 기믹 전에는 책상에 없음 (엑스레이 모니터와 같은 방식)
func set_locked(v: bool) -> void:
	locked = v
	visible = not v
	if v:
		dock(true)


func dock(instant := false) -> void:
	dragging = false
	if tw:
		tw.kill()
	var from := position
	cell = DOCK_CELL
	size = Vector2(GRID) * cell
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if instant:
		position = dock_pos
	else:
		position = from
		tw = create_tween()
		tw.tween_property(self, "position", dock_pos, BACK_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	queue_redraw()


## 책상 위에 접혀 놓인 모양 (자리 자국 tool_dents.gd 에 씀). 피어오르는 김은 빼고 몸통만
func dock_mask() -> Image:
	var sz := Vector2(GRID) * DOCK_CELL
	if tex:
		return preload("res://scripts/work/tool_dents.gd").mask_of(tex.get_image(), sz)
	var m := Image.create(roundi(sz.x), roundi(sz.y), false, Image.FORMAT_RGBA8)
	m.fill_rect(Rect2i(Vector2i((Vector2(1, 3) * DOCK_CELL).round()), Vector2i((Vector2(GRID.x - 2, GRID.y - 3) * DOCK_CELL).round())), Color.WHITE)
	return m


func center() -> Vector2:
	return position + size * 0.5


func _process(delta: float) -> void:
	t += delta
	if visible:
		queue_redraw()      # 찬 기운이 피어오르는 작은 움직임


func _gui_input(event: InputEvent) -> void:
	if locked:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		var m: Vector2 = position + mb.position
		if mb.pressed:
			if not usable:
				return
			if tw:
				tw.kill()
			dragging = true
			cell = DRAG_CELL
			size = Vector2(GRID) * cell
			Sfx.play("tick", 0.8)
			_follow(m)
			accept_event()
		elif dragging:
			dragging = false
			var at := center()
			accept_event()
			dropped.emit(at)
			dock()
	elif event is InputEventMouseMotion and dragging:
		_follow(position + (event as InputEventMouseMotion).position)
		accept_event()


func _follow(m: Vector2) -> void:
	var view := (get_parent() as Control).size
	var c := m.clamp(Vector2.ZERO, view)
	position = (c - size * 0.5).round()
	queue_redraw()


func _cell(x: int, y: int, c: Color) -> void:
	draw_rect(Rect2(Vector2(x, y) * cell, Vector2(cell, cell)), c)


func _draw() -> void:
	if not dragging:
		draw_rect(Rect2(Vector2(3, 4) + Vector2(cell, cell * 3), size - Vector2(cell * 2, cell * 3)), Color(0.15, 0.1, 0.06, 0.2))
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		return
	# 접힌 수건: 위 3칸은 찬 기운이 피어오르는 자리, 그 아래 두 겹으로 접힌 몸통
	var top := 3
	for y in range(top, GRID.y):
		for x in range(1, GRID.x - 1):
			var c := BODY
			var yy := y - top
			if yy == 0 or y == GRID.y - 1 or x == 1 or x == GRID.x - 2:
				c = EDGE
			elif yy == 5:
				c = FOLD.darkened(0.12)        # 접힌 선
			elif yy > 5 and (x == 4 or x == 6):
				c = STRIPE                     # 아래 겹의 줄무늬
			elif yy < 5 and (x == 18 or x == 20):
				c = STRIPE                     # 위 겹의 줄무늬
			elif y == GRID.y - 2 or x == GRID.x - 3:
				c = SHADE
			_cell(x, y, c)
	# 물방울 (젖은 수건)
	for d in [Vector2i(8, 5), Vector2i(13, 7), Vector2i(10, 10), Vector2i(16, 11)]:
		_cell(d.x, d.y, DROP)
	# 찬 기운: 작은 김 세 줄기가 천천히 오르내림
	for i in 3:
		var x := 6 + i * 6
		var ph := fmod(t * 0.9 + i * 0.37, 1.0)
		var y := 2 - int(ph * 3.0)
		var a := 1.0 - ph
		if y >= 0:
			draw_rect(Rect2(Vector2(x, y) * cell, Vector2(cell, cell)), Color(FROST, 0.75 * a))
			draw_rect(Rect2(Vector2(x + 1, y + 1) * cell, Vector2(cell, cell)), Color(FROST, 0.45 * a))


## 문신을 손으로 눌렀을 때: 책상 위 물수건이 톡 튀며 "나를 써" 하고 알려 줌
func nudge() -> void:
	if locked or dragging:
		return
	if tw:
		tw.kill()
	position = dock_pos
	tw = create_tween()
	tw.tween_property(self, "position", dock_pos + Vector2(0, -10), 0.09).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position", dock_pos, 0.16).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
