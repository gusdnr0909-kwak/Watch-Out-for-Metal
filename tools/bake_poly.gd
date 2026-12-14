extends SceneTree
## 로우 폴리 3D 캐릭터를 다른 환자와 같은 "그림 여섯 장"(신체·검사복·일상복 × 정면·후면)으로 구워 냅니다.
## 게임이 돌릴 때 쓰는 것과 같은 모델·같은 셰이더로 그리므로, 가만히 서 있는 그림과 도는 3D 모습이 그대로 이어집니다.
##
##   xvfb-run -a godot --rendering-driver opengl3 -s tools/bake_poly.gd -- <캐릭터 폴더> <출력 폴더> <파일 이름 머리> [옆모습도]
##   예) … -- assets/characters/115_집주인_39 /tmp/bake 115_남성_39
##
## 그림 틀은 받은 그림과 같은 941x1672, 모델 원점(가로 가운데·발바닥)은 (469, 1624).

const PolyFigure := preload("res://scripts/work/poly_figure.gd")
const FRAME := Vector2i(941, 1672)
const ORIGIN := Vector2(469.0, 1624.0)
const OUTFITS := {"body": "신체", "gown": "검사복", "street": "일상복"}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("사용법: -- <캐릭터 폴더> <출력 폴더> <파일 이름 머리> [sides]")
		quit(1)
		return
	var dir := "res://" + args[0].trim_prefix("res://").trim_suffix("/") + "/"
	var out := args[1]
	var head := args[2]
	var sides := args.size() > 3
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.mesh_lod_threshold = 0.0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.size = FRAME
	root.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	world.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(FRAME.y)
	cam.near = 1.0
	cam.far = 4000.0
	cam.position = Vector3(FRAME.x * 0.5 - ORIGIN.x, ORIGIN.y - FRAME.y * 0.5, 2000.0)
	cam.current = true
	world.add_child(cam)
	var fig: Node3D = PolyFigure.create({"dir": dir, "model": {"file": "model.glb"}})
	if fig == null:
		quit(1)
		return
	world.add_child(fig)
	fig.set_frame(1.0, Vector2.ZERO, Vector2.ZERO)
	fig.set_plane(0.0)
	var views := {"정면": 0.0, "후면": PI}
	if sides:
		views["우향"] = PI * 0.5
		views["좌향"] = -PI * 0.5
	for o in OUTFITS:
		fig.set_outfit(o)
		for v in views:
			fig.set_yaw(views[v])
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			var path := "%s/%s_%s_%s.png" % [out, head, OUTFITS[o], v]
			img.save_png(path)
			print("구움: ", path)
	quit(0)
