class_name Lang
extends RefCounted
## 언어: 목록 · 국기 · 언어별 글꼴 · 화면 글 번역 (2026-12-18 사용자).
##
## 게임 코드는 한국어 글을 그대로 씁니다. 판정·저장·도감 열쇠도 전부 한국어 그대로이고,
## 화면에 내보내는 순간에만 지금 고른 언어로 바꿉니다.
##
## - 글자·버튼(Label, Button …)은 아무것도 안 해도 바뀝니다: Godot 가 글을 그릴 때 번역기를 거치는데,
##   거기에 Lang.t() 를 끼워 넣었습니다 (LangTranslation).
## - 글을 손으로 다루는 곳(말풍선 줄바꿈, 한 글자씩 찍히는 자막, 직접 그리는 글)은 먼저 Lang.t(글) 로 바꾼 뒤 다룹니다.
## - "%d일차 (%s) 아침 브리핑" % [3, "수"] 처럼 조립된 글도 바뀝니다: 원래 틀을 찾아 숫자·낱말을 빼낸 뒤 번역한 틀에 다시 끼웁니다.
##   그래서 조립할 글은 "글" + 변수 로 잇지 말고 틀("… %s …" % 변수)로 써야 합니다.
##
## 번역 파일: assets/lang/text/source.json (한국어 원문) + <locale>.json. 관리 도구는 tools/i18n.py.
## 고른 언어는 Game.profile["lang"] 에 flags.json 의 locale 값으로 저장합니다.

const DIR := "res://assets/lang/"
const DATA := DIR + "flags.json"
const TEXT_DIR := DIR + "text/"
const FONT_DIR := "res://assets/fonts/lang/"
const DEFAULT := "ko"
const FALLBACK := "en"       # 번역이 빠진 글을 대신 보여 줄 언어

## 언어별 글꼴 [파일, 크기 배율]. 여기 없는 언어(한국어 · 라틴 문자 · 키릴 문자)는 게임 기본 글꼴 Galmuri11 을 그대로 씀
## (Galmuri11 이 영어 · 스페인어 · 포르투갈어 · 독일어 · 프랑스어 · 튀르키예어 · 폴란드어 · 이탈리아어 · 러시아어 · 우크라이나어 글자를 다 갖고 있음).
const FONTS := {
	"ja": ["PixelMplus12-Regular.ttf", 1.0],                     # 일본 M+ 비트맵 글꼴 기반, JIS 1·2수준 한자
	"zh-Hans": ["ark-pixel-12px-proportional-zh_hans.ttf", 1.0],  # 方舟像素字体 (간체 자형)
	"zh-Hant": ["Cubic_11.ttf", 1.0],                             # 俐方體11號 (대만에서 만든 번체 글꼴)
	"th": ["UnifontThai.ttf", 1.0],                               # GNU Unifont 의 태국 문자 (다른 글꼴과 점 크기가 같게 키운 것)
}
## 주 글꼴에 없는 글자를 채울 글꼴 (앞에서부터). 맨 끝에는 늘 게임 기본 글꼴이 붙음
const FALLBACKS := {
	"zh-Hans": ["Cubic_11.ttf"],
	"zh-Hant": ["ark-pixel-12px-proportional-zh_hans.ttf"],
}
## 굵은 글꼴(Galmuri11-Bold)에 그 언어 글자가 다 있는 언어. 나머지는 보통 글꼴을 굵게 그려서 씀
const BOLD_OK := ["ko", "en", "es-ES", "es-419", "pt-BR", "de", "it", "fr"]
const EMBOLDEN := 0.55
## 글자 폭이 한글의 절반쯤인 문자를 쓰는 언어가 아닌 것 (한 글자가 한 칸을 다 차지)
const WIDE := ["ko", "ja", "zh-Hans", "zh-Hant"]

static var _list: Array = []
static var _fonts := {}
static var _flags := {}

static var force := ""              # 점검용: 저장된 값 대신 쓸 언어 (스크린샷을 SHOT_LANG=en 으로 찍을 때)
static var _cur := DEFAULT          # 지금 화면에 적용된 언어
static var _map := {}               # 한국어 글 → 번역
static var _tmpl: Array = []        # 틀 목록 [{rx, key, tr}] (글자가 많은 틀부터)
static var _cache := {}
static var _trans: Translation = null
static var _tag_rx: RegEx = null
static var _sep_rx: RegEx = null
static var _spec_rx: RegEx = null
static var _money_rx: RegEx = null


