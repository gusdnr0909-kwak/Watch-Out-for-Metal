extends Control
## 근무 화면 왼쪽: 환자.
## 환자는 사용자가 준 캐릭터 그림(앞·뒤 × 일상복·검사복·신체)을 붙인 "두께 있는 하얀 보드"입니다.
## A/D·끌기(스와이프)로 돌리면 방향대로 2.5D 로 돌고, 돌 때 보드의 하얀 옆면이 보입니다.
## 휠·두 손가락으로 부드럽게 확대, 더블클릭으로 검사복 환복(섬광), 돋보기 렌즈 안은 신체 그림.
## 촬영을 누르면 같은 자리에서 베드와 MRI 기계가 나타나 그대로 들어갑니다 (scan_* 함수들).

signal touched(kind: String, index: int)   # item / change / wrong / weird
signal scan_finished(judge: Dictionary)
signal item_popped(at: Vector2)            # 물건이 떨어져 나온 자리 (무대 좌표): 반짝이 연출용
signal cooled_fx(at: Vector2)              # 찬 물수건으로 닦은 문신 자리 (무대 좌표): 물방울 반짝이 연출용
signal impact(power: float)                # 촬영 사고의 세기 0~1: 화면 흔들림용
signal quirk_fx(kind: String, at: Vector2)  # 귀여운 버릇에 곁들이는 반짝이·음표 (무대 좌표)
signal disguise(kind: String)              # 114번 변신: poof(눌러서 연기가 터짐) / revealed(본모습으로 바뀜)
signal ninja(kind: String)                 # 116번 닌자: log(환복 대신 통나무와 바꿔치기) / back · back_angry(나갈 때 닌자가 돌아옴)
signal deaf(kind: String)                  # 119번: turn(돌리려는데 못 알아들음: 붉게 움찔, 안 돎)
signal gore(power: float)                  # 120번 업보를 처치: 화면에 피가 튐 (1 = 첫 폭발, 0.5 = 잇따르는 폭발)
signal poked(at: Vector2)                  # 118번 슬라임: 몸을 누른 자리 (무대 좌표). 누를 때마다 화면에 점액이 튐
signal zipper(kind: String)                # 112번 지퍼: touch(지퍼 근처를 누름) / pull(손잡이를 잡음) / open(끝까지 내려감) / revealed(외계인으로 바뀜)

const BG := Color("#d3dee0")
const LENS_R := 92.0
const THICK := 2.4             # 보드 두께 (cm)
const CAM_DIST := 460.0
const VIEW_CM_MIN := 187.0     # 확대 1배일 때 화면 세로에 담기는 높이
const ZOOM_MAX := 3.75         # 최소는 기본 화면(1배). 최대는 3배(2026-12-10 사용자)에서 25% 더 (2026-12-12 사용자: 모든 모드)
const TOL_MOUSE := 4.0         # 액세서리 클릭 보정 (화면 px). 마우스는 그림을 눌러야 함
const TOL_TOUCH := 15.0        # 터치는 조금 더 너그럽게
const DOUBLE_SEC := 0.6          # 환복 더블클릭 간격 (2026-12-10 사용자: 0.3초 더 여유)
const CORE_LAYERS := 7

var vp: SubViewport
var view: TextureRect
var world: Node3D
var cam: Camera3D
var rig: Node3D            # 걸어 들어오기·베드 이동
var pivot: Node3D          # 돌리기·환복 때 불룩
var face_front: MeshInstance3D
var face_back: MeshInstance3D
var core_front: Node3D
var core_back: Node3D
var mat_front: ShaderMaterial
var mat_back: ShaderMaterial
var overlay: Control
var glow_layer: Control          # 안경: 물건 모양을 따라 흐르는 청록 윤곽 (셰이더)
var _glow_pool: Array[TextureRect] = []
var _glow_tex := {}
var bubble: PanelContainer
var bubble_label: Label
var bubble_time := 0.0

var p: Dictionary = {}
var cs: Dictionary = {}
var shown := false
var enabled := true
var frozen := false             # 일시 정지: 촬영 연출을 멈춤
## 도감 상세 보기 (2026-12-18 사용자): 몸을 두 번 누르면 일상복 <-> 검사복을 오가고, 한 번 누른 것은 아무 일도 아님 (잘못된 터치 없음)
var showcase := false
var glasses := false
var towel_tool := false     # 찬 물수건이 책상에 있는 날: 문신을 손으로 누르면 물수건을 쓰라고만 알려 줌
var height_cm := 165.0
var k_cm := 0.1                 # 그림 1px = 몇 cm
var img_size := Vector2i.ZERO
var org := {}                   # view -> 그림 안 (가로 중심, 발바닥) 픽셀
var tex := {}                   # "front_show" 등 -> ImageTexture
var img := {}                   # 같은 키 -> Image (클릭 판정용)
var hits := {}                  # "front_show" 등 -> [{index, rect, image}]

# 돌리기
var yaw := 0.0
var yaw_target := 0.0
var yaw_vel := 0.0
var facing := "front"
# 확대·이동
var zoom := 1.0
var zoom_target := 1.0
var center := Vector2.ZERO      # 카메라가 보는 곳 (cm)
var center_target := Vector2.ZERO
var anchor_on := false
var anchor_w := Vector2.ZERO
var anchor_s := Vector2.ZERO
var view_cm := VIEW_CM_MIN
var view_override := 0.0        # 촬영 장면용 고정 높이 (0 = 없음)
# 입력
var left_down := false
var drag_mode := ""             # "" / spin / pan
var press_pos := Vector2.ZERO
var last_touch_ms := -100000
var touches := {}
var pinch_d0 := 0.0
var pinch_z0 := 1.0
var pan_down := false
var pending_click := -1.0       # 환복 전 몸 클릭: 두 번째 클릭을 기다리는 시간
var pending_pos := Vector2.ZERO
var step_i := 0                # 걸음 소리 박자
var refuse_t := -1.0            # 이상한 캐릭터가 환복을 거부하며 붉게 반짝이는 중 (경과 초)
const REFUSE_SEC := 1.3
var last_change_ms := -100000
var last_wrong_ms := -100000
# 돋보기
var lens_on := false
var lens_pos := Vector2.ZERO
# 연출
var t := 0.0
var change_t := -1.0
var walk := 0.0
var walk_dir := 0.0
var walk_target := 0.0
var walk_done: Callable = Callable()
var bob := 0.0
var wiggle_t := 0.0
var flyers: Array = []          # 떼어낸 액세서리가 커지며 사라지는 연출
const FLY_FLASH := 0.16         # 그 연출의 처음 이만큼(0~1)은 하얗게 번쩍임
## 특수 캐릭터 (2026-12-12 사용자)
const FAIRY_LIFT := 100.0       # 요정(102번)이 떠 있는 높이 (cm). 키가 30cm 라 확대해야 물건이 보임
const WING_Z := 0.7             # 날개 판: 등 바로 뒤 (앞에서는 몸에 가리고, 뒤에서는 몸 위로)
var fairy := false
var robot := false
var lift := 0.0                 # 지금 떠 있는 높이 (촬영 때는 베드로 내려앉음)
var wing: Array = []            # 날개 판 [앞에서 보이는 면, 뒤에서 보이는 면]
var wing_mat: Array = []
var wing_tex: Array = []        # 날갯짓 두 장 [A 올림, B 내림]
var wing_frame := -1
var flap_i := 0
var bits: Array = []            # 로봇(103번)을 누르면 튀어나오는 나사 조각
var bits_layer: Control
static var _bit_tex: Array = []
# 귀여운 버릇 (2026-12-13 사용자): 몇몇 캐릭터만 가끔 하는 몸짓. 판정과 무관하고, 누르거나 확대하면 바로 멈춤
const QUIRK_SEC := {"hop": 0.96, "tiptoe": 1.3, "sway": 2.0, "bow": 1.25, "doze": 2.5, "jog": 1.5}
var quirk := ""                 # 이번 방문에 나오는 버릇 ("" = 없음)
var quirk_t := -1.0             # 재생 중이면 경과 초, 쉬는 중이면 -1
var quirk_wait := 0.0           # 다음 버릇까지 남은 초 (가만히 서 있을 때만 줄어듦)
var quirk_beat := -1            # 소리·반짝이를 한 번씩만 내기 위한 박자 번호
var q_lift := 0.0               # 떠오른 높이 (cm)
var q_lean := 0.0               # 좌우로 기운 각도 (rad)
var q_tilt := 0.0               # 앞으로 숙인 각도 (rad)
var q_squash := 1.0             # 세로로 눌린 정도 (1 = 그대로)

# 112번 사람 거죽을 쓴 외계인 (2026-12-13 사용자): 뒷모습 + 돋보기로 등의 지퍼를 끌어내리면 거죽이 벗겨짐
const ZIP_AUTO := 0.5           # 이만큼 넘게 내리고 놓으면 저절로 끝까지 내려감
const ZIP_AUTO_SPEED := 1.9     # 저절로 내려가는 빠르기 (전체 길이 / 초)
const PEEL_SEC := 1.15          # 거죽 벗는 몸짓 연출 길이
const PEEL_SWAP := 0.62         # 이때 외계인 그림으로 바뀜
const SKIN_Z := 0.55            # 벗은 거죽 판: 몸 앞쪽 (정면에서는 몸 위에, 뒤에서는 몸에 가림)
var zip := {}                   # character.json 의 zipper (그림 px): x, top, bottom, tab [x, y, w, h]
var zip_on := false             # 지퍼를 내릴 수 있는 상태 (아직 거죽을 쓰고 있음)
var zip_k := 0.0                # 내린 정도 0~1
var zip_drag := false
var zip_grab := 0.0             # 잡은 점과 손잡이 위끝의 차이 (그림 px)
var zip_auto := false
var zip_cell := -1              # 마지막으로 그린 칸 (같은 칸이면 다시 안 그림)
var zip_base: Image             # 지퍼를 손대기 전의 돋보기 속 뒷모습
var peel_t := -1.0              # 거죽 벗는 연출 경과 초 (-1 = 아님)
var peel_swapped := false
var skin_root: Node3D           # 벗은 거죽 (바닥에 남으므로 걸어 나가는 몸과 따로 world 에 붙임)
var skin_mats: Array = []
var skin_t := -1.0
var pending_safe := false       # 환복 전 한 번 누른 자리가 지퍼 근처였음 (잘못된 터치로 안 침)

# 114번 일미호 (2026-12-14 사용자): 다른 환자로 변신해 있다가 누르면 연기가 펑 터지며 일상복 차림의 본모습이 나옴
const POOF_SEC := 0.95          # 연기가 터져서 걷힐 때까지 (이 동안은 누르기·촬영·이관이 잠김: 환복 더블클릭의 두 번째 터치를 삼킴)
const POOF_SWAP := 0.2          # 이때 본모습 그림으로 바뀜 (연기가 가장 짙을 때)
var disguised := false          # 아직 변신해 있는 중 (그림·키는 흉내 낸 환자 것)
var poof_t := -1.0              # 연기 연출 경과 초 (-1 = 아님)
var poof_swapped := false
var puffs: Array = []           # 연기 덩이·나뭇잎 (화면 좌표)
var poof_swap_fn := Callable()  # 연기가 가장 짙을 때 할 일 (비어 있으면 114번 변신 풀기)
var deaf_turn_miss := false     # 119번: 바로 앞의 돌리기 시도를 못 알아들었음 (그다음 시도는 무조건 됨)
var refuse_sec := REFUSE_SEC    # 지금 붉게 반짝이는 연출의 길이
var ninja_back := false         # 116번: 통나무와 다시 바꿔치기해 닌자가 돌아와 있음 (나가는 중)

var scan: Node = null

# 딸려 오는 장비 (2026-12-20 사용자): 산소통 카트·휠체어·링거 폴대가 환자 오른쪽 뒤에 같이 서 있음. 철제면 눌러서 MRI용으로 바꿈.
# 환자 판과 따로 world 에 서 있어서 돌려도 같이 돌지 않고, 걸어 들어오고 나갈 때만 같이 움직임. 촬영 장면에서는 scan_sequence 가 맡음
const PROP_Z := -2.2            # 환자 판 바로 뒤 (베드 -3 보다는 앞)
const PROP_POP_SEC := 0.28
var prop: MeshInstance3D = null
var prop_mat: ShaderMaterial
var prop_img: Image             # 지금 보이는 그림 (누르기 판정용)
var prop_path := ""
var prop_size := Vector2.ZERO   # 화면 속 크기 (cm)
var prop_x := 0.0               # 환자 가운데에서 오른쪽으로 떨어진 거리 (cm)
var prop_pop := -1.0            # 바꿔 끼운 직후 통 튀는 연출 (경과 초)

# 115번 집주인: 혼자만 진짜 3D 모델 (scripts/work/poly_figure.gd). 서 있을 때는 판 그림, 도는 동안만 모델
const POLY_KEY := 12.0          # A/D: 한 번에 매끈하게 넘어가는 빠르기 (스프링 세기, 출렁임 없음)
const POLY_FOLLOW := 22.0       # 커서: 끄는 손을 따라붙는 빠르기 (살짝 묵직하게)
const POLY_SETTLE := 10.5       # 커서를 놓은 뒤 앞/뒤로 돌아가는 빠르기
const POLY_SETTLE_DAMP := 0.58  # 1 보다 작으면 살짝 지나쳤다 돌아옴 (무게가 실린 느낌)
const POLY_VEL_MAX := 16.0      # 놓는 순간 남는 회전 빠르기 한도 (rad/초)
const POLY_HOLD := 0.28         # 끌다가 이만큼 멈춰 있으면 옆모습에 못 머물고 가까운 앞/뒤로 돌아감
const POLY_EPS := 0.0015        # 앞/뒤에서 이만큼도 안 벗어났으면 판 그림을 보여 줌
var poly: PolyFigure = null
var poly_shown := false         # 지금 모델을 보여 주는 중 (판 그림은 숨김)
var poly_dirty := true          # 액세서리 조각을 다시 얹어야 함
var poly_mode := ""             # "" 가만히·놓은 뒤 / key A·D / drag 커서로 끄는 중
var poly_drag := 0.0            # 끄는 손이 가리키는 각도
var poly_still := 0.0           # 끄는 손이 멈춰 있던 시간
var _poly_tex := {}             # 물건 그림 -> 조각용 텍스처

static var _core_cache := {}    # 윤곽선 계산은 캐릭터·옷·방향마다 한 번만


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.size = Vector2i(500, 668)
	vp.mesh_lod_threshold = 0.0
	add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	world.add_child(env)
	cam = Camera3D.new()
	cam.near = 20.0
	cam.far = 2000.0
	cam.current = true
	world.add_child(cam)
	rig = Node3D.new()
	world.add_child(rig)
	pivot = Node3D.new()
	rig.add_child(pivot)
	view = TextureRect.new()
	view.texture = vp.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(view)
	add_child(view)
	glow_layer = Control.new()
	glow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(glow_layer)
	add_child(glow_layer)
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full(overlay)
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	bits_layer = Control.new()
	bits_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bits_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST      # 도트 조각은 또렷하게
	UI.full(bits_layer)
	bits_layer.draw.connect(_draw_bits)
	add_child(bits_layer)
	bubble = PanelContainer.new()
	bubble.add_theme_stylebox_override("panel", UI.box(Color.WHITE, UI.INK, 2, 2))
	bubble_label = UI.label(bubble, "", 18)
	bubble.visible = false
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.draw.connect(_draw_bubble_tail)
	add_child(bubble)
	scan = preload("res://scripts/work/scan_sequence.gd").new()
	add_child(scan)
	scan.setup(self)
	scan.finished.connect(func(j): scan_finished.emit(j))
	resized.connect(_fit_viewport)
	_fit_viewport()


## 3D 그림을 창의 실제 해상도로 그립니다 (창을 키워도 흐려지지 않게)
func _fit_viewport() -> void:
	if not is_inside_tree():
		return
	var sc: Vector2 = get_viewport().get_final_transform().get_scale()
	var want := Vector2i((size * sc).round())
	want = want.clamp(Vector2i(64, 64), Vector2i(4096, 4096))
	if vp.size != want:
		vp.size = want


