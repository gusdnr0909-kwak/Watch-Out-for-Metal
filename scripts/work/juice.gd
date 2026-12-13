extends Control
## 손맛 연출 (2026-12-13 사용자): 물건을 뗄 때 튀는 반짝이, 콤보가 이어질 때 화면 가장자리 빛,
## 폭발할 때 화면 전체 흔들림과 번쩍임. 근무 화면 맨 위에 얹는 투명한 층이고, 누르는 것은 그대로 통과합니다.
## 흔들림·번쩍임은 설정 > 보기 편하게 > 화면 흔들림을 끄면 나오지 않습니다 (Game.shake_on).

const SHAKE_PX := 9.0          # 가장 세게 흔들릴 때 밀리는 폭 (화면 px)
const GLINT_SEC := 0.45
const SWEEP_SEC := 0.55

var target: Control            # 흔들 화면 (근무 화면 전체)
var shake := 0.0               # 0~1, 남은 흔들림
var glint := 0.0               # 가장자리 빛이 남은 정도 (1 → 0)
var glint_power := 0.0         # 콤보가 길수록 진하게 (0~1)
var sweep := -1.0              # 보너스 때 화면을 가로지르는 빛줄기 진행 (0~1), -1 = 없음
var flash := 0.0               # 폭발 순간 하얀 번쩍임 (1 → 0)
var sparks: Array = []
var _shook := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_mode = Node.PROCESS_MODE_ALWAYS       # 일시 정지 창이 떠도 남은 흔들림은 끝까지 가라앉게


## 물건을 뗀 자리에서 도트 반짝이가 튐. at = 근무 화면 좌표
func pop(at: Vector2, n := 7, warm := true) -> void:
	for i in n:
		var ang := randf_range(-PI, 0.0) if i % 3 != 0 else randf_range(0.0, TAU)
		var sp := randf_range(90.0, 230.0)
		var col: Color = [Color.WHITE, Color("#ffe9a8") if warm else Color("#bfeee8"), Color("#dfe7ea")][i % 3]
		sparks.append({"p": at + Vector2(randf_range(-5, 5), randf_range(-5, 5)), "v": Vector2(cos(ang), sin(ang)) * sp,
			"t": 0.0, "life": randf_range(0.32, 0.6), "s": float([3, 4, 5][randi() % 3]), "col": col})
	queue_redraw()


## 109번: 털 위 패치를 떼면 털 뭉치가 날림. 반짝이보다 크고, 천천히 떨어짐
func tufts(at: Vector2, n := 12) -> void:
	for i in n:
		var ang := randf_range(-PI * 0.95, -PI * 0.05)
		var sp := randf_range(70.0, 190.0)
		sparks.append({"p": at + Vector2(randf_range(-8, 8), randf_range(-8, 8)), "v": Vector2(cos(ang), sin(ang)) * sp,
			"t": 0.0, "life": randf_range(0.7, 1.15), "s": float([4, 5, 6][randi() % 3]), "col": Color(DB.FUR_COLORS[i % DB.FUR_COLORS.size()]),
			"g": 260.0, "tuft": true})
	queue_redraw()


## 귀여운 버릇에 곁들이는 것 (2026-12-13 사용자). at = 근무 화면 좌표의 머리 위치
## sparkle 머리 양옆 반짝이 / note 떠오르는 음표 / zzz 졸음 / startle 화들짝 / peek 기웃
func quirk(kind: String, at: Vector2) -> void:
	match kind:
		"sparkle":
			# 머리 양옆에서 십자 별이 반짝였다 사라짐 (트레일러의 꼬마 점프처럼)
			for side in [-1.0, 1.0]:
				for i in 2:
					sparks.append({"p": at + Vector2(side * randf_range(52.0, 92.0), randf_range(-6.0, 70.0)), "v": Vector2(0, -14.0),
						"t": -0.09 * i, "life": randf_range(0.42, 0.6), "s": float([3, 4][i]), "col": Color.WHITE, "g": 0.0, "twinkle": true})
		"note":
			_glyph("♪", at + Vector2(randf_range(44.0, 66.0) * (1.0 if randf() < 0.5 else -1.0), 30.0), UI.TEAL_D, 1.25, 36)
		"zzz":
			_glyph("z", at + Vector2(48.0 + randf_range(0.0, 16.0), 24.0), UI.MUTED, 1.25, 30)
		"startle":
			_glyph("!", at + Vector2(-6.0, 0.0), UI.INK, 0.7, 40)
		"peek":
			_glyph("?", at + Vector2(50.0, 22.0), UI.MUTED, 0.9, 32)
	queue_redraw()


func _glyph(text: String, at: Vector2, col: Color, life := 1.25, font_size := 24) -> void:
	sparks.append({"p": at, "v": Vector2(randf_range(-8.0, 8.0), -46.0), "t": 0.0, "life": life, "s": float(font_size), "col": col,
		"g": 0.0, "glyph": text})


## 콤보가 이어짐: 화면 가장자리가 한 번 빛남. 보너스(bonus)면 빛줄기가 화면을 가로지르고 반짝이가 더 튐
func combo(n: int, bonus: bool) -> void:
	glint = 1.0
	glint_power = clampf(0.4 + 0.1 * n, 0.5, 0.9)
	if bonus:
		glint_power = 1.0
		sweep = 0.0
		for i in 14:
			var edge := Vector2(randf_range(40.0, size.x - 40.0), 60.0 if i % 2 == 0 else size.y - 14.0)
			pop(edge, 1, false)
	queue_redraw()


