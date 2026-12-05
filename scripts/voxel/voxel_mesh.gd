class_name VoxelMesh
extends RefCounted
## 복셀 목록 -> ArrayMesh. 같은 묶음 안에서 맞닿은 면은 지워 가볍게 만듭니다.

const S := 0.03  # 복셀 1칸 = 3cm

const FACES := [
	[Vector3i(1, 0, 0), [Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)]],
	[Vector3i(-1, 0, 0), [Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0)]],
	[Vector3i(0, 1, 0), [Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)]],
	[Vector3i(0, -1, 0), [Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)]],
	[Vector3i(0, 0, 1), [Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1)]],
	[Vector3i(0, 0, -1), [Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0)]],
]

static var _shade := {Vector3i(0, 1, 0): 1.0, Vector3i(0, -1, 0): 0.72, Vector3i(1, 0, 0): 0.9, Vector3i(-1, 0, 0): 0.9, Vector3i(0, 0, 1): 0.96, Vector3i(0, 0, -1): 0.84}


## cells: Dictionary Vector3i -> Color.  offset: 복셀 좌표에 더할 값(칸 단위)
static func build(cells: Dictionary, offset := Vector3.ZERO, scale := S) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for c in cells:
		var col: Color = cells[c]
		for f in FACES:
			var d: Vector3i = f[0]
			if cells.has(c + d):
				continue
			var base := verts.size()
			var sh: float = _shade[d]
			var cc := Color(col.r * sh, col.g * sh, col.b * sh, col.a)
			for q in f[1]:
				verts.append((Vector3(c) + q - Vector3(0.5, 0.0, 0.5) + offset) * scale)
				norms.append(Vector3(d))
				cols.append(cc)
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


static var _mat_cache := {}


## 정점 색을 쓰는 기본 재질. lens=true면 돋보기 원 안에서 투명해지는 셰이더
static func material(lens := false, unshaded := false) -> Material:
	var key := "%s_%s" % [lens, unshaded]
	if not lens and _mat_cache.has(key):
		return _mat_cache[key]
	var m: Material
	if lens:
		var sm := ShaderMaterial.new()
		sm.shader = _lens_shader()
		sm.set_shader_parameter("lens_on", false)
		m = sm
	else:
		var st := StandardMaterial3D.new()
		st.vertex_color_use_as_albedo = true
		st.vertex_color_is_srgb = true
		st.roughness = 0.9
		if unshaded:
			st.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m = st
		_mat_cache[key] = m
	return m


static var _shader: Shader = null


static func _lens_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode cull_back;
uniform bool lens_on = false;
uniform vec2 lens_center = vec2(0.0);
uniform float lens_radius = 20.0;
varying vec3 vcol;
void vertex() {
	vcol = COLOR.rgb;
}
void fragment() {
	if (lens_on && distance(FRAGCOORD.xy, lens_center) < lens_radius) {
		discard;
	}
	ALBEDO = pow(vcol, vec3(2.2));
	ROUGHNESS = 0.9;
}
"""
	return _shader