# ------------------------------------------------------------------ 목록 · 국기

## 언어 목록. 한 줄 = {country, name, label, steam_api, steam_web, locale, file, x, y}
static func list() -> Array:
	if _list.is_empty():
		var d = _read_json(DATA)
		if d is Dictionary and d.get("languages") is Array:
			for e in d["languages"]:
				if e is Dictionary and e.has("locale") and e.has("label") and e.has("file"):
					_list.append(e)
		if _list.is_empty():      # 파일이 없거나 깨졌어도 설정 창은 열리게
			_list = [{"country": "KR", "name": "한국", "label": "한국어", "steam_api": "koreana", "steam_web": "ko", "locale": DEFAULT, "file": "PNG/KR_B3_48x32.png"}]
	return _list


static func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var txt := f.get_as_text()
	# 메모장으로 저장한 파일은 맨 앞에 보이지 않는 표시(BOM)가 붙어 있음.
	# 글자 코드로 비교함: "\ufeff" 처럼 글에 넣어 두면 내보낸 게임(스크립트를 압축해 넣음)에서 빈 글이 되어,
	# 모든 파일의 첫 글자 "{" 를 지워 버림 → 언어 목록을 못 읽어 한국어만 나왔음 (0.4.5~0.6.9, 2026-12-21 고침)
	if txt.length() > 0 and txt.unicode_at(0) == 0xFEFF:
		txt = txt.substr(1)
	return JSON.parse_string(txt)


static func index_of(locale: String) -> int:
	var rows := list()
	for i in rows.size():
		if str(rows[i]["locale"]) == locale:
			return i
	return -1


## 지금 고른 언어 (flags.json 의 locale). 저장된 값이 목록에 없으면 한국어
static func current() -> String:
	var code := force if force != "" else str(Game.profile.get("lang", DEFAULT))
	return code if index_of(code) >= 0 else DEFAULT


static func set_current(locale: String) -> void:
	if index_of(locale) < 0:
		return
	Game.profile["lang"] = locale
	Game.save_profile()


## 그 언어의 본문 번역이 들어 있는지 (번역 파일이 있으면 됨)
static func translated(locale: String) -> bool:
	return locale == DEFAULT or FileAccess.file_exists(TEXT_DIR + locale + ".json")


## 국기 그림 (48×32 도트). 정수 배율 · 최근접 필터로 그릴 것
static func flag(entry: Dictionary) -> Texture2D:
	var path := DIR + str(entry.get("file", ""))
	if not _flags.has(path):
		_flags[path] = load(path) if ResourceLoader.exists(path) else null
	return _flags[path]


# ------------------------------------------------------------------ 글꼴

## 그 언어 글을 쓸 글꼴. 주 글꼴에 없는 글자는 FALLBACKS → 게임 기본 글꼴 순으로 채움
static func font_for(locale: String) -> Font:
	if not FONTS.has(locale):
		return base_font()
	var k := "r:" + locale
	if not _fonts.has(k):
		var fv := FontVariation.new()
		fv.base_font = primary_font(locale)
		var fb: Array[Font] = []
		for name in FALLBACKS.get(locale, []):
			fb.append(load(FONT_DIR + str(name)))
		fb.append(base_font())
		fv.fallbacks = fb
		_fonts[k] = fv
	return _fonts[k]


## 그 언어의 주 글꼴 파일만 (채움 글꼴 없이). 글자가 정말 들어 있는지 점검할 때 씀
static func primary_font(locale: String) -> Font:
	if not FONTS.has(locale):
		return base_font()
	return load(FONT_DIR + str(FONTS[locale][0]))


## 그 언어 글꼴로 쓸 때의 글씨 크기 (글꼴마다 칸 수가 다르면 점 크기를 맞춤)
static func size_for(locale: String, n: int) -> int:
	if not FONTS.has(locale):
		return n
	return int(round(n * float(FONTS[locale][1])))


