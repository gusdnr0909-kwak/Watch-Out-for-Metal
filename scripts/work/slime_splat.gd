extends Control
## 118번 슬라임 (2026-12-21 사용자: "118번은 클릭할때마다 화면에 점액질이 튀게 하자").
## 몸을 누른 자리에서 점액 덩이가 튀어나와 화면 여기저기에 철썩 붙고, 천천히 흘러내리다 사라집니다.
## 근무 화면(과 도감 상세 보기) 맨 위에 얹는 투명한 층이고, 누르는 것은 그대로 통과합니다. 보드판 글씨를 가리는 것까지가 기믹.
## 덩이 수·머무는 시간·색은 DB.SLIME_* (Claude 판단). 그림 파일 없이 4px 계단 도트로 그림.

const Q := 4.0                 # 도트 한 칸 (화면 px)
const ALPHA := 0.86            # 붙은 덩이의 진하기 (뒤 글씨가 살짝 비침)

var blobs: Array = []
var landed_total := 0          # 지금까지 화면에 붙은 덩이 수 (점검용)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_mode = Node.PROCESS_MODE_ALWAYS       # 일시 정지 창이 떠도 붙은 점액은 마저 흘러내림
	set_process(false)


## at = 이 층의 좌표. 누를 때마다 DB.SLIME_SPLAT_N 개: 두 덩이는 누른 자리 가까이, 나머지는 화면 아무 데나
## n·colors 를 주면 그 수·그 색으로 (120번 업보를 처치할 때 화면에 튀는 피: colors = [몸, 밝은 곳, 반짝임, 테두리])
func splat(at: Vector2, n := -1, colors: Array = DB.SLIME_COLORS) -> void:
	if n < 0:
		n = randi_range(int(DB.SLIME_SPLAT_N[0]), int(DB.SLIME_SPLAT_N[1]))
	for i in n:
		var near := i < 2
		var to := at + Vector2.from_angle(randf() * TAU) * randf_range(36.0, 120.0)
		if not near:
			to = Vector2(randf_range(0.04, 0.96) * size.x, randf_range(0.06, 0.82) * size.y)
		var r := randf_range(13.0, 22.0) if near else randf_range(17.0, 31.0)
		# 철썩 퍼진 모양: 가운데 덩이 + 둘레에 겹친 작은 덩이 몇 개 + 멀리 튄 방울
		var lobes := [[Vector2.ZERO, r]]
		for k in randi_range(3, 5):
			lobes.append([Vector2.from_angle(randf() * TAU) * r * randf_range(0.55, 0.95), r * randf_range(0.35, 0.6)])
		var dots := []
		for k in randi_range(2, 4):
			dots.append([Vector2.from_angle(randf() * TAU) * r * randf_range(1.45, 2.3), randf_range(3.0, 6.5)])
		# 흘러내리는 줄기: 하나나 둘
		var drips := []
		for k in randi_range(1, 2):
			drips.append([randf_range(-0.5, 0.5) * r, randf_range(0.9, 3.4) * r, randf_range(0.16, 0.26) * r + 3.0, randf_range(0.0, 0.5)])
		blobs.append({"from": at, "to": to, "t": -0.02 * i, "fly": clampf(at.distance_to(to) / 2600.0, 0.08, 0.26),
			"r": r, "lobes": lobes, "dots": dots, "drips": drips, "life": float(DB.SLIME_SPLAT_SEC) * randf_range(0.8, 1.15), "hit": false, "colors": colors})
	while blobs.size() > int(DB.SLIME_SPLAT_MAX):
		blobs.pop_front()
	set_process(true)
	queue_redraw()


func clear() -> void:
	blobs.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	for b in blobs:
		b["t"] += delta
		if not b["hit"] and b["t"] >= b["fly"]:
			b["hit"] = true
			landed_total += 1
	blobs = blobs.filter(func(b): return b["t"] < float(b["fly"]) + float(b["life"]))
	if blobs.is_empty():
		set_process(false)
	queue_redraw()


