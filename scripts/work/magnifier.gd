extends Control
## 돋보기 도구 (2026-12-05 사용자 지시).
## 그림은 사용자가 준 이미지(assets/tools/magnifier.png, tools/prep_magnifier.py로 렌즈만 투명하게 처리).
## 트레이에서 끌어 옮기면 렌즈 안으로 검사복 속이 보이고, 렌즈 안을 클릭하면 아래 환자에게 전달됩니다.
## 트레이 근처에 놓으면 제자리로 착 붙습니다.

signal docked_changed(is_docked: bool)

const TEX := preload("res://assets/tools/magnifier.png")
const LENS_C := Vector2(129.3, 133.4)   # 이미지 안 렌즈 중심 (prep_magnifier.py 출력)
const LENS_R := 92.0                    # character_stage.LENS_R 과 같음
const DOCK_SCALE := 0.35
const SNAP_GROW := 50.0

var tray_rect := Rect2()     # 부모(근무 화면) 좌표
var docked := true
var dragging := false
var grab := Vector2.ZERO     # 이미지 좌표에서 잡은 점
var sc := DOCK_SCALE
var img: Image


func _ready() -> void:
	img = TEX.get_image()
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dock()


func dock() -> void:
	docked = true
	dragging = false
	sc = DOCK_SCALE
	size = TEX.get_size() * sc
	position = (tray_rect.get_center() - size * 0.5).round()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # 트레이 위 작은 그림은 부드럽게
	queue_redraw()
	docked_changed.emit(true)


## 렌즈 중심을 부모 좌표 at 에 두고 꺼내 놓기 (스크린샷용)
func place_lens_at(at: Vector2) -> void:
	docked = false
	sc = 1.0
	size = TEX.get_size()
	position = (at - LENS_C).round()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()
	docked_changed.emit(false)


## 책상 위 제자리 (부모 좌표). 자리 자국(tool_dents.gd)에 씀
func dock_rect() -> Rect2:
	var sz := Vector2(TEX.get_size()) * DOCK_SCALE
	return Rect2((tray_rect.get_center() - sz * 0.5).round(), sz)


func dock_mask() -> Image:
	return preload("res://scripts/work/tool_dents.gd").mask_of(img, dock_rect().size)


func lens_center() -> Vector2:
	return position + LENS_C * sc


## 렌즈 유리 부분은 클릭이 아래(환자)로 지나가게, 테와 손잡이만 잡힘
func _has_point(point: Vector2) -> bool:
	var tp := point / sc
	if tp.x < 0 or tp.y < 0 or tp.x >= img.get_width() or tp.y >= img.get_height():
		return false
	if not docked and tp.distance_to(LENS_C) < LENS_R - 4.0:
		return false
	return img.get_pixelv(Vector2i(tp)).a > 0.25


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		var m: Vector2 = position + mb.position      # 부모(근무 화면) 좌표
		if mb.pressed:
			grab = mb.position / sc
			dragging = true
			if docked:
				docked = false
				sc = 1.0
				size = TEX.get_size()
				texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # 꺼낸 실물 크기는 도트 그대로
				docked_changed.emit(false)
			Sfx.play("tick", 0.8)
			_follow(m)
			accept_event()
		elif dragging:
			dragging = false
			var near := tray_rect.grow(SNAP_GROW)
			if near.has_point(m) or near.has_point(lens_center()):
				dock()
				Sfx.play("tick", 1.4)
			accept_event()
	elif event is InputEventMouseMotion and dragging:
		_follow(position + (event as InputEventMouseMotion).position)
		accept_event()


func _follow(m: Vector2) -> void:
	var view := (get_parent() as Control).size
	var p := m - grab * sc
	# 렌즈 중심이 화면 밖으로 나가지 않게
	var c := p + LENS_C * sc
	c = c.clamp(Vector2.ZERO, view)
	position = (c - LENS_C * sc).round()
	queue_redraw()


func _draw() -> void:
	if docked:
		# 책상 위에 놓인 그림자
		draw_texture_rect(TEX, Rect2(Vector2(3, 4), size), false, Color(0.15, 0.1, 0.06, 0.22))
	draw_texture_rect(TEX, Rect2(Vector2.ZERO, size), false)
