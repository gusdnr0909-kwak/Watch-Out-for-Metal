class_name PolyFigure
extends Node3D
## 로우 폴리 3D 캐릭터 (115번 집주인). 다른 환자는 두께 있는 판에 그림을 붙여 돌리지만, 이 캐릭터는 진짜 3D 모델을 돌립니다.
##
## 가만히 서 있을 때는 다른 환자와 똑같이 판 그림(이 모델을 구워 낸 그림)을 보여 주고, 돌리는 동안에만 이 모델로 바꿔 끼웁니다.
## 바꿔 끼우는 순간이 눈에 안 띄게, 모델은 "판 위에 정사영으로 찍은 것처럼" 그립니다:
##   화면 자리 = 판(z = plane_z) 위에 눌러 놓은 점, 깊이 = 실제 3D 깊이.
## 그래서 앞(또는 뒤)을 똑바로 볼 때는 확대·이동·기울임과 상관없이 구운 그림과 픽셀까지 겹칩니다.
##
## 모델: tools/make_landlord.py 가 만든 .glb (head / nude / gown / street 네 덩어리, 면 색은 꼭짓점 색).
## 명암은 여기 셰이더가 직접 계산하고(빛은 화면에 고정, 몸만 돎), 같은 식을 tools/poly_kit.py 가 씁니다.

const OUTFIT_PARTS := {"body": ["head", "nude"], "gown": ["head", "nude", "gown"], "street": ["head", "nude", "street"]}

## 명암 공식 (tools/poly_kit.py 의 LIGHT·SHADE_* 와 같은 값)
const SHADE := """
const vec3 KEY_DIR = vec3(-0.4212, 0.5215, 0.7421);
const float SHADE_BASE = 0.64;
const float SHADE_KEY = 0.48;
const float SHADE_SKY = 0.05;
const float SHADE_GLOW = 0.35;
const vec3 SHADE_TINT = vec3(1.0, 1.22, 1.45);

vec3 shade(vec3 c, vec3 n) {
	float d = clamp(dot(n, KEY_DIR), 0.0, 1.0);
	float s = SHADE_BASE + SHADE_KEY * d + SHADE_SKY * n.y;
	vec3 dark = pow(vec3(min(s, 1.0)), SHADE_TINT);
	return clamp(c * dark + (1.0 - c) * max(s - 1.0, 0.0) * SHADE_GLOW, 0.0, 1.0);
}
"""

## 판 위에 눌러 찍기 (몸과 액세서리 조각이 같이 씀)
const FLATTEN := """
uniform mat4 local_xf = mat4(1.0);     // 모델 좌표 -> 판 좌표 (돌리기 + 크기 + 자리)
uniform float plane_z = 1.2;           // 판 앞면의 z (판 좌표)
uniform bool lens_on = false;
uniform vec2 lens_center = vec2(0.0);
uniform float lens_radius = 92.0;

vec4 flatten(mat4 proj, mat4 view, mat4 model, vec4 l) {
	vec4 pf = proj * (view * (model * vec4(l.xy, plane_z, 1.0)));
	vec4 pd = proj * (view * (model * l));
	return vec4(pf.xy / pf.w * pd.w, pd.z, pd.w);
}
"""

const BODY := """
shader_type spatial;
render_mode unshaded, cull_back;
""" + SHADE + FLATTEN + """
uniform bool lens_cut = false;         // 검사복: 돋보기 안에서는 걷혀서 속의 맨몸이 보임
uniform float flash = 0.0;             // 환복 섬광
uniform float wipe_y = 100000.0;       // 섬광이 걷히는 선 (판 좌표 높이). 선 위쪽은 이미 걷힘
uniform float wipe_band = 9.0;
varying flat vec3 lit;
varying float ly;

void vertex() {
	vec4 l = local_xf * vec4(VERTEX, 1.0);
	lit = shade(COLOR.rgb, normalize(mat3(local_xf) * NORMAL));
	ly = l.y;
	POSITION = flatten(PROJECTION_MATRIX, VIEW_MATRIX, MODEL_MATRIX, l);
}

void fragment() {
	if (lens_cut && lens_on && distance(SCREEN_UV * VIEWPORT_SIZE, lens_center) < lens_radius) {
		discard;
	}
	vec3 col = lit;
	if (flash > 0.0) {
		float under = 1.0 - smoothstep(wipe_y - 0.6, wipe_y + 0.6, ly);
		float band = 1.0 - smoothstep(0.0, wipe_band, abs(ly - wipe_y));
		col = mix(col, vec3(0.96, 0.99, 0.98), flash * under);
		col = mix(col, vec3(1.0), flash * band * 0.85);
	}
	ALBEDO = col;      // 꼭짓점 색은 화면 색(sRGB) 그대로 들어오고 그대로 나감 (구운 그림과 같은 값)
}
"""

