class_name LocalRankingBackend
extends RankingBackend
## 내 컴퓨터에만 저장하는 임시 랭킹 (온라인 서비스가 정해지기 전까지)

const PATH := "user://ranking_local.json"


func _load() -> Array:
	var d = SaveFile.read(PATH)
	return d if d is Array else []


func submit(entry: Dictionary, done: Callable) -> void:
	var all := _load()
	all.append(entry)
	all = RankingBackend.sort_entries(all)
	if all.size() > 100:
		all.resize(100)
	done.call(SaveFile.write(PATH, all))


func fetch_top(n: int, done: Callable) -> void:
	var all := RankingBackend.sort_entries(_load())
	if all.size() > n:
		all.resize(n)
	done.call(all)


func clear() -> void:
	SaveFile.remove(PATH)


func label() -> String:
	return "로컬 (이 컴퓨터)"