func _vp_scale() -> float:
	return float(vp.size.y) / max(1.0, size.y)


# ------------------------------------------------------------------ 환자 만들기

func set_patient(patient: Dictionary) -> void:
	clear()
	p = patient
	if not _load_look():
		return
	view_override = 0.0
	yaw = 0.0
	yaw_target = 0.0
	yaw_vel = 0.0
	facing = "front"
	zoom = 1.0
	zoom_target = 1.0
	anchor_on = false
	center = _home()
	center_target = center
	left_down = false
	drag_mode = ""
	pending_click = -1.0
	change_t = -1.0
	walk = 0.0
	walk_dir = 0.0
	walk_done = Callable()
	if rig:
		rig.rotation.z = 0.0
	flyers.clear()
	_build_board()
	_compose()
	_build_prop()
	shown = true
	_apply_camera()


## 지금 보여 줄 그림 세트와 크기 기준을 읽음. 114번이 변신해 있는 동안은 흉내 낸 환자의 그림 (p 의 키도 그 환자 것으로 바뀌어 있음)
func _load_look() -> bool:
	disguised = DB.disguised(p)
	cs = CharLib.get_set(DB.look_tag(p))
	if cs.is_empty():
		return false
	height_cm = float(p.get("height", 165))
	var front_img := CharLib.outfit_image(cs, "body", "front")
	img_size = front_img.get_size()
	k_cm = height_cm / CharLib.figure_px(cs)
	for v in ["front", "back"]:
		var l: Dictionary = cs["landmarks"][v]
		org[v] = Vector2(float(l["cx"][0]), float(l["foot_bottom"][1]))
	# 지팡이 없는 세트는 같은 틀로 잘려 있어서, 자리·크기는 기본 세트 것을 그대로 씀 (바꿔 끼워도 안 움직임)
	zip = {} if disguised else cs.get("zipper", {})
	zip_on = p.get("zipper", false) and not p.get("peeled", false) and not zip.is_empty()
	if not disguised:
		cs = CharLib.set_for(p)
	var sp := DB.special(DB.look_tag(p))
	fairy = sp.get("fairy", false) and cs.get("wings", []).size() >= 2
	robot = p.get("robot", false)
	lift = FAIRY_LIFT if fairy else 0.0
	view_cm = max(VIEW_CM_MIN, height_cm + 24.0)
	return true


func clear() -> void:
	shown = false
	disguised = false
	poof_t = -1.0
	poof_swapped = false
	poof_swap_fn = Callable()
	ninja_back = false
	deaf_turn_miss = false
	puffs.clear()
	lens_on = false
	flyers.clear()
	bits.clear()
	if bits_layer:
		bits_layer.queue_redraw()
	fairy = false
	robot = false
	zip_on = false
	zip_k = 0.0
	zip_drag = false
	zip_auto = false
	zip_cell = -1
	zip_base = null
	peel_t = -1.0
	peel_swapped = false
	_skin_free()
	_prop_free()
	lift = 0.0
	quirk = ""
	quirk_t = -1.0
	_quirk_rest()
	wing.clear()
	wing_mat.clear()
	wing_tex.clear()
	wing_frame = -1
	if scan:
		scan.reset()
	for c in pivot.get_children():
		c.queue_free()
	face_front = null
	face_back = null
	core_front = null
	core_back = null
	if poly and is_instance_valid(poly):
		poly.queue_free()
	poly = null
	poly_shown = false
	poly_dirty = true
	poly_mode = ""
	_poly_tex.clear()
	tex.clear()
	img.clear()
	hits.clear()
	if bubble:
		bubble.visible = false
	rig.position = Vector3.ZERO
	pivot.position = Vector3.ZERO
	pivot.rotation = Vector3.ZERO
	pivot.scale = Vector3.ONE
	queue_redraw()
	overlay.queue_redraw()


# ------------------------------------------------------------------ 딸려 오는 장비

func _prop_free() -> void:
	if prop and is_instance_valid(prop):
		prop.queue_free()
	prop = null
	prop_mat = null
	prop_img = null
	prop_path = ""
	prop_pop = -1.0


## 환자가 끌고 온 장비를 세움 (p["equip"] 이 없으면 아무것도 안 함). 도감 상세 보기에는 없음
func _build_prop() -> void:
	_prop_free()
	var e: Dictionary = p.get("equip", {})
	if e.is_empty() or showcase or not DB.EQUIP.has(str(e.get("id", ""))):
		return
	var info: Dictionary = DB.EQUIP[str(e["id"])]
	prop = MeshInstance3D.new()
	prop.mesh = QuadMesh.new()
	prop_mat = BoardShaders.material(BoardShaders.SPRITE)
	prop.material_override = prop_mat
	prop_x = float(info["x"])
	_prop_look(e.get("safe", false) or e.get("swapped", false))
	world.add_child(prop)
	_place_prop()


## 철제 / MRI용 그림을 끼움. 짝끼리 같은 틀이라 크기와 자리는 그대로
func _prop_look(safe: bool) -> void:
	var e: Dictionary = p["equip"]
	prop_path = DB.equip_tex(str(e["id"]), safe)
	var tx: Texture2D = load(prop_path)
	prop_img = CharLib.image(prop_path)
	var h := float(DB.EQUIP[str(e["id"])]["h"])
	prop_size = Vector2(h * tx.get_width() / float(tx.get_height()), h)
	(prop.mesh as QuadMesh).size = prop_size
	prop_mat.set_shader_parameter("tex", tx)


## 서 있는 자리: 환자를 따라 좌우로만 움직임 (걸음의 들썩임은 따라 하지 않음). 촬영 장면에서는 건드리지 않음
func _place_prop() -> void:
	if prop == null or scan.active:
		return
	var k := 1.0
	if prop_pop >= 0.0:
		k = 1.0 + 0.16 * sin(clampf(prop_pop / PROP_POP_SEC, 0.0, 1.0) * PI)
	prop.scale = Vector3(k, k, 1.0)
	prop.position = Vector3(rig.position.x + prop_x, prop_size.y * 0.5 * k - 1.0, PROP_Z)


## 장비 그림이 화면에서 차지하는 네모 (무대 좌표)
func prop_screen_rect() -> Rect2:
	if prop == null:
		return Rect2()
	var ppc := _px_per_cm()
	var c := size * 0.5 + Vector2(prop.position.x - center.x, -(prop.position.y - center.y)) * ppc
	var sz := prop_size * ppc * prop.scale.x
	return Rect2(c - sz * 0.5, sz)


## 그 화면 자리가 장비 그림 위인지 (가는 폴대도 눌리게 둘레를 조금 봐줌)
func prop_hit(at: Vector2) -> bool:
	if prop == null or prop_img == null or scan.active:
		return false
	var r := prop_screen_rect()
	var tol := TOL_TOUCH if _is_touch() else TOL_MOUSE * 2.0
	if not r.grow(tol).has_point(at):
		return false
	var isz := Vector2(prop_img.get_size())
	var k := isz.x / maxf(1.0, r.size.x)            # 화면 px → 그림 px
	var c := (at - r.position) * k
	for o in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0.7, 0.7), Vector2(-0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7)]:
		for f in [1.0, 0.5]:
			var q := Vector2i((c + (o as Vector2) * tol * k * f).floor())
			if q.x >= 0 and q.y >= 0 and q.x < int(isz.x) and q.y < int(isz.y) and prop_img.get_pixel(q.x, q.y).a > 0.5:
				return true
			if o == Vector2.ZERO:
				break
	return false


## 철제 장비를 MRI용으로 바꿈 (누른 뒤 work_screen 이 부름): 그 자리에서 통 튀며 바뀌고 반짝임
func swap_equip() -> void:
	if prop == null:
		return
	p["equip"]["swapped"] = true
	_prop_look(true)
	prop_pop = 0.0
	item_popped.emit(prop_screen_rect().get_center())
	overlay.queue_redraw()


func _home() -> Vector2:
	# 발이 바닥 조금 위, 몸 전체가 보이는 기준
	return Vector2(0.0, view_cm * 0.5 - 9.0)


## 그림 픽셀 -> 보드 좌표(cm). 뒷면은 좌우가 뒤집혀 붙습니다.
func _px_to_local(v: String, px: Vector2) -> Vector2:
	var o: Vector2 = org[v]
	var x := (px.x - o.x) * k_cm
	if v == "back":
		x = -x
	return Vector2(x, (o.y - px.y) * k_cm)


func _local_to_px(v: String, lp: Vector2) -> Vector2:
	var o: Vector2 = org[v]
	var x := lp.x / k_cm
	if v == "back":
		x = -x
	return Vector2(o.x + x, o.y - lp.y / k_cm)


## 세모 하나 추가. facing_dir +1 = +Z 쪽에서 보이는 면, -1 = -Z 쪽에서 보이는 면 (Godot 는 시계 방향이 앞면)
static func add_tri(st: SurfaceTool, pa: Vector3, pb: Vector3, pc: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, facing_dir: float) -> void:
	var nz := (pb - pa).cross(pc - pa).z
	if (nz > 0.0) == (facing_dir > 0.0):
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