## 4px 계단으로 그리는 둥근 덩이
func _disc(c: Vector2, r: float, col: Color) -> void:
	var n := int(ceil(r / Q))
	for j in range(-n, n):
		var y := (j + 0.5) * Q
		var half: float = floor(sqrt(maxf(0.0, r * r - y * y)) / Q) * Q
		if half > 0.0:
			draw_rect(Rect2(snappedf(c.x - half, Q), snappedf(c.y + j * Q, Q), half * 2.0, Q), col)


func _draw() -> void:
	for b in blobs:
		var cols: Array = b.get("colors", DB.SLIME_COLORS)
		var rim := Color(cols[3])
		var body := Color(cols[0])
		var light := Color(cols[1])
		var shine := Color(cols[2])
		var x: float = b["t"]
		if x < 0.0:
			continue
		var r: float = b["r"]
		if x < float(b["fly"]):
			# 날아가는 중: 작은 덩이가 살짝 솟았다 떨어지며 목적지로
			var k := x / float(b["fly"])
			var pos: Vector2 = (b["from"] as Vector2).lerp(b["to"], k) - Vector2(0.0, sin(k * PI) * 26.0)
			_disc(pos, r * 0.5 + Q, Color(rim, 0.95))
			_disc(pos, r * 0.5, Color(body, 0.95))
			continue
		var age := x - float(b["fly"])
		var life: float = b["life"]
		var k2 := age / life
		var a := ALPHA * (1.0 - smoothstep(0.72, 1.0, k2))
		if a <= 0.01:
			continue
		# 붙는 순간 넓게 퍼졌다가 자리 잡고, 그 뒤로는 통째로 아주 천천히 미끄러져 내림
		var spread := 1.0 + 0.3 * (1.0 - clampf(age / 0.14, 0.0, 1.0))
		var c: Vector2 = (b["to"] as Vector2) + Vector2(0.0, 18.0 * k2)
		var run := 1.0 - pow(1.0 - clampf(k2 / 0.8, 0.0, 1.0), 2.0)       # 줄기는 처음에 빨리, 갈수록 느리게
		# 테두리(어두운 살구색) 먼저, 그 위에 몸
		for pass_i in 2:
			var grow := Q if pass_i == 0 else 0.0
			var col := Color(rim, a) if pass_i == 0 else Color(body, a)
			for d in b["drips"]:
				var len: float = float(d[1]) * clampf((run - float(d[3]) * 0.3) / (1.0 - float(d[3]) * 0.3), 0.0, 1.0)
				if len < Q:
					continue
				var w: float = float(d[2]) + grow
				var dx: float = c.x + float(d[0])
				draw_rect(Rect2(snappedf(dx - w, Q), snappedf(c.y, Q), maxf(Q, snappedf(w * 2.0, Q)), snappedf(len, Q)), col)
				_disc(Vector2(dx, c.y + len), float(d[2]) * 1.5 + grow, col)       # 줄기 끝에 맺힌 방울
			for l in b["lobes"]:
				_disc(c + (l[0] as Vector2) * spread, float(l[1]) * spread + grow, col)
			for d2 in b["dots"]:
				_disc(c + (d2[0] as Vector2) * spread, float(d2[1]) + grow * 0.5, col)
		# 밝은 속과 반짝이는 점 (왼쪽 위에서 빛을 받음)
		_disc(c + Vector2(-r * 0.12, -r * 0.14), r * 0.66, Color(light, a))
		draw_rect(Rect2(snappedf(c.x - r * 0.45, Q), snappedf(c.y - r * 0.5, Q), Q * 2.0, Q), Color(shine, a))
		draw_rect(Rect2(snappedf(c.x - r * 0.45, Q) - Q, snappedf(c.y - r * 0.5, Q) + Q, Q, Q * 2.0), Color(shine, a))
