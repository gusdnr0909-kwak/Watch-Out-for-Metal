extends Control
## 크레딧 이스터에그: 만든 사람 캐릭터 (2026-12-10 사용자 요청)
## - 근무 화면 환자처럼 정면/후면이 종이 보드처럼 돎.
## - A/D: 화면의 모든 인형이 같은 방향으로 함께 반 바퀴. 마우스 끌기·터치: 각자 돌림, 놓으면 앞/뒤로 착.
## - 돌 때마다 반짝이는 빛 (별 조각 + 옆면을 지날 때 번쩍).

var front: Texture2D
var back: Texture2D
var yaw := 0.0
var target := 0.0
var dragging := false
var drag_x := 0.0
var drag_yaw := 0.0
var t := 0.0
var sparks := []           # {pos, vel, life, max, size, col}
var flash := 0.0
var last_side := 1
var rng := RandomNumberGenerator.new()

const TURN_SPEED := 7.0     # 착 붙을 때 빠르기
const SPARK_COLS := [Color("#ffffff"), Color("#9ffff1"), Color("#2de0c8"), Color("#ffe9a8")]


func setup(front_path: String, back_path: String) -> void:
	front = load(front_path)
	back = load(back_path)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	rng.randomize()


func turn(dir: int) -> void:
	# 반 바퀴 (지금 향한 쪽 기준으로 다음 면)
	target = (round(target / PI) + dir) * PI
	_burst(10)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			dragging = true
			drag_x = ev.position.x
			drag_yaw = yaw
		else:
			dragging = false
			var before := target
			target = round(yaw / PI) * PI
			if not is_equal_approx(before, target) or absf(yaw - drag_yaw) > 0.3:
				_burst(10)
		accept_event()
	elif ev is InputEventMouseMotion and dragging:
		yaw = drag_yaw + (ev.position.x - drag_x) * 0.018
		target = yaw
		accept_event()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_A:
			turn(-1)
		elif ev.keycode == KEY_D:
			turn(1)


func _process(delta: float) -> void:
	t += delta
	if not dragging:
		yaw = lerpf(yaw, target, 1.0 - exp(-TURN_SPEED * delta))
		if absf(yaw - target) < 0.002:
			yaw = target
	var side := 1 if cos(yaw) >= 0.0 else -1
	if side != last_side:
		last_side = side
		flash = 1.0          # 옆면을 지나는 순간 번쩍
		_burst(6)
	flash = maxf(0.0, flash - delta * 3.0)
	for s in sparks:
		s["life"] -= delta
		s["pos"] += s["vel"] * delta
		s["vel"] *= 0.94
	sparks = sparks.filter(func(s): return s["life"] > 0.0)
	queue_redraw()


func _burst(n: int) -> void:
	var c := size * 0.5
	for i in n:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(0.15, 0.45)
		var p := c + Vector2(cos(ang) * size.x * r, sin(ang) * size.y * r * 0.9)
		sparks.append({"pos": p, "vel": Vector2(rng.randf_range(-30, 30), rng.randf_range(-90, -30)),
			"life": rng.randf_range(0.5, 0.95), "max": 0.95, "size": rng.randf_range(5.0, 11.0),
			"col": SPARK_COLS[rng.randi() % SPARK_COLS.size()]})


func _draw() -> void:
	if front == null:
		return
	var tex: Texture2D = front if cos(yaw) >= 0.0 else back
	var ts := tex.get_size()
	var sc := minf(size.x / ts.x, size.y / ts.y)
	var w := ts.x * sc
	var h := ts.y * sc
	var k := absf(cos(yaw))
	var ww := maxf(2.0, w * k)
	var x0 := (size.x - ww) * 0.5
	var y0 := size.y - h
	# 발밑 그림자 (납작한 타원)
	draw_set_transform(Vector2(size.x * 0.5, size.y - 6), 0.0, Vector2(1.0, 0.22))
	draw_circle(Vector2.ZERO, w * 0.3, Color(0, 0, 0, 0.13))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_texture_rect(tex, Rect2(x0, y0, ww, h), false)
	# 옆면을 지날 때 번쩍 + 세로 빛줄기
	if flash > 0.0:
		var cx := size.x * 0.5
		for i in 5:
			var gw := 6.0 + i * 10.0
			draw_rect(Rect2(cx - gw * 0.5, y0, gw, h), Color(0.75, 1.0, 0.97, 0.16 * flash * (1.0 - i * 0.18)))
	# 반짝이 별
	for s in sparks:
		var a: float = clampf(s["life"] / 0.5, 0.0, 1.0)
		var grow: float = 1.0 - (s["life"] / s["max"])
		var r: float = s["size"] * (0.5 + 0.8 * sin(minf(1.0, grow * 1.6) * PI * 0.5))
		_star(s["pos"], r, Color(s["col"], a))


func _star(p: Vector2, r: float, c: Color) -> void:
	var thin := maxf(1.0, r * 0.18)
	draw_line(p - Vector2(r, 0), p + Vector2(r, 0), c, thin)
	draw_line(p - Vector2(0, r), p + Vector2(0, r), c, thin)
	draw_line(p - Vector2(r, r) * 0.45, p + Vector2(r, r) * 0.45, Color(c, c.a * 0.6), maxf(1.0, thin * 0.7))
	draw_line(p - Vector2(r, -r) * 0.45, p + Vector2(r, -r) * 0.45, Color(c, c.a * 0.6), maxf(1.0, thin * 0.7))
	draw_circle(p, thin * 1.2, Color(1, 1, 1, c.a))