func _quad(v: String, z: float, facing_dir: float) -> ArrayMesh:
	# 그림 전체를 덮는 네모
	var a := _px_to_local(v, Vector2(0, 0))
	var b := _px_to_local(v, Vector2(img_size))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [Vector3(a.x, a.y, z), Vector3(b.x, a.y, z), Vector3(b.x, b.y, z), Vector3(a.x, b.y, z)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	add_tri(st, pts[0], pts[1], pts[2], uvs[0], uvs[1], uvs[2], facing_dir)
	add_tri(st, pts[0], pts[2], pts[3], uvs[0], uvs[2], uvs[3], facing_dir)
	return st.commit()


func _build_board() -> void:
	mat_front = BoardShaders.material(BoardShaders.FACE)
	mat_back = BoardShaders.material(BoardShaders.FACE)
	face_front = MeshInstance3D.new()
	face_front.mesh = _quad("front", THICK * 0.5, 1.0)
	face_front.material_override = mat_front
	pivot.add_child(face_front)
	face_back = MeshInstance3D.new()
	face_back.mesh = _quad("back", -THICK * 0.5, -1.0)
	face_back.material_override = mat_back
	pivot.add_child(face_back)
	# 이상한 캐릭터는 사용자가 준 후드 쓴 그림 그대로 (예전 흑백 1비트 임시 그림은 폐기)
	mat_front.set_shader_parameter("mono", 0.0)
	mat_back.set_shader_parameter("mono", 0.0)
	refuse_t = -1.0
	# 입 자리 (틀니 꾸물거림)
	_set_mouth()
	_swap_cores()
	if fairy:
		_build_wings()
		pivot.position = Vector3(0, lift, 0)
	if poly and is_instance_valid(poly):
		poly.queue_free()       # 그림 세트를 통째로 바꿔 끼울 때(변신이 풀리는 114번 등) 예전 모델이 남지 않게
	poly = null
	poly_shown = false
	if cs.has("model"):
		_build_poly()


## 요정 날개 (102번): 몸 그림과 같은 틀로 잘린 두 장(A 올림, B 내림)을 등 뒤 판 하나에 번갈아 그림.
## 판이 등 바로 뒤에 있어서 앞에서 보면 몸에 가리고, 돌려서 뒤에서 보면 몸 위로 겹침.
func _build_wings() -> void:
	for f in cs.get("wings", []):
		var im: Image = CharLib.image(str(cs["dir"]) + str(f)).duplicate()
		im.generate_mipmaps()
		wing_tex.append(ImageTexture.create_from_image(im))
	var z := -THICK * 0.5 - WING_Z
	for spec in [["front", 1.0], ["back", -1.0]]:
		var m := BoardShaders.material(BoardShaders.FACE)
		m.set_shader_parameter("tex", wing_tex[0])
		m.set_shader_parameter("mono", 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = _quad(str(spec[0]), z, float(spec[1]))
		mi.material_override = m
		pivot.add_child(mi)
		wing.append(mi)
		wing_mat.append(m)
	wing_frame = 0


## 날갯짓 한 장 바꾸기 + 떠 있는 움직임. 걸어 들어오는 대신 날아 들어옴 (기울어진 채 한 번 출렁).
func _tick_fairy(delta: float) -> void:
	var flying := walk_dir != 0.0
	var beat := t * (13.0 if flying else 9.0)          # 초당 날갯짓 횟수 (빠를수록 급하게 나는 느낌)
	var fr := 0 if fmod(beat, 1.0) < 0.5 else 1
	if scan.active:
		fr = 1                                           # 베드에 누우면 날개를 내려 접음
	if fr != wing_frame and wing_tex.size() >= 2:
		wing_frame = fr
		for m in wing_mat:
			m.set_shader_parameter("tex", wing_tex[fr])
		if flying and fr == 0 and not scan.active:
			flap_i += 1
			if flap_i % 2 == 0:
				Sfx.play("tick", 2.6, -21.0)
	lift = lerp(lift, 0.0 if scan.active else FAIRY_LIFT, min(1.0, delta * 7.0))
	var hx := 0.0
	var hy := 0.0
	var lean := 0.0
	if not scan.active:
		# 제자리 비행: 느린 흔들림 두 겹 + 날갯짓마다 아주 살짝 들썩
		hx = sin(t * 1.3) * 0.8 + sin(t * 2.7 + 1.0) * 0.3
		hy = sin(t * 2.2) * 1.0 + (0.2 if wing_frame == 1 else -0.2)
		if flying:
			var k := clampf(abs(walk), 0.0, 1.0)
			hy += sin(k * PI) * 15.0 - k * 9.0
			lean = -signf(walk_dir) * 0.24 * clampf(k * 3.0, 0.0, 1.0)
	pivot.position = Vector3(hx, lift + hy, 0)
	pivot.rotation.z = lerp_angle(pivot.rotation.z, lean, min(1.0, delta * 10.0))


## 판의 속과 옆면은 지금 입은 옷의 윤곽을 따릅니다 (옷이 바뀌면 다시 만듦)
# ------------------------------------------------------------------ 115번: 로우 폴리 3D 모델

func _build_poly() -> void:
	poly = PolyFigure.create(cs)
	if poly == null:
		return
	var mo: Array = cs["model"].get("origin", [0, 0])
	var m := Vector2(float(mo[0]), float(mo[1]))
	var sh := {}
	for v in ["front", "back"]:
		var o: Vector2 = org[v]
		sh[v] = Vector2(m.x - o.x, o.y - m.y) * k_cm
	rig.add_child(poly)         # 도는 축(pivot) 밖: 모델은 셰이더가 직접 돌림
	poly.set_frame(k_cm, sh["front"], sh["back"])
	poly.set_plane(THICK * 0.5)
	poly.visible = false
	poly_shown = false
	poly_dirty = true
	poly_mode = ""


## 스프링 한 걸음 (각도). zeta 1 = 출렁임 없이, 1 미만 = 살짝 지나쳤다 돌아옴
func _poly_spring(target: float, omega: float, zeta: float, delta: float) -> void:
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, 1.0 / 240.0)
		left -= h
		yaw_vel += (omega * omega * (target - yaw) - 2.0 * zeta * omega * yaw_vel) * h
		yaw += yaw_vel * h


## 3D 캐릭터 돌리기.
## A/D 는 늘 같은 박자로 매끈하게, 커서는 손의 빠르기가 그대로 실려서 빨리 휘두르면 휙 돌고 놓으면 기세가 남음.
## 어느 쪽이든 옆모습에 세워 둘 수는 없음: 끌다 멈추면 가까운 앞/뒤로 돌아감.
func _tick_poly_spin(delta: float) -> void:
	if left_down and drag_mode == "spin" and poly_mode == "drag":
		poly_still += delta
		if poly_still > POLY_HOLD:
			var rest: float = round(poly_drag / PI) * PI
			poly_drag = lerp(poly_drag, rest, min(1.0, delta * 7.0))
		_poly_spring(poly_drag, POLY_FOLLOW, 1.0, delta)
		yaw_target = round(yaw / PI) * PI
		return
	if poly_mode == "drag":
		poly_mode = ""          # 끌던 손이 다른 일로 끊김
	if yaw == yaw_target and yaw_vel == 0.0:
		return
	if poly_mode == "key":
		_poly_spring(yaw_target, POLY_KEY, 1.0, delta)
	else:
		_poly_spring(yaw_target, POLY_SETTLE, POLY_SETTLE_DAMP, delta)
	if abs(yaw_target - yaw) < 0.002 and abs(yaw_vel) < 0.03:
		yaw = yaw_target
		yaw_vel = 0.0
		poly_mode = ""


## 판 그림 <-> 모델 바꿔 끼우기. 앞이나 뒤를 똑바로 보고 서 있을 때만 판 그림(물건·돋보기·촬영이 전부 그 위에서 돌아감).
func _tick_poly() -> void:
	if not is_instance_valid(poly):
		return
	var turning: bool = abs(yaw - round(yaw / PI) * PI) > POLY_EPS
	if scan.active or face_front == null or core_front == null:
		# 촬영 연출은 판 그림이 맡음
		if poly_shown:
			poly_shown = false
			poly.visible = false
			if face_front and core_front:
				face_front.visible = true
				face_back.visible = true
		return
	if turning != poly_shown:
		poly_shown = turning
		poly.visible = turning
		face_front.visible = not turning
		face_back.visible = not turning
	if not turning:
		return
	core_front.visible = false
	core_back.visible = false
	poly.position = pivot.position
	poly.scale = pivot.scale
	poly.set_yaw(yaw)
	var o := outfit()
	if poly.cur_outfit != o:
		poly.set_outfit(o)
		poly_dirty = true
	var on: bool = lens_on and p.get("changed", false) and not p.get("weird", false)
	var s := _vp_scale()
	poly.set_lens(on, lens_pos * s, LENS_R * s)
	if change_t < 0.0:
		poly.set_flash(0.0, 100000.0)
	if poly_dirty:
		_poly_refresh()


## 지금 몸에 붙어 있는 물건을 모델 겉면에 조각으로 얹음 (판 그림에 합쳐 그린 것과 같은 그림, 같은 자리)
func _poly_refresh() -> void:
	poly_dirty = false
	poly.clear_decals()
	for v in ["front", "back"]:
		for kind in ["show", "lens"]:
			for h in hits.get(v + "_" + kind, []):
				var r: Rect2i = h["rect"]
				var key: int = h["image"].get_instance_id()
				if not _poly_tex.has(key):
					var im: Image = (h["image"] as Image).duplicate()
					im.generate_mipmaps()
					_poly_tex[key] = ImageTexture.create_from_image(im)
				poly.add_decal(v, _poly_tex[key], Rect2(r), _px_to_local(v, Vector2(r.position)), _px_to_local(v, Vector2(r.end)), kind == "lens")


func _swap_cores() -> void:
	for c in [core_front, core_back]:
		if c and is_instance_valid(c):
			c.queue_free()
	core_front = _build_core("front", outfit())
	core_back = _build_core("back", outfit())
	pivot.add_child(core_front)
	pivot.add_child(core_back)
	core_front.visible = facing == "front"
	core_back.visible = facing == "back"


## 하얀 보드의 속과 옆면: 실루엣을 여러 겹 쌓고, 윤곽선을 따라 벽을 세웁니다.
func _build_core(v: String, o: String) -> Node3D:
	var root := Node3D.new()
	var sil := _silhouette(v, o)
	var key := "core_%s_%s_%s" % [cs["tag"], o, v]
	if not _core_cache.has(key):
		var bm0 := BitMap.new()
		bm0.create_from_image_alpha(sil, 0.5)
		_core_cache[key] = {"tex": ImageTexture.create_from_image(sil),
			"polys": bm0.opaque_to_polygons(Rect2i(Vector2i.ZERO, sil.get_size()), 1.5)}
	var m := BoardShaders.material(BoardShaders.CORE)
	m.set_shader_parameter("tex", _core_cache[key]["tex"])
	root.set_meta("core_mat", m)
	for i in CORE_LAYERS:
		var z: float = lerp(-THICK * 0.42, THICK * 0.42, float(i) / float(CORE_LAYERS - 1))
		var mi := MeshInstance3D.new()
		mi.mesh = _quad(v, z, 1.0)
		mi.material_override = m
		root.add_child(mi)
	# 윤곽선 벽
	var polys: Array = _core_cache[key]["polys"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := THICK * 0.5
	for poly in polys:
		var n: int = poly.size()
		for i in n:
			var a := _px_to_local(v, poly[i])
			var b := _px_to_local(v, poly[(i + 1) % n])
			var d := (b - a).normalized()
			# 위를 보는 면은 밝게, 아래를 보는 면은 어둡게
			var up: float = abs(d.x) * (1.0 if d.x > 0.0 else -1.0)
			var shade: float = 0.93 + 0.06 * clamp(up, -1.0, 1.0)
			if v == "back":
				shade = 0.93 - 0.06 * clamp(up, -1.0, 1.0)
			var col := Color(shade, shade + 0.005, shade + 0.01)
			var q := [Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(b.x, b.y, -h), Vector3(a.x, a.y, -h)]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(col)
				st.add_vertex(q[k])
	var wall := MeshInstance3D.new()
	wall.mesh = st.commit()
	var wm := BoardShaders.material(BoardShaders.WALL)
	wall.material_override = wm
	root.set_meta("wall_mat", wm)
	root.add_child(wall)
	return root


## 그 방향, 그 옷의 윤곽 (그림의 불투명한 부분)
func _silhouette(v: String, o: String) -> Image:
	return CharLib.outfit_image(cs, o, v)


# ------------------------------------------------------------------ 그림 합치기 (옷 + 액세서리)

func outfit() -> String:
	if p.get("weird", false) or ninja_back:
		return "street"
	return "gown" if p.get("changed", false) else "street"


## 지금 옷 위에 보이는 그림과, 돋보기 렌즈 안에 보일 신체 그림을 다시 만듭니다.
func _compose() -> void:
	if cs.is_empty():
		return
	var o := outfit()
	var changed: bool = p.get("changed", false)
	_set_mouth()
	for v in ["front", "back"]:
		var show: Image = CharLib.outfit_image(cs, o, v).duplicate()
		var lens: Image = CharLib.outfit_image(cs, "body", v).duplicate() if changed else null
		var hs := []
		var hl := []
		# 114번이 변신해 있는 동안은 본인 몸에 맞춘 물건을 그리지 않음 (변신이 풀려야 보임). 116번이 돌아온 뒤엔 통나무에 박힌 것도 안 그림
		var items: Array = [] if disguised or ninja_back else p.get("items", [])
		for i in items.size():
			var it: Dictionary = items[i]
			if it.get("kind", "item") != "item" or it.get("hidden", false):
				continue
			if it.get("gown_only", false) and not changed:
				continue
			var pair := CharLib.acc(cs, str(it["id"]), str(it["anchor"]))
			if not pair.has(v):
				continue
			var a: Dictionary = pair[v]
			var pos := Vector2i(int(a["pos"][0]), int(a["pos"][1]))
			if it.get("cooled", false):
				# 찬 물수건으로 닦은 문신 (2026-12-19 사용자): 그대로 남고, 젖어서 반질반질 빛남. 다시 눌러도 잘못된 터치가 아님
				var gfull := _glossy(CharLib.acc_image(cs, a, "body"))
				var gmode: String = a["shows"].get(o, "full")
				if gmode != "none":
					var gai := _glossy(CharLib.acc_image(cs, a, o))
					var gpos := _acc_pos(a, o)
					show.blend_rect(gai, Rect2i(Vector2i.ZERO, gai.get_size()), gpos)
					hs.append({"index": i, "rect": Rect2i(gpos, gai.get_size()), "image": gai, "cooled": true})
				if lens != null:
					lens.blend_rect(gfull, Rect2i(Vector2i.ZERO, gfull.get_size()), pos)
					hl.append({"index": i, "rect": Rect2i(pos, gfull.get_size()), "image": gfull, "cooled": true})
				continue
			if it.get("removed", false):
				# 109번: 털 위에 붙어 있던 패치를 뗀 자리는 맨살이 남음 (tools/accessories.py 의 *_after.png)
				if a.has("after"):
					var mk := CharLib.image(str(cs["dir"]) + str(a["after"]))
					var mk_rect := Rect2i(Vector2i.ZERO, mk.get_size())
					if a["shows"].get(o, "full") != "none":
						var clip := CharLib.acc_image(cs, a, o)
						if clip.get_size() == mk.get_size():
							show.blend_rect_mask(mk, clip, mk_rect, _acc_pos(a, o))
						else:
							show.blend_rect(mk, mk_rect, _acc_pos(a, o))
					if lens != null:
						lens.blend_rect(mk, mk_rect, pos)
				continue
			var full := CharLib.acc_image(cs, a, "body")
			var mode: String = a["shows"].get(o, "full")
			if mode != "none":
				var ai := CharLib.acc_image(cs, a, o)
				# 옷 그림에서 손 자세가 달라 따로 맞춘 자리 (pos_<옷>)
				var opos := _acc_pos(a, o)
				show.blend_rect(ai, Rect2i(Vector2i.ZERO, ai.get_size()), opos)
				hs.append({"index": i, "rect": Rect2i(opos, ai.get_size()), "image": ai})
			if lens != null:
				lens.blend_rect(full, Rect2i(Vector2i.ZERO, full.get_size()), pos)
				hl.append({"index": i, "rect": Rect2i(pos, full.get_size()), "image": full})
		_set_tex(v + "_show", show)
		hits[v + "_show"] = hs
		if lens != null:
			if v == "back" and zip_on:
				zip_base = lens.duplicate()
				_zip_draw(lens)
			_set_tex(v + "_lens", lens)
			hits[v + "_lens"] = hl
	mat_front.set_shader_parameter("tex", tex["front_show"])
	mat_back.set_shader_parameter("tex", tex["back_show"])
	if changed:
		mat_front.set_shader_parameter("tex_lens", tex["front_lens"])
		mat_back.set_shader_parameter("tex_lens", tex["back_lens"])
	poly_dirty = true
	_update_lens()
	overlay.queue_redraw()


func _set_tex(key: String, image: Image) -> void:
	img[key] = image
	var with_mips: Image = image.duplicate()
	with_mips.generate_mipmaps()
	tex[key] = ImageTexture.create_from_image(with_mips)


## 검사복으로 환복 (최초 1회 필수). 섬광 실루엣 -> 불룩 -> 머리끝에서 발끝으로 걷힘.
func change_clothes() -> void:
	if p.get("ninja", false):
		_ninja_poof(true)
		return
	p["changed"] = true
	_compose()
	_swap_cores()
	change_t = 0.0
	last_change_ms = Time.get_ticks_msec()
	pending_click = -1.0


## 이상한 캐릭터가 후드를 벗음 (멍청이 월드 엔딩을 본 뒤, 2026-12-23 사용자): 환복과 같은 섬광이 머리끝부터 걷히며 후드 없는 그림으로
func unhood() -> void:
	if not p.get("weird", false) or p.get("unhooded", false):
		return
	p["unhooded"] = true
	var f := CharLib.set_for(p)
	if f.is_empty() or f == cs:
		return
	cs = f
	_glow_tex.clear()
	_compose()
	_swap_cores()
	change_t = 0.0
	pending_click = -1.0


## 도감 상세 보기: 일상복 <-> 검사복 (같은 섬광 연출)
func toggle_clothes() -> void:
	if DB.special(str(p.get("char", ""))).get("ninja", false):
		_ninja_poof(not p.get("changed", false))      # 도감에서도 펑
		return
	p["changed"] = not p.get("changed", false)
	_compose()
	_swap_cores()
	change_t = 0.0
	last_change_ms = Time.get_ticks_msec()
	pending_click = -1.0


## 찬 물수건으로 문신을 닦음 (2026-12-19 사용자): 판정에선 치운 것과 같고(removed), 그림은 그대로 남아 젖은 광이 남 (cooled)
func cool_item(index: int) -> void:
	var it: Dictionary = p["items"][index]
	it["removed"] = true
	it["cooled"] = true
	var pair := CharLib.acc(cs, str(it["id"]), str(it["anchor"]))
	_compose()
	if pair.has(facing):
		cooled_fx.emit(_item_screen_rect(pair[facing], facing).get_center())


## 젖은 광: 문신 그림 위에 비스듬한 빛줄기 두 겹과 작은 하이라이트 점, 전체를 살짝 차갑고 밝게. 알파(모양)는 그대로
var _gloss_cache := {}
func _glossy(src: Image) -> Image:
	var key := src.get_instance_id()
	if _gloss_cache.has(key):
		return _gloss_cache[key]
	var im: Image = src.duplicate()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	var w := im.get_width()
	var h := im.get_height()
	# 빛은 도트 한 칸 단위로: 그림 속 도트 한 칸이 몇 픽셀인지(같은 색이 이어지는 길이의 최빈값) 어림
	var px := _dot_size(im)
	var nb := float(w + h) / float(px)          # 대각선 방향 칸 수
	var wet := Color("#eef9ff")
	for y in h:
		for x in w:
			var c := im.get_pixel(x, y)
			if c.a <= 0.02:
				continue
			var bx := x / px
			var by := y / px
			# 왼쪽 위에서 오른쪽 아래로 비스듬한 빛줄기 두 개 (젖은 면에 비친 형광등)
			var u := float(bx + by) / nb
			var k := 0.2                                     # 전체가 젖어 살짝 밝고 차가움
			if u > 0.30 and u < 0.40:
				k = 0.66                                     # 굵은 빛줄기
			elif u > 0.47 and u < 0.51:
				k = 0.48                                     # 가는 빛줄기
			var g := c.lerp(wet, k)
			g.a = c.a
			im.set_pixel(x, y, g)
	# 반짝 점 세 개 (도트 한 칸 크기, 십자 모양)
	for sp in [Vector2(0.28, 0.22), Vector2(0.7, 0.45), Vector2(0.45, 0.78)]:
		var cx := int(sp.x * w / px)
		var cy := int(sp.y * h / px)
		for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var k2 := 0.95 if d == Vector2i.ZERO else 0.6
			for yy in px:
				for xx in px:
					var X: int = (cx + d.x) * px + xx
					var Y: int = (cy + d.y) * px + yy
					if X < 0 or Y < 0 or X >= w or Y >= h:
						continue
					var c2 := im.get_pixel(X, Y)
					if c2.a <= 0.02:
						continue
					var g2 := c2.lerp(Color.WHITE, k2)
					g2.a = c2.a
					im.set_pixel(X, Y, g2)
	if _gloss_cache.size() > 64:
		_gloss_cache.clear()
	_gloss_cache[key] = im
	return im


## 그림 속 도트 한 칸의 픽셀 수: 가로로 같은 색이 이어지는 길이 가운데 가장 흔한 값 (1~8)
func _dot_size(im: Image) -> int:
	var count := {}
	var step := maxi(1, im.get_height() / 24)
	for y in range(0, im.get_height(), step):
		var run := 0
		var prev := Color(0, 0, 0, 0)
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			if c.a > 0.5 and run > 0 and c.is_equal_approx(prev):
				run += 1
			else:
				if run > 0 and prev.a > 0.5:
					count[run] = int(count.get(run, 0)) + 1
				run = 1 if c.a > 0.5 else 0
			prev = c
	var best := 1
	var best_n := 0
	for r in count:
		if int(r) <= 8 and int(count[r]) > best_n:
			best = int(r)
			best_n = int(count[r])
	return best


## 물수건을 놓은 자리(무대 좌표)에 아직 닦지 않은 문신이 있으면 그 물건 번호, 없으면 -1.
## 검사복 속 문신은 돋보기 렌즈 안에 놓았을 때만. 물수건은 손끝보다 넓어서 판정 테두리를 넉넉하게 봄
func towel_hit(at: Vector2) -> int:
	if not shown or walk_dir != 0.0 or scan.active or disguised:
		return -1
	var px := _to_pixel(at)
	if px.x < 0:
		return -1
	var key := facing + ("_lens" if _in_lens(at) else "_show")
	var tol_px: float = TOL_TOUCH * 1.6 / (_px_per_cm() * k_cm)
	var best := -1
	var best_d := INF
	for h in hits.get(key, []):
		if h.get("cooled", false):
			continue
		var it: Dictionary = p["items"][int(h["index"])]
		if str(it.get("action", "")) != "cool" or it.get("removed", false):
			continue
		var d := _dist_to_image(h, px, tol_px)
		if d <= tol_px and d < best_d:
			best_d = d
			best = int(h["index"])
	return best


func remove_item(index: int, at := Vector2(-1, -1)) -> void:
	var it: Dictionary = p["items"][index]
	# 떼어낸 그림이 모든 것 위로 올라와 커지며 사라짐
	if it.get("hidden", false):
		_fly(CharLib.image(str(cs["dir"]) + "acc/denture.png"), px_to_screen("front", _lip_px()), 2.4, true)
	else:
		var pair := CharLib.acc(cs, str(it["id"]), str(it["anchor"]))
		if pair.has(facing):
			var a: Dictionary = pair[facing]
			var ai := CharLib.acc_image(cs, a, "body")
			var c := Vector2(_acc_pos(a, outfit())) + Vector2(ai.get_size()) * 0.5
			_fly(ai, px_to_screen(facing, c), 1.0, false)
	it["removed"] = true
	var swap: Array = CharLib.SWAP_ITEMS.get(str(it.get("id", "")), [])
	if not swap.is_empty() and not p.get(swap[1], false):
		_drop_swap(str(swap[1]))
	_compose()


## 뗀 자리에 자국이 남는 물건인지 (109번 털 위 패치)
func leaves_mark(index: int) -> bool:
	var it: Dictionary = p["items"][index]
	var pair := CharLib.acc(cs, str(it.get("id", "")), str(it.get("anchor", "")))
	for v in pair:
		if (pair[v] as Dictionary).has("after"):
			return true
	return false


## 지팡이(86번, tools/cane.py)·목걸이(101번, tools/collar.py)를 치우면 그것이 없는 그림 세트로 통째로 바꿈. 판 윤곽·입 자리도 새 그림 것으로.
func _drop_swap(flag: String) -> void:
	p[flag] = true
	var f := CharLib.set_for(p)
	if f.is_empty() or f == cs:
		return
	cs = f
	_set_mouth()
	_swap_cores()
	_glow_tex.clear()


## 그림과 같은 모양의 하얀 그림: 떼는 순간 물건이 한 번 하얗게 번쩍이는 데 씀 (2026-12-28 다듬기)
func _white_of(image: Image) -> ImageTexture:
	var src := image.duplicate() as Image
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var white := Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	var out := Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8)
	out.blit_rect_mask(white, src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i.ZERO)
	return ImageTexture.create_from_image(out)


func _fly(image: Image, at: Vector2, start_scale: float, pop: bool) -> void:
	var c := size * 0.5
	var d := at - c
	# 무대 한가운데를 지나는 십자선 기준: 있던 쪽으로 조금 밀려나며 커지다 사라짐
	var dir := Vector2.ZERO
	if d.length() > 12.0:
		dir = Vector2(clamp(d.x / (size.x * 0.25), -1.0, 1.0), clamp(d.y / (size.y * 0.25), -1.0, 1.0))
	# 많이 확대한 상태에서도 화면을 뒤덮지 않게 크기를 묶어 둠
	var big: float = max(image.get_width(), image.get_height())
	var s0: float = min(start_scale * _px_per_cm() * k_cm, 110.0 / big)
	if pop:
		s0 = 110.0 / big
	flyers.append({"tex": ImageTexture.create_from_image(image), "white": _white_of(image), "from": at, "dir": dir, "t": 0.0, "s0": s0, "pop": pop})
	item_popped.emit(at)


# ------------------------------------------------------------------ 카메라, 좌표

func _cur_view_cm() -> float:
	return view_override if view_override > 0.0 else view_cm / zoom


func _px_per_cm() -> float:
	return size.y / _cur_view_cm()


func _apply_camera() -> void:
	var vh := _cur_view_cm()
	cam.fov = rad_to_deg(2.0 * atan(vh * 0.5 / CAM_DIST))
	cam.position = Vector3(center.x, center.y, CAM_DIST)
	cam.rotation = Vector3.ZERO


func _world_to_screen(w: Vector2) -> Vector2:
	var ppc := _px_per_cm()
	return size * 0.5 + Vector2(w.x - center.x + rig.position.x + pivot.position.x, -(w.y - center.y + rig.position.y + pivot.position.y)) * ppc


func _screen_to_world(s: Vector2) -> Vector2:
	var ppc := _px_per_cm()
	var d := (s - size * 0.5) / ppc
	return Vector2(center.x + d.x - rig.position.x - pivot.position.x, center.y - d.y - rig.position.y - pivot.position.y)


func _clamp_center(c: Vector2, z: float) -> Vector2:
	var vh := view_cm / z
	var vw := vh * size.x / size.y
	var home := _home()
	var half_w: float = img_size.x * k_cm * 0.5
	var lo_y: float = min(home.y, vh * 0.5 - 9.0)
	var hi_y: float = max(home.y, height_cm + lift + 12.0 - vh * 0.5)
	var ex: float = max(0.0, half_w + 6.0 - vw * 0.5)
	return Vector2(clamp(c.x, -ex, ex), clamp(c.y, min(lo_y, hi_y), max(lo_y, hi_y)))


# ------------------------------------------------------------------ 그리기 (바탕)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if shown and change_t >= 0.0:
		# 환복 섬광이 도드라지게 둘레가 잠깐 어두워짐
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.13, 0.16, 0.42 * clamp(1.0 - change_t / 0.46, 0.0, 1.0)))
	if not shown or cs.is_empty() or scan.active:
		return
	var ppc := _px_per_cm()
	# 키 재는 눈금 (10cm 마다)
	var foot := _world_to_screen(Vector2(0, -pivot.position.y))      # 떠 있어도(요정) 눈금·그림자는 바닥에
	# 눈금과 그림자는 바닥에 붙어 있음: 걸음·점프로 몸이 들썩여도 같이 오르내리지 않음
	var air: float = max(0.0, rig.position.y)
	foot.y += rig.position.y * ppc
	# 눈금 자리: 그림 왼쪽 바깥. 아주 작은 환자(요정)라도 보통 환자 때 자리에서 너무 안쪽으로 들어오지 않게
	var rx: float = size.x * 0.5 - (center.x * ppc) - (max(img_size.x * k_cm * 0.5, 34.0 if fairy else 0.0) + 10.0) * ppc
	if not showcase:      # 도감 상세 보기에는 줄자 없음 (2026-12-18 사용자: "도감에서 줄자 없애버려")
		draw_rect(Rect2(rx - 6, foot.y - 200 * ppc, 12, 200 * ppc), Color("#eef3f4"))
		for i in 21:
			var yy := foot.y - i * 10 * ppc
			var wlen := 12.0 if i % 5 == 0 else 6.0
			draw_rect(Rect2(rx - 6, yy - 1, wlen, 2), Color("#6b7c84"))
	# 바닥 그림자
	var w: float = img_size.x * k_cm * ppc * 0.36 * max(0.78 if poly else 0.25, abs(cos(yaw))) * (1.0 - min(0.3, air * 0.02))      # 뛰어오르면 그림자가 작아짐
	draw_set_transform(Vector2(foot.x, foot.y - 2.0), 0, Vector2(1, 0.16))
	draw_circle(Vector2.ZERO, w, Color(0.42, 0.5, 0.53, 0.22 if fairy else 0.35))
	draw_set_transform(Vector2.ZERO)


