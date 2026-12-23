class_name CharLib
extends RefCounted
## 캐릭터 그림 세트 보관소.
## assets/characters/<번호_이름_나이>/ 폴더 하나가 캐릭터 한 명입니다 (tools/prep_character.py 가 만듭니다).
## 새 캐릭터 그림을 받으면 도구만 다시 돌리면 되고, 게임 코드는 손대지 않습니다.
## 환자는 캐릭터의 이름·나이·성별만 물려받고 나머지 차트 정보는 매번 새로 뽑습니다.

const ROOT := "res://assets/characters/"
## 일반 환자 목록에 섞이지 않는 특별 캐릭터 (이상한 캐릭터). get_set("weird") 로 꺼냅니다.
const WEIRD_DIR := "res://assets/characters_special/예외04_이상한캐릭터_33/"
const WEIRD_TAG := "weird"
## 후드를 벗은 이상한 캐릭터 (2026-12-23 사용자: 멍청이 월드 엔딩을 본 뒤로는 출근 모드에서 후드를 벗고 "동지"라 부르며 인사, 도감도 이 모습).
## 같은 틀·기준점으로 잘라 두어서 바꿔 끼워도 크기·자리가 그대로. p["unhooded"] 면 set_for 가 이 세트를 돌려줌
const WEIRD_UNHOOD_DIR := "res://assets/characters_special/예외04_이상한캐릭터_33_후드해제/"
const WEIRD_UNHOOD_TAG := "weird_unhood"
## 지팡이를 든 캐릭터의 "지팡이 없는" 그림 세트 (tools/cane.py). character.json 의 cane_free 가 이 폴더의 태그.
const SPECIAL_ROOT := "res://assets/characters_special/"

## 물건 id -> [character.json 의 다른 한 벌 키, 환자에 남기는 표시]. 그 물건을 치우면 그림 세트가 통째로 바뀜
const SWAP_ITEMS := {"cane": ["cane_free", "cane_off"], "collar": ["collar_free", "collar_off"]}
const SWAP_KEYS := ["cane_free", "collar_free", "alien"]

static var _sets := {}        # tag -> Dictionary
static var _tags: Array = []
static var _free_tags: Array = []      # _tags 에서 조건부 캐릭터(120번)를 뺀 것: cast 를 안 준 뽑기가 고르는 범위
static var _img := {}         # 경로 -> Image
static var _loaded := false


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var idx = _json(ROOT + "index.json")
	if not (idx is Dictionary):
		push_error("캐릭터 목록(index.json)을 읽지 못했습니다")
		return
	for tag in idx.get("characters", []):
		var d = _json(ROOT + str(tag) + "/character.json")
		if d is Dictionary:
			d["dir"] = ROOT + str(tag) + "/"
			_index_accessories(d)
			_sets[tag] = d
			# 잠깐 막아 둔 캐릭터(DB.BLOCKED_CAST): 그림은 읽어 두되(이어하기에 남아 있을 수 있음) 등장·도감 목록에는 안 넣음
			if not DB.is_blocked(str(tag)):
				_tags.append(tag)
				# 120번 업보(DB.KARMA_CAST)는 도감 칸은 있지만 "아무나 뽑기"에는 안 섞임 (Game._draw_karma 로만 등장)
				if not DB.is_karma(str(tag)):
					_free_tags.append(tag)
			# 누르면 통째로 바뀌는 다른 한 벌: 지팡이 없는 그림(86번), 목걸이 없는 그림(101번)
			for fk in SWAP_KEYS:
				if d.has(fk):
					var ft := str(d[fk])
					var f = _json(SPECIAL_ROOT + ft + "/character.json")
					if f is Dictionary:
						f["dir"] = SPECIAL_ROOT + ft + "/"
						f["tag"] = ft
						_index_accessories(f)
						_sets[ft] = f
					else:
						d.erase(fk)
	var w = _json(WEIRD_DIR + "character.json")
	if w is Dictionary:
		w["dir"] = WEIRD_DIR
		w["tag"] = WEIRD_TAG
		_index_accessories(w)
		_sets[WEIRD_TAG] = w
	var wu = _json(WEIRD_UNHOOD_DIR + "character.json")
	if wu is Dictionary:
		wu["dir"] = WEIRD_UNHOOD_DIR
		wu["tag"] = WEIRD_UNHOOD_TAG
		_index_accessories(wu)
		_sets[WEIRD_UNHOOD_TAG] = wu


