class_name Voxel
extends RefCounted
## 2D 픽셀 이미지를 3D 큐브 덩어리로 바꿉니다. (픽셀 1개 = 큐브 1개)

const S := 0.03       # 픽셀 1개의 크기(m). 32x64 픽셀이면 약 1m x 1.8m
const DEPTH := 0.12   # 몸 두께

static var _mesh: BoxMesh = null


static func cube_mesh() -> BoxMesh:
	if _mesh == null:
		_mesh = BoxMesh.new()
		_mesh.size = Vector3(S, S, DEPTH)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.85
		_mesh.material = m
	return _mesh


## 픽셀 좌표 -> 몸 기준 로컬 좌표 (발바닥이 y=0)
static func pixel_to_local(px: float, py: float) -> Vector3:
	return Vector3((px - 15.5) * S, (59.5 - py) * S, 0.0)


static func cells_of(img: Image) -> Array:
	var cells: Array = []
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				cells.append([x, y, c])
	return cells


static func build(img: Image) -> MultiMeshInstance3D:
	return build_cells(cells_of(img), Vector3.ZERO)


static func build_cells(cells: Array, center: Vector3) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cube_mesh()
	mm.instance_count = cells.size()
	for i in cells.size():
		var cell: Array = cells[i]
		mm.set_instance_transform(i, Transform3D(Basis(), pixel_to_local(cell[0], cell[1]) - center))
		mm.set_instance_color(i, cell[2])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	return mmi
