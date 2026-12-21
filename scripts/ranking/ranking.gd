extends Node
## 랭킹 autoload "Ranking". 백엔드를 바꾸려면 backend 만 교체하면 됩니다.

const VERSION := "0.6.10"
var backend: RankingBackend = LocalRankingBackend.new()


func submit(name: String, total: int, penalties: int, days: int, done: Callable) -> void:
	var entry := {"name": name, "total": total, "penalties": penalties, "days": days,
		"version": VERSION, "date": Time.get_datetime_string_from_system()}
	backend.submit(entry, done)


func fetch_top(n: int, done: Callable) -> void:
	backend.fetch_top(n, done)