## 게임 기본 글꼴 (한국어 · 라틴 문자 · 키릴 문자)
static func base_font() -> Font:
	if not _fonts.has("base"):
		_fonts["base"] = load("res://assets/fonts/Galmuri11.ttf")
	return _fonts["base"]


## 지금 언어의 화면 글꼴. kind = "regular" · "bold" · "small" (UI.font() · UI.bold() · UI.small() 이 부름)
static func ui_font(kind: String) -> Font:
	var k := kind + ":" + _cur
	if _fonts.has(k):
		return _fonts[k]
	var f: Font = null
	match kind:
		"bold":
			var heavy := FontVariation.new()       # 보통 글꼴을 굵게 그린 것
			heavy.base_font = font_for(_cur)
			heavy.variation_embolden = EMBOLDEN
			if _cur in BOLD_OK:
				var b := FontVariation.new()
				b.base_font = load("res://assets/fonts/Galmuri11-Bold.ttf")
				var fb: Array[Font] = [heavy]
				b.fallbacks = fb
				f = b
			else:
				f = heavy
		"small":
			f = font_for(_cur) if FONTS.has(_cur) else load("res://assets/fonts/Galmuri9.ttf")
		_:
			f = font_for(_cur)
	_fonts[k] = f
	return f


# ------------------------------------------------------------------ 번역 적용

## 화면에 적용된 언어
static func cur() -> String:
	return _cur


## 한글처럼 한 글자가 한 칸을 다 차지하는 언어인지 (아니면 글자 폭이 절반쯤)
static func wide() -> bool:
	return _cur in WIDE


## 고른 언어를 화면에 적용: 번역 파일을 읽고, 글꼴을 바꾸고, Godot 번역기에 끼움.
## 이미 만들어진 화면은 다시 그려야 글꼴·조립된 글까지 바뀜 (타이틀이 알아서 다시 그림)
static func apply() -> void:
	var want := current()
	if not translated(want):
		want = DEFAULT
	_cur = want
	_map = {}
	_tmpl = []
	_cache = {}
	if _trans:
		TranslationServer.remove_translation(_trans)
		_trans = null
	UI.reset_fonts()
	if want == DEFAULT:
		TranslationServer.set_locale("ko")
		return
	var src = _read_json(TEXT_DIR + "source.json")
	var tr = _read_json(TEXT_DIR + want + ".json")
	if not (src is Array and tr is Dictionary):
		_cur = DEFAULT
		UI.reset_fonts()
		return
	# 그 언어에 아직 번역이 없는 글은 영어로, 영어도 없으면 한국어 그대로 나옴 (새로 더한 글이 번역을 기다리는 동안)
	var en = _read_json(TEXT_DIR + FALLBACK + ".json") if want != FALLBACK else null
	for r in src:
		var t := _pick_tr(tr, r)
		if t == "" and en is Dictionary:
			t = _pick_tr(en, r)
		if t != "":
			_map[str(r["ko"])] = t
	_build_templates()
	TranslationServer.set_locale(want.replace("-", "_"))
	_trans = load("res://scripts/ui/lang_translation.gd").new()
	_trans.locale = TranslationServer.get_locale()
	TranslationServer.add_translation(_trans)


## 번역 파일에서 그 글의 번역을 찾음. 원문이 조금 고쳐져 id 가 바뀐 글은 고치기 전 id("was")의 번역을 그대로 씀
## (낡은 번역: tools/i18n.py check 가 세어 알려 줌)
static func _pick_tr(tr: Dictionary, row: Dictionary) -> String:
	var t = tr.get(str(row.get("id", "")))
	if t is String and t != "":
		return t
	for old in row.get("was", []):
		t = tr.get(str(old))
		if t is String and t != "":
			return t
	return ""


## 게임을 끌 때: Godot 번역기에서 우리 번역기를 뗌 (붙인 채로 끝내면 엔진이 정리하다가 죽음)
static func shutdown() -> void:
	if _trans:
		TranslationServer.remove_translation(_trans)
		_trans = null
	_map = {}
	_tmpl = []
	_cache = {}
	_fonts = {}
	_flags = {}


