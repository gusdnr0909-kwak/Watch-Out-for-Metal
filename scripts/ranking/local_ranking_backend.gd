class_name LocalRankingBackend
extends RankingBackend
## 내 컴퓨터에만 저장하는 임시 랭킹 (온라인 서비스가 정해지기 전까지)

const PATH := "user://ranking_local.json"


func _load() -> Array:
	if not FileAccess.file_exists(PATH):
		return []
	var f := FileAccess.open(PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Array else []


func submit(entry: Dictionary, done: Callable) -> void:
	var all := _load()
	all.append(entry)
	all = RankingBackend.sort_entries(all)
	if all.size() > 100:
		all.resize(100)
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(all))
	done.call(true)


func fetch_top(n: int, done: Callable) -> void:
	var all := RankingBackend.sort_entries(_load())
	if all.size() > n:
		all.resize(n)
	done.call(all)


func clear() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func label() -> String:
	return "로컬 (이 컴퓨터)"
