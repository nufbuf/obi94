extends Node

## SfxService: Централизованная звуковая система FPV-футбола
## Поддерживает 17 WAV-файлов из res://audio/, приоритеты, ducking, лимит 24 голоса и 3D-звуки.

enum Priority {
	BACKGROUND = 0,
	UI = 1,
	NORMAL = 2,
	HIGH = 3,
	CRITICAL = 4
}

const ARENA_LENGTH: float = 100.0
const MAX_ACTIVE_VOICES: int = 24
const MAX_VOICES_PER_KEY: int = 3
const MAX_VOICES_PER_KEY_OVERRIDES := {
	"drone_explosion": 2,
	"door_spawn": 2,
	"door_despawn": 2,
}
const PAUSE_DUCK_DB: float = -10.0

# Таблица калибровки исходных аудиофайлов (в дБ)
# Рассчитана по реальным RMS и пикам каждого файла в res://audio/
const SOUND_CALIBRATION_DB: Dictionary = {
	"ui_hover": -4.0,
	"ui_click": -2.0,
	"ui_confirm": -2.0,
	"ui_error": -6.0,
	"ui_back": -2.0,
	"countdown_tick": -1.0,
	"countdown_go": 1.0,
	"goal_scored": -0.5,
	"match_whistle": 6.5,
	"match_overtime": -0.5,
	"match_victory": 1.5,
	"match_defeat": 0.5,
	"ball_bounce": 1.0,
	"ball_dropped": 0.0,
	"ball_lost": 0.0,
	"ball_steal": 3.5,
	"ball_knockout_pop": 2.0,
	"pass_send": -3.0,
	"pass_receive": 1.5,
	"damage_hit": 0.5,
	"drone_explosion": 1.0,
	"drone_respawn": -1.0,
	"drone_motor_loop": 2.0,
	"drone_arm": -4.0,
	"drone_flyby": 3.5,
	"duel_touch_kill": 4.5,
	"teleport_whoosh": 4.5,
	"door_pass": -1.5,
	"door_spawn": -2.0,
	"door_despawn": 1.0,
	"door_denied": -5.5,
	"freeze_catch": 1.0,
	"freeze_hunter_catch": 2.5,
	"unfreeze_tick": -1.0,
	"unfreeze_complete": 1.0,
}

## Преобразование значения ползунка (0.0..1.0) в децибелы (дБ)
## 0%  = полная тишина (-80 dB)
## 1%  = еле слышно (-34 dB, ровно 1% от базового уровня)
## 50% = эталонная нормальная громкость (0 dB)
## 100% = очень громко (+10 dB усиления)
static func volume_slider_to_db(v: float) -> float:
	v = clampf(v, 0.0, 1.0)
	if v <= 0.001:
		return -80.0
	if v <= 0.50:
		var norm: float = v / 0.50
		return linear_to_db(norm)
	else:
		var extra: float = (v - 0.50) / 0.50
		return extra * 10.0

const SOUND_TITLES: Dictionary = {
	"ui_hover": "Button hover",
	"ui_click": "Button click",
	"drone_explosion": "Drone explosion",
	"goal_scored": "Goal scored",
	"pass_send": "Ball throw / pass",
	"pass_receive": "Ball receive",
	"damage_hit": "Hit / drone damage",
	"ball_bounce": "Ball bounce",
	"ball_dropped": "Ball dropped",
	"ball_lost": "Ball lost",
	"ball_steal": "Ball steal",
	"drone_respawn": "Drone respawn",
	"drone_motor_loop": "Drone motors loop",
	"door_pass": "Gate / frame touch",
	"door_spawn": "Door spawn (close)",
	"door_despawn": "Door despawn (open)",
	"lobby_chat_ping": "Lobby chat ping",
	"match_chat_ping": "Match chat ping",
	"countdown_tick": "Countdown 3–2–1",
	"countdown_go": "Signal \"GO!\"",
	"match_whistle": "Match whistle",
	"match_overtime": "Overtime signal",
	"match_victory": "Match victory",
	"match_defeat": "Match defeat",
	"ball_knockout_pop": "Ball knockout (pop)",
	"duel_touch_kill": "Duel touch / kill",
	"teleport_whoosh": "Teleport / ball reset",
	"drone_arm": "Drone motor arm",
	"drone_flyby": "Drone flyby",
	"door_denied": "Door entry denied",
	"ui_confirm": "Action confirm",
	"ui_error": "UI / network error",
	"ui_back": "Back / cancel / delete",
	"freeze_catch": "Ice catch / freeze",
	"freeze_hunter_catch": "Runner catch (hunter)",
	"unfreeze_tick": "Unfreeze checkpoint tick",
	"unfreeze_complete": "Unfreeze / ice shatter",
}

const SOUND_PRIORITIES := {
	"goal_scored": Priority.CRITICAL,
	"drone_explosion": Priority.CRITICAL,
	"countdown_tick": Priority.CRITICAL,
	"countdown_go": Priority.CRITICAL,
	"match_whistle": Priority.CRITICAL,
	"match_overtime": Priority.CRITICAL,
	"match_victory": Priority.CRITICAL,
	"match_defeat": Priority.CRITICAL,
	"duel_touch_kill": Priority.CRITICAL,
	"freeze_catch": Priority.CRITICAL,
	"freeze_hunter_catch": Priority.CRITICAL,
	"unfreeze_complete": Priority.HIGH,
	"unfreeze_tick": Priority.NORMAL,
	"damage_hit": Priority.HIGH,
	"ball_dropped": Priority.HIGH,
	"ball_steal": Priority.HIGH,
	"ball_lost": Priority.HIGH,
	"ball_knockout_pop": Priority.HIGH,
	"drone_respawn": Priority.HIGH,
	"teleport_whoosh": Priority.HIGH,
	"pass_send": Priority.NORMAL,
	"pass_receive": Priority.NORMAL,
	"ball_bounce": Priority.NORMAL,
	"door_pass": Priority.NORMAL,
	"door_spawn": Priority.NORMAL,
	"door_despawn": Priority.NORMAL,
	"door_denied": Priority.NORMAL,
	"drone_arm": Priority.NORMAL,
	"drone_flyby": Priority.NORMAL,
	"ui_hover": Priority.UI,
	"ui_click": Priority.UI,
	"ui_confirm": Priority.UI,
	"ui_error": Priority.UI,
	"ui_back": Priority.UI,
	"lobby_chat_ping": Priority.UI,
	"match_chat_ping": Priority.UI,
	"drone_motor_loop": Priority.BACKGROUND,
}

