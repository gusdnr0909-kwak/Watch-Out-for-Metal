extends Node
## 코드로 만든 칩튠 효과음 (autoload "Sfx"). 전자오락 느낌이지만 차갑고 짧게.

const RATE := 22050
var streams := {}
var players: Array[AudioStreamPlayer] = []
var _voice_queue: Array = []
var _voice_timer := 0.0

## 배경음 (2026-12-13 사용자: 트레일러 음악을 바탕으로 한 전체 음원 패키지의 세 곡을 전부 사용. 그전의 코드로 만든 5곡은 뺌).
## 세 곡 모두 E단조, 끝없이 이어지게 만든 OGG. 버스: Master > Music(배경음) / SFX(효과음). 설정에서 따로 줄이고, 음소거는 Master 를 끔.
##   first  첫 출근 (기본 테마)      : 타이틀·브리핑·급여명세서, 근무 1~10일
##   charts 쌓이는 차트 (변주)       : 근무 11일~
##   rush   마감 1분 전 (긴박한 변주) : 날마다 근무 시간이 1분 남으면, 그리고 마지막 주는 처음부터
## 어느 곡을 언제 쓰는지는 곡 이름·설명에 맞춰 Claude 가 정함 (사용자 확인 전)
## 오프닝·엔딩 이야기에는 2026-12-15 사용자가 만든 이야기별 12곡 (아래 story_*). 주말 자막은 여전히 무음
const BGM := {
	"first": "res://assets/audio/bgm_first_shift.ogg",
	"charts": "res://assets/audio/bgm_charts_piling_up.ogg",
	"rush": "res://assets/audio/bgm_one_minute_left.ogg",
	# 스토리 곡 (2026-12-15 사용자 제공 12곡, 같이 온 '장면별 음원 안내' 대로 이야기마다 한 곡).
	# 이야기 첫 컷에서 시작해 컷이 바뀌어도 이어지고, 마지막 컷에 오래 있으면 반복, 나갈 때 0.15초로 줄임 (DB.STORY_BGM)
	"story_opening": "res://assets/audio/story/00_breaking_news.ogg",     # 오프닝 〈속보, 첫 출근입니다〉
	"story_home": "res://assets/audio/story/01_house_keys.ogg",           # 승진과 내 집 마련 〈열쇠 두 개〉
	"story_luxury": "res://assets/audio/story/02_fine_print.ogg",         # 럭셔리 라이프 〈샴페인과 등기우편〉
	"story_promo": "res://assets/audio/story/03_paid_leave.ogg",          # 승진 〈휴가계는 내일〉
	"story_decent": "res://assets/audio/story/04_next_review.ogg",        # 번듯한 직장인 〈내년의 내 자리〉
	"story_mom": "res://assets/audio/story/05_phone_home.ogg",            # 엄마 걱정하지마 〈엄마, 나 밥 먹었어〉
	"story_fired": "res://assets/audio/story/06_pink_slip.ogg",           # 해고 〈타인의 박수〉
	"story_jail": "res://assets/audio/story/07_cell.ogg",                 # 감옥 수감 〈면회 시간〉
	"story_early": "res://assets/audio/story/08_one_can.ogg",             # 조기 해고 〈캔 하나의 퇴직금〉
	"story_early2": "res://assets/audio/story/09_one_can_plus.ogg",       # 조기 해고 2 〈안경을 썼는데도〉
	"story_volunteer": "res://assets/audio/story/10_ten_years.ogg",       # 히든 무료 봉사원 10년 〈마지막 대기 번호〉
	"story_dumbworld": "res://assets/audio/story/11_outside.ogg",         # 히든 멍청이 월드에서 탈출 〈안경 너머의 세계〉
}
const BGM_ALIAS := {"title": "first"}      # 타이틀 화면은 기본 테마. 1~10일 근무로 넘어갈 때 끊기지 않고 이어짐
## 곡마다 크기가 달라 맞춤 (dB). 배경음은 효과음보다 한참 뒤에 깔리게
const BGM_GAIN := {"first": -11.0, "charts": -11.0, "rush": -11.5,
	# 스토리 12곡: 잰 크기(-15.7~-16.3 LUFS)에 맞춰 근무 곡과 같은 크기(약 -27.8)로 들리게
	"story_opening": -12.1, "story_home": -11.6, "story_luxury": -11.9, "story_promo": -11.7,
	"story_decent": -11.9, "story_mom": -11.5, "story_fired": -11.7, "story_jail": -12.0,
	"story_early": -11.7, "story_early2": -11.8, "story_volunteer": -11.6, "story_dumbworld": -11.9}
