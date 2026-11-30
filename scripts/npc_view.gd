extends Control
## 탈의실: 환자 전신을 크게 보여주고, 클릭으로 금속을 뺍니다.

signal item_clicked(id: String)

const SCALE := 8

var npc: Dictionary = {}
var tex: ImageTexture = null
var slide := 0.0          # 등장 애니메이션 (0 -> 1)
var pops: Array = []      # 클릭 이펙트 [위치, 남은 시간]


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true


func set_npc(n: Dictionary) -> void:
	npc = n
	slide = 0.0
	refresh()


func refresh() -> void:
	tex = null if npc.is_empty() else ImageTexture.create_from_image(NpcArt.render(npc))
	queue_redraw()


func _process(delta: float) -> void:
	var dirty := false
	if slide < 1.0:
		slide = min(1.0, slide + delta * 3.0)
		dirty = true
	for p in pops:
		p[1] -= delta
		dirty = true
	pops = pops.filter(func(p): return p[1] > 0.0)
	if dirty:
		queue_redraw()


func _npc_origin() -> Vector2:
	var ease_v := 1.0 - pow(1.0 - slide, 3.0)
	var x := (size.x - NpcArt.W * SCALE) / 2.0 - (1.0 - ease_v) * size.x
	return Vector2(round(x), size.y - NpcArt.H * SCALE + 8)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#b9c6cf"))
	var t := 40
	for y in range(0, int(size.y), t):
		for x in range(0, int(size.x), t):
			if (x / t + y / t) % 2 == 0:
				draw_rect(Rect2(x, y, t, t), Color("#aebcc6"))
	# 키 재는 눈금
	for i in range(0, 14):
		var yy := size.y - 24 - i * 36
		draw_rect(Rect2(10, yy, 16 if i % 2 == 0 else 9, 3), Color("#6f7f8a"))
	# 사물함
	for i in 3:
		var lx := size.x - 70
		var ly := 30 + i * 110
		draw_rect(Rect2(lx, ly, 56, 100), Color("#7d8f9c"))
		draw_rect(Rect2(lx + 4, ly + 4, 48, 92), Color("#8fa2b0"))
		draw_rect(Rect2(lx + 40, ly + 44, 6, 12), Color("#cfd8de"))
	if tex == null:
		return
	var o := _npc_origin()
	draw_rect(Rect2(o.x + 7 * SCALE, o.y + 58 * SCALE, 18 * SCALE, 2 * SCALE), Color(0, 0, 0, 0.18))
	draw_texture_rect(tex, Rect2(o, Vector2(NpcArt.W, NpcArt.H) * SCALE), false)
	for p in pops:
		var a: float = p[1] / 0.4
		var r: float = (1.0 - a) * 40.0 + 6.0
		draw_arc(p[0], r, 0, TAU, 16, Color(1, 0.95, 0.4, a), 4.0)


func _gui_input(event: InputEvent) -> void:
	if tex == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := item_at(event.position)
		if id != "":
			pops.append([event.position, 0.4])
			item_clicked.emit(id)


func item_at(pos: Vector2) -> String:
	var p := (pos - _npc_origin()) / SCALE
	var cell := Vector2i(floori(p.x), floori(p.y))
	var best := ""
	var best_area := 1 << 30
	for id in npc.items:
		for r in NpcArt.ITEM_RECTS[id]:
			var rect: Rect2i = r
			if rect.has_point(cell) and rect.get_area() < best_area:
				best = id
				best_area = rect.get_area()
	return best


## 자동 테스트용: 아이템의 화면 좌표
func item_screen_pos(id: String) -> Vector2:
	var c := NpcArt.item_origin(id)
	return _npc_origin() + (Vector2(c) + Vector2(0.5, 0.5)) * SCALE