# CC0-паки (Kenney, artisticdude, StumpyStrust, rubberduck) + Lumina SFX (Lumina Open Game Audio License 1.0).
const SOUND_FILES := {
	"ui_hover": "res://audio/ui_hover.wav",
	"ui_click": "res://audio/ui_click.wav",
	"ui_confirm": "res://audio/ui_confirm.wav",
	"ui_error": "res://audio/ui_error.ogg",
	"ui_back": "res://audio/ui_back.wav",
	"countdown_tick": "res://audio/countdown_tick.wav",
	"countdown_go": "res://audio/countdown_go.wav",
	"goal_scored": "res://audio/goal_scored.wav",
	"match_whistle": "res://audio/match_whistle.wav",
	"match_overtime": "res://audio/match_overtime.wav",
	"match_victory": "res://audio/match_victory.wav",
	"match_defeat": "res://audio/match_defeat.wav",
	"ball_bounce": "res://audio/ball_bounce.wav",
	"ball_dropped": "res://audio/ball_dropped.wav",
	"ball_lost": "res://audio/ball_lost.wav",
	"ball_steal": "res://audio/ball_steal.wav",
	"ball_knockout_pop": "res://audio/ball_knockout_pop.wav",
	"pass_send": "res://audio/pass_send.wav",
	"pass_receive": "res://audio/pass_receive.wav",
	"damage_hit": "res://audio/damage_hit.wav",
	"drone_explosion": "res://audio/drone_explosion.wav",
	"drone_respawn": "res://audio/drone_respawn.wav",
	"drone_motor_loop": "res://audio/drone_motor_loop.wav",
	"drone_arm": "res://audio/drone_arm.ogg",
	"drone_flyby": "res://audio/drone_flyby.wav",
	"duel_touch_kill": "res://audio/duel_touch_kill.wav",
	"teleport_whoosh": "res://audio/teleport_whoosh.wav",
	"door_pass": "res://audio/door_pass.wav",
	"door_spawn": "res://audio/door_spawn.wav",
	"door_despawn": "res://audio/door_despawn.wav",
	"door_denied": "res://audio/door_denied.ogg",
}

# Вариации сэмплов для часто повторяющихся звуков
const SOUND_VARIATIONS := {
	"ball_bounce": [
		"res://audio/ball_bounce.wav",
		"res://audio/ball_bounce_2.wav",
		"res://audio/ball_bounce_3.wav",
	],
	"damage_hit": [
		"res://audio/damage_hit.wav",
		"res://audio/damage_hit_2.wav",
		"res://audio/damage_hit_3.wav",
	],
	"door_pass": [
		"res://audio/door_pass.wav",
		"res://audio/door_pass_2.wav",
	],
	"pass_send": [
		"res://audio/pass_send.wav",
		"res://audio/pass_send_2.wav",
		"res://audio/pass_send_3.wav",
	],
}

# Минимальные интервалы между повторами одного и того же звука (мс)
const MIN_INTERVALS_MS := {
	"ui_hover": 25,
	"ball_bounce": 60,
	"damage_hit": 100,
	"door_pass": 80,
	"door_denied": 350,
	"drone_arm": 300,
	"drone_flyby": 350,
	"lobby_chat_ping": 120,
	"match_chat_ping": 120,
	"ui_error": 250,
}

# Звуки с рандомизацией pitch (+-4%) и громкости (+-1.5 dB)
const VARIATION_SOUNDS := [
	"ui_hover",
	"ui_click",
	"damage_hit",
	"ball_bounce",
	"pass_send",
	"pass_receive",
	"door_pass",
	"drone_flyby",
]

# Дальности слышимости для 3D звуков (доля от ARENA_LENGTH)
const SOUND_3D_DISTANCES := {
	"drone_explosion": 1.0 * ARENA_LENGTH,      # 100 м
	"duel_touch_kill": 0.65 * ARENA_LENGTH,     # 65 м
	"teleport_whoosh": 0.6 * ARENA_LENGTH,      # 60 м
	"ball_knockout_pop": 0.45 * ARENA_LENGTH,   # 45 м
	"pass_send": 0.35 * ARENA_LENGTH,           # 35 м
	"pass_receive": 0.35 * ARENA_LENGTH,        # 35 м
	"drone_respawn": 0.35 * ARENA_LENGTH,       # 35 м
	"door_spawn": 0.4 * ARENA_LENGTH,           # 40 м
	"door_despawn": 0.4 * ARENA_LENGTH,         # 40 м
	"door_pass": 0.35 * ARENA_LENGTH,           # 35 м
	"door_denied": 0.35 * ARENA_LENGTH,         # 35 м
	"drone_motor_loop": 0.3 * ARENA_LENGTH,     # 30 м
	"drone_flyby": 0.25 * ARENA_LENGTH,         # 25 м
	"ball_bounce": 0.2 * ARENA_LENGTH,          # 20 м
	"freeze_catch": 0.70 * ARENA_LENGTH,        # 70 м
	"freeze_hunter_catch": 0.70 * ARENA_LENGTH, # 70 м
	"unfreeze_tick": 0.30 * ARENA_LENGTH,       # 30 м
	"unfreeze_complete": 0.65 * ARENA_LENGTH,   # 65 м
}

var _streams: Dictionary = {}
var _stream_variants: Dictionary = {}
var _last_variant_idx: Dictionary = {}
var _last_play_time: Dictionary = {}

# Активные голоса
class Voice:
	var player: Node = null # AudioStreamPlayer or AudioStreamPlayer3D
	var key: String = ""
	var priority: int = Priority.NORMAL
	var base_db: float = 0.0
	var is_3d: bool = false
	var is_active: bool = false
	var is_preview: bool = false
	var started_msec: int = 0

var _voices_2d: Array[Voice] = []
var _voices_3d: Array[Voice] = []

# Отдельный плеер для ball_warning (затухание 30 мс)
var _warning_player: AudioStreamPlayer = null
var _warning_fade_tween: Tween = null
var _warning_is_preview: bool = false

# Отдельный плеер для фоновой музыки лобби (шина Music, мимо лимита голосов и дакинга)
const LOBBY_MUSIC_PATH: String = "res://audio/lobby_music.ogg"
var _music_player: AudioStreamPlayer = null
var _music_fade_tween: Tween = null
var _music_should_play: bool = false
var _lobby_music_pos_sec: float = 0.0
var _lobby_music_has_started_once: bool = false
var _music_paused_by_focus: bool = false

# Даккинг: приглушение Обычных и Фоновых звуков на 6 дБ
var _duck_target_db: float = 0.0
var _duck_current_db: float = 0.0
var _critical_active_count: int = 0

# Приглушение звуков арены при открытом меню паузы
var _pause_menu_open: bool = false
var _pause_duck_db: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_all_streams()
	_init_voice_pools()
	if is_inside_tree():
		var tree = get_tree()
		if tree:
			tree.node_added.connect(_on_node_added)
			call_deferred("_connect_tree_buttons")

func _connect_tree_buttons() -> void:
	if not is_inside_tree():
		return
	var tree = get_tree()
	if tree and tree.root:
		connect_ui_buttons(tree.root)