static func _rx(pattern: String) -> RegEx:
	var r := RegEx.new()
	r.compile(pattern)
	return r


static func has_ko(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if (c >= 0xAC00 and c <= 0xD7A3) or (c >= 0x3131 and c <= 0x318E):
			return true
	return false


static func _ko_count(s: String) -> int:
	var n := 0
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 0xAC00 and c <= 0xD7A3:
			n += 1
	return n


## 틀 목록 만들기: 자리 표시(%d, %s …)가 있는 원문마다 "이 틀로 조립된 글"을 알아보는 정규식을 만듦
static func _build_templates() -> void:
	if _spec_rx == null:
		_spec_rx = _rx("%(?:(\\d+)\\$)?[-+0 ]*\\d*(?:\\.\\d+)?([sdf])|%%|\\{([a-zA-Z][a-zA-Z0-9_]*)\\}")
		_money_rx = _rx("^([-+]?\\d[\\d,]*)원$")
		_tag_rx = _rx("\\[/?[a-z]+[^\\]\\n]*\\]")
		_sep_rx = _rx("\\s+·\\s+|\\s{3,}")
	var esc := _rx("[\\\\^$.|?*+()\\[\\]{}]")
	var rows := []
	for ko in _map:
		var key: String = ko
		if not (key.contains("%") or key.contains("{")):
			continue
		var ms := _spec_rx.search_all(key)
		if ms.is_empty():
			continue
		var lit := ""            # 자리 표시를 뺀 글자
		var pat := "^"
		var longest := ""
		var at := 0
		var n_d := 0
		var n_spec := 0
		var names := []          # 자리마다: "" = 차례대로 끼우는 자리(%d %s), 이름 = {money} 같은 이름 붙은 자리
		for m in ms:
			var chunk := key.substr(at, m.get_start() - at)
			at = m.get_end()
			lit += chunk
			if chunk.length() > longest.length():
				longest = chunk
			pat += esc.sub(chunk, "\\$0", true)
			if m.get_string() == "%%":
				pat += "%"
				continue
			n_spec += 1
			names.append(m.get_string(3))
			if m.get_string(3) != "":
				pat += "(.+?)"
				continue
			match m.get_string(2):
				"d":
					n_d += 1
					pat += "(-?\\d[\\d,]*|\\d{4}-\\d{2}-\\d{2})"
				"f":
					pat += "(-?\\d[\\d.,]*)"
				_:
					pat += "(.*?)"
		var tail := key.substr(at)
		lit += tail
		if tail.length() > longest.length():
			longest = tail
		pat += esc.sub(tail, "\\$0", true) + "$"
		if n_spec == 0:
			continue
		# 글자가 너무 적은 틀("%s원" 같은 것)은 엉뚱한 글까지 맞아 버리므로 뺌. 그런 글은 코드에서 Lang.f() 로 직접 번역
		var kn := _ko_count(lit)
		if kn < 2 and not (kn >= 1 and n_d >= 1):
			continue
		rows.append({"rx": _rx(pat), "key": longest, "tr": _map[ko], "w": lit.length(), "names": names})
		# "%d년 …" 틀은 연도 자리에 날짜(2026-11-02)가 통째로 들어가기도 함: "년" 없이도 알아보게
		if key.contains("%d년"):
			var p2 := pat.replace("(-?\\d[\\d,]*|\\d{4}-\\d{2}-\\d{2})년", "(\\d{4}-\\d{2}-\\d{2})")
			if p2 != pat:
				rows.append({"rx": _rx(p2), "key": longest.replace("년", "").strip_edges(), "tr": _map[ko], "w": lit.length() - 1, "names": names})
	rows.sort_custom(func(a, b): return int(a["w"]) > int(b["w"]))
	_tmpl = rows


## 화면에 내보낼 글을 지금 언어로. 번역이 없으면 받은 그대로 돌려줌
static func t(s: String) -> String:
	if _map.is_empty() or s == "":
		return s
	if _map.has(s):
		return _map[s]
	if not has_ko(s):
		return s
	if _cache.has(s):
		return _cache[s]
	var out := _smart(s, 0)
	if _cache.size() > 6000:
		_cache = {}
	_cache[s] = out
	return out


## 같은 한국어가 뜻이 둘일 때: 갈래(kind)가 붙은 번역("직업|모델")이 있으면 그것을, 없으면 보통 번역을 씀
static func t2(s: String, kind: String) -> String:
	if _map.has(kind + "|" + s):
		return _map[kind + "|" + s]
	return t(s)


## 통째로 번역이 있는 글만 바꿈 (조각내어 맞춰 보지 않음). 사람이 직접 쓴 긴 글(도감 설명)에 씀
static func exact(s: String) -> String:
	return _map.get(s, s)


## 틀과 값으로 글 만들기: 틀을 번역한 뒤 값을 끼움 (글자인 값은 그것도 번역). 번역문은 "%2$s" 처럼 순서를 바꿔 쓸 수 있음.
## 글자가 한두 자뿐인 틀("%s원")이나, 만든 글을 바로 손으로 다뤄야 할 때 씀
static func f(tmpl: String, args: Array) -> String:
	if _map.is_empty():
		return tmpl % args
	var a := []
	for x in args:
		a.append(t(x) if x is String else x)
	return _fill(_map.get(tmpl, tmpl), a)


static func _smart(s: String, depth: int) -> String:
	if _map.has(s):
		return _map[s]
	if depth > 4 or not has_ko(s):
		return s
	# 앞뒤 빈칸은 떼고 번역
	var core := s.strip_edges()
	if core != s and core != "":
		var at := s.find(core)
		return s.substr(0, at) + _smart(core, depth + 1) + s.substr(at + core.length())
	# 금액 ("12,300원")
	var mm := _money_rx.search(s)
	if mm:
		return _fill(_map.get("%s원", "%s원"), [mm.get_string(1)])
	# 틀로 조립된 글
	for row in _tmpl:
		if not s.contains(row["key"]):
			continue
		var m: RegExMatch = (row["rx"] as RegEx).search(s)
		if m == null:
			continue
		var args := []
		var named := {}
		var names: Array = row["names"]
		for i in range(1, m.get_group_count() + 1):
			var v := _smart(m.get_string(i), depth + 1)
			if i - 1 < names.size() and str(names[i - 1]) != "":
				named[str(names[i - 1])] = v
			else:
				args.append(v)
		return _fill(row["tr"], args, named)
	# 여러 줄: 줄마다
	if s.contains("\n"):
		var lines := s.split("\n")
		var out := PackedStringArray()
		for ln in lines:
			out.append(_smart(ln, depth + 1))
		return "\n".join(out)
	# 꺾쇠 태그([b] [cell] …) 사이 글, " · " 로 이은 글: 조각마다
	for rx in [_tag_rx, _sep_rx]:
		var ms: Array[RegExMatch] = (rx as RegEx).search_all(s)
		if ms.is_empty():
			continue
		var out2 := ""
		var at2 := 0
		for m2 in ms:
			out2 += _smart(s.substr(at2, m2.get_start() - at2), depth + 1) + m2.get_string()
			at2 = m2.get_end()
		return out2 + _smart(s.substr(at2), depth + 1)
	# 목록 표시가 앞에 붙은 줄
	for pre in ["- ", "· ", "• ", "○ ", "✕ "]:
		if s.begins_with(pre) and s.length() > pre.length():
			var rest := _smart(s.substr(pre.length()), depth + 1)
			if rest != s.substr(pre.length()):
				return pre + rest
	return s


## 번역한 틀에 값을 끼움. 자리 표시는 차례대로, 또는 "%2$s" 처럼 번호로
static func _fill(tmpl: String, args: Array, named := {}) -> String:
	var ms := _spec_rx.search_all(tmpl)
	if ms.is_empty():
		return tmpl
	var out := ""
	var at := 0
	var next := 0
	for m in ms:
		out += tmpl.substr(at, m.get_start() - at)
		at = m.get_end()
		var whole := m.get_string()
		if whole == "%%":
			out += "%"
			continue
		if m.get_string(3) != "":      # {money} 같은 이름 붙은 자리: 값이 없으면 그대로 둠 (부른 쪽이 나중에 바꿔 넣음)
			out += str(named.get(m.get_string(3), whole))
			continue
		var i := next
		if m.get_string(1) != "":
			i = int(m.get_string(1)) - 1
		else:
			next += 1
		if i < 0 or i >= args.size():
			continue
		var v = args[i]
		if v is String:
			out += v
		else:
			var spec := whole
			var dollar := spec.find("$")
			if dollar >= 0:
				spec = "%" + spec.substr(dollar + 1)
			out += spec % [v]
	return out + tmpl.substr(at)


## 사람 이름: 번역이 있으면 그것, 없으면(게임이 지어낸 이름) 로마자로 옮겨 적음
static func person(s: String) -> String:
	if _map.is_empty():
		return s
	var o := t(s)
	return o if not has_ko(o) else romanize(o)


const _CHO := ["g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h"]
const _JUNG := ["a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i"]
const _JONG := ["", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l", "p", "l", "m", "p", "p", "t", "t", "ng", "t", "t", "k", "t", "p", "t"]

const _SURNAME := {"김": "Kim", "이": "Lee", "박": "Park", "최": "Choi", "강": "Kang"}

## 한글을 로마자로 (국어의 로마자 표기법을 글자 단위로만 적용한 간단한 것). 세 글자 이름은 "성 이름" 으로 띄움
static func romanize(s: String) -> String:
	var parts := []
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 0xAC00 or c > 0xD7A3:
			parts.append(s[i])
			continue
		var n := c - 0xAC00
		parts.append(_CHO[n / 588] + _JUNG[(n % 588) / 28] + _JONG[n % 28])
	if parts.size() >= 2 and parts.size() <= 4 and not s.contains(" "):
		# 번역한 이름과 같은 꼴로: 흔한 성은 익숙한 철자(Kim, Lee…), 두 글자 이름은 "Ha-yun" 처럼 이음
		var family: String = _SURNAME.get(s[0], str(parts[0]).capitalize())
		if parts.size() == 3:
			return family + " " + str(parts[1]).capitalize() + "-" + str(parts[2])
		var given := ""
		for i in range(1, parts.size()):
			given += str(parts[i])
		return family + " " + given.capitalize()
	return "".join(parts)


## 글의 폭을 한글 글자 수로 어림 (한글·한자·가나는 1, 태국어 위아래 부호는 0, 나머지는 0.5). 말풍선 줄바꿈·길이 판단에 씀
static func width_of(s: String) -> float:
	var w := 0.0
	for i in s.length():
		var c := s.unicode_at(i)
		if (c >= 0xAC00 and c <= 0xD7A3) or (c >= 0x2E80 and c <= 0x9FFF) or (c >= 0x1100 and c <= 0x11FF) or (c >= 0xFF00 and c <= 0xFF60):
			w += 1.0
		elif c == 0x0E31 or (c >= 0x0E34 and c <= 0x0E3A) or (c >= 0x0E47 and c <= 0x0E4E):
			pass
		else:
			w += 0.5
	return w


## 한 줄이 한글 n 글자 폭을 넘지 않게 줄바꿈. 띄어쓰기에서 끊고, 한 낱말이 한 줄보다 길면(중국어·일본어) 글자 단위로 끊음.
## 태국어는 띄어쓰기가 없고 아무 데서나 끊으면 안 되므로 Godot 의 낱말 경계 사전으로 끊음
static func wrap(text: String, n: int) -> String:
	var out := PackedStringArray()
	for para in text.split("\n"):
		if _cur == "th" and width_of(para) > n:
			var br := TextServerManager.get_primary_interface().string_get_word_breaks(para, "th", int(n * 2.3))
			if br.size() >= 2:
				for i in range(0, br.size() - 1, 2):
					out.append(para.substr(br[i], br[i + 1] - br[i]).strip_edges())
				continue
		var line := ""
		for word in para.split(" "):
			var cand := word if line == "" else line + " " + word
			if line != "" and width_of(cand) > n:
				out.append(line)
				line = word
			else:
				line = cand
			while width_of(line) > n + 1 and _cur != "th":
				var cut := 0
				var w := 0.0
				while cut < line.length() and w < n:
					w += width_of(line[cut])
					cut += 1
				out.append(line.substr(0, cut))
				line = line.substr(cut)
		out.append(line)
	return "\n".join(out)