# ------------------------------------------------------------------ 돋보기

func _update_lens() -> void:
	if mat_front == null:
		return
	var on: bool = lens_on and shown and p.get("changed", false) and not p.get("weird", false)
	var s := _vp_scale()
	for m in [mat_front, mat_back]:
		m.set_shader_parameter("lens_on", on)
		m.set_shader_parameter("lens_center", lens_pos * s)
		m.set_shader_parameter("lens_radius", LENS_R * s)
	# 투명인간(111번): 돋보기 안에서는 판의 하얀 속·옆면도 걷어 냄 → 속옷과 물건만 허공에 떠 보임
	# 3D 캐릭터(115번)도 같음: 도는 3D 모델에는 하얀 판이 없으니, 서 있을 때도 맨몸 틈으로 판이 비치지 않게
	var cut: bool = on and (cs.get("invisible", false) or cs.has("model"))
	for c in [core_front, core_back]:
		if c and is_instance_valid(c):
			for mk in ["core_mat", "wall_mat"]:
				var cm: ShaderMaterial = c.get_meta(mk, null)
				if cm:
					cm.set_shader_parameter("lens_cut", cut)
					cm.set_shader_parameter("lens_center", lens_pos * s)
					cm.set_shader_parameter("lens_radius", LENS_R * s)


func _in_lens(at: Vector2) -> bool:
	return lens_on and p.get("changed", false) and at.distance_to(lens_pos) <= LENS_R


## 돋보기가 지금 정면 그림의 그 부위(예: 눈)를 비추고 있는지
func lens_over(key: String) -> bool:
	if not (shown and lens_on and facing == "front" and p.get("changed", false)) or cs.is_empty():
		return false
	if not cs["landmarks"]["front"].has(key):
		return false
	return px_to_screen("front", CharLib.landmark(cs, "front", key)).distance_to(lens_pos) <= LENS_R * 0.75


# ------------------------------------------------------------------ 입력

func _is_touch() -> bool:
	return Time.get_ticks_msec() - last_touch_ms < 700


func _input(event: InputEvent) -> void:
	# 터치인지 마우스인지 기억해 둠 (터치는 판정을 너그럽게)
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		last_touch_ms = Time.get_ticks_msec()
	if not is_visible_in_tree() or not enabled or not shown:
		return
	# 두 손가락: 벌리면 확대
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var lp := st.position - global_position
		if st.pressed and Rect2(Vector2.ZERO, size).has_point(lp):
			touches[st.index] = lp
		else:
			touches.erase(st.index)
		if touches.size() == 2:
			var ks := touches.keys()
			pinch_d0 = (touches[ks[0]] as Vector2).distance_to(touches[ks[1]])
			pinch_z0 = zoom_target
			left_down = false
			drag_mode = ""
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if touches.has(sd.index):
			touches[sd.index] = sd.position - global_position
			if touches.size() == 2 and pinch_d0 > 10.0:
				var ks := touches.keys()
				var a: Vector2 = touches[ks[0]]
				var b: Vector2 = touches[ks[1]]
				_zoom_to(pinch_z0 * a.distance_to(b) / pinch_d0, (a + b) * 0.5)
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		_zoom_to(zoom_target * mg.factor, mg.position - global_position)