const STORY_EXIT_FADE := 0.15             # 이야기를 나갈 때 (끝까지 보든 건너뛰든) 줄이는 시간 (음원 안내문)
const RUSH_SEC := 60.0                     # 근무 시간이 이만큼 남으면 '마감 1분 전' 으로 바뀜

## 사용자 제공 효과음 (2026-12-13, 같은 음원 패키지의 04_SFX). 이름 → [assets/audio/sfx 안의 파일, 크기 보정 dB]
## 같은 이름의 코드로 만든 소리가 있으면 이 파일이 대신함 (click). 반복용은 loop() 로 틀고 끔.
const FILE_SFX := {
	"click": ["ui_click", 5.0],                 # 버튼 누르는 소리
	"change_gown": ["change_gown", -3.0],       # 검사복으로 갈아입을 때
	"pay_stamp": ["pay_deduction", -3.0],       # 급여명세서 도장
	"mri_start": ["mri_start", -5.0],           # 사고가 날 촬영: 기계가 돌기 시작
	"mri_scan": ["mri_scan_loop", -5.0],        # 사고가 나는 동안 기계 박동 (반복)
	"mri_hum": ["mri_hum_loop", -7.0],          # 인트로의 검은 화면에 깔리는 낮은 자석 소리 (반복)
	"pixel_break": ["pixel_break", -2.0],       # 몸이 박살 나는 순간
	"phone_loop": ["phone_loop", -6.0],         # 쓸데없는 전화: 끊을 때까지 벨과 진동 (반복)
	"phone_bell": ["phone_bell_only", -10.0],   # 장비회사 콜: 거는 동안 신호음
	"phone_buzz": ["phone_vibration", -5.0],    # 전화를 끊은 뒤 문자가 올 때 진동
	"metal_found": ["metal_found", -5.0],       # 돋보기로 숨은 금속을 찾아 뺄 때 맑은 두 음
	"m_necklace": ["metal_removed", -3.0],      # 목걸이를 뺄 때
	"m_watch": ["watch_bounce", -2.0],          # 손목시계를 뺄 때 (바닥에 튀는 소리)
	# 아침 브리핑 화면 (2026-12-15 사용자: 예전 "띠로로로로록" 말소리를 빼고 "다른걸로 만들어줘 대충").
	# 지금은 코드로 만든 출입증 찍는 소리(_briefing_beep). assets/audio/sfx/briefing.wav 를 넣으면 그 파일이 대신 남
	"briefing": ["briefing", 0.0],
}
const LOOP_SFX := ["mri_hum", "mri_scan", "phone_loop"]
## 파일이 없으면 코드로 만든 소리를 쓰는 자리 (파일을 넣으면 파일이 우선)
const PENDING_SFX := ["briefing"]
var file_gain := {}
var loops := {}                # 이름 -> 반복 재생 중인 AudioStreamPlayer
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


## 그날 근무에 깔리는 곡. 출근 모드: 근무일 D1~D10(첫 두 주) '첫 출근', D11 부터 '쌓이는 차트', 원장 등장(근무일 D19 = 25일차)부터는 처음부터 '마감 1분 전'.
## 방사선사 모드는 날마다 두 곡을 번갈아. 어느 모드든 근무 시간이 1분 남으면 '마감 1분 전' 으로 바뀜 (work_screen)
func work_track(day: int, radio := false) -> String:
	if radio:
		return ["charts", "first"][(maxi(day, 1) - 1) % 2]
	if DB.workdays_until(day) >= DB.FINAL_WEEK_D:
		return "rush"
	return "first" if DB.workdays_until(day) <= 10 else "charts"


