extends CanvasLayer
## 화면 전환 (2026-12-13 사용자: 트레일러 11~12초의 넘어가는 연출을 더 고급스럽게).
## 계단 모양 도트 톱니가 왼쪽에서 밀려와 화면을 덮고 → 다 덮인 사이에 다음 화면으로 바꾸고 → 같은 방향으로 걷히며 새 화면이 드러남.
## 앞머리에는 밝은 한 칸 + 청록 두 칸, 그 앞뒤로 도트 조각이 드문드문 흩어짐.

const COVER_SEC := 0.40
const HOLD_SEC := 0.10
const OPEN_SEC := 0.46
const CELL := 20.0             # 도트 한 칸 (화면 px)
const PAD := 8.0               # 띠·조각이 화면 밖에서 출발하도록 미리 물러나 있는 칸 수
const SLANT := 22.0            # 맨 아랫줄이 맨 윗줄보다 뒤처지는 칸 수 (비스듬한 계단 + 톱니)

const SHADER := "
shader_type canvas_item;
uniform float lead = -100.0;       // 덮는 가장자리 (칸)
uniform float trail = -100.0;      // 걷히는 가장자리 (칸)
uniform vec2 px = vec2(1280.0, 720.0);
uniform float cell = 20.0;
uniform vec4 ink : source_color = vec4(0.118, 0.169, 0.192, 1.0);
uniform vec4 teal : source_color = vec4(0.373, 0.659, 0.627, 1.0);
uniform vec4 pale : source_color = vec4(0.86, 0.95, 0.93, 1.0);

float hash(vec2 v) {
	return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453);
}

// 줄마다 가장자리가 얼마나 뒤처지는지: 아래로 갈수록 한 칸씩 물러나는 비스듬한 계단 + 두 줄씩 번갈아 튀어나온 톱니
float teeth(float row) {
	float pair = mod(floor(row / 2.0), 2.0);
	return floor(row * 0.5) + pair * 3.0;
}

void fragment() {
	vec2 c = floor(UV * px / cell);
	float off = teeth(c.y);
	float a = lead - off - c.x;        // 0 보다 크면 덮인 칸
	float b = trail - off - c.x;       // 0 보다 크면 다시 걷힌 칸
	float n = hash(c);
	vec4 deep = mix(ink, teal, 0.42);
	vec4 col = vec4(0.0);
	if (a > 0.0) {
		// 앞머리부터: 밝은 한 칸 → 청록 세 칸 → 짙은 청록 두 칸 → 먹색
		col = ink;
		if (a < 1.0) {
			col = pale;
		} else if (a < 4.0) {
			col = teal;
		} else if (a < 6.0) {
			col = deep;
		} else if (a < 9.0 && n > 0.86) {
			col = deep;                        // 띠 뒤에 드문드문 남는 잔상
		}
	} else if (a > -5.0 && n > 0.84 + (-a) * 0.03) {
		col = (a > -2.0) ? pale : teal;        // 앞서 튀어 나가는 조각 몇 개
	}
	if (b > 0.0) {
		col = vec4(0.0);
		if (b < 5.0 && n > 0.86 + b * 0.028) {
			col = ink;                         // 걷힌 자리에 잠깐 남는 조각 몇 개
		}
	} else if (a > 0.0) {
		// 걷히는 가장자리도 같은 띠: 밝은 한 칸 → 청록 세 칸 → 짙은 청록 두 칸
		if (b > -1.0) {
			col = pale;
		} else if (b > -4.0) {
			col = teal;
		} else if (b > -6.0) {
			col = deep;
		}
	}
	COLOR = col;
}
"

var rect: ColorRect
var mat: ShaderMaterial
var busy := false
var _phase := 0                # 0 쉬는 중 / 1 덮는 중 / 2 다 덮임 / 3 걷히는 중
var _t := 0.0
var _mid: Callable = Callable()


func _init() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	rect = ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("cell", CELL)
	rect.material = mat
	rect.visible = false
	add_child(rect)


## 화면을 덮은 뒤 mid 를 부르고(여기서 다음 화면으로 바꿈) 다시 걷힘. 전환 중에는 눌리지 않음.
func run(mid: Callable) -> void:
	if busy:
		return
	busy = true
	_mid = mid
	_phase = 1
	_t = 0.0
	mat.set_shader_parameter("ink", UI.INK)
	mat.set_shader_parameter("teal", UI.TEAL)
	mat.set_shader_parameter("lead", -PAD)
	mat.set_shader_parameter("trail", -100.0)
	rect.visible = true
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	Sfx.play("wipe_in")


func _span() -> float:
	return 1280.0 / CELL + SLANT + PAD * 2.0


func _process(delta: float) -> void:
	if _phase == 0:
		return
	# 게임 속도·무거운 화면을 만드느라 한 프레임이 길어져도 연출이 건너뛰지 않게
	_t += minf(delta / maxf(0.01, Engine.time_scale), 1.0 / 30.0)
	match _phase:
		1:
			var k := clampf(_t / COVER_SEC, 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			mat.set_shader_parameter("lead", -PAD + _span() * k)
			if _t >= COVER_SEC:
				_phase = 2
				_t = 0.0
				mat.set_shader_parameter("lead", 1000.0)
				var m := _mid
				_mid = Callable()
				if m.is_valid():
					m.call()
		2:
			if _t >= HOLD_SEC:
				_phase = 3
				_t = 0.0
				Sfx.play("wipe_out")
		3:
			var k2 := clampf(_t / OPEN_SEC, 0.0, 1.0)
			k2 = 1.0 - pow(1.0 - k2, 2.2)
			mat.set_shader_parameter("trail", -PAD + _span() * k2)
			if _t >= OPEN_SEC:
				_phase = 0
				busy = false
				rect.visible = false
				rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
