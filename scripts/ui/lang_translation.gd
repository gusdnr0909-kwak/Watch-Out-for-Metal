extends Translation
## Godot 번역기에 끼우는 다리: 글자·버튼이 글을 그릴 때 Godot 가 이 함수에 "이 글의 번역은?" 하고 물으면 Lang.t() 로 답함.
## 번역이 없으면 빈 값을 돌려주고, 그러면 Godot 는 원래 글을 그대로 씀.


func _get_message(src_message: StringName, _context: StringName) -> StringName:
	var s := String(src_message)
	var o := Lang.t(s)
	return StringName(o) if o != s else &""