## 배경음 바꾸기. "" 이면 끔. 같은 곡이면 그대로 이어 감
func music(name: String, fade := FADE_SEC) -> void:
	name = str(BGM_ALIAS.get(name, name))
	if name == music_name:
		return
	music_name = name
	if _music_tw:
		_music_tw.kill()
	var old := music_a
	music_a = music_b
	music_b = old            # music_a = 새 곡, music_b = 물러나는 곡
	_music_tw = create_tween().set_parallel(true)
	_music_tw.tween_property(music_b, "volume_db", -60.0, fade)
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
	create_tween().tween_property(music_a, "volume_db", -60.0 if hushed else _gain(name), fade)


func _gain(name: String) -> float:
	return float(BGM_GAIN.get(name, -11.0))


## 배경음만 끔/다시 켬 (120번 업보가 와 있는 동안, 2026-12-21 사용자: "이 녀석이 등장하면 음악만 없어져"). 효과음·기계 소리는 그대로.
## 곡은 소리만 줄인 채 계속 흘러서, 다시 켜면 이어서 들림. 꺼 둔 동안 곡이 바뀌어도(마감 1분 전) 조용한 채로 바뀜
var hushed := false

func hush(on: bool) -> void:
	if hushed == on:
		return
	hushed = on
	if music_name == "" or music_a == null or not music_a.playing:
		return
	if _duck_tw:
		_duck_tw.kill()
	_duck_tw = create_tween()
	_duck_tw.tween_property(music_a, "volume_db", -60.0 if on else _gain(music_name), 0.25 if on else 0.6)


## 촬영 연출 동안 배경음을 낮춤 (기계 소리가 들리게)
func duck(on: bool) -> void:
	if music_name == "" or not music_a.playing or hushed:
		return
	if _duck_tw:
		_duck_tw.kill()
	_duck_tw = create_tween()
	_duck_tw.tween_property(music_a, "volume_db", _gain(music_name) - (14.0 if on else 0.0), 0.35)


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
	# 엑스레이 열람 모니터 (2026-12-14): 켤 때 낮게 웅 하고 올라오는 두 음, 끌 때 내려가는 한 음
	streams["xray_on"] = _tone([[196, 0.04], [392, 0.04], [1175, 0.07]], "tri", 0.2)
	streams["xray_off"] = _tone([[587, 0.03], [196, 0.06]], "tri", 0.16)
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
	# 타이틀 인트로·화면 전환·귀여운 버릇 (2026-12-13 사용자: 트레일러 연출을 게임에)
	streams["logo_pop"] = _tone([[784, 0.04], [1175, 0.05], [1568, 0.13]], "square", 0.2)
	streams["logo_shine"] = _metal([[0.0, 2349.0, 0.10], [0.16, 3136.0, 0.12], [0.34, 3951.0, 0.34]], 0.13)
	streams["wipe_in"] = _noise(0.42, 0.3, 1800.0)
	streams["wipe_out"] = _noise(0.46, 0.2, 5200.0)
	streams["boing"] = _sweep(420, 980, 0.13, 0.17)
	streams["logo_roll"] = _logo_roll()
	# 114번: 변신이 풀리며 연기가 펑 (2026-12-14)
	streams["poof"] = _noise(0.36, 0.5, 950.0)
	# 118번: 점액이 화면에 튀는 소리 (2026-12-21)
	streams["squish"] = _squish()
	# 사용자 제공 효과음 파일
	for name in FILE_SFX:
		var path := "res://assets/audio/sfx/%s.wav" % FILE_SFX[name][0]
		if not ResourceLoader.exists(path):
			continue       # 아직 안 받은 효과음 자리 (briefing 등)
		var st = load(path)
		if st is AudioStreamWAV:
			if name in LOOP_SFX:
				st.loop_mode = AudioStreamWAV.LOOP_FORWARD
				st.loop_begin = 0
				st.loop_end = int(st.get_length() * st.mix_rate)
			streams[name] = st
			file_gain[name] = float(FILE_SFX[name][1])
	# 브리핑: 차갑게 "띡—딩" 출입증 찍는 소리 (2026-12-15, Claude 가 만듦). 사용자 파일이 없을 때만
	if not streams.has("briefing"):
		streams["briefing"] = _tone([[1319, 0.05], [0, 0.06], [880, 0.18]], "tri", 0.2)