## 폭발: 화면 전체가 흔들리고 하얗게 번쩍임. power 0~1
func impact(power: float) -> void:
	if not Game.shake_on():
		return
	shake = maxf(shake, clampf(power, 0.0, 1.0))
	flash = maxf(flash, clampf(power, 0.0, 1.0) * 0.8)
	queue_redraw()


## 잘못 만졌을 때처럼 작게 한 번 덜컥
func jolt(power := 0.3) -> void:
	if not Game.shake_on():
		return
	shake = maxf(shake, power)


func _process(delta: float) -> void:
	var d: float = delta / maxf(0.01, Engine.time_scale)      # 촬영 가속 중에도 같은 빠르기로
	if shake > 0.0 and Game.shake_on():
		shake = maxf(0.0, shake - d * 2.4)
		if target:
			var amp := shake * shake * SHAKE_PX
			target.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)).round() * ceilf(amp) if amp > 0.4 else Vector2.ZERO
			_shook = true
	elif _shook or shake > 0.0:
		shake = 0.0
		_shook = false
		if target:
			target.position = Vector2.ZERO
	var busy := false
	if glint > 0.0:
		glint = maxf(0.0, glint - d / GLINT_SEC)
		busy = true
	if sweep >= 0.0:
		sweep += d / SWEEP_SEC
		if sweep >= 1.0:
			sweep = -1.0
		busy = true
	if flash > 0.0:
		flash = maxf(0.0, flash - d / 0.14)
		busy = true
	if not sparks.is_empty():
		for s in sparks:
			s["t"] += d
			s["v"] = (s["v"] as Vector2) + Vector2(0, float(s.get("g", 620.0))) * d
			if s.has("tuft"):
				s["v"] = (s["v"] as Vector2) * (1.0 - minf(1.0, d * 2.2))      # 털은 공기에 걸려 느려짐
			s["p"] = (s["p"] as Vector2) + (s["v"] as Vector2) * d
		sparks = sparks.filter(func(s): return s["t"] < s["life"])
		busy = true
	if busy:
		queue_redraw()


func _draw() -> void:
	# 가장자리 빛: 도트 계단처럼 네 겹, 안쪽으로 갈수록 옅게
	if glint > 0.0:
		var a := sqrt(glint) * glint_power
		var col := UI.TEAL.lerp(Color.WHITE, 0.3)
		for i in 4:
			var th := 5.0
			var o := i * th
			var c := Color(col, a * float([0.95, 0.62, 0.36, 0.16][i]))
			draw_rect(Rect2(o, o, size.x - o * 2.0, th), c)
			draw_rect(Rect2(o, size.y - o - th, size.x - o * 2.0, th), c)
			draw_rect(Rect2(o, o + th, th, size.y - (o + th) * 2.0), c)
			draw_rect(Rect2(size.x - o - th, o + th, th, size.y - (o + th) * 2.0), c)
	# 보너스: 비스듬한 빛줄기가 왼쪽에서 오른쪽으로 지나감
	if sweep >= 0.0:
		var x := lerpf(-260.0, size.x + 60.0, sweep)
		var a2 := 0.26 * sin(clampf(sweep, 0.0, 1.0) * PI)
		for band in [[0.0, 90.0, 1.0], [110.0, 26.0, 0.6]]:
			var x0: float = x + float(band[0])
			var w: float = band[1]
			draw_colored_polygon(PackedVector2Array([Vector2(x0 + 200.0, 0), Vector2(x0 + 200.0 + w, 0),
				Vector2(x0 + w, size.y), Vector2(x0, size.y)]), Color(1, 1, 1, a2 * float(band[2])))
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.42 * flash))
	for s in sparks:
		var k: float = float(s["t"]) / float(s["life"])
		var sz: float = s["s"]
		var p: Vector2 = (s["p"] as Vector2).round()
		var c2 := Color(s["col"], 1.0 - k * k)
		if s.has("twinkle"):
			# 십자 별: 커졌다가 작아짐
			if k > 0.0:
				var arm: float = round(1.0 + 3.0 * sin(k * PI)) * sz
				var cw := Color(1, 1, 1, minf(1.0, sin(k * PI) * 1.8))
				draw_rect(Rect2(p - Vector2(arm, sz * 0.5), Vector2(arm * 2.0, sz)), cw)
				draw_rect(Rect2(p - Vector2(sz * 0.5, arm), Vector2(sz, arm * 2.0)), cw)
		elif s.has("glyph"):
			# 글자 조각(음표·z·!): 흰 테두리를 두르고 둥실 떠오르며 흐려짐
			var gp := p + Vector2(sin(float(s["t"]) * 5.0) * 4.0, 0.0).round()
			var f := UI.bold()
			for o in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
				draw_string(f, gp + o, str(s["glyph"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(sz), Color(1, 1, 1, c2.a))
			draw_string(f, gp, str(s["glyph"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(sz), c2)
		elif s.has("tuft"):
			# 털 뭉치: 삐죽한 세 가닥
			draw_rect(Rect2(p - Vector2(sz, sz * 0.5), Vector2(sz * 2.0, sz)), c2)
			draw_rect(Rect2(p - Vector2(sz * 0.5, sz * 1.5), Vector2(sz * 0.5, sz)), c2)
			draw_rect(Rect2(p + Vector2(sz * 0.25, -sz * 1.2), Vector2(sz * 0.5, sz * 0.8)), c2)
		elif k < 0.45:
			# 막 튄 반짝이는 십자 모양
			draw_rect(Rect2(p - Vector2(sz * 1.5, sz * 0.5), Vector2(sz * 3.0, sz)), c2)
			draw_rect(Rect2(p - Vector2(sz * 0.5, sz * 1.5), Vector2(sz, sz * 3.0)), c2)
		else:
			draw_rect(Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), c2)