## 몸에 붙어 같이 도는 액세서리 조각 (판 그림에 합쳐 그리던 것을 도는 동안만 낱장으로)
const DECAL := """
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_always;
""" + FLATTEN + """
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float flash = 0.0;
uniform float wipe_y = 100000.0;
uniform bool lens_only = false;        // 옷 속 물건: 돋보기 안에서만 보임 (나머지는 돋보기 밖에서만)
varying float ly;

void vertex() {
	vec4 l = local_xf * vec4(VERTEX, 1.0);
	ly = l.y;
	POSITION = flatten(PROJECTION_MATRIX, VIEW_MATRIX, MODEL_MATRIX, l);
}

void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.02) {
		discard;
	}
	bool inside = lens_on && distance(SCREEN_UV * VIEWPORT_SIZE, lens_center) < lens_radius;
	if (inside != lens_only) {
		discard;
	}
	vec3 col = c.rgb;
	if (flash > 0.0) {
		col = mix(col, vec3(0.96, 0.99, 0.98), flash * (1.0 - smoothstep(wipe_y - 0.6, wipe_y + 0.6, ly)));
	}
	ALBEDO = col;
	ALPHA = c.a;       // 안경알처럼 비치는 부분은 판 그림과 똑같이 비치게
}
"""

const DECAL_GRID := 3.2        # 조각을 이만큼(cm)씩 나눠 몸의 굴곡을 따라 얹음
const DECAL_LIFT := 0.3        # 몸 겉면에서 띄우는 높이 (cm)
const DECAL_WRAP := 1.6        # 몸 밖으로 이만큼(cm) 나간 부분은 몸 한가운데 깊이까지 감아 넘김
const DECAL_REACH := 7.0       # 조각 한 장 안에서 깊이가 이보다 더 벌어지지 않게 (귀걸이처럼 몸 밖으로 나간 부분이 멀리 끌려가지 않게)

static var _shaders := {}
static var _models := {}       # glb 경로 -> {이름: Mesh}
static var _depths := {}       # json 경로 -> {cell, w, h, maps: {키: PackedByteArray}}

var parts := {}                # 이름 -> MeshInstance3D
var mats: Array[ShaderMaterial] = []
var decal_root: Node3D
var decal_mats: Array[ShaderMaterial] = []
var depth := {}
var crop := Vector2.ZERO       # 구운 틀(941x1672)에서 게임 그림을 잘라 낸 자리 (그림 px + crop = 틀 px)
var k := 0.1                   # 모델 1칸(= 그림 1px)이 몇 cm 인지
var shift_front := Vector2.ZERO    # 모델 원점이 판 좌표에서 놓이는 자리 (cm). 앞을 볼 때 / 뒤를 볼 때
var shift_back := Vector2.ZERO
var yaw := 0.0
var plane := 1.2               # 판 앞면의 z (판 좌표). 구울 때는 0
var cur_outfit := ""


static func _shader(code: String) -> Shader:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	return _shaders[code]