func _gui_input(event: InputEvent) -> void:
	if not enabled or not shown or walk_dir != 0.0 or scan.active or peel_t >= 0.0 or poof_t >= 0.0:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if touches.size() >= 2:
					return
				left_down = true
				quirk_stop()
				drag_mode = ""
				press_pos = mb.position
				if _zip_grab_at(mb.position):
					drag_mode = "zip"
			elif left_down:
				left_down = false
				if drag_mode == "spin":
					_end_spin()
				elif drag_mode == "zip":
					_zip_release()
				elif drag_mode == "":
					_click(mb.position)
				drag_mode = ""
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			pan_down = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_to(zoom_target * 1.22, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_to(zoom_target / 1.22, mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if pan_down and zoom > 1.01:
			_pan_by(mm.relative)
			return
		if left_down and drag_mode == "" and mm.position.distance_to(press_pos) > (14.0 if _is_touch() else 8.0):
			var d := mm.position - press_pos
			# 확대한 상태에서 위아래로 끌면 화면 이동, 옆으로 끌면 돌리기
			drag_mode = "pan" if (zoom > 1.05 and abs(d.y) > abs(d.x) * 1.2) else "spin"
			if drag_mode == "spin" and _deaf_turn():
				drag_mode = "blocked"      # 119번이 못 알아들음: 이번 끌기는 버림 (손을 떼도 누른 것으로 안 침)
		if left_down and drag_mode == "spin" and poly:
			# 3D 캐릭터: 손은 '가리키는 각도'만 옮기고, 몸은 무게를 갖고 따라옴 (_tick_poly_spin)
			if poly_mode != "drag":
				poly_mode = "drag"
				poly_drag = yaw
			poly_drag += mm.relative.x * 0.0125
			poly_still = 0.0
		elif left_down and drag_mode == "spin":
			var dy := mm.relative.x * 0.0125
			yaw += dy
			yaw_target = yaw
			yaw_vel = lerp(yaw_vel, dy / max(0.001, get_process_delta_time()), 0.5)
		elif left_down and drag_mode == "pan":
			_pan_by(mm.relative)
		elif left_down and drag_mode == "zip":
			_zip_move(mm.position)


func _pan_by(rel: Vector2) -> void:
	var ppc := _px_per_cm()
	anchor_on = false
	center_target = _clamp_center(center_target + Vector2(-rel.x, rel.y) / ppc, zoom_target)
	center = center_target


func _end_spin() -> void:
	# 손을 떼면 돌리던 방향을 살려 가까운 앞/뒤로 착 돌아감
	if poly:
		# 3D 캐릭터: 돌던 기세를 그대로 싣고 가까운 앞/뒤로 (살짝 지나쳤다 돌아옴)
		poly_mode = ""
		yaw_vel = clamp(yaw_vel, -POLY_VEL_MAX, POLY_VEL_MAX)
		yaw_target = round((yaw + clamp(yaw_vel * 0.11, -1.2, 1.2)) / PI) * PI
		return
	var lead: float = clamp(yaw_vel * 0.14, -1.2, 1.2)
	yaw_target = round((yaw + lead) / PI) * PI
	yaw_vel = 0.0


## A/D: 반 바퀴 (앞 <-> 뒤). dir +1 = D(오른쪽으로), -1 = A(왼쪽으로)
func rotate_step(dir: int) -> void:
	if not shown or scan.active:
		return
	if _deaf_turn():
		return
	yaw_target = round(yaw_target / PI) * PI + dir * PI
	if poly and not (left_down and drag_mode == "spin"):
		poly_mode = "key"
	Sfx.play("tick", 1.3)


func _zoom_to(z: float, at: Vector2) -> void:
	if not shown or scan.active:
		return
	z = clamp(z, 1.0, ZOOM_MAX)
	if is_equal_approx(z, zoom_target):
		return
	anchor_w = _screen_to_world(at)
	anchor_s = at
	anchor_on = true
	if abs(z - zoom_target) > 0.05:
		Sfx.play("tick", 1.6 if z > zoom_target else 1.1, -10.0)
	zoom_target = z


func zoom_in(at: Vector2) -> void:
	_zoom_to(zoom_target * 1.5, at)


func zoom_out() -> void:
	_zoom_to(zoom_target / 1.5, size * 0.5)


func pan(dy: float) -> void:
	if not shown or zoom <= 1.01:
		return
	anchor_on = false
	center_target = _clamp_center(center_target + Vector2(0, dy * view_cm / zoom), zoom_target)


## 화면 좌표 -> 지금 보이는 면의 그림 픽셀. 돌아가는 중이면 (-1,-1)
func _to_pixel(at: Vector2) -> Vector2:
	if abs(sin(yaw)) > 0.12:
		return Vector2(-1, -1)
	return _local_to_px(facing, _board_local(at))


func _board_local(at: Vector2) -> Vector2:
	# 뒤를 보고 있으면 보드의 좌우가 화면과 반대
	var w := _screen_to_world(at)
	if facing == "back":
		w.x = -w.x
	return w


## 그림 한 장에서 px 과 가장 가까운 불투명 픽셀까지의 거리 (limit 안에서만 찾음)
func _dist_to_image(h: Dictionary, px: Vector2, limit: float) -> float:
	var r: Rect2i = h["rect"]
	var im: Image = h["image"]
	var lp := px - Vector2(r.position)
	var lim := int(ceil(limit))
	if lp.x < -lim or lp.y < -lim or lp.x > r.size.x + lim or lp.y > r.size.y + lim:
		return INF
	var best := INF
	var x0: int = max(0, int(lp.x) - lim)
	var x1: int = min(r.size.x - 1, int(lp.x) + lim)
	var y0: int = max(0, int(lp.y) - lim)
	var y1: int = min(r.size.y - 1, int(lp.y) + lim)
	var step: int = max(1, lim / 8)
	var y := y0
	while y <= y1:
		var x := x0
		while x <= x1:
			if im.get_pixel(x, y).a > 0.3:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(lp)
				if d < best:
					best = d
			x += step
		y += step
	# 그림 안을 직접 눌렀으면 0
	if lp.x >= 0 and lp.y >= 0 and lp.x < r.size.x and lp.y < r.size.y and im.get_pixel(int(lp.x), int(lp.y)).a > 0.3:
		best = 0.0
	return best


func _click(at: Vector2) -> void:
	var px := _to_pixel(at)
	if px.x < 0:
		# 몸 그림 밖(또는 돌아서는 중)이어도 옆에 선 장비는 눌림
		if prop and prop_hit(at):
			pending_click = -1.0
			touched.emit("equip", -1)
		return
	if p.get("weird", false):
		# 이상한 캐릭터: 두 번 눌러 환복하려 하면 붉게 반짝이며 거부 (옷은 절대 안 바뀜). 한 번은 말만 겁니다.
		if not _opaque(facing + "_show", px):
			return
		if pending_click >= 0.0 and at.distance_to(pending_pos) < 60.0:
			pending_click = -1.0
			refuse()
			touched.emit("weird_change", -1)
		else:
			pending_click = 0.0
			pending_pos = at
			if showcase:
				touched.emit("weird", -1)      # 도감: 누르자마자 한마디
		return
	if showcase:
		# 도감: 몸(가장자리 조금 바깥 포함)을 누를 때마다 한마디("talk"), 곧바로 두 번 누르면 옷을 바꿔 입음
		if not _opaque_near(facing + "_show", px, (TOL_TOUCH if _is_touch() else TOL_MOUSE * 2.0) / (_px_per_cm() * k_cm)):
			return
		if DB.special(str(p.get("char", ""))).get("slime", false):
			poked.emit(at)      # 118번: 도감에서도 누를 때마다 점액이 튐
		if pending_click >= 0.0 and at.distance_to(pending_pos) < 60.0:
			pending_click = -1.0
			touched.emit("change", -1)
		else:
			pending_click = 0.0
			pending_pos = at
			touched.emit("talk", -1)
		return
	if disguised:
		# 114번: 변신해 있는 동안은 몸 어디를 눌러도 연기가 터지며 본모습이 나옴 (2026-12-14 사용자). 잘못된 터치로 안 침
		if _opaque_near(facing + "_show", px, (TOL_TOUCH if _is_touch() else TOL_MOUSE * 2.0) / (_px_per_cm() * k_cm)):
			_poof_start()
		return
	if robot and p.get("changed", false):
		# 로봇(103번): 환복한 뒤에는 어디를 눌러도 나사 같은 조각만 끝없이 튀어나옴 (2026-12-12 사용자). 잘못된 터치로 안 침
		if _opaque(facing + "_show", px) and Time.get_ticks_msec() - last_change_ms >= 450:
			pop_bits(at)
			touched.emit("bits", -1)
		return
	var in_lens := _in_lens(at)
	var key := facing + ("_lens" if in_lens else "_show")
	# 118번 슬라임: 몸(가장자리 조금 바깥 포함)을 누를 때마다 화면에 점액이 튐. 환복·물건·잘못된 터치 판정은 평소대로 이어짐 (2026-12-21 사용자)
	if p.get("slime", false) and _opaque_near(key, px, (TOL_TOUCH if _is_touch() else TOL_MOUSE * 2.0) / (_px_per_cm() * k_cm)):
		poked.emit(at)
	# 환복 더블클릭의 두 번째 터치는 물건 판정보다 먼저 (2026-12-10 테스터: 환복 터치가 잘 안 먹음).
	# 첫 번째를 몸에 눌렀고 거의 같은 자리를 곧바로 다시 누르면, 물건 테두리나 몸 가장자리에 걸쳐도 환복
	if not p.get("changed", false) and pending_click >= 0.0 and at.distance_to(pending_pos) < (36.0 if _is_touch() else 20.0):
		pending_click = -1.0
		touched.emit("change", -1)
		return
	# 액세서리가 먼저: 보이지 않는 판정 테두리(마우스는 얇게, 터치는 넉넉하게) 안이면 액세서리
	var tol_screen := TOL_TOUCH if _is_touch() else TOL_MOUSE
	if fairy:
		# 요정(102번): 판정 테두리도 몸 크기만큼 줄어듦 → 확대하지 않으면 깨알 같은 물건을 정확히 눌러야 함 (2026-12-12 사용자: 꼭 확대해서 작업하게)
		tol_screen *= clampf(height_cm * _px_per_cm() / 320.0, 0.2, 1.0)      # 끝까지 확대하면 보통 환자와 같은 너그러움
	var tol_px: float = tol_screen / (_px_per_cm() * k_cm)
	var best := -1
	var best_d := INF
	for h in hits.get(key, []):
		var d := _dist_to_image(h, px, tol_px)
		if d <= tol_px and d < best_d:
			best_d = d
			best = int(h["index"])
	if best < 0 and facing == "front":
		best = _denture_hit(px, tol_px)
	if best >= 0:
		pending_click = -1.0
		var bit: Dictionary = p["items"][best]
		if bit.get("cooled", false):
			touched.emit("cooled", best)        # 이미 닦은 문신: 아무 일 없음
		elif str(bit.get("action", "")) == "cool" and towel_tool:
			touched.emit("towel_hint", best)    # 문신은 손가락이 아니라 찬 물수건으로 (패널티 없음)
		else:
			touched.emit("item", best)
		return
	# 딸려 온 장비: 환자 뒤에 서 있으므로 몸에 가리지 않은 곳만 (2026-12-20 사용자)
	if prop and prop_hit(at) and not _opaque(key, px):
		pending_click = -1.0
		touched.emit("equip", -1)
		return
	if not p.get("changed", false):
		# 환복 전 첫 터치는 몸 가장자리 조금 바깥(팔 사이 틈 등)도 몸으로 봄
		if not _opaque_near(key, px, (TOL_TOUCH if _is_touch() else TOL_MOUSE * 2.0) / (_px_per_cm() * k_cm)):
			return
	elif not _opaque(key, px):
		return
	if not p.get("changed", false):
		# 환복 전: 두 번 빠르게 누르면 검사복. 한 번만 누르고 말면 잘못된 터치.
		if pending_click >= 0.0 and at.distance_to(pending_pos) < 60.0:
			pending_click = -1.0
			touched.emit("change", -1)
		else:
			pending_click = 0.0
			pending_pos = at
			pending_safe = _zip_zone(px)
		return
	if _zip_zone(px):
		# 112번: 지퍼 근처는 몇 번을 눌러도 패널티 없음 (2026-12-13 사용자)
		zipper.emit("touch")
		return
	if Time.get_ticks_msec() - last_change_ms < 450:
		return      # 환복 더블클릭의 여운
	if Time.get_ticks_msec() - last_wrong_ms < 350:
		return      # 실수로 연달아 누른 것은 한 번으로
	last_wrong_ms = Time.get_ticks_msec()
	touched.emit("wrong", -1)


func _opaque_near(key: String, px: Vector2, r: float) -> bool:
	if _opaque(key, px):
		return true
	for i in 8:
		var o := Vector2.from_angle(i * TAU / 8.0)
		if _opaque(key, px + o * r) or _opaque(key, px + o * r * 0.5):
			return true
	return false


func _opaque(key: String, px: Vector2) -> bool:
	if not img.has(key):
		return false
	var im: Image = img[key]
	if px.x < 0 or px.y < 0 or px.x >= im.get_width() or px.y >= im.get_height():
		return false
	return im.get_pixel(int(px.x), int(px.y)).a > 0.5


## 지금 옷 그림에서 입이 있는 자리. 모자·후드·마스크를 쓴 옷 그림은 얼굴이 몇 칸 옮겨 그려져 있어 face_shift 만큼 따라감.
func _lip_px() -> Vector2:
	var lip := CharLib.landmark(cs, "front", "lip")
	var sh: Array = cs.get("face_shift", {}).get(outfit(), [])
	if sh.size() >= 2:
		lip += Vector2(float(sh[0]), float(sh[1]))
	return lip


## 입 자리 (틀니 꾸물거림) 를 지금 옷 그림에 맞춤
func _set_mouth() -> void:
	if mat_front == null or cs.is_empty() or img_size.x <= 0:
		return
	var lip := _lip_px()
	var mw: float = float(cs["landmarks"]["front"].get("mouth_w", [12.0])[0])
	mat_front.set_shader_parameter("mouth", Vector4(lip.x / img_size.x, lip.y / img_size.y, mw * 1.7 / img_size.x, mw * 1.1 / img_size.y))


## 틀니: 그림에는 없고 입가를 누르면 빠짐
func _denture_hit(px: Vector2, tol_px: float) -> int:
	var items: Array = [] if disguised else p.get("items", [])
	for i in items.size():
		var it: Dictionary = items[i]
		if it.get("hidden", false) and not it.get("removed", false):
			var lip := _lip_px()
			var mw: float = float(cs["landmarks"]["front"].get("mouth_w", [12.0])[0])
			var d := (px - lip) / Vector2(mw * 1.5 + tol_px, mw * 0.9 + tol_px)
			if d.length() <= 1.0:
				return i
	return -1


func has_denture() -> bool:
	if disguised:
		return false
	for it in p.get("items", []):
		if it.get("hidden", false) and not it.get("removed", false):
			return true
	return false


# ------------------------------------------------------------------ 움직임

func walk_in(done: Callable) -> void:
	if not shown:
		done.call()
		return
	walk = -1.0
	walk_target = 0.0
	walk_dir = 1.05      # 왼쪽에서 걸어 들어옴 (약 1초, 2026-12-10 사용자: 입장이 보이게)
	walk_done = done


func walk_out(angry: bool, done: Callable) -> void:
	if not shown:
		done.call()
		return
	walk_target = -1.05 if angry else 1.05
	var dir := -1.9 if angry else 1.2   # 화나면 왼쪽(돌아감)으로 빠르게, 촬영·이관은 오른쪽으로 퇴장
	walk_done = done
	if p.get("ninja", false) and p.get("changed", false) and not ninja_back and poof_t < 0.0:
		# 116번: 통나무를 두고 갈 수는 없으니, 연기와 함께 닌자가 돌아와서 걸어 나감
		ninja_back = true
		_ninja_smoke(func():
			_compose()
			_swap_cores()
			walk_dir = dir)
		ninja.emit("back_angry" if angry else "back")
	else:
		walk_dir = dir
	yaw_target = round(yaw_target / TAU) * TAU
	zoom_target = 1.0
	anchor_on = false
	center_target = _home()
	lens_on = false
	_update_lens()


## 말풍선 색: 120번 업보만 붉은 바탕에 흰 글씨 (2026-12-21 사용자: "붉은색 말풍선으로 무서운 말을 하고"), 나머지는 흰 바탕
var bubble_red := false
## 말풍선 꼬리와 등장 (2026-12-28 다듬기): 꼬리는 말하는 사람 머리 쪽을 가리키는 도트 계단 삼각형,
## 말풍선은 꼬리 끝에서 톡 튀어나오듯 커지며 나옴. 머리가 화면 밖이거나 돋보기를 피해 옮겨 앉으면 꼬리는 안 그림.
const BUBBLE_POP_SEC := 0.2
var bubble_tail := -1.0         # 꼬리 x (말풍선 안 좌표). 음수 = 꼬리 없음
var bubble_pop := 1.0           # 나온 뒤 지난 시간 (초)

func _draw_bubble_tail() -> void:
	if bubble_tail < 0.0:
		return
	var fill := Color(DB.KARMA_BUBBLE) if bubble_red else Color.WHITE
	var ink := Color(DB.KARMA_BUBBLE_EDGE) if bubble_red else UI.INK
	var tx := roundf(bubble_tail)
	var y0 := bubble.size.y
	# 상자 아래 테두리(선 2 + 그림자 2)를 꼬리 폭만큼 바탕색으로 덮어 속이 이어져 보이게
	bubble.draw_rect(Rect2(tx - 4.0, y0 - 4.0, 8.0, 4.0), fill)
	for i in 4:
		var w := 8.0 - 2.0 * i
		var y := y0 + 2.0 * i
		bubble.draw_rect(Rect2(tx - w * 0.5 - 2.0, y, w + 4.0, 2.0), ink)
		bubble.draw_rect(Rect2(tx - w * 0.5, y, w, 2.0), fill)
	bubble.draw_rect(Rect2(tx - 1.0, y0 + 8.0, 2.0, 2.0), ink)


func _bubble_look() -> void:
	var red: bool = p.get("karma", false)
	if red == bubble_red:
		return
	bubble_red = red
	if red:
		bubble.add_theme_stylebox_override("panel", UI.box(Color(DB.KARMA_BUBBLE), Color(DB.KARMA_BUBBLE_EDGE), 2, 2))
		bubble_label.add_theme_color_override("font_color", Color(DB.KARMA_BUBBLE_INK))
	else:
		bubble.add_theme_stylebox_override("panel", UI.box(Color.WHITE, UI.INK, 2, 2))
		bubble_label.add_theme_color_override("font_color", UI.INK)


func say(text: String, sec := 1.8) -> void:
	text = Lang.t(text)
	_bubble_look()
	bubble_label.text = text
	bubble_label.add_theme_font_size_override("font_size", UI.fs(18))      # 글씨 크기 설정 반영
	var long := Lang.width_of(text) > 18.0
	bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if long else TextServer.AUTOWRAP_OFF
	bubble_label.custom_minimum_size = Vector2(minf(380.0 * UI.fs(18) / 18.0, size.x - 40.0) if long else 0.0, 0)
	bubble.custom_minimum_size = Vector2.ZERO
	bubble.size = Vector2.ZERO
	bubble.visible = true
	bubble.reset_size()
	bubble_pop = 0.0
	bubble.scale = Vector2.ONE * 0.6
	bubble.queue_redraw()
	bubble_time = max(sec, 0.9 + Lang.width_of(text) * 0.06)      # 긴 대사는 읽을 시간을 더 줌


func head_screen() -> Vector2:
	if not shown or cs.is_empty():
		return size * 0.5
	return _world_to_screen(Vector2(0, height_cm * (1.0 - 0.02)))


func _process(delta: float) -> void:
	t += delta
	_fit_viewport()
	if not shown or cs.is_empty():
		return
	# 환복 전 한 번 클릭: 두 번째가 안 오면 잘못된 터치
	if pending_click >= 0.0:
		pending_click += delta
		if pending_click > DOUBLE_SEC:
			pending_click = -1.0
			if showcase:
				pass      # 도감에서는 누른 순간 이미 말을 함
			elif enabled and p.get("weird", false):
				touched.emit("weird", -1)
			elif enabled and not p.get("changed", false) and not showcase:
				if pending_safe:
					zipper.emit("touch")
				else:
					touched.emit("wrong", -1)
	# 돌리기: 빠르게 따라붙는 스프링
	if poly:
		_tick_poly_spin(delta)
	elif not (left_down and drag_mode == "spin"):
		var diff := yaw_target - yaw
		if abs(diff) > 0.0005:
			yaw += diff * min(1.0, delta * 16.0)
			if abs(yaw_target - yaw) < 0.003:
				yaw = yaw_target
	var nface := "front" if cos(yaw) >= 0.0 else "back"
	if nface != facing:
		facing = nface
		overlay.queue_redraw()
	pivot.rotation.y = yaw
	if core_front:
		# 촬영대에 반듯이 누워 있는 동안은 판의 하얀 속·옆면을 그리지 않음 (2026-12-21 사용자: "누울때는 아예 안보이게").
		# 멀리서 내려다보면 원근 때문에 하얀 속이 윤곽선 밖으로 한두 점씩 삐져나와 누끼 찌꺼기처럼 보였음
		var flat: bool = scan.lying()
		core_front.visible = facing == "front" and not flat
		core_back.visible = facing == "back" and not flat
	if poly:
		_tick_poly()
	# 확대: 커서 아래 지점을 붙잡은 채 부드럽게
	if not scan.active:
		view_override = 0.0          # 촬영 연출이 아닐 때는 늘 기본 화면 기준 (축소된 채 남는 일 방지)
		if abs(zoom - zoom_target) > 0.0005:
			zoom = lerp(zoom, zoom_target, min(1.0, delta * 18.0))
			if abs(zoom - zoom_target) < 0.002:
				zoom = zoom_target
			if anchor_on:
				var ppc := size.y / (view_cm / zoom)
				var d := (anchor_s - size * 0.5) / ppc
				center_target = _clamp_center(Vector2(anchor_w.x - d.x, anchor_w.y + d.y + lift), zoom)
				center = center_target
		elif anchor_on:
			anchor_on = false
		if zoom_target <= 1.001 and not anchor_on:
			center_target = _home()
		if center.distance_to(center_target) > 0.01:
			center = center.lerp(center_target, min(1.0, delta * 16.0))
	# 걸어 들어오고 나가기
	if walk_dir != 0.0:
		# 들어올 때는 도착 직전에 살짝 느려지며 멈춤
		var slow := 1.0
		if walk_target == 0.0:
			slow = clampf(abs(walk_target - walk) * 4.0, 0.3, 1.0)
		walk += walk_dir * delta * slow
		var arrived := (walk_dir > 0 and walk >= walk_target) or (walk_dir < 0 and walk <= walk_target)
		var stride := t * 10.0
		if fairy:
			bob = 0.0           # 날아서 들어오고 나감 (_tick_fairy)
		else:
			bob = abs(sin(stride)) * 3.2
			rig.rotation.z = sin(stride) * 0.035
			if int(stride / PI) != step_i:
				step_i = int(stride / PI)
				if not scan.active:
					if robot:
						Sfx.play("clink", 0.55 + randf() * 0.1, -13.0)      # 쇠 발소리
					else:
						Sfx.play("steps", 1.0 + randf() * 0.15, -9.0)
		if arrived:
			walk = walk_target
			walk_dir = 0.0
			bob = 0.0
			rig.rotation.z = 0.0
			if walk_done.is_valid():
				var cb := walk_done
				walk_done = Callable()
				cb.call()
	_tick_quirk(delta)
	if not scan.active:
		var jit := 0.0
		if p.get("weird", false) and int(t * 7.0) % 5 == 0:
			jit = 1.2
		var span := view_cm * size.x / size.y
		rig.position = Vector3(walk * span, bob + jit + q_lift, 0)
		if quirk_t >= 0.0:
			rig.rotation.z = q_lean
			rig.rotation.x = q_tilt * (1.0 if facing == "front" else -1.0)      # 등을 보이고 있으면 반대쪽이 '앞'
			rig.scale = Vector3(2.0 - q_squash, q_squash, 1.0)
	if prop:
		if prop_pop >= 0.0:
			prop_pop += delta
			if prop_pop >= PROP_POP_SEC:
				prop_pop = -1.0
		_place_prop()
	if fairy:
		_tick_fairy(delta)
	_tick_zip(delta)
	_tick_poof(delta)
	# 환복 연출
	_tick_change(delta)
	_tick_refuse(delta)
	# 틀니: 3초에 한 번 입이 빠르게 꾸물거림
	var wig := 0.0
	if has_denture():
		wiggle_t = fmod(wiggle_t + delta, 3.0)
		if wiggle_t < 0.42:
			wig = sin(wiggle_t * 46.0) * (1.0 - wiggle_t / 0.42)
	if mat_front:
		mat_front.set_shader_parameter("wiggle", wig)
	_apply_camera()
	_update_lens()
	queue_redraw()
	_tick_bits(delta)
	# 떼어낸 액세서리
	if not flyers.is_empty():
		for f in flyers:
			f["t"] += delta
		flyers = flyers.filter(func(f): return f["t"] < 1.0)
		overlay.queue_redraw()
	elif glasses:
		overlay.queue_redraw()
	_update_glow()
	if bubble.visible:
		bubble_time -= delta
		if bubble_time <= 0:
			bubble.visible = false
		else:
			var sp := head_screen()
			# 머리 위 12px: 그 틈에 꼬리(10px)가 들어감
			bubble.position = (sp - Vector2(bubble.size.x * 0.5, bubble.size.y + 12)).clamp(Vector2(8, 8), size - bubble.size - Vector2(8, 8)).round()
			var tail := sp.x - bubble.position.x
			# 꼬리는 말풍선이 제자리(머리 바로 위)에 있을 때만: 머리가 화면 밖이라 밀려났으면 가리킬 곳이 없음
			if bubble.position.y + bubble.size.y > sp.y - 10.0 or tail < 14.0 or tail > bubble.size.x - 14.0:
				tail = -1.0
			# 돋보기가 얼굴 위에 있으면 말풍선이 돋보기에 가려지므로 돋보기 위(자리가 없으면 아래)로 비켜 줌
			if lens_on and Rect2(bubble.position, bubble.size).intersects(Rect2(lens_pos - Vector2(LENS_R, LENS_R) * 1.42, Vector2(LENS_R, LENS_R) * 2.84)):
				var by: float = lens_pos.y - LENS_R * 1.42 - bubble.size.y - 6.0
				if by < 8.0:
					by = lens_pos.y + LENS_R * 1.42 + 6.0
				bubble.position.y = minf(by, size.y - bubble.size.y - 8.0)
				tail = -1.0
			if tail != bubble_tail:
				bubble_tail = tail
				bubble.queue_redraw()
			# 톡 튀어나옴: 꼬리 끝(없으면 아래 가운데)을 축으로 살짝 넘쳤다가 제 크기로
			if bubble_pop < BUBBLE_POP_SEC:
				bubble_pop += delta / maxf(0.01, Engine.time_scale)
				var k := clampf(bubble_pop / BUBBLE_POP_SEC, 0.0, 1.0) - 1.0
				bubble.pivot_offset = Vector2(tail if tail >= 0.0 else bubble.size.x * 0.5, bubble.size.y + 10.0)
				bubble.scale = Vector2.ONE * (0.6 + 0.4 * (1.0 + 2.70158 * k * k * k + 1.70158 * k * k))
			elif bubble.scale != Vector2.ONE:
				bubble.scale = Vector2.ONE


# ------------------------------------------------------------------ 귀여운 버릇

## 이번 방문의 버릇을 정함 ("" = 없음). 들어와서 잠깐 뒤 한 번, 그 뒤로는 가만히 서 있을 때 가끔 다시 나옴.
func set_quirk(kind: String) -> void:
	quirk = kind if QUIRK_SEC.has(kind) else ""
	quirk_t = -1.0
	quirk_wait = randf_range(DB.QUIRK_FIRST[0], DB.QUIRK_FIRST[1])
	_quirk_rest()


## 하던 버릇을 바로 멈춤 (화면을 누르거나, 확대·돋보기·환복·촬영이 시작될 때)
func quirk_stop() -> void:
	if quirk_t < 0.0:
		return
	quirk_t = -1.0
	quirk_wait = randf_range(DB.QUIRK_GAP[0], DB.QUIRK_GAP[1])
	_quirk_rest()


func _quirk_rest() -> void:
	if rig and scan and not scan.active:
		rig.position.y -= q_lift      # 이번 프레임에 바로 누른 자리 계산이 맞도록
	q_lift = 0.0
	q_lean = 0.0
	q_tilt = 0.0
	q_squash = 1.0
	if rig:
		rig.rotation.x = 0.0
		rig.scale = Vector3.ONE
		if walk_dir == 0.0:
			rig.rotation.z = 0.0


## 버릇을 해도 되는 때: 가만히 서 있고, 플레이어가 들여다보거나 만지는 중이 아닐 때만
func _quirk_ok() -> bool:
	return quirk != "" and shown and enabled and not frozen and not scan.active and walk_dir == 0.0 and change_t < 0.0 and peel_t < 0.0 \
		and refuse_t < 0.0 and zoom_target <= 1.05 and not lens_on and not left_down and drag_mode == "" and not p.get("weird", false)


func _quirk_beat(n: int) -> bool:
	if n <= quirk_beat:
		return false
	quirk_beat = n
	return true


func _tick_quirk(delta: float) -> void:
	if quirk == "":
		return
	if quirk_t < 0.0:
		if _quirk_ok():
			quirk_wait -= delta
			if quirk_wait <= 0.0:
				quirk_t = 0.0
				quirk_beat = -1
		return
	if not _quirk_ok():
		quirk_stop()
		return
	quirk_t += delta
	var x := quirk_t
	var dur: float = QUIRK_SEC[quirk]
	var head := head_screen()
	q_lift = 0.0
	q_lean = 0.0
	q_tilt = 0.0
	q_squash = 1.0
	match quirk:
		"hop":
			# 움츠렸다가 크게 한 번, 작게 한 번 깡충. 뛸 때마다 머리 옆에 반짝이
			if x < 0.10:
				q_squash = 1.0 - 0.07 * sin(x / 0.10 * PI * 0.5)
			elif x < 0.46:
				var k := (x - 0.10) / 0.36
				q_lift = 11.0 * sin(k * PI)
				q_squash = 1.0 + 0.04 * (1.0 - k)
				if _quirk_beat(0):
					Sfx.play("boing", 1.0, -7.0)
					quirk_fx.emit("sparkle", head)
			elif x < 0.54:
				q_squash = 1.0 - 0.06 * sin((x - 0.46) / 0.08 * PI * 0.5)
			elif x < 0.84:
				var k2 := (x - 0.54) / 0.30
				q_lift = 7.0 * sin(k2 * PI)
				q_squash = 1.0 + 0.03 * (1.0 - k2)
				if _quirk_beat(1):
					Sfx.play("boing", 1.2, -9.0)
					quirk_fx.emit("sparkle", head)
			else:
				q_squash = 1.0 - 0.04 * (1.0 - (x - 0.84) / (dur - 0.84))
		"tiptoe":
			# 까치발을 들고 보드판 쪽으로 기웃
			var up := clampf(x / 0.22, 0.0, 1.0) if x < 1.05 else clampf(1.0 - (x - 1.05) / 0.2, 0.0, 1.0)
			up = up * up * (3.0 - 2.0 * up)
			q_lift = 3.2 * up + (0.5 * sin(x * 11.0) * up)
			q_squash = 1.0 + 0.022 * up
			q_lean = -0.04 * up
			if _quirk_beat(0):
				quirk_fx.emit("peek", head)
		"sway":
			# 흥얼거리며 좌우로 두 번 흔들. 음표가 떠오름
			var env := sin(clampf(x / dur, 0.0, 1.0) * PI)
			q_lean = sin(x / dur * TAU * 2.0) * 0.055 * env
			q_lift = absf(sin(x / dur * TAU * 2.0)) * 0.9 * env
			if x > 0.2 and _quirk_beat(0):
				Sfx.play("combo", 0.75, -12.0)
				quirk_fx.emit("note", head)
			if x > 1.15 and _quirk_beat(1):
				Sfx.play("combo", 0.94, -12.0)
				quirk_fx.emit("note", head)
		"bow":
			# 꾸벅 인사: 앞으로 숙였다가 잠깐 멈추고 일어남
			var b := 0.0
			if x < 0.3:
				b = sin(x / 0.3 * PI * 0.5)
			elif x < 0.72:
				b = 1.0
			else:
				b = cos(clampf((x - 0.72) / 0.4, 0.0, 1.0) * PI * 0.5)
			q_tilt = 0.5 * b
			q_squash = 1.0 - 0.035 * b
		"doze":
			# 꾸벅꾸벅 기울다가 화들짝 깸
			if x < 1.7:
				var d := x / 1.7
				q_lean = 0.085 * d * d + 0.012 * sin(x * 6.5) * d
				q_squash = 1.0 - 0.02 * d
				if x > 0.35 and _quirk_beat(0):
					quirk_fx.emit("zzz", head)
				if x > 1.05 and _quirk_beat(1):
					quirk_fx.emit("zzz", head)
			else:
				var w := clampf((x - 1.7) / 0.3, 0.0, 1.0)
				q_lift = 3.5 * sin(w * PI)
				q_lean = 0.085 * maxf(0.0, 1.0 - (x - 1.7) / 0.07)
				if _quirk_beat(2):
					Sfx.play("tick", 0.8, -8.0)
					quirk_fx.emit("startle", head)
		"jog":
			# 제자리 뛰기: 몸이 근질근질한 달리기 애호가
			var env2 := sin(clampf(x / dur, 0.0, 1.0) * PI)
			var stride := x * 15.0
			q_lift = absf(sin(stride)) * 2.8 * env2
			q_lean = sin(stride) * 0.032 * env2
			if _quirk_beat(int(stride / PI)):
				Sfx.play("steps", 1.25 + randf() * 0.15, -13.0)
	if quirk_t >= dur:
		quirk_stop()


## 환복 거부: 붉게 세 번 반짝이고 살짝 떨림. 누를 때마다 다시 처음부터.
func refuse(sec := REFUSE_SEC) -> void:
	refuse_t = 0.0
	refuse_sec = sec


## 119번 (2026-12-21 사용자): 돌리려 하면 절반은 못 알아듣고 붉게 움찔거림. 못 알아들은 바로 다음 시도는 무조건 됨.
## true 면 이번 돌리기는 없던 일. 도감 상세 보기에서는 그냥 돎
func _deaf_turn() -> bool:
	if showcase or not p.get("deaf", false) or walk_dir != 0.0:
		return false
	if deaf_turn_miss:
		deaf_turn_miss = false
		return false
	if randf() >= float(DB.DEAF_TURN_MISS):
		return false
	deaf_turn_miss = true
	refuse(float(DB.DEAF_REFUSE_SEC))
	deaf.emit("turn")
	return true


func _tick_refuse(delta: float) -> void:
	if refuse_t < 0.0 or mat_front == null:
		return
	refuse_t += delta
	var a := 0.0
	if refuse_t < refuse_sec:
		a = pow(abs(sin(refuse_t / refuse_sec * PI * (3.0 if refuse_sec > 1.0 else 2.0))), 0.6)
	else:
		refuse_t = -1.0
	for m in [mat_front, mat_back]:
		m.set_shader_parameter("alarm", a)
	if a > 0.0 and not scan.active:
		rig.position.x += sin(refuse_t * 90.0) * 0.35 * a


func _tick_change(delta: float) -> void:
	if change_t < 0.0 or mat_front == null:
		return
	change_t += delta
	var ct := change_t
	# 0.00~0.10 전체가 섬광 실루엣 + 앞으로 불룩 / 0.10~0.20 제자리 / 0.12~0.42 머리끝에서 발끝으로 걷힘
	var bulge := 0.0
	if ct < 0.10:
		bulge = sin(ct / 0.10 * PI * 0.5)
	elif ct < 0.22:
		bulge = cos((ct - 0.10) / 0.12 * PI * 0.5)
	pivot.scale = Vector3.ONE * (1.0 + 0.075 * bulge)
	var top_v: float = float(cs["landmarks"]["front"]["top"][1]) / img_size.y
	var bot_v: float = float(cs["landmarks"]["front"]["foot_bottom"][1]) / img_size.y
	var k: float = clamp((ct - 0.12) / 0.30, 0.0, 1.0)
	var wipe: float = lerp(top_v - 0.06, bot_v + 0.06, k)
	var on := 1.0
	if ct >= 0.46:
		on = 0.0
		change_t = -1.0
		pivot.scale = Vector3.ONE
	for m in [mat_front, mat_back]:
		m.set_shader_parameter("flash", on)
		m.set_shader_parameter("wipe", wipe)
	if poly:
		poly.set_flash(on, (org["front"].y - wipe * img_size.y) * k_cm)


# ------------------------------------------------------------------ 114번: 변신이 풀리는 연기

## 변신한 몸을 누름: 발끝부터 머리까지 연기 덩이가 터지고, 가장 짙을 때 본모습으로 바뀜
func _poof_start() -> void:
	if poof_t >= 0.0 or not disguised:
		return
	poof_t = 0.0
	poof_swapped = false
	pending_click = -1.0
	left_down = false
	drag_mode = ""
	quirk_stop()
	_puff_burst(height_cm, true)
	disguise.emit("poof")


## 연기 덩이: 키를 따라 13cm 마다 양옆으로 한 쌍(+ 하나 걸러 가운데 하나). 빠르게 부풀었다가 위로 흩어지며 줄어듦
func _puff_burst(tall: float, leaf: bool) -> void:
	var ppc := _px_per_cm()
	var rows := int(ceil(tall / 13.0)) + 1
	for r in rows:
		var y := minf(tall + 4.0, r * 13.0 + randf_range(-3.0, 3.0))
		var xs := [-randf_range(7.0, 18.0), randf_range(7.0, 18.0)]
		if r % 2 == 0:
			xs.append(randf_range(-4.0, 4.0))
		for x in xs:
			var out := Vector2(signf(x) * randf_range(8.0, 26.0), -randf_range(10.0, 34.0)) * ppc / 3.0
			puffs.append({"pos": _world_to_screen(Vector2(x, y)), "vel": out, "r": randf_range(14.0, 22.0) * ppc, "t": -randf() * 0.07,
				"life": randf_range(0.6, 0.92), "col": randi() % DB.POOF_COLORS.size(), "leaf": false})
	# 펑: 작은 덩이 몇 개는 사방으로 멀리 튐
	for i in 10:
		var dir := Vector2.from_angle(randf() * TAU)
		puffs.append({"pos": _world_to_screen(Vector2(dir.x * 10.0, tall * randf_range(0.25, 0.85))), "vel": dir * randf_range(70.0, 130.0) * ppc / 3.0,
			"r": randf_range(6.0, 10.0) * ppc, "t": -randf() * 0.04, "life": randf_range(0.45, 0.7), "col": randi() % DB.POOF_COLORS.size(), "leaf": false})
	puffs.shuffle()         # 줄 맞춰 쌓인 것처럼 보이지 않게 그리는 순서를 섞음
	if leaf:
		# 머리 위에서 나뭇잎 한 장이 팔랑팔랑 (둔갑이 풀린 표시)
		puffs.append({"pos": _world_to_screen(Vector2(randf_range(-6.0, 6.0), tall + 6.0)), "vel": Vector2(0.0, 46.0), "r": 2.2 * ppc,
			"t": -POOF_SWAP, "life": 1.7, "col": 0, "leaf": true, "ph": randf() * TAU})


func _tick_poof(delta: float) -> void:
	if poof_t >= 0.0:
		poof_t += delta
		if poof_t < POOF_SWAP:
			# 연기 속으로 움츠러듦
			var g := poof_t / POOF_SWAP
			pivot.scale = Vector3(1.0 - 0.1 * g, 1.0 - 0.1 * g, 1.0)
			for m in [mat_front, mat_back]:
				m.set_shader_parameter("flash", clampf(g * 1.6, 0.0, 1.0))
				m.set_shader_parameter("wipe", -1.0)
		else:
			if not poof_swapped:
				poof_swapped = true
				if poof_swap_fn.is_valid():
					var fn := poof_swap_fn
					poof_swap_fn = Callable()
					fn.call()
				else:
					_poof_swap()
			# 본모습이 한 번 통 튀며 자리 잡음
			var k := clampf((poof_t - POOF_SWAP) / 0.34, 0.0, 1.0)
			var pop := sin(k * PI)
			pivot.scale = Vector3(lerpf(0.9, 1.0, k) - 0.03 * pop, lerpf(0.9, 1.0, k) + 0.07 * pop, 1.0)
			for m in [mat_front, mat_back]:
				m.set_shader_parameter("flash", 1.0 - clampf((poof_t - POOF_SWAP) / 0.16, 0.0, 1.0))
				m.set_shader_parameter("wipe", -1.0)
		if poof_t >= POOF_SEC:
			poof_t = -1.0
			pivot.scale = Vector3.ONE
			for m in [mat_front, mat_back]:
				m.set_shader_parameter("flash", 0.0)
	if puffs.is_empty():
		return
	for q in puffs:
		q["t"] += delta
		if q["t"] > 0.0:
			if q["leaf"]:
				q["pos"] += Vector2(sin(q["t"] * 5.0 + q["ph"]) * 34.0, q["vel"].y) * delta
			else:
				q["pos"] += q["vel"] * delta
				q["vel"] *= 1.0 - minf(1.0, delta * 2.4)
	puffs = puffs.filter(func(q): return q["t"] < q["life"])
	bits_layer.queue_redraw()


## 본모습으로 바꿈: 차트의 인적 사항을 본인 것으로 되돌리고, 판을 본인 그림·키로 다시 세움 (보던 방향·확대는 그대로)
func _poof_swap() -> void:
	PatientGen.reveal(p)
	for c in pivot.get_children():
		c.queue_free()
	face_front = null
	face_back = null
	core_front = null
	core_back = null
	tex.clear()
	img.clear()
	hits.clear()
	_glow_tex.clear()
	if not _load_look():
		return
	_build_board()
	_compose()
	center_target = _clamp_center(center_target, zoom_target)
	_apply_camera()
	disguise.emit("revealed")


# ------------------------------------------------------------------ 116번: 통나무 변신술

## 환복 대신 연기가 펑 터지고, 연기가 가장 짙을 때 통나무(검사복·신체 그림)와 바뀜. 도감에서는 누를 때마다 오감
func _ninja_poof(to_log: bool) -> void:
	if poof_t >= 0.0:
		return
	p["changed"] = to_log
	last_change_ms = Time.get_ticks_msec()
	_ninja_smoke(func():
		_compose()
		_swap_cores())
	ninja.emit("log" if to_log else "back")


func _ninja_smoke(at_swap: Callable) -> void:
	poof_t = 0.0
	poof_swapped = false
	poof_swap_fn = at_swap
	pending_click = -1.0
	left_down = false
	drag_mode = ""
	quirk_stop()
	_puff_burst(height_cm, false)


## 도트 느낌의 둥근 덩이 (4px 계단)
func _blob(c: Vector2, r: float, col: Color) -> void:
	var q := 4.0
	var n := int(ceil(r / q))
	for j in range(-n, n):
		var y := (j + 0.5) * q
		var half: float = floor(sqrt(maxf(0.0, r * r - y * y)) / q) * q
		if half > 0.0:
			bits_layer.draw_rect(Rect2(snappedf(c.x - half, q), snappedf(c.y + j * q, q), half * 2.0, q), col)


func _draw_puffs() -> void:
	for q in puffs:
		var x: float = q["t"]
		if x <= 0.0:
			continue
		var k: float = x / float(q["life"])
		if q["leaf"]:
			var a := 1.0 - smoothstep(0.75, 1.0, k)
			var lr: float = q["r"]
			bits_layer.draw_set_transform(q["pos"], sin(x * 5.0 + float(q["ph"])) * 0.9, Vector2.ONE)
			bits_layer.draw_rect(Rect2(-lr * 1.6, -lr * 0.5, lr * 3.2, lr), Color(Color("#2f6b3a"), a))
			bits_layer.draw_rect(Rect2(-lr * 1.1, -lr * 0.95, lr * 2.2, lr * 1.9), Color(Color("#3f8f4a"), a))
			bits_layer.draw_rect(Rect2(-lr * 1.3, -lr * 0.12, lr * 2.6, lr * 0.24), Color(Color("#2f6b3a"), a))
			bits_layer.draw_set_transform(Vector2.ZERO)
			continue
		# 빠르게 부풀고(0.12초) 버티다가 뒤쪽 절반 동안 줄어듦
		var grow := 1.0 - pow(1.0 - clampf(x / 0.12, 0.0, 1.0), 3.0)
		var fade := 1.0 - smoothstep(0.45, 1.0, k)
		var r: float = float(q["r"]) * grow * lerpf(0.35, 1.0, fade)
		if r < 3.0:
			continue
		_blob(q["pos"] + Vector2(0, 4), r + 4.0, Color(Color("#8d98a0"), 0.9))
		_blob(q["pos"], r, Color(DB.POOF_COLORS[int(q["col"])]))
		_blob(q["pos"] + Vector2(-r * 0.22, -r * 0.24), r * 0.5, Color(1, 1, 1, 0.95))


# ------------------------------------------------------------------ 112번: 등의 지퍼, 거죽 벗기

func _zip_travel() -> float:
	return maxf(1.0, float(zip["bottom"]) - float(zip["tab"][1]) - float(zip["tab"][3]))


## 지금 손잡이가 있는 네모 (뒷모습 그림 px)
func _zip_tab_rect() -> Rect2:
	var tb: Array = zip["tab"]
	return Rect2(float(tb[0]), float(tb[1]) + zip_k * _zip_travel(), float(tb[2]), float(tb[3]))


## 지퍼 근처인지 (뒷모습 그림 px). 여기를 누른 것은 잘못된 터치로 치지 않음
func _zip_zone(px: Vector2) -> bool:
	if not zip_on or facing != "back" or px.x < 0.0:
		return false
	var x := float(zip["x"])
	return absf(px.x - x) <= 58.0 and px.y >= float(zip["tab"][1]) - 46.0 and px.y <= float(zip["bottom"]) + 46.0


## 지퍼 손잡이를 잡았는지: 검사복을 입히고, 뒤로 돌리고, 돋보기로 등을 비춘 상태에서만
func _zip_grab_at(at: Vector2) -> bool:
	if not zip_on or zip_auto or facing != "back" or not p.get("changed", false) or not _in_lens(at):
		return false
	var px := _to_pixel(at)
	if px.x < 0.0:
		return false
	var tol: float = (24.0 if _is_touch() else 13.0) / (_px_per_cm() * k_cm)
	var r := _zip_tab_rect().grow(tol)
	if not r.has_point(px):
		return false
	zip_drag = true
	zip_grab = px.y - _zip_tab_rect().position.y
	pending_click = -1.0
	zipper.emit("pull")
	return true


func _zip_move(at: Vector2) -> void:
	if not zip_drag:
		return
	var px := _to_pixel(at)
	if px.x < 0.0:
		return
	_zip_set((px.y - zip_grab - float(zip["tab"][1])) / _zip_travel())


func _zip_release() -> void:
	if not zip_drag:
		return
	zip_drag = false
	if zip_on and zip_k >= ZIP_AUTO:
		zip_auto = true           # 절반 넘게 내렸으면 저절로 끝까지 (2026-12-13 사용자)


func _zip_set(k: float) -> void:
	if not zip_on:
		return
	zip_k = clampf(k, 0.0, 1.0)
	var cell := int(zip_k * _zip_travel() / 5.5)
	if cell != zip_cell:
		if zip_cell >= 0:
			Sfx.play("tick", 1.9 + 0.5 * zip_k + randf() * 0.1, -11.0)      # 드르륵
		zip_cell = cell
		_zip_refresh()
	if zip_k >= 1.0:
		_zip_done()


func _zip_refresh() -> void:
	if zip_base == null or not tex.has("back_lens"):
		return
	var im: Image = zip_base.duplicate()
	_zip_draw(im)
	_set_tex("back_lens", im)
	mat_back.set_shader_parameter("tex_lens", tex["back_lens"])


## 내린 만큼 지퍼를 다시 그림: 손잡이를 아래로 옮기고, 그 위로는 이빨이 양쪽으로 벌어지며 속(보랏빛)이 보임.
## 새 그림 없이 사용자가 준 그림의 손잡이를 옮기고 틈만 칠함.
func _zip_draw(im: Image) -> void:
	if zip_k <= 0.0 or zip_base == null:
		return
	var tb: Array = zip["tab"]
	var cx := int(zip["x"])
	var d := int(round(zip_k * _zip_travel()))
	var y0 := int(tb[1])
	var y1 := y0 + int(tb[3]) + d
	var w := im.get_width()
	var edge_col := Color("#35262c")
	var teeth := [Color("#f4f4f5"), Color("#a9aeb4")]
	var inner := [Color("#b58fdb"), Color("#8f66bd"), Color("#5b3a7c")]      # 가운데 → 가장자리 (속에 비치는 외계인 살빛)
	for y in range(y0, mini(y1, im.get_height())):
		# 원래 손잡이·이빨이 있던 줄을 옆의 살색으로 덮음
		var skin: Color = zip_base.get_pixel(clampi(cx - 26, 0, w - 1), y)
		for x in range(cx - 19, cx + 20):
			im.set_pixel(x, y, skin)
		# 벌어진 틈: 손잡이에서 멀수록(위로 갈수록) 넓게, 도트 칸 단위로
		var up := float(y1 - int(tb[3]) * 0.55 - y)
		if up <= 0.0:
			continue
		var half := int(floor(clampf(up * 0.2, 0.0, 26.0) / 5.5) * 5.5)
		var tooth: Color = teeth[int(y / 6) % 2]
		for x in range(cx - half - 7, cx + half + 8):
			var ax := absi(x - cx)
			var col: Color
			if ax <= half - 1:
				var k := float(ax) / maxf(1.0, float(half))
				col = inner[0] if k < 0.4 else (inner[1] if k < 0.75 else inner[2])
			elif ax <= half + 4:
				col = tooth
			else:
				col = edge_col
			im.set_pixel(x, y, col)
	# 손잡이
	var tr := Rect2i(int(tb[0]), y0, int(tb[2]), int(tb[3]))
	im.blit_rect(zip_base, tr, Vector2i(tr.position.x, y0 + d))


## 지퍼가 끝까지 내려감 → 몸짓 연출 → 외계인으로 바뀌고 거죽은 바닥에
func _zip_done() -> void:
	if not zip_on:
		return
	zip_on = false
	zip_drag = false
	zip_auto = false
	zip_k = 1.0
	if drag_mode == "zip":
		drag_mode = ""
		left_down = false
	peel_t = 0.0
	peel_swapped = false
	quirk_stop()
	zipper.emit("open")


func _tick_zip(delta: float) -> void:
	if zip_auto and zip_on:
		_zip_set(zip_k + delta * ZIP_AUTO_SPEED)
	if peel_t >= 0.0:
		peel_t += delta
		var x := peel_t
		if x < PEEL_SWAP:
			# 꿈틀꿈틀: 점점 세게 떨다가 한 번 크게 부풂
			var g := x / PEEL_SWAP
			if not scan.active:
				rig.rotation.z = sin(x * 46.0) * 0.045 * g
			pivot.scale = Vector3(1.0 + 0.07 * g * absf(sin(x * 21.0)), 1.0 - 0.05 * g * absf(sin(x * 21.0)), 1.0)
			var fl := clampf((x - PEEL_SWAP + 0.14) / 0.14, 0.0, 1.0)
			for m in [mat_front, mat_back]:
				m.set_shader_parameter("flash", fl)
				m.set_shader_parameter("wipe", -1.0)
		else:
			if not peel_swapped:
				peel_swapped = true
				_peel_swap()
			# 섬광 실루엣이 머리끝에서 발끝으로 걷히며 본모습이 드러남 (환복 연출과 같은 문법)
			var k := clampf((x - PEEL_SWAP) / (PEEL_SEC - PEEL_SWAP - 0.08), 0.0, 1.0)
			var top_v: float = float(cs["landmarks"]["front"]["top"][1]) / img_size.y
			var bot_v: float = float(cs["landmarks"]["front"]["foot_bottom"][1]) / img_size.y
			var pop := sin(clampf((x - PEEL_SWAP) / 0.2, 0.0, 1.0) * PI)
			pivot.scale = Vector3(1.0 - 0.04 * pop, 1.0 + 0.07 * pop, 1.0)
			if not scan.active:
				rig.rotation.z = 0.0
			for m in [mat_front, mat_back]:
				m.set_shader_parameter("flash", 1.0 if x < PEEL_SEC else 0.0)
				m.set_shader_parameter("wipe", lerpf(top_v - 0.06, bot_v + 0.06, k))
			if x >= PEEL_SEC:
				peel_t = -1.0
				pivot.scale = Vector3.ONE
	if skin_t >= 0.0 and skin_root != null:
		skin_t += delta
		skin_root.rotation.y = yaw
		for i in skin_root.get_child_count():
			(skin_root.get_child(i) as Node3D).visible = (i == 0) == (facing == "front")
		# 툭 떨어져 한 번 눌렸다가 자리 잡음
		var land := clampf(skin_t / 0.22, 0.0, 1.0)
		skin_root.scale = Vector3(1.0 + 0.1 * sin(land * PI), 1.0 - 0.18 * sin(land * PI), 1.0)
		var a := 1.0 - clampf((skin_t - DB.ALIEN_FADE_HOLD) / DB.ALIEN_FADE_SEC, 0.0, 1.0)
		for m in skin_mats:
			(m as ShaderMaterial).set_shader_parameter("alpha", a)
		if a <= 0.0:
			_skin_free()


## 거죽을 벗음: 그림 세트를 외계인으로 바꾸고, 거죽에 붙어 있던 물건은 거죽과 함께 벗겨진 것으로 침
func _peel_swap() -> void:
	p["alien"] = true
	p["peeled"] = true
	for it in p.get("items", []):
		it["removed"] = true
	var base := CharLib.get_set(str(p.get("char", "")))
	var f := CharLib.set_for(p)
	if not f.is_empty() and f != cs:
		cs = f
		_set_mouth()
		_swap_cores()
		_glow_tex.clear()
	zip_base = null
	_compose()
	_skin_build(base)
	zipper.emit("revealed")


## 벗은 거죽 두 장(앞에서 본 것, 뒤에서 본 것)을 발치에 놓음. 사용법 메모대로 정면은 몸 위에, 뒷면은 몸 아래에 겹침
func _skin_build(base: Dictionary) -> void:
	_skin_free()
	var sk: Dictionary = base.get("skin", {})
	if not (sk.has("front") and sk.has("back")):
		return
	skin_root = Node3D.new()
	skin_root.position = Vector3(rig.position.x + pivot.position.x, 0.0, 0.0)
	world.add_child(skin_root)
	for v in ["front", "back"]:
		var e: Dictionary = sk[v]
		var im: Image = CharLib.image(str(base["dir"]) + str(e["file"])).duplicate()
		im.generate_mipmaps()
		var m := BoardShaders.material(BoardShaders.SPRITE)
		m.set_shader_parameter("tex", ImageTexture.create_from_image(im))
		m.set_shader_parameter("alpha", 1.0)
		var a := _px_to_local(v, Vector2(float(e["pos"][0]), float(e["pos"][1])))
		var b := _px_to_local(v, Vector2(float(e["pos"][0]) + float(e["size"][0]), float(e["pos"][1]) + float(e["size"][1])))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var z := THICK * 0.5 + SKIN_Z
		var pts := [Vector3(a.x, a.y, z), Vector3(b.x, a.y, z), Vector3(b.x, b.y, z), Vector3(a.x, b.y, z)]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		add_tri(st, pts[0], pts[1], pts[2], uvs[0], uvs[1], uvs[2], 1.0)
		add_tri(st, pts[0], pts[2], pts[3], uvs[0], uvs[2], uvs[3], 1.0)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.visible = v == facing
		skin_root.add_child(mi)
		skin_mats.append(m)
	skin_root.rotation.y = yaw
	skin_t = 0.0


func _skin_free() -> void:
	if skin_root != null and is_instance_valid(skin_root):
		skin_root.queue_free()
	skin_root = null
	skin_mats.clear()
	skin_t = -1.0


## 벗은 거죽이 아직 바닥에 있는지 (점검용)
func skin_alpha() -> float:
	if skin_t < 0.0:
		return 0.0
	return 1.0 - clampf((skin_t - DB.ALIEN_FADE_HOLD) / DB.ALIEN_FADE_SEC, 0.0, 1.0)


# ------------------------------------------------------------------ 겹쳐 그리기: 떼어낸 액세서리, 안경 치트 테두리

## 그림 픽셀 -> 화면 좌표 (그 면이 카메라를 보고 있을 때)
func px_to_screen(v: String, px: Vector2) -> Vector2:
	var lp := _px_to_local(v, px)
	if v == "back":
		lp.x = -lp.x      # 보드가 돌아 있어 화면에서 좌우가 다시 뒤집힘
	return _world_to_screen(lp)


## 지금 옷 그림에서 그 물건이 놓이는 자리. 옷 그림의 손 자세가 신체 그림과 다르면 pos_<옷> 이 따로 있음.
func _acc_pos(a: Dictionary, o: String) -> Vector2i:
	var q: Array = a.get("pos_" + o, a["pos"])
	if a.get("shows", {}).get(o, "full") == "none":
		q = a["pos"]
	return Vector2i(int(q[0]), int(q[1]))


func _item_screen_rect(a: Dictionary, v: String) -> Rect2:
	var o := outfit()
	var pos := Vector2(_acc_pos(a, o))
	var sz := Vector2(float(a["size"][0]), float(a["size"][1]))
	if a.has("pos_" + o) and not cs.is_empty():
		sz = Vector2(CharLib.acc_image(cs, a, o).get_size())
	var p0 := px_to_screen(v, pos)
	var p1 := px_to_screen(v, pos + sz)
	return Rect2(Vector2(min(p0.x, p1.x), min(p0.y, p1.y)), (p1 - p0).abs())


## 로봇 조각: 누른 자리에서 서너 개가 튀어 올라 빙글 돌며 떨어짐. 개수 제한 없이 계속.
func pop_bits(at: Vector2, n := -1) -> void:
	if _bit_tex.is_empty():
		for i in DB.ROBOT_BITS:
			_bit_tex.append(load("res://assets/fx/robot_bit_%d.png" % i))
	if n < 0:
		n = randi_range(3, 5)
	for i in n:
		bits.append({"tex": _bit_tex[randi() % _bit_tex.size()], "pos": at + Vector2(randf_range(-5, 5), randf_range(-5, 5)),
			"vel": Vector2(randf_range(-210, 210), randf_range(-430, -190)), "rot": randf() * TAU, "spin": randf_range(-11.0, 11.0),
			"t": 0.0, "life": randf_range(0.9, 1.3), "sc": float(randi_range(2, 3))})
	Sfx.play("clink", randf_range(1.1, 1.7), -9.0)
	if bits.size() > 260:
		bits = bits.slice(bits.size() - 260)       # 아무리 눌러도 느려지지 않게 오래된 것부터 지움


func _tick_bits(delta: float) -> void:
	if bits.is_empty():
		return
	for b in bits:
		b["t"] += delta
		b["vel"].y += 980.0 * delta
		b["pos"] += b["vel"] * delta
		b["rot"] += b["spin"] * delta
	bits = bits.filter(func(b): return b["t"] < b["life"] and b["pos"].y < size.y + 40.0)
	bits_layer.queue_redraw()


func _draw_bits() -> void:
	_draw_puffs()
	for b in bits:
		var tx: Texture2D = b["tex"]
		var a: float = 1.0 - smoothstep(0.7, 1.0, b["t"] / b["life"])
		bits_layer.draw_set_transform(b["pos"], b["rot"], Vector2.ONE * float(b["sc"]))
		bits_layer.draw_texture(tx, -tx.get_size() * 0.5, Color(1, 1, 1, a))
	bits_layer.draw_set_transform(Vector2.ZERO)


func _draw_overlay() -> void:
	for f in flyers:
		var k: float = f["t"]
		var e := 1.0 - pow(1.0 - k, 3.0)
		var tx: Texture2D = f["tex"]
		var sc: float = f["s0"] * (1.0 + 1.5 * e)
		if f["pop"]:
			sc = f["s0"] * (0.4 + 0.9 * min(1.0, k / 0.18)) * (1.0 + 0.5 * e)
		var pos: Vector2 = f["from"] + (f["dir"] as Vector2) * 46.0 * e
		var a: float = 1.0 - smoothstep(0.55, 1.0, k)
		var sz := tx.get_size() * sc
		overlay.draw_texture_rect(tx, Rect2(pos - sz * 0.5, sz), false, Color(1, 1, 1, a))
		if k < FLY_FLASH and f.has("white"):
			# 떼는 순간: 물건 모양 그대로 하얗게 번쩍였다가 제 색으로
			overlay.draw_texture_rect(f["white"], Rect2(pos - sz * 0.5, sz), false, Color(1, 1, 1, 0.9 * (1.0 - k / FLY_FLASH)))
	# 안경: 입안의 틀니처럼 그림이 없는 것만 모서리 괄호로 (나머지는 glow_layer 가 모양 그대로 윤곽)
	for r in _glow_brackets():
		_bracket_rect(r.grow(5))


## 안경을 꼈을 때 빛낼 것들: [{tex, rect}] (그림 모양 그대로 윤곽)
func _glow_targets() -> Array:
	var out := []
	if not glasses or not shown or p.is_empty() or p.get("weird", false) or abs(sin(yaw)) > 0.05 or scan.active:
		return out
	if not p.get("changed", false):
		# 아직 일상복: 사람 전체 윤곽이 빛남 (환복이 먼저라는 뜻)
		var path := str(cs["dir"]) + str(cs["files"]["street_" + facing])
		var img := CharLib.image(path)
		if img:
			var p0 := px_to_screen(facing, Vector2.ZERO)
			var p1 := px_to_screen(facing, Vector2(img.get_width(), img.get_height()))
			out.append({"key": path, "img": img, "rect": Rect2(Vector2(min(p0.x, p1.x), min(p0.y, p1.y)), (p1 - p0).abs())})
	var items: Array = p.get("items", [])
	for it in items:
		if it.get("removed", false) or it.get("kind", "item") != "item" or it.get("hidden", false):
			continue
		if it.get("gown_only", false) and not p.get("changed", false):
			continue
		var pair := CharLib.acc(cs, str(it["id"]), str(it["anchor"]))
		if pair.has(facing):
			var e: Dictionary = pair[facing]
			var path2 := str(cs["dir"]) + str(e["file"])
			if e.has("pos_" + outfit()):
				path2 = str(cs["dir"]) + str(e.get("file_" + outfit(), e["file"]))
			out.append({"key": path2, "img": CharLib.image(path2), "rect": _item_screen_rect(e, facing)})
	if prop and prop_img and PatientGen.equip_risk(p):
		out.append({"key": prop_path, "img": prop_img, "rect": prop_screen_rect()})      # 아직 철제인 딸려 온 장비
	return out


func _glow_brackets() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if not glasses or not shown or p.is_empty() or p.get("weird", false) or abs(sin(yaw)) > 0.05 or scan.active or facing != "front":
		return rects
	for it in p.get("items", []):
		if it.get("hidden", false) and not it.get("removed", false):
			var c := px_to_screen("front", _lip_px())
			rects.append(Rect2(c - Vector2(14, 9), Vector2(28, 18)))
	return rects


const GLOW_SHADER := """
shader_type canvas_item;
uniform vec2 pad = vec2(0.1);
uniform vec2 rsize = vec2(100.0);
uniform float tm = 0.0;
uniform float r1 = 2.5;
uniform float r2 = 7.0;
float a_at(sampler2D tx, vec2 uv) {
	vec2 u = (uv - pad) / (vec2(1.0) - 2.0 * pad);
	if (u.x < 0.0 || u.y < 0.0 || u.x > 1.0 || u.y > 1.0) return 0.0;
	return step(0.3, texture(tx, u).a);
}
float ring(sampler2D tx, vec2 uv, float r) {
	float m = 0.0;
	for (int i = 0; i < 16; i++) {
		float ang = float(i) * 0.3927;
		m = max(m, a_at(tx, uv + vec2(cos(ang), sin(ang)) * r / rsize));
	}
	return m;
}
void fragment() {
	float a = a_at(TEXTURE, UV);
	float o1 = ring(TEXTURE, UV, r1) * (1.0 - a);
	float o2 = max(ring(TEXTURE, UV, r2), ring(TEXTURE, UV, r2 * 0.6)) * (1.0 - a) * (1.0 - o1);
	vec2 sp = UV * rsize;
	float ph = fract(tm * 0.9 - (sp.x + sp.y) * 0.012);
	float k = 0.5 + 0.5 * sin(ph * 6.2832);
	vec3 c = mix(vec3(0.07, 0.66, 0.62), vec3(0.62, 1.0, 0.95), k);
	// 대각선으로 지나가는 반짝임
	float sw = fract(tm * 0.45);
	float band = 1.0 - smoothstep(0.0, 0.06, abs((UV.x + UV.y) * 0.5 - (sw * 1.6 - 0.3)));
	vec3 oc = mix(c, vec3(1.0), band * 0.85);
	float pulse = 0.55 + 0.45 * sin(tm * 4.0);
	float alpha = o1 * 0.95 + o2 * 0.32 * pulse + a * (0.10 + band * 0.45);
	COLOR = vec4(oc, alpha);
}
"""
var _glow_shader: Shader


func _update_glow() -> void:
	var targets := _glow_targets()
	if _glow_shader == null and not targets.is_empty():
		_glow_shader = Shader.new()
		_glow_shader.code = GLOW_SHADER
	while _glow_pool.size() < targets.size():
		var tr := TextureRect.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		var mat := ShaderMaterial.new()
		mat.shader = _glow_shader
		tr.material = mat
		glow_layer.add_child(tr)
		_glow_pool.append(tr)
	for i in _glow_pool.size():
		var tr: TextureRect = _glow_pool[i]
		if i >= targets.size():
			tr.visible = false
			continue
		var g: Dictionary = targets[i]
		var key := str(g["key"])
		if not _glow_tex.has(key) and g["img"] != null:
			_glow_tex[key] = ImageTexture.create_from_image(g["img"])
		var r: Rect2 = g["rect"]
		if r.size.x <= 1.0 or not _glow_tex.has(key):
			tr.visible = false
			continue
		var m := 10.0
		var big := r.grow(m)
		tr.texture = _glow_tex[key]
		tr.position = big.position
		tr.size = big.size
		tr.visible = true
		var mat: ShaderMaterial = tr.material
		mat.set_shader_parameter("pad", Vector2(m / big.size.x, m / big.size.y))
		mat.set_shader_parameter("rsize", big.size)
		mat.set_shader_parameter("tm", t)


func _bracket_rect(r: Rect2) -> void:
	var k := 0.5 + 0.5 * sin(t * 5.0)
	var c := Color("#13a89e").lerp(Color("#e8fffb"), k)
	var L: float = min(10.0, r.size.x * 0.4)
	for corner in [[r.position, 1, 1], [Vector2(r.end.x, r.position.y), -1, 1], [r.end, -1, -1], [Vector2(r.position.x, r.end.y), 1, -1]]:
		var q: Vector2 = corner[0]
		overlay.draw_line(q, q + Vector2(L * corner[1], 0), c, 3.0)
		overlay.draw_line(q, q + Vector2(0, L * corner[2]), c, 3.0)
	overlay.draw_rect(r, Color(0.18, 0.88, 0.78, 0.12 + 0.08 * k), true)


func _dashed_rect(r: Rect2, dash: float, off: float) -> void:
	var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	var c1 := Color("#2de0c8")
	var c2 := Color("#ffffff")
	for i in 4:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var len := a.distance_to(b)
		var dirv: Vector2 = (b - a) / max(0.001, len)
		var s := -off
		var k := 0
		while s < len:
			var s0: float = max(0.0, s)
			var s1: float = min(len, s + dash)
			if s1 > s0:
				overlay.draw_line(a + dirv * s0, a + dirv * s1, c1 if k % 2 == 0 else c2, 3.0)
			s += dash
			k += 1


# ------------------------------------------------------------------ 촬영

func start_scan(judge: Dictionary) -> void:
	_skin_free()          # 바닥에 남은 거죽은 촬영 장면에 따라가지 않음
	puffs.clear()
	zip_drag = false
	zip_auto = false
	lens_on = false
	_update_lens()
	pending_click = -1.0
	scan.run(judge)
