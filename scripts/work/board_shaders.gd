class_name BoardShaders
extends RefCounted
## 캐릭터 보드(두께 있는 판)와 촬영 장면에 쓰는 셰이더 모음.

## 판의 앞·뒷면. 돋보기(렌즈 안은 신체 그림), 환복 섬광, 틀니 입 꾸물거림, 보어 안쪽 가림을 처리합니다.
const FACE := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_lens : source_color, filter_linear_mipmap, repeat_disable;
uniform bool lens_on = false;
uniform vec2 lens_center = vec2(0.0);
uniform float lens_radius = 92.0;
uniform float flash = 0.0;          // 0 = 없음, 1 = 섬광 실루엣
uniform float wipe = -1.0;          // 섬광이 걷히는 선 (v 좌표). 선 위쪽은 이미 걷힘
uniform float wipe_band = 0.05;
uniform vec4 mouth = vec4(0.5, 0.5, 0.05, 0.02);   // 입 중심 uv, 반경 uv
uniform float wiggle = 0.0;
uniform float mono = 0.0;           // 이상한 캐릭터: 흑백 1비트
uniform bool clip_on = false;       // 촬영: 보어 위쪽 테두리 너머는 가림
uniform vec4 clip_arc = vec4(0.0, 0.0, 1.0, 1.0);   // 월드 cx, cy, rx, ry
uniform float tunnel_dark = 0.0;
uniform float burn = 0.0;
uniform float pale = 0.0;           // 의료 사고: 핏기가 가심
uniform float alarm = 0.0;          // 이상한 캐릭터가 환복을 거부: 붉게 반짝
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float bayer(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = x + y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void fragment() {
	vec2 uv = UV;
	if (wiggle != 0.0) {
		vec2 d = (uv - mouth.xy) / mouth.zw;
		float f = exp(-dot(d, d) * 0.9);
		uv.x += wiggle * f * mouth.z * 0.8;
		uv.y += abs(wiggle) * f * mouth.w * 0.5 * (d.y > 0.0 ? -1.0 : 1.0);
	}
	vec4 c = texture(tex, uv);
	vec2 sp = SCREEN_UV * VIEWPORT_SIZE;
	if (lens_on && distance(sp, lens_center) < lens_radius) {
		c = texture(tex_lens, uv);
	}
	if (c.a < 0.5) {
		discard;
	}
	vec3 col = c.rgb;
	if (clip_on) {
		float dx = (wpos.x - clip_arc.x) / clip_arc.z;
		float top = clip_arc.y + clip_arc.w * sqrt(max(0.0, 1.0 - dx * dx));
		if (wpos.y > top) {
			discard;
		}
		// 보어 안으로 들어간 부분은 그늘지게
		float k = smoothstep(clip_arc.y - clip_arc.w * 1.9, top, wpos.y);
		col *= 1.0 - tunnel_dark * k;
	}
	if (mono > 0.5) {
		float l = dot(col, vec3(0.3, 0.59, 0.11));
		float t = step(bayer(floor(sp / 3.0)), l * 1.15);
		col = mix(vec3(0.07, 0.08, 0.09), vec3(0.93, 0.94, 0.93), t);
	}
	if (burn > 0.0) {
		col = mix(col, vec3(0.08, 0.05, 0.04), burn);
	}
	if (pale > 0.0) {
		float l2 = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(l2 * 0.82 + 0.1, l2 * 0.88 + 0.1, l2 * 0.9 + 0.1), pale);
	}
	if (alarm > 0.0) {
		float l3 = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(0.35 + l3 * 1.4, 0.03 + l3 * 0.15, 0.04 + l3 * 0.15), alarm * 0.85);
	}
	if (flash > 0.0) {
		float under = smoothstep(wipe - 0.004, wipe + 0.004, UV.y);          // 아직 걷히지 않은 아래쪽
		float band = 1.0 - smoothstep(0.0, wipe_band, abs(UV.y - wipe));       // 걷히는 선의 둔탁한 빛
		vec3 dull = vec3(0.96, 0.99, 0.98);
		col = mix(col, dull, flash * under);
		col = mix(col, vec3(1.0), flash * band * 0.85);
	}
	ALBEDO = col;
}
"""

## 판의 속(하얀 보드). 같은 실루엣을 여러 겹 쌓아 두께를 만듭니다.
const CORE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : filter_nearest, repeat_disable;
uniform vec3 color = vec3(0.95, 0.96, 0.96);
uniform bool hide = false;          // 촬영대에 누운 채 제자리에 남은 조각: 하얀 속을 그리지 않음
uniform bool clip_on = false;
uniform vec4 clip_arc = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool lens_cut = false;      // 투명인간(111번): 돋보기 안에서는 하얀 판도 안 보임 (속옷과 물건만 허공에)
uniform vec2 lens_center = vec2(0.0);
uniform float lens_radius = 92.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (hide || texture(tex, UV).a < 0.5) {
		discard;
	}
	if (lens_cut && distance(SCREEN_UV * VIEWPORT_SIZE, lens_center) < lens_radius) {
		discard;
	}
	if (clip_on) {
		float dx = (wpos.x - clip_arc.x) / clip_arc.z;
		if (wpos.y > clip_arc.y + clip_arc.w * sqrt(max(0.0, 1.0 - dx * dx))) {
			discard;
		}
	}
	ALBEDO = color;
}
"""

## 판의 옆면(테두리 벽). 꼭짓점 색으로 위아래 명암을 줍니다.
const WALL := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool clip_on = false;
uniform vec4 clip_arc = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool lens_cut = false;
uniform vec2 lens_center = vec2(0.0);
uniform float lens_radius = 92.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (clip_on) {
		float dx = (wpos.x - clip_arc.x) / clip_arc.z;
		if (wpos.y > clip_arc.y + clip_arc.w * sqrt(max(0.0, 1.0 - dx * dx))) {
			discard;
		}
	}
	if (lens_cut && distance(SCREEN_UV * VIEWPORT_SIZE, lens_center) < lens_radius) {
		discard;
	}
	ALBEDO = COLOR.rgb;
}
"""

## 베드, MRI 기계 그림 (그냥 그림 한 장)
const SPRITE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha = 1.0;
uniform bool clip_on = false;
uniform vec4 clip_arc = vec4(0.0, 0.0, 1.0, 1.0);
uniform float tunnel_dark = 0.0;
uniform float glow = 0.0;           // 경보: 붉게
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) {
		discard;
	}
	vec3 col = c.rgb;
	if (clip_on) {
		float dx = (wpos.x - clip_arc.x) / clip_arc.z;
		float top = clip_arc.y + clip_arc.w * sqrt(max(0.0, 1.0 - dx * dx));
		if (wpos.y > top) {
			discard;
		}
		float k = smoothstep(clip_arc.y - clip_arc.w * 1.9, top, wpos.y);
		col *= 1.0 - tunnel_dark * k;
	}
	if (alpha < 1.0) {
		// 투명도 대신 도트 디더로 나타나고 사라짐
		vec2 sp = floor(SCREEN_UV * VIEWPORT_SIZE / 2.0);
		float th = fract(sin(dot(sp, vec2(12.9898, 78.233))) * 43758.5453);
		if (th > alpha) {
			discard;
		}
	}
	col = mix(col, vec3(0.95, 0.25, 0.2), glow * 0.2);
	ALBEDO = col;
}
"""

static var _cache := {}


static func shader(code: String) -> Shader:
	if not _cache.has(code):
		var s := Shader.new()
		s.code = code
		_cache[code] = s
	return _cache[code]


static func material(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(code)
	return m
