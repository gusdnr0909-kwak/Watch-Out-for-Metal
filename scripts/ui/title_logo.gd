extends Control
## 타이틀 로고 연출 (2026-12-13 사용자: 트레일러 4~10초 인트로를 게임에도).
## 도트 조각이 왼쪽부터 날아와 로고로 맞춰지고 → 느낌표가 톡 튀어나오고 → 비스듬한 빛줄기가 훑고 지나가며 느낌표 끝이 반짝.
## play() = 처음부터 재생, finish() = 다 모인 상태로 건너뜀. 다 모인 뒤에는 몇 초에 한 번 빛줄기만 조용히 지나감.

signal settled                 # 조립·느낌표·첫 빛줄기까지 끝남

const CELL := 8                # 조각 하나 = 로고 그림 8px
const SWEEP_SEC := 1.15        # 맞춰지는 물결이 왼쪽 끝에서 오른쪽 끝까지 가는 시간
const JITTER_SEC := 0.32       # 조각마다 어긋나는 시간
const FLY_SEC := 0.42          # 날아오는 조각이 제자리에 닿기까지
const T_BANG := 1.62           # 느낌표가 튀어나오는 때
const BANG_SEC := 0.26
const T_SHINE := 2.05          # 빛줄기 시작
const SHINE_SEC := 0.8
const T_END := 2.95
const IDLE_SHINE_EVERY := 7.5  # 가만히 있을 때 빛줄기 간격 (초)
const BANG := Rect2(696, 127, 50, 119)     # 로고 그림에서 느낌표(흰 부분)가 들어 있는 칸
const STAR_AT := Vector2(741, 136)         # 반짝이가 뜨는 느낌표 오른쪽 위

const SHINE_SHADER := "
shader_type canvas_item;
uniform float shine = -1.0;        // 빛줄기 위치 (로고 그림 px, 음수 = 없음)
uniform vec2 tex_px = vec2(760.0, 256.0);
void fragment() {
	if (shine > -900.0) {
		vec2 p = UV * tex_px;
		float d = p.x + p.y * 0.55 - shine;      // 오른쪽으로 기운 띠 ( / 모양 )
		float band = step(0.0, d) * step(d, 54.0) + step(78.0, d) * step(d, 94.0) * 0.6;
		// 청록 글자 면만 밝아짐 (어두운 테두리와 흰 느낌표는 그대로)
		float face = step(0.45, COLOR.g) * step(COLOR.r, 0.6);
		COLOR.rgb = mix(COLOR.rgb, vec3(1.0), 0.42 * band * face);
	}
}
"

var tex: Texture2D
var ink := Color("#051514")
var cells: Array = []          # {r: Rect2 (그림 칸), t: 닿는 때, fly: bool, from: Vector2, col: Color, bang: Rect2}
var playing := false
var sound := true
var t := 0.0
var shine_t := -1.0            # 빛줄기 진행 (초), -1 = 없음
var star_t := -1.0
var idle_t := 0.0
var _tick := 0.0
var _banged := false
var _shined := false
var _mat: ShaderMaterial


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tex = UI.wordmark()
	var sh := Shader.new()
	sh.code = SHINE_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("tex_px", tex.get_size())
	_mat.set_shader_parameter("shine", -1000.0)
	material = _mat


## 로고 그림을 조각으로 나눠 둠 (재생할 때 한 번만)
func _build_cells() -> void:
	cells.clear()
	var im := tex.get_image()
	if im == null:
		return
	if im.is_compressed():
		im.decompress()
	var w := im.get_width()
	var h := im.get_height()
	ink = im.get_pixel(mini(690, w - 1), mini(180, h - 1))
	ink.a = 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261213
	for cy in range(0, h, CELL):
		for cx in range(0, w, CELL):
			var r := Rect2(cx, cy, mini(CELL, w - cx), mini(CELL, h - cy))
			var solid := 0
			var col := ink
			for s in [Vector2(0.5, 0.5), Vector2(0.15, 0.15), Vector2(0.85, 0.15), Vector2(0.15, 0.85), Vector2(0.85, 0.85)]:
				var px := im.get_pixelv(Vector2i(r.position + r.size * s))
				if px.a > 0.4:
					solid += 1
					if s == Vector2(0.5, 0.5):
						col = Color(px.r, px.g, px.b)
			if solid == 0:
				continue
			# 느낌표 흰 부분은 나중에 따로 튀어나오므로 날아오는 조각은 테두리 색으로
			var bang := r.intersection(BANG)
			if bang.has_area() and col.r > 0.7:
				col = ink
			cells.append({"r": r, "t": float(cx) / w * SWEEP_SEC + rng.randf() * JITTER_SEC, "fly": rng.randf() < 0.36,
				"from": Vector2(rng.randf_range(30.0, 250.0), rng.randf_range(-130.0, 130.0)), "col": col, "bang": bang})