func _load_all_streams() -> void:
	var gl: Node = get_node_or_null("/root/GameLog")
	for key in SOUND_FILES:
		var path = SOUND_FILES[key]
		if ResourceLoader.exists(path):
			var res = load(path)
			if res is AudioStream:
				if key == "drone_motor_loop" and res is AudioStreamWAV:
					res.loop_mode = AudioStreamWAV.LOOP_FORWARD
					res.loop_begin = 0
					var sr = res.mix_rate if res.mix_rate > 0 else 44100
					res.loop_end = int(round(res.get_length() * sr))
				_streams[key] = res
			elif gl:
				gl.warn(&"AUDIO_UI", "sfx_load_invalid_type", {"key": key, "path": path})
		elif gl:
			gl.warn(&"AUDIO_UI", "sfx_file_missing", {"key": key, "path": path})
	for key in SOUND_VARIATIONS:
		var variants: Array[AudioStream] = []
		for v_path in SOUND_VARIATIONS[key]:
			if ResourceLoader.exists(v_path):
				var v_res = load(v_path)
				if v_res is AudioStream:
					variants.append(v_res as AudioStream)
				elif gl:
					gl.warn(&"AUDIO_UI", "sfx_variant_invalid_type", {"key": key, "path": v_path})
			elif gl:
				gl.warn(&"AUDIO_UI", "sfx_variant_missing", {"key": key, "path": v_path})
		if not variants.is_empty():
			_stream_variants[key] = variants
	var ping_stream := _build_chat_ping_stream()
	if not _streams.has("lobby_chat_ping"):
		_streams["lobby_chat_ping"] = ping_stream
	if not _streams.has("match_chat_ping"):
		_streams["match_chat_ping"] = ping_stream
	if not _streams.has("freeze_catch"):
		_streams["freeze_catch"] = _build_freeze_catch_stream()
	if not _streams.has("freeze_hunter_catch"):
		_streams["freeze_hunter_catch"] = _build_freeze_hunter_catch_stream()
	if not _streams.has("unfreeze_tick"):
		_streams["unfreeze_tick"] = _build_unfreeze_tick_stream()
	if not _streams.has("unfreeze_complete"):
		_streams["unfreeze_complete"] = _build_unfreeze_complete_stream()
	if gl:
		gl.info(&"AUDIO_UI", "sfx_streams_loaded", {"streams": _streams.size(), "variations": _stream_variants.size()})

func _pick_stream(key: String) -> AudioStream:
	if _stream_variants.has(key):
		var variants: Array = _stream_variants[key]
		if variants.size() == 1:
			return variants[0] as AudioStream
		if variants.size() > 1:
			var last_idx: int = int(_last_variant_idx.get(key, -1))
			var idx: int = randi() % variants.size()
			if idx == last_idx:
				idx = (idx + 1 + (randi() % (variants.size() - 1))) % variants.size()
			_last_variant_idx[key] = idx
			return variants[idx] as AudioStream
	return _streams.get(key, null) as AudioStream

func _build_chat_ping_stream() -> AudioStreamWAV:
	var sample_rate: int = 44100
	var duration_sec: float = 0.14
	var total_samples: int = int(round(duration_sec * float(sample_rate)))
	var data := PackedByteArray()
	data.resize(total_samples * 2)
	for i in range(total_samples):
		var t: float = float(i) / float(sample_rate)
		var sample_val: float = 0.0
		if t < 0.065:
			var env1: float = minf(t / 0.004, 1.0) * exp(-t * 38.0)
			sample_val += sin(TAU * 880.0 * t) * env1 * 0.28
		if t >= 0.040:
			var t2: float = t - 0.040
			var env2: float = minf(t2 / 0.004, 1.0) * exp(-t2 * 32.0)
			sample_val += sin(TAU * 1174.66 * t2) * env2 * 0.32
		# Плавный спад в самом конце, чтобы избежать щелчка
		if t > duration_sec - 0.015:
			sample_val *= maxf(0.0, (duration_sec - t) / 0.015)
		var pcm: int = clampi(int(round(sample_val * 32767.0)), -32767, 32767)
		data.encode_s16(i * 2, pcm)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream


func _build_freeze_catch_stream() -> AudioStreamWAV:
	# Ледяное дыхание (отфильтрованный шумовой выдох) + 3 кристаллических хруста льда
	var sample_rate: int = 44100
	var duration_sec: float = 0.48
	var total_samples: int = int(round(duration_sec * float(sample_rate)))
	var data := PackedByteArray()
	data.resize(total_samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 46101
	var lp_noise: float = 0.0
	for i in range(total_samples):
		var t: float = float(i) / float(sample_rate)
		var raw_n: float = rng.randf_range(-1.0, 1.0)
		lp_noise = lerpf(lp_noise, raw_n, clampf(0.18 - t * 0.25, 0.03, 0.18))
		var breath_env: float = minf(t / 0.03, 1.0) * exp(-t * 5.2)
		var val: float = lp_noise * breath_env * 0.42
		# Кристаллические щелчки замерзания
		for crack_t in [0.015, 0.075, 0.145]:
			if t >= crack_t:
				var dt_c: float = t - crack_t
				var c_env: float = minf(dt_c / 0.002, 1.0) * exp(-dt_c * 34.0)
				var f1: float = 1950.0 + crack_t * 6000.0
				val += (sin(TAU * f1 * dt_c) * 0.65 + sin(TAU * (f1 * 1.47) * dt_c) * 0.35) * c_env * 0.34
		if t > duration_sec - 0.025:
			val *= maxf(0.0, (duration_sec - t) / 0.025)
		data.encode_s16(i * 2, clampi(int(round(val * 32767.0)), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream


func _build_freeze_hunter_catch_stream() -> AudioStreamWAV:
	# Сочный импакт поимки для охотника: плотный удар + каскад ледяного хруста + восходящий кристальный аккорд
	var sample_rate: int = 44100
	var duration_sec: float = 0.42
	var total_samples: int = int(round(duration_sec * float(sample_rate)))
	var data := PackedByteArray()
	data.resize(total_samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 49107
	var lp_noise: float = 0.0
	for i in range(total_samples):
		var t: float = float(i) / float(sample_rate)
		var raw_n: float = rng.randf_range(-1.0, 1.0)
		lp_noise = lerpf(lp_noise, raw_n, 0.24)
		var punch_freq: float = lerpf(210.0, 72.0, clampf(t / 0.10, 0.0, 1.0))
		var punch_env: float = minf(t / 0.003, 1.0) * exp(-t * 18.0)
		var val: float = sin(TAU * punch_freq * t) * punch_env * 0.48
		var frost_env: float = minf(t / 0.015, 1.0) * exp(-t * 8.5)
		val += lp_noise * frost_env * 0.30
		for crack_t in [0.008, 0.045, 0.090]:
			if t >= crack_t:
				var dt_c: float = t - crack_t
				var c_env: float = minf(dt_c / 0.002, 1.0) * exp(-dt_c * 32.0)
				var cf: float = 2150.0 + crack_t * 7000.0
				val += (sin(TAU * cf * dt_c) * 0.65 + sin(TAU * (cf * 1.42) * dt_c) * 0.35) * c_env * 0.28
		if t >= 0.05:
			var dt_ch: float = t - 0.05
			var ch_env: float = minf(dt_ch / 0.014, 1.0) * exp(-dt_ch * 7.2)
			var chime: float = sin(TAU * 880.0 * dt_ch) * 0.40 + sin(TAU * 1318.5 * dt_ch) * 0.35 + sin(TAU * 1760.0 * dt_ch) * 0.25
			val += chime * ch_env * 0.32
		if t > duration_sec - 0.025:
			val *= maxf(0.0, (duration_sec - t) / 0.025)
		data.encode_s16(i * 2, clampi(int(round(val * 32767.0)), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream


func _build_unfreeze_tick_stream() -> AudioStreamWAV:
	# Кристальный колокольчик чекпоинта разморозки
	var sample_rate: int = 44100
	var duration_sec: float = 0.14
	var total_samples: int = int(round(duration_sec * float(sample_rate)))
	var data := PackedByteArray()
	data.resize(total_samples * 2)
	for i in range(total_samples):
		var t: float = float(i) / float(sample_rate)
		var env: float = minf(t / 0.004, 1.0) * exp(-t * 24.0)
		var val: float = (sin(TAU * 1320.0 * t) * 0.55 + sin(TAU * 1980.0 * t) * 0.30) * env * 0.36
		if t > duration_sec - 0.015:
			val *= maxf(0.0, (duration_sec - t) / 0.015)
		data.encode_s16(i * 2, clampi(int(round(val * 32767.0)), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream


func _build_unfreeze_complete_stream() -> AudioStreamWAV:
	# Раскол льда + восходящий гармонический аккорд освобождения
	var sample_rate: int = 44100
	var duration_sec: float = 0.38
	var total_samples: int = int(round(duration_sec * float(sample_rate)))
	var data := PackedByteArray()
	data.resize(total_samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 46102
	for i in range(total_samples):
		var t: float = float(i) / float(sample_rate)
		var shatter: float = rng.randf_range(-1.0, 1.0) * minf(t / 0.003, 1.0) * exp(-t * 28.0) * 0.30
		var env1: float = minf(t / 0.006, 1.0) * exp(-t * 9.5)
		var tone: float = sin(TAU * 784.0 * t) * env1 * 0.25
		if t >= 0.055:
			var t2: float = t - 0.055
			var env2: float = minf(t2 / 0.006, 1.0) * exp(-t2 * 8.0)
			tone += (sin(TAU * 1174.66 * t2) * 0.65 + sin(TAU * 1567.98 * t2) * 0.35) * env2 * 0.32
		var val: float = shatter + tone
		if t > duration_sec - 0.025:
			val *= maxf(0.0, (duration_sec - t) / 0.025)
		data.encode_s16(i * 2, clampi(int(round(val * 32767.0)), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream

func _ensure_bus_under_master(bus_name: StringName) -> void:
	if AudioServer.get_bus_index(bus_name) < 0:
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, &"Master")

func _get_bus_for_key(key: String, prio: int) -> StringName:
	var target: StringName = &"SFX"
	if prio == Priority.UI or key.begins_with("ui_") or key == "lobby_chat_ping" or key == "match_found" or key == "editor_place":
		target = &"UI"
	elif key == "drone_motor_loop" or key == "drone_arm" or key == "drone_flyby":
		target = &"Motors"
	return target if AudioServer.get_bus_index(target) != -1 else &"Master"

func _init_voice_pools() -> void:
	for b_name in [&"UI", &"SFX", &"Motors", &"Music"]:
		_ensure_bus_under_master(b_name)

	var bus_name: StringName = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"

	var m_idx = AudioServer.get_bus_index("Master")
	if m_idx >= 0:
		var has_lim = false
		for e in AudioServer.get_bus_effect_count(m_idx):
			if AudioServer.get_bus_effect(m_idx, e) is AudioEffectLimiter:
				has_lim = true
				break
		if not has_lim:
			var lim = AudioEffectLimiter.new()
			lim.ceiling_db = -0.5
			lim.threshold_db = 0.0
			AudioServer.add_bus_effect(m_idx, lim)

	# 2D голоса (до 16 плееров)
	for i in range(16):
		var p = AudioStreamPlayer.new()
		p.name = "SfxVoice2D_%d" % i
		p.bus = bus_name
		add_child(p)
		var v = Voice.new()
		v.player = p
		v.is_3d = false
		p.finished.connect(func(): v.is_active = false)
		_voices_2d.append(v)

	# 3D голоса (до 12 плееров)
	for i in range(12):
		var p3 = AudioStreamPlayer3D.new()
		p3.name = "SfxVoice3D_%d" % i
		p3.bus = bus_name
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		var v = Voice.new()
		v.player = p3
		v.is_3d = true
		p3.finished.connect(func(): v.is_active = false)
		_voices_3d.append(v)

	# Плеер для ball_warning
	_warning_player = AudioStreamPlayer.new()
	_warning_player.name = "BallWarningPlayer"
	_warning_player.bus = _get_bus_for_key("ball_warning", Priority.CRITICAL)
	add_child(_warning_player)
	if _streams.has("ball_warning"):
		_warning_player.stream = _streams["ball_warning"]

	# Плеер для музыки лобби
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "LobbyMusicPlayer"
	_music_player.bus = &"Music" if AudioServer.get_bus_index(&"Music") != -1 else &"Master"
	add_child(_music_player)
	if not LOBBY_MUSIC_PATH.is_empty() and ResourceLoader.exists(LOBBY_MUSIC_PATH):
		var music_res := load(LOBBY_MUSIC_PATH)
		if music_res is AudioStream:
			if music_res is AudioStreamOggVorbis:
				(music_res as AudioStreamOggVorbis).loop = true
			_music_player.stream = music_res
		else:
			var gl_m: Node = get_node_or_null("/root/GameLog")
			if gl_m:
				gl_m.warn(&"AUDIO_UI", "sfx_lobby_music_invalid", {"path": LOBBY_MUSIC_PATH})
	elif not LOBBY_MUSIC_PATH.is_empty():
		var gl_m2: Node = get_node_or_null("/root/GameLog")
		if gl_m2:
			gl_m2.warn(&"AUDIO_UI", "sfx_lobby_music_missing", {"path": LOBBY_MUSIC_PATH})

func set_pause_menu_open(is_open: bool) -> void:
	_pause_menu_open = is_open

func get_pause_duck_db() -> float:
	return _pause_duck_db

func _process(delta: float) -> void:
	# Проверяем, играют ли сейчас звуки критического уровня, требующие ducking
	var has_ducking = false
	for v in _voices_2d:
		if v.is_active and not v.is_preview and (v.key == "goal_scored" or v.key == "drone_explosion"):
			has_ducking = true
			break
	if not has_ducking:
		var vp := get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp else null
		if cam != null:
			var cam_pos: Vector3 = cam.global_position
			for v in _voices_3d:
				if v.is_active and v.key == "drone_explosion":
					var p3_exp := v.player as AudioStreamPlayer3D
					if p3_exp and p3_exp.global_position.distance_squared_to(cam_pos) <= 625.0:
						has_ducking = true
						break

	# Плавный переход приглушения: 50 мс на вход (атака), 200 мс на выход (релиз)
	_duck_target_db = -6.0 if has_ducking else 0.0
	var speed = (6.0 / 0.050) if has_ducking else (6.0 / 0.200)
	_duck_current_db = move_toward(_duck_current_db, _duck_target_db, speed * delta)

	# Плавное приглушение арены при открытом PauseMenu
	var pause_target: float = PAUSE_DUCK_DB if _pause_menu_open else 0.0
	if not is_equal_approx(_pause_duck_db, pause_target):
		var pause_speed: float = absf(PAUSE_DUCK_DB) / 0.12
		_pause_duck_db = move_toward(_pause_duck_db, pause_target, pause_speed * delta)
		var ss = get_node_or_null("/root/SettingsService")
		if ss and ss.has_method("apply_drone_bus_volumes"):
			ss.apply_drone_bus_volumes()

	# Применяем ducking и приглушение паузы к активным голосам
	for v in _voices_2d:
		if v.is_active:
			var p = v.player as AudioStreamPlayer
			var d_db: float = _duck_current_db if ((v.priority == Priority.NORMAL or v.priority == Priority.BACKGROUND) and not v.is_preview) else 0.0
			var p_db: float = _pause_duck_db if (v.priority != Priority.UI and not v.is_preview) else 0.0
			p.volume_db = v.base_db + d_db + p_db

	for v in _voices_3d:
		if v.is_active:
			var p3 = v.player as AudioStreamPlayer3D
			var d_db: float = _duck_current_db if (v.priority == Priority.NORMAL or v.priority == Priority.BACKGROUND) else 0.0
			var p_db: float = _pause_duck_db if not v.is_preview else 0.0
			p3.volume_db = v.base_db + d_db + p_db

	if _warning_player and _warning_player.playing and (_warning_fade_tween == null or not _warning_fade_tween.is_valid()):
		var raw_w: float = _get_sound_volume("ball_warning")
		if raw_w > 0.001:
			var w_db: float = volume_slider_to_db(raw_w) + float(SOUND_CALIBRATION_DB.get("ball_warning", 1.5))
			var p_db_w: float = _pause_duck_db if not _warning_is_preview else 0.0
			_warning_player.volume_db = w_db + p_db_w

func _get_total_active_voices() -> int:
	var c = 0
	for v in _voices_2d:
		if v.is_active: c += 1
	for v in _voices_3d:
		if v.is_active: c += 1
	return c

## Воспроизведение 2D звука
func play_sfx_2d(key: String, volume_offset_db: float = 0.0, is_preview: bool = false, pitch_override: float = -1.0) -> AudioStreamPlayer:
	if not _streams.has(key) and not _stream_variants.has(key):
		return null

	var now = Time.get_ticks_msec()
	if not is_preview and MIN_INTERVALS_MS.has(key):
		var last = _last_play_time.get(key, 0)
		if now - last < MIN_INTERVALS_MS[key]:
			return null
	if not is_preview:
		_last_play_time[key] = now

	# Итоговая громкость: откалиброванная база + кривая ползунка (0-100%)
	var raw_val = _get_sound_volume(key)
	if raw_val <= 0.001:
		return null
	var slider_db = volume_slider_to_db(raw_val)
	if slider_db <= -70.0:
		return null
	var calib_db = float(SOUND_CALIBRATION_DB.get(key, 0.0))
	var final_db = slider_db + calib_db + volume_offset_db

	# Вариации частых звуков
	var pitch = 1.0
	if pitch_override > 0.0:
		pitch = pitch_override
	elif VARIATION_SOUNDS.has(key):
		pitch = randf_range(0.96, 1.04) # +-4%
		final_db += randf_range(-1.5, 1.5)

	var prio = SOUND_PRIORITIES.get(key, Priority.NORMAL)

	# Выбираем свободный плеер или вытесняем тихий с низким приоритетом
	var voice = _obtain_voice_2d(prio, key)
	if voice == null:
		return null

	voice.key = key
	voice.priority = prio
	voice.base_db = final_db
	voice.is_preview = is_preview
	voice.started_msec = now
	voice.is_active = true

	var p = voice.player as AudioStreamPlayer
	p.stop()
	p.bus = _get_bus_for_key(key, prio)
	p.stream = _pick_stream(key)
	p.pitch_scale = pitch
	var d_db: float = _duck_current_db if ((prio == Priority.NORMAL or prio == Priority.BACKGROUND) and not is_preview) else 0.0
	var p_db: float = _pause_duck_db if (prio != Priority.UI and not is_preview) else 0.0
	p.volume_db = final_db + d_db + p_db
	p.play()
	return p

## Воспроизведение 3D звука с дальностью от ARENA_LENGTH
func play_sfx_3d(key: String, global_pos: Vector3, volume_offset_db: float = 0.0) -> AudioStreamPlayer3D:
	if not _streams.has(key) and not _stream_variants.has(key):
		return null

	var now = Time.get_ticks_msec()
	if MIN_INTERVALS_MS.has(key):
		var last = _last_play_time.get(key, 0)
		if now - last < MIN_INTERVALS_MS[key]:
			return null
	_last_play_time[key] = now

	var raw_val = _get_sound_volume(key)
	if raw_val <= 0.001:
		return null
	var slider_db = volume_slider_to_db(raw_val)
	if slider_db <= -70.0:
		return null
	var calib_db = float(SOUND_CALIBRATION_DB.get(key, 0.0))
	var final_db = slider_db + calib_db + volume_offset_db

	var pitch = 1.0
	if VARIATION_SOUNDS.has(key):
		pitch = randf_range(0.96, 1.04)
		final_db += randf_range(-1.5, 1.5)

	var prio = SOUND_PRIORITIES.get(key, Priority.NORMAL)
	var max_dist = SOUND_3D_DISTANCES.get(key, 0.35 * ARENA_LENGTH)

	var voice = _obtain_voice_3d(prio, key)
	if voice == null:
		return null

	voice.key = key
	voice.priority = prio
	voice.base_db = final_db
	voice.is_preview = false
	voice.started_msec = now
	voice.is_active = true

	var p3 = voice.player as AudioStreamPlayer3D
	p3.stop()
	p3.bus = _get_bus_for_key(key, prio)
	p3.stream = _pick_stream(key)
	p3.global_position = global_pos
	p3.max_distance = max_dist
	p3.unit_size = maxf(4.0, max_dist * 0.25)
	p3.pitch_scale = pitch
	var d_db: float = _duck_current_db if (prio == Priority.NORMAL or prio == Priority.BACKGROUND) else 0.0
	p3.volume_db = final_db + d_db + _pause_duck_db
	p3.play()
	return p3

func _obtain_voice_2d(requested_prio: int, key: String = "") -> Voice:
	return _obtain_voice(_voices_2d, _voices_3d, requested_prio, key)

func _obtain_voice_3d(requested_prio: int, key: String = "") -> Voice:
	return _obtain_voice(_voices_3d, _voices_2d, requested_prio, key)

func _obtain_voice(pool: Array[Voice], other_pool: Array[Voice], requested_prio: int, key: String) -> Voice:
	if not key.is_empty():
		var same_count: int = 0
		var oldest_in_pool: Voice = null
		var oldest_in_other: Voice = null
		for v in pool:
			if v.is_active and v.key == key:
				same_count += 1
				if oldest_in_pool == null or v.started_msec < oldest_in_pool.started_msec or (v.started_msec == oldest_in_pool.started_msec and v.base_db < oldest_in_pool.base_db):
					oldest_in_pool = v
		for v in other_pool:
			if v.is_active and v.key == key:
				same_count += 1
				if oldest_in_other == null or v.started_msec < oldest_in_other.started_msec or (v.started_msec == oldest_in_other.started_msec and v.base_db < oldest_in_other.base_db):
					oldest_in_other = v
		var max_per_key: int = int(MAX_VOICES_PER_KEY_OVERRIDES.get(key, MAX_VOICES_PER_KEY))
		if same_count >= max_per_key:
			if oldest_in_pool != null:
				oldest_in_pool.player.stop()
				oldest_in_pool.is_active = false
				return oldest_in_pool
			if oldest_in_other != null:
				oldest_in_other.player.stop()
				oldest_in_other.is_active = false

	if _get_total_active_voices() >= MAX_ACTIVE_VOICES:
		var lowest: Voice = null
		for v in pool:
			if v.is_active and v.priority < requested_prio:
				if lowest == null or v.priority < lowest.priority or (v.priority == lowest.priority and v.base_db < lowest.base_db):
					lowest = v
		if lowest != null:
			lowest.player.stop()
			lowest.is_active = false
			return lowest
		var lowest_other: Voice = null
		for v in other_pool:
			if v.is_active and v.priority < requested_prio:
				if lowest_other == null or v.priority < lowest_other.priority or (v.priority == lowest_other.priority and v.base_db < lowest_other.base_db):
					lowest_other = v
		if lowest_other == null:
			return null
		lowest_other.player.stop()
		lowest_other.is_active = false

	for v in pool:
		if not v.is_active:
			return v

	var cand: Voice = null
	for v in pool:
		if v.priority < requested_prio:
			if cand == null or v.priority < cand.priority or (v.priority == cand.priority and v.base_db < cand.base_db):
				cand = v
	if cand != null:
		cand.player.stop()
		cand.is_active = false
		return cand
	return null

func _get_sound_volume(key: String) -> float:
	var ss = get_node_or_null("/root/SettingsService")
	if ss != null:
		if ss.has_method("get_volume"):
			return ss.get_volume(key)
	return 1.0

# ==============================================================================
# СПЕЦИФИЧНЫЕ МЕТОДЫ ОЗВУЧИВАНИЯ (согласно ТЗ FPV-футбола)
# ==============================================================================

## 1. Наведение курсора на кнопку (UI)
func play_ui_hover() -> void:
	play_sfx_2d("ui_hover")

## 2. Нажатие любой кнопки (UI)
func play_ui_click() -> void:
	play_sfx_2d("ui_click")

## 3. Взрыв дрона (3D, слышат все)
func play_drone_explosion(pos: Vector3 = Vector3.ZERO, is_local_player: bool = false) -> void:
	if is_local_player:
		play_sfx_2d("drone_explosion")
	else:
		play_sfx_3d("drone_explosion", pos)

## 4. Засчитанный гол (2D, слышат все игроки)
func play_goal_scored() -> void:
	play_sfx_2d("goal_scored")

## 5. Бросок мяча (3D)
func play_pass_send(pos: Vector3, is_local: bool = false) -> void:
	if is_local:
		play_sfx_2d("pass_send")
	else:
		play_sfx_3d("pass_send", pos)

## 6. Мяч подобран с воздуха (3D)
func play_pass_receive(pos: Vector3, is_local: bool = false) -> void:
	if is_local:
		play_sfx_2d("pass_receive")
	else:
		play_sfx_3d("pass_receive", pos)

## 7. Дрон получил урон от столкновения или мягкое касание (2D, только себе)
func play_damage_hit(impact_speed: float = -1.0) -> void:
	if impact_speed < 0.0:
		play_sfx_2d("damage_hit")
		return
	var offset_db: float = 0.0
	if impact_speed < 4.0:
		var t_soft: float = clampf((impact_speed - 1.2) / 2.8, 0.0, 1.0)
		offset_db = lerpf(-9.0, -4.0, t_soft)
	else:
		var t_hard: float = clampf((impact_speed - 4.0) / 21.0, 0.0, 1.0)
		offset_db = lerpf(-3.0, 2.0, t_hard)
	play_sfx_2d("damage_hit", offset_db)

## 8. Предупреждение о скором выпадении мяча (BALL_WARNING_TIME, не приглушается)
func play_ball_warning(is_preview: bool = false) -> void:
	if not _warning_player or not _streams.has("ball_warning"):
		return
	if _warning_fade_tween:
		_warning_fade_tween.kill()
		_warning_fade_tween = null
	var raw_val = _get_sound_volume("ball_warning")
	if raw_val <= 0.001:
		return
	var slider_db = volume_slider_to_db(raw_val)
	if slider_db <= -70.0:
		return
	var calib_db = float(SOUND_CALIBRATION_DB.get("ball_warning", 1.5))
	_warning_is_preview = is_preview
	_warning_player.bus = _get_bus_for_key("ball_warning", Priority.CRITICAL)
	var p_db: float = _pause_duck_db if not is_preview else 0.0
	_warning_player.volume_db = slider_db + calib_db + p_db
	_warning_player.play()

## Прекращение ball_warning с плавным затуханием 30 мс
func stop_ball_warning() -> void:
	if not _warning_player or not _warning_player.playing:
		return
	if _warning_fade_tween:
		_warning_fade_tween.kill()
	_warning_fade_tween = create_tween()
	_warning_fade_tween.tween_property(_warning_player, "volume_db", -80.0, 0.030)
	_warning_fade_tween.tween_callback(func(): _warning_player.stop())

## 9. Мяч столкнулся с препятствием (громкость зависит от скорости)
func play_ball_bounce(pos: Vector3, speed: float = 10.0) -> void:
	var sp_ratio = clampf(speed / 30.0, 0.2, 1.2)
	var vol_offset = linear_to_db(sp_ratio)
	play_sfx_3d("ball_bounce", pos, vol_offset)

## 10. Мяч выпал по таймеру удержания (2D у носителя)
func play_ball_dropped() -> void:
	stop_ball_warning()
	play_sfx_2d("ball_dropped")

## 11. У тебя отобрали мяч (2D у потерявшего)
func play_ball_lost() -> void:
	stop_ball_warning()
	play_sfx_2d("ball_lost")

## 12. Ты отобрал мяч у соперника (2D у отобравшего)
func play_ball_steal() -> void:
	stop_ball_warning()
	play_sfx_2d("ball_steal")

## 13. Возрождение дрона
func play_drone_respawn(pos: Vector3, is_local: bool) -> void:
	if is_local:
		play_sfx_2d("drone_respawn")
	else:
		play_sfx_3d("drone_respawn", pos)

## Тест звука в настройках
func preview(key: String) -> void:
	if key == "ball_warning":
		play_ball_warning(true)
	else:
		play_sfx_2d(key, 0.0, true)

## Автоматическое подключение звуков ко всем кнопкам и вкладкам
func connect_ui_buttons(root_node: Node) -> void:
	if root_node == null:
		return
	if root_node is Slider:
		(root_node as Slider).scrollable = false
	if root_node is BaseButton:
		_hook_button(root_node as BaseButton)
	elif root_node is TabContainer or root_node is TabBar:
		_hook_tab(root_node)
	for child in root_node.get_children():
		connect_ui_buttons(child)

func _on_node_added(node: Node) -> void:
	if node is Slider:
		(node as Slider).scrollable = false
	if node is BaseButton:
		_hook_button(node as BaseButton)
	elif node is TabContainer or node is TabBar:
		_hook_tab(node)

func _hook_button(btn: BaseButton) -> void:
	var hover_cb := _on_button_hovered.bind(btn)
	if not btn.mouse_entered.is_connected(hover_cb):
		btn.mouse_entered.connect(hover_cb)
	var focus_cb := _on_button_focused.bind(btn)
	if not btn.focus_entered.is_connected(focus_cb):
		btn.focus_entered.connect(focus_cb)
	var callable = _on_button_pressed.bind(btn)
	if not btn.pressed.is_connected(callable):
		btn.pressed.connect(callable)

func _on_button_hovered(btn: BaseButton) -> void:
	if btn and btn.disabled:
		return
	play_ui_hover()

func _on_button_focused(btn: BaseButton) -> void:
	if btn == null or btn.disabled or btn.is_hovered() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	play_ui_hover()

func _on_button_pressed(btn: BaseButton) -> void:
	if btn and btn.get_meta("no_ui_click", false):
		return
	if btn and btn.get_meta("use_ui_back", false):
		play_ui_back()
		return
	if btn and btn.get_meta("use_ui_confirm", false):
		play_ui_confirm()
		return
	play_ui_click()

func _hook_tab(node: Node) -> void:
	if node is TabContainer:
		var tc = node as TabContainer
		if not tc.tab_hovered.is_connected(_on_tab_hovered):
			tc.tab_hovered.connect(_on_tab_hovered)
		if not tc.tab_clicked.is_connected(_on_tab_clicked):
			tc.tab_clicked.connect(_on_tab_clicked)
	elif node is TabBar:
		var tb = node as TabBar
		if not tb.tab_hovered.is_connected(_on_tab_hovered):
			tb.tab_hovered.connect(_on_tab_hovered)
		if not tb.tab_clicked.is_connected(_on_tab_clicked):
			tb.tab_clicked.connect(_on_tab_clicked)

func _on_tab_hovered(_tab_idx: int) -> void:
	play_ui_hover()

func _on_tab_clicked(_tab_idx: int) -> void:
	play_ui_click()

## Остановка воспроизведения звука по ключу (например, зацикленных пропеллеров)
func stop_sound_key(key: String) -> void:
	if key == "ball_warning":
		stop_ball_warning()
		return
	for v in _voices_2d:
		if v.is_active and v.key == key:
			v.player.stop()
			v.is_active = false
	for v in _voices_3d:
		if v.is_active and v.key == key:
			v.player.stop()
			v.is_active = false

## Остановка всех проигрываемых звуков
func stop_all_sfx() -> void:
	stop_ball_warning()
	for v in _voices_2d:
		if v.is_active:
			v.player.stop()
			v.is_active = false
	for v in _voices_3d:
		if v.is_active:
			v.player.stop()
			v.is_active = false

## Динамическое обновление громкости активного голоса на лету при движении ползунка
func update_active_voice_volume(key: String) -> void:
	var raw_val = _get_sound_volume(key)
	var slider_db = volume_slider_to_db(raw_val)
	var calib_db = float(SOUND_CALIBRATION_DB.get(key, 0.0))
	var new_base_db = slider_db + calib_db
	if key == "ball_warning" and _warning_player and _warning_player.playing:
		var p_db_w: float = _pause_duck_db if not _warning_is_preview else 0.0
		_warning_player.volume_db = new_base_db + p_db_w
	for v in _voices_2d:
		if v.is_active and v.key == key:
			v.base_db = new_base_db
			var d_db: float = _duck_current_db if ((v.priority == Priority.NORMAL or v.priority == Priority.BACKGROUND) and not v.is_preview) else 0.0
			var p_db: float = _pause_duck_db if (v.priority != Priority.UI and not v.is_preview) else 0.0
			(v.player as AudioStreamPlayer).volume_db = new_base_db + d_db + p_db
	for v in _voices_3d:
		if v.is_active and v.key == key:
			v.base_db = new_base_db
			var d_db: float = _duck_current_db if (v.priority == Priority.NORMAL or v.priority == Priority.BACKGROUND) else 0.0
			var p_db: float = _pause_duck_db if not v.is_preview else 0.0
			(v.player as AudioStreamPlayer3D).volume_db = new_base_db + d_db + p_db

# ==============================================================================
# АЛИАСЫ ДЛЯ СТАРОГО КОДА (обратная совместимость)
# ==============================================================================
func play_ball_pickup() -> void:
	play_pass_receive(Vector3.ZERO, true)

func play_ball_throw() -> void:
	play_pass_send(Vector3.ZERO, true)

func play_goal() -> void:
	play_goal_scored()

func play_goal_horn() -> void:
	play_goal_scored()

func play_warn() -> void:
	play_ball_warning()

func play_damage(impact_speed: float = -1.0) -> void:
	play_damage_hit(impact_speed)

func play_death() -> void:
	play_drone_explosion(Vector3.ZERO, true)

func play_respawn() -> void:
	play_drone_respawn(Vector3.ZERO, true)

func play_pass_open() -> void:
	pass

func play_countdown_tick(pitch_scale: float = 1.0) -> void:
	play_sfx_2d("countdown_tick", 0.0, false, pitch_scale)

func play_countdown_go() -> void:
	play_sfx_2d("countdown_go")

func play_match_start() -> void:
	play_sfx_2d("match_whistle")

func play_match_end(outcome: int = 0) -> void:
	if outcome > 0:
		play_sfx_2d("match_victory")
	elif outcome < 0:
		play_sfx_2d("match_defeat")
	else:
		play_sfx_2d("match_whistle")

func play_match_overtime() -> void:
	play_sfx_2d("match_overtime")

func play_teleport_whoosh(pos: Vector3 = Vector3.ZERO, is_local: bool = true) -> void:
	if is_local:
		play_sfx_2d("teleport_whoosh")
	else:
		play_sfx_3d("teleport_whoosh", pos)

func play_drone_arm() -> void:
	play_sfx_2d("drone_arm")

func play_drone_flyby(pos: Vector3, speed: float = 20.0) -> void:
	var sp_ratio: float = clampf(speed / 28.0, 0.45, 1.15)
	play_sfx_3d("drone_flyby", pos, linear_to_db(sp_ratio))

func play_low_hp_beep(_volume_offset_db: float = 0.0) -> void:
	pass

func play_door_denied(pos: Vector3 = Vector3.ZERO, is_local: bool = true) -> void:
	if is_local:
		play_sfx_2d("door_denied")
	else:
		play_sfx_3d("door_denied", pos)

func play_match_found() -> void:
	pass

func play_ui_confirm(pitch_scale: float = 1.0) -> void:
	play_sfx_2d("ui_confirm", 0.0, false, pitch_scale)

func play_ui_error() -> void:
	play_sfx_2d("ui_error")

func play_ui_back() -> void:
	play_sfx_2d("ui_back")

func play_editor_place(_pitch_scale: float = 1.0) -> void:
	pass

func play_lobby_chat_ping() -> void:
	play_sfx_2d("lobby_chat_ping")

func play_door_pass(pos_or_vol: Variant = null, vol_db: float = 0.0) -> Node:
	if pos_or_vol is Vector3:
		return play_sfx_3d("door_pass", pos_or_vol as Vector3, vol_db)
	var offset: float = float(pos_or_vol) if (pos_or_vol is float or pos_or_vol is int) else vol_db
	return play_sfx_2d("door_pass", offset)

func play_door_touch(pos_or_vol: Variant = null, vol_db: float = 0.0) -> Node:
	return play_door_pass(pos_or_vol, vol_db)

func play_door_spawn(pos_or_vol: Variant = null, vol_db: float = 0.0) -> Node:
	if pos_or_vol is Vector3:
		return play_sfx_3d("door_spawn", pos_or_vol as Vector3, vol_db)
	var offset: float = float(pos_or_vol) if (pos_or_vol is float or pos_or_vol is int) else vol_db
	return play_sfx_2d("door_spawn", offset)

func play_door_despawn(pos_or_vol: Variant = null, vol_db: float = 0.0) -> Node:
	if pos_or_vol is Vector3:
		return play_sfx_3d("door_despawn", pos_or_vol as Vector3, vol_db)
	var offset: float = float(pos_or_vol) if (pos_or_vol is float or pos_or_vol is int) else vol_db
	return play_sfx_2d("door_despawn", offset)

func play_duel_role_swap(is_now_runner: bool) -> void:
	if is_now_runner:
		play_sfx_2d("pass_receive", 0.0)
	else:
		play_sfx_2d("ball_steal", 0.0)

func play_duel_touch_kill(pos: Vector3 = Vector3.ZERO, is_local: bool = true) -> void:
	if is_local:
		play_sfx_2d("duel_touch_kill")
	else:
		play_sfx_3d("duel_touch_kill", pos)

func play_ball_knockout_pop(pos: Vector3 = Vector3.ZERO, is_local: bool = false) -> void:
	if is_local:
		play_sfx_2d("ball_knockout_pop")
	else:
		play_sfx_3d("ball_knockout_pop", pos)

func play_duel_zone_warning() -> void:
	play_sfx_2d("ball_warning", -6.0)

func play_duel_countdown_tick(_sec_left: int) -> void:
	pass


func play_freeze_catch(pos: Vector3 = Vector3.ZERO, is_local: bool = false) -> void:
	if is_local:
		play_sfx_2d("freeze_catch")
	else:
		play_sfx_3d("freeze_catch", pos)


func play_freeze_hunter_catch() -> void:
	play_sfx_2d("freeze_hunter_catch")


func play_unfreeze_tick(pos: Vector3 = Vector3.ZERO, is_local: bool = false, pitch_scale: float = 1.0) -> void:
	if is_local:
		play_sfx_2d("unfreeze_tick", 0.0, false, pitch_scale)
	else:
		var p3 := play_sfx_3d("unfreeze_tick", pos)
		if p3 != null:
			p3.pitch_scale = pitch_scale


func play_unfreeze_complete(pos: Vector3 = Vector3.ZERO, is_local: bool = false) -> void:
	if is_local:
		play_sfx_2d("unfreeze_complete")
	else:
		play_sfx_3d("unfreeze_complete", pos)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _music_should_play and _music_player and _music_player.playing and not _music_player.stream_paused:
			_music_player.stream_paused = true
			_music_paused_by_focus = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if _music_paused_by_focus and _music_player:
			_music_paused_by_focus = false
			if _music_should_play:
				_music_player.stream_paused = false


func play_lobby_music(fade_sec: float = 0.6) -> void:
	if _music_player == null or _music_player.stream == null:
		return
	_music_should_play = true
	_music_paused_by_focus = false
	_music_player.stream_paused = false
	if _music_fade_tween and _music_fade_tween.is_valid():
		_music_fade_tween.kill()
	if not _music_player.playing:
		var start_pos: float = 0.0
		if _lobby_music_has_started_once:
			var stream_len: float = _music_player.stream.get_length()
			start_pos = fmod(_lobby_music_pos_sec, stream_len) if stream_len > 0.0 else 0.0
		_lobby_music_has_started_once = true
		_music_player.volume_db = -32.0 if fade_sec > 0.0 else 0.0
		_music_player.play(start_pos)
	if fade_sec > 0.0 and _music_player.volume_db < -0.1:
		_music_fade_tween = create_tween()
		_music_fade_tween.tween_property(_music_player, "volume_db", 0.0, fade_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		_music_player.volume_db = 0.0


func stop_lobby_music(fade_sec: float = 0.35) -> void:
	_music_should_play = false
	_music_paused_by_focus = false
	if _music_player == null or (not _music_player.playing and not _music_player.stream_paused):
		return
	if _music_fade_tween and _music_fade_tween.is_valid():
		_music_fade_tween.kill()
	if fade_sec <= 0.0:
		_lobby_music_pos_sec = _music_player.get_playback_position()
		_music_player.stream_paused = false
		_music_player.stop()
		_music_player.volume_db = 0.0
		return
	_music_fade_tween = create_tween()
	_music_fade_tween.tween_property(_music_player, "volume_db", -40.0, fade_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_music_fade_tween.tween_callback(func():
		if not _music_should_play and _music_player:
			_lobby_music_pos_sec = _music_player.get_playback_position()
			_music_player.stream_paused = false
			_music_player.stop()
			_music_player.volume_db = 0.0
	)
