extends RefCounted
## 내보낸 게임(exe 안에 든 데이터)을 그대로 열어 확인합니다 (2026-12-21).
## 자체 점검(--selftest)은 저장소 파일로 돌아서, 내보낼 때만 생기는 문제(스크립트 압축, 빠진 파일)는 못 잡습니다.
## 예: "\ufeff" 글이 압축 뒤 빈 글이 되어 언어 목록을 못 읽고 한국어만 나왔던 일 (0.4.5~0.6.9).
##
##   godot --headless --main-pack build/windows/WatchOutForMetal.exe -- --tool=$PWD/tools/export_check.gd
##   (리눅스용 godot 으로 Windows exe 안의 데이터를 그대로 읽음.) 통과하면 "EXPORT CHECK OK" 줄을 찍음.


func run(_args: Array) -> void:
	var ok := true
	var rows: Array = Lang.list()
	if rows.size() != 16:
		print("EXPORT CHECK: 언어 목록이 16개가 아님: ", rows.size(), " (flags.json 을 못 읽었을 수 있음)")
		ok = false
	var keep := Lang.force
	for e in rows:
		var code := str(e["locale"])
		if code == Lang.DEFAULT:
			continue
		if not Lang.translated(code):
			print("EXPORT CHECK: 번역 파일이 내보낸 게임에 없음: ", code)
			ok = false
			continue
		if Lang.flag(e) == null:
			print("EXPORT CHECK: 국기 그림이 없음: ", code)
			ok = false
		Lang.force = code
		Lang.apply()
		var shot := Lang.t("촬영")
		if Lang.cur() != code or shot == "촬영" or Lang.has_ko(shot):
			print("EXPORT CHECK: 골라도 번역이 적용되지 않음: ", code, " → ", shot)
			ok = false
	Lang.force = keep
	Lang.apply()
	print("EXPORT CHECK OK" if ok else "EXPORT CHECK FAILED")