static func _json(path: String):
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## 액세서리를 "아이템:자리" 로 묶어 둡니다. {front: 항목, back: 항목}
static func _index_accessories(d: Dictionary) -> void:
	var by := {}
	for a in d.get("accessories", []):
		var key := "%s:%s" % [a["item"], a["anchor"]]
		if not by.has(key):
			by[key] = {}
		by[key][a["view"]] = a
	d["acc_by"] = by


static func tags() -> Array:
	_ensure()
	return _tags


static func get_set(tag: String) -> Dictionary:
	_ensure()
	return _sets.get(RENAMED.get(tag, tag), {})


## 이름이 바뀐 캐릭터의 옛 태그 → 새 태그. 예전 저장·도감 기록을 읽을 때 씀 (Game.migrate_tags)
## 2026-12-15 사용자: "기존에 곽씨인 놈은 다른 성을 붙여" (곽씨는 100번 곽영욱만) → 38번 곽병훈 → 정병훈
## 2026-12-18 사용자: "박유진은 일본사람으로 바꿔줘 이름도" → 43번 박유진 → 사토 유키 (이름은 Claude 가 붙임)
const RENAMED := {"38_곽병훈_43": "38_정병훈_43", "43_박유진_25": "43_사토유키_25"}


## 저장된 Dictionary 의 키 / Array 의 값 중 옛 태그를 새 태그로 바꿔서 돌려줌
static func migrate(v):
	if v is Dictionary:
		var out := {}
		for k in v:
			out[RENAMED.get(str(k), k)] = v[k]
		return out
	if v is Array:
		return v.map(func(x): return RENAMED.get(str(x), x) if x is String else x)
	if v is String:
		return RENAMED.get(v, v)
	return v


## 시드로 캐릭터 한 명 고르기. cast > 0 이면 DB.CAST_ORDER 앞에서 cast 명 안에서만 고름 (그날 나올 수 있는 얼굴들)
static func pick(rng: RandomNumberGenerator, cast := -1) -> Dictionary:
	_ensure()
	var pool := cast_pool(cast)
	if pool.is_empty():
		return {}
	return _sets[pool[rng.randi_range(0, pool.size() - 1)]]


## 이 환자가 지금 보여 줄 그림 세트: 지팡이를 안 들고 왔거나 치웠으면 지팡이 없는 세트
static func set_for(p: Dictionary) -> Dictionary:
	var cs := get_set(str(p.get("char", "")))
	# 이상한 캐릭터가 후드를 벗었으면 후드 없는 세트
	if p.get("weird", false) and p.get("unhooded", false):
		var wu := get_set(WEIRD_UNHOOD_TAG)
		if not wu.is_empty():
			return wu
	# 112번: 거죽을 벗었거나 처음부터 본모습으로 온 날은 외계인 세트
	if p.get("alien", false) and cs.has("alien"):
		var al := get_set(str(cs["alien"]))
		if not al.is_empty():
			return al
	for id in SWAP_ITEMS:
		var pair: Array = SWAP_ITEMS[id]
		if p.get(pair[1], false) and cs.has(pair[0]):
			var f := get_set(str(cs[pair[0]]))
			if not f.is_empty():
				return f
	return cs


## 번호 -> 태그 ("01" -> "01_서하윤_22")
static func tag_of(cid: String) -> String:
	_ensure()
	for t in _tags:
		if str(t).begins_with(cid + "_"):
			return str(t)
	return ""


static var _pools := {}

static func cast_pool(cast := -1) -> Array:
	_ensure()
	if cast <= 0:
		return _free_tags
	if _pools.has(cast):
		return _pools[cast]
	var pool := []
	for i in mini(cast, DB.CAST_ORDER.size()):
		var t := tag_of(str(DB.CAST_ORDER[i]))
		if t != "":
			pool.append(t)
	if pool.is_empty():
		pool = _free_tags      # 순서표에 있는 캐릭터가 아직 하나도 없으면 전부에서
	_pools[cast] = pool
	return pool