func play(with_sound := true) -> void:
	if cells.is_empty():
		_build_cells()
	sound = with_sound
	if sound:
		Sfx.play("logo_roll")      # 또로로로록: 조각이 맞춰지는 동안 굴러 올라가는 음
	playing = true
	t = 0.0
	shine_t = -1.0
	star_t = -1.0
	_banged = false
	_shined = false
	_mat.set_shader_parameter("shine", -1000.0)
	queue_redraw()


func finish() -> void:
	if not playing:
		return
	playing = false
	shine_t = -1.0
	star_t = -1.0
	idle_t = 0.0
	_mat.set_shader_parameter("shine", -1000.0)
	queue_redraw()
	settled.emit()


func _process(delta: float) -> void:
	if playing:
		t += delta
		if t < SWEEP_SEC + JITTER_SEC:
			_tick -= delta
			if _tick <= 0.0 and sound:
				_tick = 0.05
				Sfx.play("tick", randf_range(0.7, 1.7), -24.0)      # 조각이 맞춰지는 자잘한 소리 (굴러 올라가는 음 밑에 깔림)
		if not _banged and t >= T_BANG:
			_banged = true
			if sound:
				Sfx.play("logo_pop")
		if not _shined and t >= T_SHINE:
			_shined = true
			_start_shine()
			if sound:
				Sfx.play("logo_shine")
		if t >= T_END:
			playing = false
			idle_t = 0.0
			settled.emit()
		queue_redraw()
	else:
		idle_t += delta
		if idle_t >= IDLE_SHINE_EVERY and shine_t < 0.0:
			idle_t = 0.0
			_start_shine()
	if shine_t >= 0.0:
		shine_t += delta
		var w := tex.get_size().x
		_mat.set_shader_parameter("shine", lerpf(-110.0, w + 250.0, shine_t / SHINE_SEC))
		if star_t < 0.0 and shine_t >= SHINE_SEC * 0.72:
			star_t = 0.0
		if shine_t >= SHINE_SEC:
			shine_t = -1.0
			_mat.set_shader_parameter("shine", -1000.0)
	if star_t >= 0.0:
		star_t += delta
		if star_t >= 0.55:
			star_t = -1.0
		queue_redraw()


func _start_shine() -> void:
	shine_t = 0.0
	star_t = -1.0


func _draw() -> void:
	var k := size / tex.get_size()
	if not playing:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
	else:
		for c in cells:
			var r: Rect2 = c["r"]
			var dt: float = t - float(c["t"])
			var dst := Rect2(r.position * k, r.size * k)
			if dt >= 0.0:
				draw_texture_rect_region(tex, dst, r)
				var bang: Rect2 = c["bang"]
				if bang.has_area() and t < T_BANG + BANG_SEC:
					draw_rect(Rect2(bang.position * k, bang.size * k), ink)      # 느낌표 자리는 아직 비워 둠
				if dt < 0.07:
					draw_rect(dst, Color(1, 1, 1, 0.5))      # 닿는 순간 한 번 번쩍
			elif c["fly"] and dt > -FLY_SEC:
				var e := 1.0 - pow(-dt / FLY_SEC, 3.0)      # 빠르게 날아와 살짝 느려지며 닿음
				var off: Vector2 = (c["from"] as Vector2) * (1.0 - e)
				var pos := ((r.position + off) * k / 4.0).floor() * 4.0      # 도트 격자에 맞춰 뚝뚝 움직이게
				draw_rect(Rect2(pos, r.size * k + Vector2(2, 2)), c["col"])
		# 느낌표: 조금 크게 튀어나왔다가 제자리로
		if t >= T_BANG:
			var b := clampf((t - T_BANG) / BANG_SEC, 0.0, 1.0)
			var s := 1.0
			if b < 0.3:
				s = lerpf(0.2, 1.3, b / 0.3)
			elif b < 1.0:
				s = lerpf(1.3, 1.0, (b - 0.3) / 0.7)
			var ctr := BANG.get_center() * k
			var sz := BANG.size * k * s
			draw_texture_rect_region(tex, Rect2(ctr - sz * 0.5, sz), BANG)
	# 느낌표 끝 반짝이: 십자 모양 도트 별이 커졌다 작아짐
	if star_t >= 0.0:
		var a := sin(clampf(star_t / 0.55, 0.0, 1.0) * PI)
		var u: float = maxf(2.0, round(3.0 * k.x))
		var arm: float = round(1.0 + 3.0 * a) * u
		var p: Vector2 = (STAR_AT * k).round()
		var col := Color(1, 1, 1, minf(1.0, a * 1.6))
		draw_rect(Rect2(p - Vector2(arm, u * 0.5), Vector2(arm * 2.0, u)), col)
		draw_rect(Rect2(p - Vector2(u * 0.5, arm), Vector2(u, arm * 2.0)), col)
		draw_rect(Rect2(p - Vector2(u, u), Vector2(u * 2.0, u * 2.0)), col)
