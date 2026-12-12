extends Node
## 코드로 만든 칩튠 효과음 (autoload "Sfx"). 전자오락 느낌이지만 차갑고 짧게.

const RATE := 22050
var streams := {}
var players: Array[AudioStreamPlayer] = []
var _voice_queue: Array = []
var _voice_timer := 0.0

## 배경음 (2026-12-11 사용자: "10일차마다 써먹을 bgm"). 곡은 tools/make_bgm.py 가 만든 칩튠 루프.
## 버스: Master > Music(배경음) / SFX(효과음). 설정에서 따로 줄이고, 음소거는 Master 를 끔.
const BGM := {
	"title": "res://assets/audio/bgm_title.ogg",
	"work1": "res://assets/audio/bgm_work1.ogg",
	"work2": "res://assets/audio/bgm_work2.ogg",
	"work3": "res://assets/audio/bgm_work3.ogg",
	"final": "res://assets/audio/bgm_final.ogg",
}
## 곡마다 크기가 달라 맞춤 (dB). 배경음은 효과음보다 한참 뒤에 깔리게
const BGM_GAIN := {"title": -15.0, "work1": -10.0, "work2": -11.0, "work3": -11.0, "final": -10.5}
const FADE_SEC := 0.7
var music_a: AudioStreamPlayer
var music_b: AudioStreamPlayer
var music_name := ""
var _music_tw: Tween
var _duck_tw: Tween
var _bgm_cache := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	for i in 10:
		var pl := AudioStreamPlayer.new()
		pl.bus = "SFX"
		add_child(pl)
		players.append(pl)
	music_a = AudioStreamPlayer.new()
	music_b = AudioStreamPlayer.new()
	for m in [music_a, music_b]:
		m.bus = "Music"
		m.volume_db = -60.0
		add_child(m)
	_build()
	apply_volumes()


## 설정 값(Game.profile)을 버스에 적용: volume(전체) · vol_bgm(배경음) · vol_sfx(효과음) · mute(음소거)
func apply_volumes() -> void:
	var pf: Dictionary = Game.profile
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.001, float(pf.get("volume", 0.8)))))
	AudioServer.set_bus_mute(0, bool(pf.get("mute", false)))
	for pair in [["Music", "vol_bgm", 0.7], ["SFX", "vol_sfx", 1.0]]:
		var idx := AudioServer.get_bus_index(pair[0])
		if idx >= 0:
			var v := float(pf.get(pair[1], pair[2]))
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(0.001, v)))
			AudioServer.set_bus_mute(idx, v <= 0.001)


## 그날 근무에 깔리는 곡 (출근 모드). 10일마다 바뀌고, 마지막 주(근무일 D20 = 26일차)부터는 긴장된 곡.
## 방사선사 모드는 10일마다 세 곡을 돌려 씀
func work_track(day: int, radio := false) -> String:
	if radio:
		return ["work1", "work2", "work3"][((maxi(day, 1) - 1) / 10) % 3]
	if DB.workdays_until(day) >= DB.FINAL_WEEK_D:
		return "final"
	return "work1" if day <= 10 else ("work2" if day <= 20 else "work3")


## 배경음 바꾸기. "" 이면 끔. 같은 곡이면 그대로 이어 감
func music(name: String) -> void:
	if name == music_name:
		return
	music_name = name
	if _music_tw:
		_music_tw.kill()
	var old := music_a
	music_a = music_b
	music_b = old            # music_a = 새 곡, music_b = 물러나는 곡
	_music_tw = create_tween().set_parallel(true)
	_music_tw.tween_property(music_b, "volume_db", -60.0, FADE_SEC)
	_music_tw.chain().tween_callback(music_b.stop)
	if name == "" or not BGM.has(name):
		return
	if not _bgm_cache.has(name):
		var st = load(BGM[name])
		if st is AudioStreamOggVorbis:
			st.loop = true
		_bgm_cache[name] = st
	if _bgm_cache[name] == null:
		return
	music_a.stream = _bgm_cache[name]
	music_a.volume_db = -60.0
	music_a.play()
	create_tween().tween_property(music_a, "volume_db", float(BGM_GAIN.get(name, -11.0)), FADE_SEC)


## 촬영 연출 동안 배경음을 낮춤 (기계 소리가 들리게)
func duck(on: bool) -> void:
	if music_name == "" or not music_a.playing:
		return
	if _duck_tw:
		_duck_tw.kill()
	_duck_tw = create_tween()
	_duck_tw.tween_property(music_a, "volume_db", float(BGM_GAIN.get(music_name, -11.0)) - (14.0 if on else 0.0), 0.35)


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
	# 손맛 (2026-12-13 사용자): 물건을 뗄 때 금속 소리. 차갑고 짧게, 물건 모양마다 다르게
	streams["m_chain"] = _metal([[0.0, 2637.0, 0.11], [0.05, 3322.0, 0.10], [0.10, 2960.0, 0.17]], 0.26)
	streams["m_ring"] = _metal([[0.0, 3136.0, 0.24]], 0.26, 2.41)
	streams["m_band"] = _metal([[0.0, 2093.0, 0.10], [0.06, 2794.0, 0.19]], 0.26)
	streams["m_glasses"] = _metal([[0.0, 1397.0, 0.05], [0.07, 1109.0, 0.09]], 0.3, 3.1)
	streams["m_pin"] = _metal([[0.0, 3520.0, 0.08]], 0.2)
	streams["m_clunk"] = _metal([[0.0, 311.0, 0.10], [0.0, 196.0, 0.14], [0.05, 1865.0, 0.07]], 0.34, 1.5)
	streams["m_denture"] = _metal([[0.0, 932.0, 0.04], [0.08, 784.0, 0.06]], 0.3, 3.4)
	streams["peel"] = _peel()
	# 콤보가 이어질 때 한 음씩 올라가는 짧은 음, 보너스 때 반짝이는 소리, 폭발에 실리는 낮은 울림
	streams["combo"] = _tone([[1568, 0.045], [2093, 0.05]], "tri", 0.2)
	streams["sparkle"] = _metal([[0.0, 2093.0, 0.08], [0.06, 2637.0, 0.08], [0.12, 3136.0, 0.08], [0.18, 3520.0, 0.3]], 0.2)
	streams["thud"] = _thud()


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


