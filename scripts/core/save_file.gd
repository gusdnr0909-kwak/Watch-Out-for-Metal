class_name SaveFile
extends RefCounted
## 저장 파일 안전장치 (2026-12-17 완성도 점검 → 사용자 "고쳐봐").
## 예전에는 저장할 때마다 파일을 그 자리에서 바로 덮어써서, 쓰는 도중 컴퓨터가 꺼지면 파일이 반쯤 쓰인 채 깨졌고
## 깨진 출근 저장은 말없이 1일차 새 게임이 됐음. 그래서:
##   쓰기: "<파일>.tmp" 에 끝까지 쓴 뒤 → 지금 파일을 "<파일>.bak"(직전 저장)으로 → 임시 파일을 제자리로.
##         어느 순간에 꺼져도 온전한 파일이 적어도 하나는 남음.
##   읽기: 본 파일이 없거나 깨졌으면 임시 파일(가장 새것) → 백업 순으로 되살림.
##         다 못 읽으면 깨진 파일을 "<파일>.broken" 으로 옮겨 두고 "lost" 를 알림 (부르는 쪽이 플레이어에게 알려 줌).
## 게임 데이터는 모두 JSON 의 Dictionary 또는 Array.

const TMP := ".tmp"
const BAK := ".bak"
const BROKEN := ".broken"

## read() 가 마지막으로 어디서 읽었는지: "" 본 파일 / "tmp"·"bak" 되살림 / "lost" 있었지만 못 읽음 / "none" 파일 없음
static var last_source := ""


## 파일 하나를 JSON 으로 읽음. 없거나 깨졌으면 null (오류 로그는 남기지 않음)
static func _parse(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var j := JSON.new()
	if j.parse(f.get_as_text()) != OK:
		return null
	var d = j.data
	return d if (d is Dictionary or d is Array) else null


## 읽기. 돌려주는 값은 Dictionary·Array 또는 null. 어디서 읽었는지는 last_source
static func read(path: String) -> Variant:
	var d = _parse(path)
	if d != null:
		last_source = ""
		return d
	var had := exists(path)
	for ext in [TMP, BAK]:
		var r = _parse(path + ext)
		if r != null:
			last_source = "tmp" if ext == TMP else "bak"
			# 되살린 내용을 제자리에 다시 써 둠 (다음 실행도 같은 값을 읽게). 깨진 본 파일은 따로 옮겨 둠
			if FileAccess.file_exists(path):
				_move(path, path + BROKEN)
			_store(path, r)
			return r
	# 아무것도 못 읽음: 깨진 본 파일은 옮겨 두고, 못 읽는 임시·백업은 치움 (다음 읽기에서 또 걸리지 않게)
	if FileAccess.file_exists(path):
		_move(path, path + BROKEN)
	for ext in [TMP, BAK]:
		if FileAccess.file_exists(path + ext):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ext))
	last_source = "lost" if had else "none"
	return null


## 들여다보기만: 파일을 옮기거나 고쳐 쓰지 않고, last_source 도 그대로 (타이틀의 "N일차 이어하기" 표시용)
static func peek(path: String) -> Variant:
	for ext in ["", TMP, BAK]:
		var d = _parse(path + ext)
		if d != null:
			return d
	return null


## 쓰기. 성공하면 true
static func write(path: String, data) -> bool:
	if not _store(path + TMP, data):
		return false
	if FileAccess.file_exists(path):
		_move(path, path + BAK)
	return _move(path + TMP, path)


## 본 파일·임시 파일·백업을 모두 지움 (하나만 지우면 다음에 백업에서 되살아남)
static func remove(path: String) -> void:
	for ext in ["", TMP, BAK]:
		if FileAccess.file_exists(path + ext):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ext))


## 이어 갈 저장이 있는지 (본 파일이 없어도 임시·백업이 남아 있으면 있음)
static func exists(path: String) -> bool:
	for ext in ["", TMP, BAK]:
		if FileAccess.file_exists(path + ext):
			return true
	return false


static func _store(path: String, data) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "  "))
	var ok := f.get_error() == OK
	f.close()
	return ok


## 옮기기 (같은 이름이 있으면 덮어씀)
static func _move(from: String, to: String) -> bool:
	var a := ProjectSettings.globalize_path(from)
	var b := ProjectSettings.globalize_path(to)
	if DirAccess.rename_absolute(a, b) == OK:
		return true
	# 덮어쓰기를 못 하는 환경이면 받는 쪽을 지우고 한 번 더
	if FileAccess.file_exists(to):
		DirAccess.remove_absolute(b)
	return DirAccess.rename_absolute(a, b) == OK
