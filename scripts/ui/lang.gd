class_name Lang
extends RefCounted
## 언어 목록과 언어별 글꼴 (2026-12-18 사용자: 설정에서 국기 버튼 + 자기 나라말로 쓴 언어 이름).
##
## 목록은 사용자가 준 묶음(assets/lang/flags.json, 국기 B3 16종)을 그대로 읽습니다. 순서도 그 파일 순서.
## 고른 언어는 Game.profile["lang"] 에 flags.json 의 locale 값으로 저장합니다.
## 게임 본문 번역은 아직 없어서, 지금은 어느 언어를 골라도 글은 한국어로 나옵니다 (TRANSLATED 참고).

const DIR := "res://assets/lang/"
const DATA := DIR + "flags.json"
const FONT_DIR := "res://assets/fonts/lang/"
const DEFAULT := "ko"
## 본문 번역이 들어간 언어. 번역을 넣을 때마다 여기에 locale 을 더하면 설정의 "준비 중" 안내가 그 언어에서는 사라짐
const TRANSLATED := ["ko"]

## 언어별 글꼴 [파일, 크기 배율]. 여기 없는 언어(한국어 · 라틴 문자 · 키릴 문자)는 게임 기본 글꼴 Galmuri11 을 그대로 씀
## (Galmuri11 이 영어 · 스페인어 · 포르투갈어 · 독일어 · 프랑스어 · 튀르키예어 · 폴란드어 · 이탈리아어 · 러시아어 · 우크라이나어 글자를 다 갖고 있음).
## 배율: Unifont 는 16칸 글꼴이라 12칸짜리 다른 글꼴과 점 크기를 맞추려면 16/12 배로 키워야 함.
const FONTS := {
	"ja": ["PixelMplus12-Regular.ttf", 1.0],                     # 일본 M+ 비트맵 글꼴 기반, JIS 1·2수준 한자
	"zh-Hans": ["ark-pixel-12px-proportional-zh_hans.ttf", 1.0],  # 方舟像素字体 (간체 자형)
	"zh-Hant": ["Cubic_11.ttf", 1.0],                             # 俐方體11號 (대만에서 만든 번체 글꼴)
	"th": ["UnifontThai.otf", 1.3333],                            # GNU Unifont 에서 태국 문자만 추린 것
}
## 주 글꼴에 없는 글자를 채울 글꼴 (앞에서부터). 맨 끝에는 늘 게임 기본 글꼴이 붙음
const FALLBACKS := {
	"zh-Hans": ["Cubic_11.ttf"],
	"zh-Hant": ["ark-pixel-12px-proportional-zh_hans.ttf"],
}

static var _list: Array = []
static var _fonts := {}
static var _flags := {}


## 언어 목록. 한 줄 = {country, name, label, steam_api, steam_web, locale, file, x, y}
static func list() -> Array:
	if _list.is_empty():
		var f := FileAccess.open(DATA, FileAccess.READ)
		if f:
			var txt := f.get_as_text()
			if txt.begins_with("\ufeff"):      # 메모장으로 저장한 파일은 맨 앞에 보이지 않는 표시(BOM)가 붙어 있음
				txt = txt.substr(1)
			var d = JSON.parse_string(txt)
			if d is Dictionary and d.get("languages") is Array:
				for e in d["languages"]:
					if e is Dictionary and e.has("locale") and e.has("label") and e.has("file"):
						_list.append(e)
		if _list.is_empty():      # 파일이 없거나 깨졌어도 설정 창은 열리게
			_list = [{"country": "KR", "name": "한국", "label": "한국어", "steam_api": "koreana", "steam_web": "ko", "locale": DEFAULT, "file": "PNG/KR_B3_48x32.png"}]
	return _list


static func index_of(locale: String) -> int:
	var rows := list()
	for i in rows.size():
		if str(rows[i]["locale"]) == locale:
			return i
	return -1


## 지금 고른 언어 (flags.json 의 locale). 저장된 값이 목록에 없으면 한국어
static func current() -> String:
	var code := str(Game.profile.get("lang", DEFAULT))
	return code if index_of(code) >= 0 else DEFAULT


static func set_current(locale: String) -> void:
	if index_of(locale) < 0:
		return
	Game.profile["lang"] = locale
	Game.save_profile()


## 그 언어의 본문 번역이 들어 있는지
static func translated(locale: String) -> bool:
	return locale in TRANSLATED


## 국기 그림 (48×32 도트). 정수 배율 · 최근접 필터로 그릴 것
static func flag(entry: Dictionary) -> Texture2D:
	var path := DIR + str(entry.get("file", ""))
	if not _flags.has(path):
		_flags[path] = load(path) if ResourceLoader.exists(path) else null
	return _flags[path]


## 그 언어 글을 쓸 글꼴. 주 글꼴에 없는 글자는 FALLBACKS → 게임 기본 글꼴 순으로 채움
static func font_for(locale: String) -> Font:
	if not FONTS.has(locale):
		return UI.font()
	if not _fonts.has(locale):
		var fv := FontVariation.new()
		fv.base_font = primary_font(locale)
		var fb: Array[Font] = []
		for name in FALLBACKS.get(locale, []):
			fb.append(load(FONT_DIR + str(name)))
		fb.append(UI.font())
		fv.fallbacks = fb
		_fonts[locale] = fv
	return _fonts[locale]


## 그 언어의 주 글꼴 파일만 (채움 글꼴 없이). 글자가 정말 들어 있는지 점검할 때 씀
static func primary_font(locale: String) -> Font:
	if not FONTS.has(locale):
		return UI.font()
	return load(FONT_DIR + str(FONTS[locale][0]))


## 그 언어 글꼴로 쓸 때의 글씨 크기 (글꼴마다 칸 수가 달라 점 크기를 맞춤)
static func size_for(locale: String, n: int) -> int:
	if not FONTS.has(locale):
		return n
	return int(round(n * float(FONTS[locale][1])))