## 물건을 뗄 때 나는 소리. 모양(shape)·조치(action)에 따라 고름: 사슬은 짤랑, 반지는 띵, 패치는 찌익
const ITEM_SOUND := {"chain": "m_chain", "pendant": "m_chain", "ring": "m_ring", "hoop": "m_ring", "stud": "m_pin",
	"band": "m_band", "watch": "m_band", "headband": "m_band", "glasses": "m_glasses", "pin": "m_pin", "clip": "m_glasses",
	"lashes": "m_pin", "device": "m_clunk", "phone": "m_clunk"}
const ITEM_SOUND_ID := {"denture": "m_denture", "collar": "m_chain", "ribkey": "m_chain", "ribcoin": "m_ring",
	"beardring": "m_ring", "haircuff": "m_ring", "ribphone": "m_clunk", "cane": "m_clunk", "prosthesis": "m_clunk",
	"colorlens": "m_pin"}


var _item_shape := {}      # 물건 id -> 모양 (DB.ITEMS 에서 한 번만 읽음)


func item_sound_name(it: Dictionary) -> String:
	if str(it.get("kind", "")) == "layered":
		return "gown"
	match str(it.get("action", "remove")):
		"peel":
			return "peel"
		"cool":
			return "gown"
	var id := str(it.get("id", ""))
	if ITEM_SOUND_ID.has(id):
		return ITEM_SOUND_ID[id]
	if _item_shape.is_empty():
		for d in DB.ITEMS:
			_item_shape[str(d["id"])] = str(d.get("shape", ""))
	return str(ITEM_SOUND.get(str(it.get("shape", _item_shape.get(id, ""))), "m_band"))


func item_sound(it: Dictionary) -> void:
	var n := item_sound_name(it)
	if n == "gown":
		play("gown", 1.4 if str(it.get("action", "")) == "cool" else 1.0)
	else:
		play(n, randf_range(0.95, 1.07))


## 콤보가 이어질 때: 다음 보너스에 가까울수록 높은 음 (step 1~COMBO_EVERY)
func combo_step(step: int) -> void:
	play("combo", pow(2.0, float(clampi(step, 1, 8) - 1) * 2.0 / 12.0), -5.0)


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


## 금속 소리: 높은 세모파에 어긋난 배음(네모파)을 얹어 짧게 울림. strikes = [[시작 초, 주파수, 길이 초], …]
func _metal(strikes: Array, vol: float, ratio := 2.76) -> AudioStreamWAV:
	var total := 0.0
	for st in strikes:
		total = maxf(total, float(st[0]) + float(st[2]))
	var out := PackedFloat32Array()
	out.resize(int(total * RATE) + 1)
	for st in strikes:
		var start := int(float(st[0]) * RATE)
		var f: float = st[1]
		var n := int(float(st[2]) * RATE)
		var ph1 := 0.0
		var ph2 := 0.0
		for i in n:
			var k := float(i) / n
			var env := pow(1.0 - k, 2.6) * minf(1.0, i / 10.0)
			ph1 += f / RATE
			ph2 += minf(f * ratio, RATE * 0.45) / RATE
			out[start + i] += (_osc("tri", ph1) * 0.62 + _osc("square", ph2) * 0.24 * (1.0 - k)) * vol * env
	return _wav(out)


## 패치를 떼는 소리: 점점 높아지는 거친 잡음
func _peel() -> AudioStreamWAV:
	var out := PackedFloat32Array()
	var count := int(0.16 * RATE)
	var y := 0.0
	var hold := 0.0
	for i in count:
		var k := float(i) / count
		if i % int(lerpf(6.0, 2.0, k)) == 0:
			hold = randf_range(-1.0, 1.0)
		y += (hold - y) * lerpf(0.25, 0.9, k)
		out.append(y * 0.3 * sin(k * PI) * (0.6 + 0.4 * k))
	return _wav(out)


## 폭발에 실리는 낮은 울림: 뚝 떨어지는 네모파
func _thud() -> AudioStreamWAV:
	var out := PackedFloat32Array()
	var count := int(0.4 * RATE)
	var phase := 0.0
	for i in count:
		var k := float(i) / count
		phase += lerpf(150.0, 38.0, sqrt(k)) / RATE
		out.append((_osc("square", phase) * 0.5 + _osc("tri", phase * 0.5) * 0.5) * 0.5 * pow(1.0 - k, 1.8))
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
