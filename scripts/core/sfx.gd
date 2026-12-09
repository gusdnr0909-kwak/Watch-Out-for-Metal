extends Node
## 코드로 만든 칩튠 효과음 (autoload "Sfx"). 전자오락 느낌이지만 차갑고 짧게.

const RATE := 22050
var streams := {}
var players: Array[AudioStreamPlayer] = []
var _voice_queue: Array = []
var _voice_timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 10:
		var pl := AudioStreamPlayer.new()
		add_child(pl)
		players.append(pl)
	_build()


func _build() -> void:
	streams["click"] = _tone([[880, 0.03]], "square", 0.25)
	streams["tick"] = _tone([[1320, 0.025]], "square", 0.18)
	streams["remove"] = _tone([[1046, 0.04], [1568, 0.05]], "square", 0.22)
	streams["clink"] = _tone([[2093, 0.03], [2637, 0.06]], "tri", 0.3)
	streams["gown"] = _noise(0.18, 0.18, 4000.0)
	streams["buzz"] = _tone([[110, 0.22]], "square", 0.3)
	streams["coin_down"] = _tone([[784, 0.05], [659, 0.05], [523, 0.05], [392, 0.09]], "square", 0.22)
	streams["coin_up"] = _tone([[523, 0.04], [784, 0.06]], "square", 0.2)
	streams["save"] = _tone([[1760, 0.02], [0, 0.02], [1760, 0.02]], "square", 0.12)
	streams["door"] = _noise(0.25, 0.5, 600.0)
	streams["steps"] = _noise(0.06, 0.25, 1500.0)
	streams["badge"] = _tone([[1568, 0.06], [0, 0.04], [1175, 0.05], [1568, 0.12]], "square", 0.2)
	streams["knock"] = _tone([[196, 0.05], [0, 0.07], [196, 0.05], [0, 0.07]], "square", 0.28)
	streams["whine"] = _sweep(200, 1800, 0.9, 0.25)
	streams["boom"] = _noise(0.6, 0.6, 300.0)
	streams["sizzle"] = _noise(0.7, 0.25, 7000.0)
	streams["alarm"] = _tone([[880, 0.15], [660, 0.15], [880, 0.15], [660, 0.15]], "square", 0.25)
	streams["beep"] = _tone([[1318, 0.08]], "square", 0.15)
	streams["glitch"] = _glitch()
	streams["page"] = _noise(0.08, 0.15, 5000.0)
	streams["stamp"] = _noise(0.09, 0.45, 900.0)
	streams["glasses"] = _tone([[659, 0.05], [988, 0.05], [1319, 0.05], [1976, 0.15]], "tri", 0.25)
	for i in 8:
		streams["syl%d" % i] = _syllable(i)


func play(name: String, pitch := 1.0, vol_db := 0.0) -> void:
	if not streams.has(name):
		return
	for pl in players:
		if not pl.playing:
			pl.stream = streams[name]
			pl.pitch_scale = pitch
			pl.volume_db = vol_db
			pl.play()
			return


## 동물의 숲풍 옹알이. pitch로 사람마다 목소리가 달라짐
func voice(pitch: float, syllables := 6) -> void:
	_voice_queue.clear()
	for i in syllables:
		_voice_queue.append(pitch * randf_range(0.9, 1.15))
	_voice_timer = 0.0


func _process(delta: float) -> void:
	if _voice_queue.is_empty():
		return
	_voice_timer -= delta / max(0.01, Engine.time_scale)
	if _voice_timer <= 0.0:
		var p: float = _voice_queue.pop_front()
		play("syl%d" % randi_range(0, 7), p)
		_voice_timer = 0.075


# ------------------------------------------------------------------ 파형

func _wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		var v := int(clamp(data[i], -1.0, 1.0) * 32000.0)
		bytes.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


func _osc(kind: String, phase: float) -> float:
	var f := fmod(phase, 1.0)
	match kind:
		"square":
			return 1.0 if f < 0.5 else -1.0
		"tri":
			return 4.0 * abs(f - 0.5) - 1.0
		_:
			return sin(phase * TAU)


func _tone(notes: Array, kind: String, vol: float) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	for n in notes:
		var freq: float = n[0]
		var dur: float = n[1]
		var count := int(dur * RATE)
		var phase := 0.0
		for i in count:
			var env := 1.0 - float(i) / count
			env = min(1.0, float(i) / 40.0) * (0.35 + 0.65 * env)
			var v := 0.0
			if freq > 0:
				phase += freq / RATE
				v = _osc(kind, phase) * vol * env
			out.append(v)
	return _wav(out)


func _sweep(f0: float, f1: float, dur: float, vol: float) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	var count := int(dur * RATE)
	var phase := 0.0
	for i in count:
		var t := float(i) / count
		var f: float = lerp(f0, f1, t * t)
		phase += f / RATE
		out.append(_osc("square", phase) * vol * (1.0 - t * 0.3))
	return _wav(out)


func _noise(dur: float, vol: float, cutoff: float) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	var count := int(dur * RATE)
	var a: float = clamp(cutoff / RATE * 6.0, 0.01, 1.0)
	var y := 0.0
	var hold := 0.0
	for i in count:
		if i % 3 == 0:
			hold = randf_range(-1.0, 1.0)
		y += (hold - y) * a
		var env := pow(1.0 - float(i) / count, 1.6)
		out.append(y * vol * env * 1.6)
	return _wav(out)


func _glitch() -> AudioStreamWAV:
	var out := PackedFloat32Array()
	var count := int(0.5 * RATE)
	var phase := 0.0
	var f := 300.0
	for i in count:
		if i % 900 == 0:
			f = randf_range(80, 1600)
		phase += f / RATE
		var v := _osc("square", phase) * 0.18
		if (i / 400) % 3 == 0:
			v = randf_range(-0.2, 0.2)
		out.append(v)
	return _wav(out)


func _syllable(i: int) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	var count := int(0.07 * RATE)
	var base: float = [330.0, 370.0, 415.0, 440.0, 494.0, 523.0, 587.0, 392.0][i]
	var phase := 0.0
	for k in count:
		var t := float(k) / count
		var f: float = base * (1.0 + 0.25 * sin(t * PI)) * (1.0 + 0.03 * sin(k * 0.05))
		phase += f / RATE
		var env := sin(t * PI)
		var v := (_osc("square", phase) * 0.5 + _osc("tri", phase * 2.0) * 0.5) * 0.22 * env
		out.append(v)
	return _wav(out)
