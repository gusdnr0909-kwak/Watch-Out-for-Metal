extends Control
## 엑스레이 열람 모니터 (2026-12-14 사용자).
## 그림은 사용자가 준 이미지(assets/tools/xray_monitor_off.png · _on.png, tools/prep_monitor.py 로 꼭 맞게 자름).
## 책상 위(돋보기 · 찬 물수건 아래, 안경은 그 아래)에 작게 놓여 있다가, 누르면 켜지면서 크게 올라와 그 환자의 엑스레이를 보여 줍니다.
## 다시 누르거나 다른 곳을 누르면 꺼져 제자리로 돌아갑니다. 무료이고, 보는 동안에도 근무 시계는 흐릅니다.
## 화면 속 사진은 부위별 도트 네 장(tools/make_xrays.py)을 돌려 쓰고, 파편(순백 점)만 환자마다 다르게 찍습니다.
## 금속 파편 기믹이 열리는 날(DB.XRAY_STAGE)까지는 어둡게 잠겨 있습니다 (이유 문구는 쓰지 않음).

signal opened
signal docked      # 꺼져서 책상 위 제자리로 다 내려옴

const OFF := preload("res://assets/tools/xray_monitor_off.png")
const ON := preload("res://assets/tools/xray_monitor_on.png")
const FILMS := {
	"eyes": preload("res://assets/tools/xray_eyes.png"),
	"thigh": preload("res://assets/tools/xray_thigh.png"),
	"forearm": preload("res://assets/tools/xray_forearm.png"),
	"back": preload("res://assets/tools/xray_back.png"),
}
const SCREEN := Rect2(23, 40, 244, 319)     # 그림 안 검은 화면 칸 (prep_monitor.py 출력)
const CELL := 3.0                            # 엑스레이 한 칸 = 화면 3픽셀 (80x104 칸 → 240x312)
const DOCK_SCALE := 0.24      # 2026-12-19 찬 물수건이 들어오며 0.34 → 0.24 (안경은 늘 맨 아래, 전화기 바로 위)
const OPEN_SEC := 0.16
const SPARK := Color("#ffffff")              # 파편: 뼈(가장 밝아도 회백색)보다 밝은 순백
const INFO := Color("#4fb8ad")               # 화면 글자: 파편과 헷갈리지 않게 어두운 청록
const GLOW := Color("#9ffff1")

var dock_pos := Vector2.ZERO      # 책상 위 제자리 (부모 좌표, 왼쪽 위)
var open_pos := Vector2.ZERO      # 켰을 때 자리 (부모 좌표, 왼쪽 위)
var locked := true                # 아직 열리지 않은 날
var usable := false               # 근무 중이고 볼 환자가 있을 때만 켜짐 (근무 화면이 매 프레임 알려 줌)
var glasses := false              # 안경 치트: 파편이 찍힌 환자면 모니터와 점이 청록으로 빛남
var on := false
var k := 0.0                      # 0 = 책상 위, 1 = 다 올라옴
var lit := 0.0                    # 화면이 켜지는 연출 (0 → 1)
var t := 0.0
var p: Dictionary = {}
var img: Image
var _tap_ms := -1000


func _ready() -> void:
	img = OFF.get_image()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_place()


func set_patient(patient: Dictionary) -> void:
	p = patient
	close(true)


## 2026-12-18 사용자 "엑스레이 도구 그림은 나중에 나오게": 열리기 전(잠긴 날)에는 책상에 아예 안 보임
func set_locked(v: bool) -> void:
	locked = v
	visible = not v
	mouse_default_cursor_shape = Control.CURSOR_ARROW if v else Control.CURSOR_POINTING_HAND
	queue_redraw()


func open() -> void:
	if on or locked or not usable or p.is_empty():
		return
	on = true
	lit = 0.0
	Sfx.play("xray_on")
	opened.emit()


func close(silent := false) -> void:
	if not on:
		return
	on = false
	if not silent:
		Sfx.play("xray_off")