## 로고가 맞춰질 때 "또로로로록": 배경음과 같은 E단조 5음 음계를 빠르게 굴러 올라감 (트레일러 인트로의 올라가는 음을 본뜸)
func _logo_roll() -> AudioStreamWAV:
	var scale := [659.3, 784.0, 880.0, 987.8, 1174.7, 1318.5, 1568.0, 1760.0, 1975.5, 2349.3, 2637.0, 3136.0, 3520.0, 3951.1, 4698.6, 5274.0]
	var step := 0.078
	var out := PackedFloat32Array()
	out.resize(int((scale.size() * step + 0.25) * RATE))
	for i in scale.size():
		var f: float = scale[i]
		var start := int(i * step * RATE)
		var n := int(0.2 * RATE)
		var ph := 0.0
		for j in n:
			var k := float(j) / n
			var env := pow(1.0 - k, 3.2) * minf(1.0, j / 12.0)
			ph += f / RATE
			out[start + j] += (_osc("tri", ph) * 0.7 + _osc("square", ph * 2.0) * 0.12 * (1.0 - k)) * 0.16 * env
	return _wav(out)


## 반복용 효과음을 틀거나 끔 (촬영 중 기계 소리, 전화벨). 이미 그 상태면 그대로 둠
func loop(name: String, on: bool, vol_db := 0.0) -> void:
	if on:
		if loops.has(name) or not streams.has(name):
			return
		var pl := AudioStreamPlayer.new()
		pl.bus = "SFX"
		pl.stream = streams[name]
		pl.volume_db = vol_db + float(file_gain.get(name, 0.0))
		add_child(pl)
		pl.play()
		loops[name] = pl
	elif loops.has(name):
		var old: AudioStreamPlayer = loops[name]
		loops.erase(name)
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, 0.12)
		tw.tween_callback(old.queue_free)


func stop_loops() -> void:
	for name in loops.keys():
		loop(name, false)


func play(name: String, pitch := 1.0, vol_db := 0.0) -> void:
	if not streams.has(name):
		return
	for pl in players:
		if not pl.playing:
			pl.stream = streams[name]
			pl.pitch_scale = pitch
			pl.volume_db = vol_db + float(file_gain.get(name, 0.0))
			pl.play()
			return


## 물건을 뗄 때 나는 소리. 모양(shape)·조치(action)에 따라 고름: 사슬은 짤랑, 반지는 띵, 패치는 찌익
## 2026-12-13: 목걸이(사슬·펜던트)와 손목시계는 사용자 제공 효과음, 나머지는 코드로 만든 소리 그대로 (사용자: "니가 만들었던 것도 좋아")
const ITEM_SOUND := {"chain": "m_necklace", "pendant": "m_necklace", "ring": "m_ring", "hoop": "m_ring", "stud": "m_pin",
	"band": "m_band", "watch": "m_watch", "headband": "m_band", "glasses": "m_glasses", "pin": "m_pin", "clip": "m_glasses",
	"lashes": "m_pin", "device": "m_clunk", "phone": "m_clunk"}
const ITEM_SOUND_ID := {"denture": "m_denture", "collar": "m_chain", "ribkey": "m_chain", "ribcoin": "m_ring",
	"beardring": "m_ring", "haircuff": "m_ring", "ribphone": "m_clunk", "cane": "m_clunk", "prosthesis": "m_clunk",
	"colorlens": "m_pin", "shuriken": "m_pin", "kunai": "m_clunk", "tailring": "m_ring",
	"slimecoin": "m_ring", "slimekey": "m_chain", "slimepin": "m_pin",
	"earbud": "m_pin", "pocketkeys": "m_chain"}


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


## 콤보가 이어질 때: 다음 보너스에 가까울수록 높은 음 (step = DB.combo_step)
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


## 118번 슬라임: 질척. 물렁하게 떨어지는 음에 젖은 잡음을 섞음
func _squish() -> AudioStreamWAV:
	var out := PackedFloat32Array()
	var count := int(0.2 * RATE)
	var phase := 0.0
	var y := 0.0
	var hold := 0.0
	for i in count:
		var k := float(i) / count
		phase += lerpf(520.0, 140.0, sqrt(k)) * (1.0 + 0.25 * sin(k * 46.0)) / RATE
		if i % 4 == 0:
			hold = randf_range(-1.0, 1.0)
		y += (hold - y) * 0.18
		out.append((sin(phase * TAU) * 0.6 + y * 0.9) * 0.32 * sin(pow(k, 0.6) * PI))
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
