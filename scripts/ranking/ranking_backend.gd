class_name RankingBackend
extends RefCounted
## 랭킹 서버 연결부. 온라인 서비스는 아직 정하지 않았으므로(사용자 결정 대기)
## 이 인터페이스만 지키면 Steam 리더보드, Supabase, 자체 서버 무엇이든 끼울 수 있습니다.
## entry: {"name": String, "total": int, "penalties": int, "days": int, "version": String, "date": String}


## 기록 올리기. 끝나면 done.call(ok: bool) 호출
func submit(_entry: Dictionary, done: Callable) -> void:
	done.call(false)


## 상위 n개 가져오기. 끝나면 done.call(entries: Array) 호출. 정렬: 총 소득 ↓, 패널티 ↑, 날짜 ↑ (동점 규칙: 제안)
func fetch_top(_n: int, done: Callable) -> void:
	done.call([])


## 이 기기에 남은 기록 지우기 (설정 > 기록 초기화). 온라인 백엔드는 서버 기록을 건드리지 않음
func clear() -> void:
	pass


func label() -> String:
	return "없음"


static func sort_entries(entries: Array) -> Array:
	entries.sort_custom(func(a, b):
		if int(a["total"]) != int(b["total"]):
			return int(a["total"]) > int(b["total"])
		if int(a["penalties"]) != int(b["penalties"]):
			return int(a["penalties"]) < int(b["penalties"])
		return str(a["date"]) < str(b["date"]))
	return entries