## 이 환자 사진에 파편이 찍혀 있는지
func has_dots() -> bool:
	return not ((p.get("xray", {}) as Dictionary).get("dots", []) as Array).is_empty()


## 안경을 꼈을 때 모니터가 빛날 환자: 파편이 찍혀 있거나, 확인 누락을 따지는 규칙이면 아직 안 본 확인 대상
func _wants_look() -> bool:
	if DB.XRAY_SKIP_PENALTY and p.get("xray_need", false):
		return not p.get("xray_seen", false) or has_dots()
	return has_dots()


## 책상 위에 놓인 모양 (자리 자국 tool_dents.gd 에 씀)
func dock_mask() -> Image:
	return preload("res://scripts/work/tool_dents.gd").mask_of(img, Vector2(OFF.get_size()) * DOCK_SCALE)


func _place() -> void:
	var e := ease(k, 0.35) if on else k * k
	var sc := lerpf(DOCK_SCALE, 1.0, e)
	size = Vector2(OFF.get_size()) * sc
	position = dock_pos.lerp(open_pos, e).round()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if k >= 1.0 else CanvasItem.TEXTURE_FILTER_LINEAR


func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	if on and not usable:
		close(true)           # 촬영이 시작되거나 근무가 끝나면 스스로 꺼짐
	var want := 1.0 if on else 0.0
	if k != want:
		k = move_toward(k, want, delta / OPEN_SEC)
		_place()
		if k <= 0.0:
			docked.emit()
	if on and k >= 1.0 and lit < 1.0:
		lit = minf(1.0, lit + delta / 0.22)
	queue_redraw()


## 그림이 있는 곳만 눌림 (투명한 모서리·받침대 옆은 아래로 지나감)
func _has_point(point: Vector2) -> bool:
	var q := point / maxf(0.001, size.x / float(OFF.get_width()))
	if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
		return false
	return img.get_pixelv(Vector2i(q)).a > 0.25


func _gui_input(event: InputEvent) -> void:
	var press: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if not press:
		return
	accept_event()
	# 터치 한 번이 터치·마우스 두 번으로 들어와도 한 번만 (켜자마자 꺼지지 않게)
	var now := Time.get_ticks_msec()
	if now - _tap_ms < 150:
		return
	_tap_ms = now
	if on:
		close()
	else:
		open()


## 켜져 있을 때 모니터 밖을 누르면 꺼짐. 누른 것은 그대로 아래로 전달됨 (사진 보고 바로 [진료과로 이관]을 누를 수 있게)
func _input(event: InputEvent) -> void:
	if not on or not is_visible_in_tree():
		return
	var at := Vector2.INF
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		at = (event as InputEventMouseButton).position
	elif event is InputEventScreenTouch and event.pressed:
		at = (event as InputEventScreenTouch).position
	if at == Vector2.INF:
		return
	var local := get_global_transform_with_canvas().affine_inverse() * at
	if not _has_point(local):
		close()