## 이 캐릭터 그림에 그 자리의 그 액세서리가 준비되어 있는지
static func has_acc(cs: Dictionary, item: String, anchor: String) -> bool:
	return cs.get("acc_by", {}).has("%s:%s" % [item, anchor])


static func acc(cs: Dictionary, item: String, anchor: String) -> Dictionary:
	return cs.get("acc_by", {}).get("%s:%s" % [item, anchor], {})


## 돋보기 전용인지: 수염·머리카락에 덮인 자리라 어느 면에서도 겉으로 안 보이고 돋보기 속에서만 보이는 물건 (tools/accessories.py 의 lens)
static func lens_only(cs: Dictionary, item: String, anchor: String) -> bool:
	var pr := acc(cs, item, anchor)
	if pr.is_empty():
		return false
	for v in pr:
		if not pr[v].get("lens", false):
			return false
	return true


## 그림 읽기 (가져오기 된 텍스처에서 원본 픽셀을 꺼냄). 한 번 읽은 그림은 보관합니다.
static func image(path: String) -> Image:
	if _img.has(path):
		return _img[path]
	var img: Image = null
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Texture2D:
			img = (t as Texture2D).get_image()
	if img == null and FileAccess.file_exists(path):
		img = Image.load_from_file(path)
	if img == null:
		push_error("그림을 읽지 못했습니다: " + path)
		img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	_img[path] = img
	return img


## outfit: body / gown / street, view: front / back
static func outfit_image(cs: Dictionary, outfit: String, view: String) -> Image:
	return image(str(cs["dir"]) + str(cs["files"][outfit + "_" + view]))


static func acc_image(cs: Dictionary, entry: Dictionary, outfit: String) -> Image:
	var f: String = entry.get("file_" + outfit, entry["file"])
	return image(str(cs["dir"]) + f)


static func landmark(cs: Dictionary, view: String, key: String) -> Vector2:
	var l: Dictionary = cs["landmarks"][view]
	if l.has(key):
		return Vector2(l[key][0], l[key][1])
	return Vector2(l["cx"][0], (l["top"][1] + l["foot_bottom"][1]) * 0.5)


## 발끝에서 정수리까지의 그림 높이(픽셀)
static func figure_px(cs: Dictionary) -> float:
	var l: Dictionary = cs["landmarks"]["front"]
	return float(l["foot_bottom"][1]) - float(l["top"][1])


## 자리(anchor) 이름 -> 발바닥에서 잰 높이 비율 (0 = 발, 1 = 정수리)
static func anchor_height(cs: Dictionary, anchor: String) -> float:
	var l: Dictionary = cs["landmarks"]["front"]
	# 샴쌍둥이(104번) 둘째 몸의 자리는 이름 뒤에 _b
	var who := "_b" if anchor.ends_with("_b") else ""
	var base := anchor.trim_suffix("_b") if who != "" else anchor
	var key: String = str({
		"head_top": "head", "hair_back": "head", "hair_side_r": "head", "hair_side_l": "head",
		"face": "eyes", "ear_back_r": "ear_r", "ear_back_l": "ear_l", "body": "belly",
		"arm": "arm_upper_r", "hand": "wrist_r", "collar": "neck",
	}.get(base, base)) + who
	if not l.has(key) and cs["landmarks"]["back"].has(key):
		# 뒤에서만 보이는 자리 (105번 뒷머리 헤어 커프)
		var lb: Dictionary = cs["landmarks"]["back"]
		return clamp((float(lb["foot_bottom"][1]) - float(lb[key][1])) / maxf(1.0, float(lb["foot_bottom"][1]) - float(lb["top"][1])), 0.0, 1.0)
	if not l.has(key):
		key = key.trim_suffix("_b") if (who != "" and l.has(key.trim_suffix("_b"))) else "belly"
	return clamp((float(l["foot_bottom"][1]) - float(l[key][1])) / figure_px(cs), 0.0, 1.0)
