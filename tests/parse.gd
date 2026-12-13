extends SceneTree
## 모든 스크립트가 문법 오류 없이 불러와지는지 확인: godot --headless -s tests/parse.gd

func _init() -> void:
	var bad := 0
	for path in _scripts("res://scripts"):
		var s = load(path)
		if s == null or not (s as Script).can_instantiate():
			print("FAIL ", path)
			bad += 1
	print("parse done, failed: ", bad)
	quit()


func _scripts(dir: String) -> Array:
	var out := []
	var d := DirAccess.open(dir)
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for sub in d.get_directories():
		out.append_array(_scripts(dir + "/" + sub))
	return out