func _draw() -> void:
	var sc := size.x / float(OFF.get_width())
	var full := Rect2(Vector2.ZERO, size)
	# 책상 위 그림자 (돋보기와 같은 느낌). 올라올수록 멀리, 옅게
	draw_texture_rect(OFF, Rect2(Vector2(3, 4) + Vector2(5, 7) * k, size), false, Color(0.15, 0.1, 0.06, 0.22 - 0.06 * k))
	var body := Color(0.5, 0.52, 0.56) if locked else Color.WHITE
	draw_texture_rect(ON if on else OFF, full, false, body)
	# 안경: 파편이 찍힌 환자면 꺼져 있는 모니터 둘레에 청록 빛이 흐름
	if glasses and not locked and not on and k <= 0.0 and _wants_look():
		var pulse := 0.5 + 0.5 * sin(t * 5.0)
		for i in 3:
			draw_rect(full.grow(1.0 + i * 2.0), Color(GLOW, (0.9 - i * 0.25) * (0.65 + 0.35 * pulse)), false, 2.0)
	if k <= 0.0:
		return
	# ---- 화면 ----
	var scr := Rect2(SCREEN.position * sc, SCREEN.size * sc)
	var cell := CELL * sc
	var film := Rect2(scr.position + (scr.size - Vector2(80, 104) * cell) * 0.5, Vector2(80, 104) * cell)
	if k < 1.0:
		# 올라오는 동안: 화면 가운데에 가로줄 하나 (켜지는 중)
		draw_rect(Rect2(scr.position.x + scr.size.x * 0.2, scr.get_center().y - 1.0, scr.size.x * 0.6, 2.0), Color(INFO, 0.7 * k))
		return
	if p.get("weird", false):
		_draw_noise(film, cell)
	else:
		var x: Dictionary = p.get("xray", {})
		var part := str(x.get("part", "back"))
		draw_texture_rect(FILMS.get(part, FILMS["back"]), film, false)
		var around := Rect2()
		for d in x.get("dots", []):
			var shape: Array = DB.XRAY_SHAPES[int(d[2]) % DB.XRAY_SHAPES.size()]
			var o := film.position + Vector2(float(d[0]), float(d[1])) * cell
			for c in shape:
				draw_rect(Rect2(o + Vector2(float(c[0]), float(c[1])) * cell, Vector2(cell, cell)), SPARK)
			var box := Rect2(o, Vector2(cell, cell) * 3.0)
			around = box if around.size == Vector2.ZERO else around.merge(box)
		# 안경: 파편 무리를 청록 테두리 하나로 짚어 줌
		if glasses and around.size != Vector2.ZERO:
			draw_rect(around.grow(cell * 2.0), Color(GLOW, 0.6 + 0.4 * sin(t * 6.0)), false, 2.0)
		# 사진 정보: 차트와 같은 번호, 부위 이름 (밝은 뼈 위에서도 읽히게 어두운 띠를 깔고)
		var f := UI.small()
		draw_rect(Rect2(scr.position, Vector2(scr.size.x, 22.0)), Color(0.0, 0.02, 0.03, 0.72))
		draw_string(f, scr.position + Vector2(7, 16), "No. %05d" % (int(p.get("seed", 0)) % 100000), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INFO)
		draw_string(f, scr.position + Vector2(0, 16), Lang.t(str(DB.XRAY_LABEL.get(part, ""))), HORIZONTAL_ALIGNMENT_RIGHT, scr.size.x - 7.0, 12, INFO)
	# 켜지는 순간: 위아래에서 열리는 검은 막 + 밝은 줄
	if lit < 1.0:
		var gap := scr.size.y * 0.5 * (1.0 - ease(lit, 0.4))
		draw_rect(Rect2(scr.position, Vector2(scr.size.x, gap)), Color.BLACK)
		draw_rect(Rect2(scr.position.x, scr.end.y - gap, scr.size.x, gap), Color.BLACK)
		draw_rect(Rect2(scr.position.x, scr.position.y + gap - 1.0, scr.size.x, 2.0), Color(INFO, 1.0 - lit))
		draw_rect(Rect2(scr.position.x, scr.end.y - gap - 1.0, scr.size.x, 2.0), Color(INFO, 1.0 - lit))


## 이상한 캐릭터: 사진이 잡히지 않고 지직거림
func _draw_noise(film: Rect2, cell: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(t * 14.0)
	var step := cell * 4.0
	var y := film.position.y
	while y < film.end.y - 0.5:
		var x := film.position.x
		while x < film.end.x - 0.5:
			var v := rng.randf()
			if v > 0.45:
				var c := Color(0.69, 0.29, 0.85) if v > 0.96 else Color(v * 0.5, v * 0.55, v * 0.6)
				draw_rect(Rect2(x, y, step, step), c)
			x += step
		y += step
	draw_string(UI.small(), film.position + Vector2(5, 14), "No. ?????", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INFO, 0.9))