static func _material(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(code)
	return m


## cs = 캐릭터 정보 (character.json). "model": {"file", "depth", "origin": {front, back}, "crop"} 이 있어야 함
static func create(cs: Dictionary) -> PolyFigure:
	var info: Dictionary = cs.get("model", {})
	var path := str(cs.get("dir", "")) + str(info.get("file", "model.glb"))
	if not _models.has(path):
		var found := {}
		var scene = load(path) if ResourceLoader.exists(path) else null
		if scene is PackedScene:
			var root: Node = (scene as PackedScene).instantiate()
			for n in root.find_children("*", "MeshInstance3D", true, false):
				found[str(n.name)] = (n as MeshInstance3D).mesh
			root.free()
		_models[path] = found
	var meshes: Dictionary = _models[path]
	if meshes.is_empty():
		push_error("3D 모델을 읽지 못했습니다: " + path)
		return null
	var f := PolyFigure.new()
	for nm in meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[nm]
		var m := _material(BODY)
		m.set_shader_parameter("lens_cut", nm == "gown")
		mi.material_override = m
		mi.extra_cull_margin = 4000.0      # 꼭짓점을 셰이더가 옮기므로 화면 밖 판정에 걸리지 않게
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.add_child(mi)
		f.parts[nm] = mi
		f.mats.append(m)
	f.decal_root = Node3D.new()
	f.add_child(f.decal_root)
	var dpath := str(cs.get("dir", "")) + str(info.get("depth", "model_depth.json"))
	if not _depths.has(dpath):
		var d := {}
		if FileAccess.file_exists(dpath):
			var js = JSON.parse_string(FileAccess.get_file_as_string(dpath))
			if js is Dictionary:
				d = {"cell": float(js["cell"]), "w": int(js["w"]), "h": int(js["h"]), "step": float(js["step"]), "ox": float(js["origin"][0]), "maps": {}}
				for key in js["maps"]:
					d["maps"][key] = Marshalls.base64_to_raw(str(js["maps"][key]))
		_depths[dpath] = d
	f.depth = _depths[dpath]
	var cr: Array = info.get("crop", [0, 0])
	f.crop = Vector2(float(cr[0]), float(cr[1]))
	return f


## 판 좌표에 맞추기. k_cm = 그림 1px 의 cm, shift = 모델 원점의 판 좌표 (앞면 그림 기준 / 뒷면 그림 기준)
func set_frame(k_cm: float, front: Vector2, back: Vector2) -> void:
	k = k_cm
	shift_front = front
	shift_back = back
	_push()


func set_yaw(y: float) -> void:
	yaw = y
	_push()


func set_plane(z: float) -> void:
	plane = z
	for m in mats + decal_mats:
		m.set_shader_parameter("plane_z", z)


func _push() -> void:
	# 앞·뒤 그림의 기준점이 한두 칸 어긋나 있어도 돌리는 도중에 튀지 않게 고개 방향에 따라 섞음
	var f := 0.5 + 0.5 * cos(yaw)
	var sh := shift_back.lerp(shift_front, f)
	var rot := Basis(Vector3.UP, yaw)
	var body := Transform3D(rot.scaled(Vector3.ONE * k), Vector3(sh.x, sh.y, 0.0))
	for m in mats:
		m.set_shader_parameter("local_xf", body)
	var flat := Transform3D(rot, Vector3.ZERO)
	for m in decal_mats:
		m.set_shader_parameter("local_xf", flat)


func set_outfit(o: String) -> void:
	cur_outfit = o
	var on: Array = OUTFIT_PARTS.get(o, OUTFIT_PARTS["body"])
	for nm in parts:
		(parts[nm] as MeshInstance3D).visible = on.has(nm)


func set_lens(on: bool, center: Vector2, radius: float) -> void:
	for m in mats + decal_mats:
		m.set_shader_parameter("lens_on", on)
		m.set_shader_parameter("lens_center", center)
		m.set_shader_parameter("lens_radius", radius)


## 환복 섬광 (판 그림의 섬광과 같은 박자). wipe = 걷히는 선의 높이 (판 좌표 cm)
func set_flash(amount: float, wipe: float) -> void:
	for m in mats + decal_mats:
		m.set_shader_parameter("flash", amount)
		m.set_shader_parameter("wipe_y", wipe)


## 그 면(front/back) 그림의 px 자리에서 몸 겉면이 판 가운데에서 얼마나 튀어나와 있는지 (cm). 몸이 없는 자리는 NAN
func depth_at(view: String, px: Vector2, o := "") -> float:
	if depth.is_empty():
		return NAN
	var data: PackedByteArray = depth["maps"].get((cur_outfit if o == "" else o) + "_" + view, PackedByteArray())
	if data.is_empty():
		return NAN
	var q := (px + crop) / float(depth["cell"])
	var cx := int(floor(q.x))
	var cy := int(floor(q.y))
	if cx < 0 or cy < 0 or cx >= int(depth["w"]) or cy >= int(depth["h"]):
		return NAN
	var v := data[cy * int(depth["w"]) + cx]
	if v == 0:
		return NAN
	return (float(v) - 128.0) * float(depth["step"]) * k


## 그 자리에서 몸의 한가운데 깊이 (앞 겉면과 뒤 겉면의 중간). 팔찌처럼 몸을 두르는 물건이 옆으로 삐져나온 부분을 여기까지 감아 넘김
func mid_at(view: String, px: Vector2, o := "") -> float:
	var near := depth_at(view, px, o)
	if is_nan(near):
		return NAN
	# 반대쪽 면의 그림은 좌우가 뒤집혀 있음 (틀의 가로 가운데 = 모델 원점 기준)
	var other := "back" if view == "front" else "front"
	var mirrored := Vector2(2.0 * float(depth.get("ox", 0.0)) - (px.x + crop.x) - crop.x, px.y)
	var far := depth_at(other, mirrored, o)
	if is_nan(far):
		return near - 4.0
	return (near - far) * 0.5


func clear_decals() -> void:
	for c in decal_root.get_children():
		c.queue_free()
	decal_mats.clear()


## 액세서리 조각 하나를 몸 겉면에 얹음.
## view = 그 그림이 붙는 면, rect = 그 면 그림 안의 px 네모, a·b = 네모의 왼쪽 위·오른쪽 아래가 놓이는 판 좌표 (cm, 뒷면은 좌우가 뒤집혀 있음)
## lens_only = 돋보기 안에서만 보이는 조각 (맨몸 겉면에 얹음)
func add_decal(view: String, tex: Texture2D, rect: Rect2, a: Vector2, b: Vector2, lens_only := false) -> void:
	var back := view == "back"
	var o := "body" if lens_only else ""
	var nx: int = clampi(int(ceil(abs(b.x - a.x) / DECAL_GRID)), 2, 14)
	var ny: int = clampi(int(ceil(abs(b.y - a.y) / DECAL_GRID)), 1, 12)
	# 격자 점마다 몸 겉면의 깊이
	var cols := nx + 1
	var zs := PackedFloat32Array()
	var known: Array[float] = []
	for j in ny + 1:
		for i in cols:
			var uv := Vector2(float(i) / nx, float(j) / ny)
			var z := depth_at(view, rect.position + rect.size * uv, o)
			zs.append(z)
			if not is_nan(z):
				known.append(z)
	var base := 0.0
	if not known.is_empty():
		known.sort()
		base = known[known.size() / 2]
	else:
		# 조각 전체가 몸 밖 (손에 든 물건 등): 둘레에서 가장 가까운 몸의 깊이
		for r in [12.0, 30.0, 60.0]:
			var best := -INF
			for d4 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var z2 := depth_at(view, rect.get_center() + d4 * (rect.size * 0.5 + Vector2(r, r)), o)
				if not is_nan(z2):
					best = maxf(best, z2)
			if best > -INF:
				base = best
				break
	# 몸 밖으로 삐져나온 칸(팔찌 양 끝, 안경다리): 가장 가까운 몸의 깊이에서 뒤로 감아 넘김 → 옆에서 봐도 몸을 두른 것처럼 보임
	var step := Vector2(abs(b.x - a.x) / nx, abs(b.y - a.y) / ny)
	var filled := zs.duplicate()
	if not known.is_empty():
		for j in ny + 1:
			for i in cols:
				if not is_nan(zs[j * cols + i]):
					continue
				var bd := INF
				var bz := base
				var bi := -1
				for jj in ny + 1:
					for ii in cols:
						var zk: float = zs[jj * cols + ii]
						if is_nan(zk):
							continue
						var d := Vector2((ii - i) * step.x, (jj - j) * step.y * 2.0).length()      # 같은 높이의 몸을 먼저 찾음
						if d < bd:
							bd = d
							bz = zk
							bi = jj * cols + ii
				var mid := mid_at(view, rect.position + rect.size * Vector2(float(bi % cols) / nx, float(bi / cols) / ny), o)
				if is_nan(mid):
					mid = bz - 4.0
				filled[j * cols + i] = minf(bz, lerpf(bz, mid, clampf(bd / DECAL_WRAP, 0.0, 1.0)))
	# 넓은 물건(안경)은 머리를 따라 멀리까지 감기고, 작은 물건은 한 덩어리로 붙어 있게
	var reach: float = maxf(DECAL_REACH, abs(b.x - a.x) * 0.55)
	for n in filled.size():
		filled[n] = base if is_nan(filled[n]) else clampf(filled[n], base - reach, base + reach)
	# 옷깃처럼 깊이가 뚝 끊기는 곳에서 조각이 벽처럼 서지 않게 한 번 고름
	var smooth := filled.duplicate()
	for j in ny + 1:
		for i in cols:
			var acc := 0.0
			var cnt := 0.0
			for dj in [-1, 0, 1]:
				for di in [-1, 0, 1]:
					var ii2: int = i + di
					var jj2: int = j + dj
					if ii2 < 0 or jj2 < 0 or ii2 > nx or jj2 > ny:
						continue
					var wgt := 2.0 if (di == 0 and dj == 0) else 1.0
					acc += filled[jj2 * cols + ii2] * wgt
					cnt += wgt
			# 몸 위에 얹힌 칸은 겉면 밑으로 가라앉지 않게 (가라앉으면 몸에 가려 조각이 끊겨 보임)
			smooth[j * cols + i] = acc / cnt if is_nan(zs[j * cols + i]) else maxf(acc / cnt, filled[j * cols + i])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for j in ny + 1:
		for i in cols:
			var uv := Vector2(float(i) / nx, float(j) / ny)
			var z: float = smooth[j * cols + i] + DECAL_LIFT
			var p := a + (b - a) * uv
			pts.append(Vector3(p.x, p.y, -z if back else z))
			uvs.append(uv)
	var dir := -1.0 if back else 1.0
	for j in ny:
		for i in nx:
			var i0 := j * (nx + 1) + i
			var i1 := i0 + 1
			var i2 := i0 + nx + 1
			var i3 := i2 + 1
			_tri(st, pts[i0], pts[i1], pts[i3], uvs[i0], uvs[i1], uvs[i3], dir)
			_tri(st, pts[i0], pts[i3], pts[i2], uvs[i0], uvs[i3], uvs[i2], dir)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := _material(DECAL)
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("lens_only", lens_only)
	mi.material_override = m
	mi.extra_cull_margin = 4000.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decal_root.add_child(mi)
	decal_mats.append(m)
	m.set_shader_parameter("plane_z", plane)
	_push()


## 세모 하나. dir +1 = +Z 쪽에서 보이는 면, -1 = -Z 쪽에서 보이는 면 (Godot 는 시계 방향이 앞면)
static func _tri(st: SurfaceTool, pa: Vector3, pb: Vector3, pc: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, dir: float) -> void:
	var nz := (pb.x - pa.x) * (pc.y - pa.y) - (pb.y - pa.y) * (pc.x - pa.x)
	if (nz > 0.0) == (dir > 0.0):
		st.set_uv(ua)
		st.add_vertex(pa)
		st.set_uv(uc)
		st.add_vertex(pc)
		st.set_uv(ub)
		st.add_vertex(pb)
	else:
		st.set_uv(ua)
		st.add_vertex(pa)
		st.set_uv(ub)
		st.add_vertex(pb)
		st.set_uv(uc)
		st.add_vertex(pc)
