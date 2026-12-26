extends Control
## 찬 물수건 도구 (2026-12-19 사용자: "찬 물수건으로 작업하자", "찬 물수건으로 닦아서 문신이 반딱반딱해지게").
## 가운데 칸(돋보기 아래, 엑스레이 모니터 위. 2026-12-23 사용자) 책상 위에 접혀 놓여 있다가, 꾹 눌러 끌어다 문신 위에 놓으면 닦아 줍니다.
## 문신은 그대로 남고, 젖어서 반질반질 빛나는 모습으로 바뀝니다 (character_stage.cool_item).
## 검사복 속 문신은 돋보기를 그 자리에 대 둔 채, 렌즈 안으로 끌어다 놓습니다.
## 문신이 아닌 곳에 놓으면 아무 일 없이 제자리로 돌아옵니다 (패널티 없음).
## 문신 기믹이 열리는 날(DB.TOWEL_STAGE)까지는 책상에 보이지 않습니다.
## 그림: 코드로 그린 도트 (책상 위 한 칸 2px, 다른 도구와 같은 굵기). assets/tools/cold_towel.png 를 넣으면 그 그림을 씁니다.

signal dropped(at: Vector2)     # 부모(근무 화면) 좌표, 물수건 가운데

const TEX_PATH := "res://assets/tools/cold_towel.png"
# 2026-12-26 사용자 "찬물수건만 도트가 너무 굵어" → 한 칸 3.5px → 2px (돋보기·모니터·안경·전화기와 같은 굵기), 칸 수를 늘려 더 촘촘히
const GRID := Vector2i(40, 23)
const TOP := 5                  # 위 5칸은 찬 기운이 피어오르는 자리
const DOCK_CELL := 2.0
const DRAG_CELL := 4.0
const BACK_SEC := 0.18
const OUTLINE := Color("#2e1920")     # 돋보기·안경 외곽선과 같은 진한 색
const BODY := Color("#e6f3f7")
const LIGHT := Color("#f7fcfd")
const STRIPE := Color("#8fc7dc")
const STRIPE_D := Color("#6fb0c8")
const SHADE := Color("#bcdbe6")
const SHADE_D := Color("#9cc6d6")
const FOLD := Color("#a9cfdc")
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
	m.fill_rect(Rect2i(Vector2i((Vector2(1, TOP) * DOCK_CELL).round()), Vector2i((Vector2(GRID.x - 2, GRID.y - TOP) * DOCK_CELL).round())), Color.WHITE)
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
		draw_rect(Rect2(Vector2(3, 4) + Vector2(cell, cell * TOP), size - Vector2(cell * 2, cell * TOP)), Color(0.15, 0.1, 0.06, 0.22))
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		return
	# 접힌 수건 (TOP 아래): 두 겹으로 접힌 몸통, 둥근 모서리에 진한 외곽선
	var x0 := 1
	var x1 := GRID.x - 2
	var y0 := TOP
	var y1 := GRID.y - 1
	var fold := y0 + 9                 # 접힌 선
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var corner := (x == x0 or x == x1) and (y == y0 or y == y1)
			if corner:
				continue
			var edge := x == x0 or x == x1 or y == y0 or y == y1
			var c := BODY
			if edge:
				c = OUTLINE
			elif y == fold:
				c = FOLD
			elif y == fold + 1:
				c = SHADE                       # 아래 겹 위쪽에 진 그늘
			elif y == y0 + 1 or (x == x0 + 1 and y < fold):
				c = LIGHT                       # 위 겹 윗면에 받은 빛
			elif y == y1 - 1:
				c = SHADE_D
			elif x == x1 - 1:
				c = SHADE
			elif y < fold and (x == 29 or x == 30 or x == 33):
				c = STRIPE if x != 30 else STRIPE_D     # 위 겹 줄무늬
			elif y > fold and (x == 6 or x == 9 or x == 10):
				c = STRIPE if x != 10 else STRIPE_D     # 아래 겹 줄무늬
			elif (x + y * 3) % 7 == 0 and y != fold - 1:
				c = BODY.darkened(0.035)        # 올 결
			_cell(x, y, c)
	# 물방울 (젖은 수건): 하얀 점 아래 옅은 그늘
	for d in [Vector2i(12, 8), Vector2i(21, 11), Vector2i(17, 17), Vector2i(26, 19), Vector2i(35, 9)]:
		_cell(d.x, d.y, DROP)
		_cell(d.x, d.y + 1, SHADE)
	# 찬 기운: 작은 김 세 줄기가 천천히 오르내림
	for i in 3:
		var x := 9 + i * 10
		var ph := fmod(t * 0.9 + i * 0.37, 1.0)
		var y := TOP - 2 - int(ph * float(TOP - 1))
		var a := 1.0 - ph
		if y >= 0:
			var wob := int(round(sin((ph + i) * 6.0)))
			draw_rect(Rect2(Vector2(x + wob, y) * cell, Vector2(cell, cell) * 2.0), Color(FROST, 0.75 * a))
			draw_rect(Rect2(Vector2(x + wob + 2, y + 1) * cell, Vector2(cell, cell)), Color(FROST, 0.45 * a))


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
