class_name DroneSound
extends Node3D
## Адаптивный звук полёта FPV-дрона (архитектура «4 + 2» и аэродинамический бархат)
##
## Особенности:
## - Для своего дрона (`LOCAL`): 4 независимых роторных плеера (`FL`, `FR`, `BL`, `BR`) +
##   слой тела рамы (`Frame_Body_Scream`) + слой воздушного потока (`Aero_Propwash_Proximity`).
## - Для чужих дронов (`ALLY`/`ENEMY`): 1 облегчённый 3D-плеер с отсечкой на 65 м.
## - Однократная процедурная генерация раздельных WAV-буферов при старте (0 чтения с диска).
## - Динамический LowPass + стационарный EQ6 (вырез 3.2 кГц) + ранние отражения Delay на шине `DroneLocal`.

enum Relation { LOCAL, ALLY, ENEMY }

const BUS_NAMES := {
	Relation.LOCAL: &"DroneLocal",
	Relation.ALLY: &"DroneAlly",
	Relation.ENEMY: &"DroneEnemy",
}
const BUS_OCCLUDED: StringName = &"DroneOccluded"
const DEFAULT_AUDIO_DIR := "res://audio/drone/"

# Дистанции слышимости и оптимизация
const MAX_HEAR_DIST: float = 65.0
const STOP_HEAR_DIST_SQ: float = 65.0 * 65.0
const START_HEAR_DIST_SQ: float = 61.0 * 61.0
const OCCLUSION_CHECK_DIST_SQ: float = 58.0 * 58.0
const OCCLUSION_INTERVAL: float = 0.14
const PROX_RADAR_INTERVAL: float = 0.03
const OCCLUSION_COLLISION_MASK: int = 1 | 8 # Стены карты и двери (без слоя 2 — дронов)

# Параметры 4 независимых роторов (FL, FR, BL, BR)
const ROTOR_COUNT: int = 4
const ROTOR_NAMES: Array[String] = ["Rotor_FL", "Rotor_FR", "Rotor_BL", "Rotor_BR"]
const ROTOR_KV_OFFSETS: Array[float] = [-0.013, 0.009, -0.007, 0.011]
const ROTOR_LOCAL_POSITIONS: Array[Vector3] = [
	Vector3(-0.18, -0.04, -0.16),
	Vector3(0.18, -0.04, -0.16),
	Vector3(-0.18, -0.04, 0.14),
	Vector3(0.18, -0.04, 0.14),
]
const ROTOR_PAN_OFFSETS: Array[float] = [-0.18, 0.18, -0.14, 0.14]
const ROTOR_SUM_COMP_DB: float = -7.5

# Акустический радар препятствий (5-лучевой Round-Robin Raycast)
const PROX_RAY_COUNT: int = 5 # 0: Down, 1: Left, 2: Right, 3: Up, 4: Forward
const PROX_MAX_DIST: float = 4.0
const PROX_ORIGIN_OFFSET: float = 0.32

# ---------- НАСТРОЙКИ ЗВУКА (совместимость с SettingsService / UI) ----------
@export var is_preview_mode: bool = false
@export var relation: Relation = Relation.ENEMY
@export var base_volume_db: float = 0.0

@export var min_pitch: float = 0.85
@export var max_pitch: float = 1.75
@export var pitch_multiplier: float = 1.0
@export var pitch_variation: float = 0.05
@export var softness: float = 0.5
@export var smoothing: float = 7.0
@export var rpm_jitter: float = 0.006

@export var unit_size: float = 5.5
@export var max_distance: float = MAX_HEAR_DIST
@export var bus_lowpass_hz: float = 3600.0
@export var distance_muffle: float = 0.5
@export var doppler_mode: int = 1

@export var motor_volume: float = 1.0
@export var wind_volume: float = 0.7
@export var wind_speed_scale: float = 1.0
@export var enable_motor: bool = true
@export var enable_wind: bool = true
@export var motor_detune: float = 0.025
@export var motor_brightness: float = 2.6
@export var motor_rasp: float = 0.25

# Совместимость со старыми пресетами и тестами
@export var whoosh_volume: float = 0.8
@export var air_volume: float = 0.5
@export var subbass_volume: float = 0.5
var current_base_freq: float = 112.5

# Тестовые параметры предпрослушивания
var test_distance: float = 1.0
var test_pan: float = 0.0
var test_rear_muffle: bool = false
var test_doppler_offset: float = 1.0

# ---------- ОБЩИЙ КЭШ ВСТРОЕННЫХ СЭМПЛОВ ----------
static var _single_rotor_stream: AudioStreamWAV = null
static var _frame_body_stream: AudioStreamWAV = null
static var _aero_propwash_stream: AudioStreamWAV = null
static var _remote_composite_stream: AudioStreamWAV = null
# Алиасы обратной совместимости
static var _prop_stream: AudioStreamWAV = null
static var _air_stream: AudioStreamWAV = null
static var _buses_initialized: bool = false
static var _active_pack_path: String = DEFAULT_AUDIO_DIR

# Плееры: схема «4 + 2» для LOCAL/preview, 1 для ALLY/ENEMY
var _rotor_players: Array[Node] = []
var _body_player: Node = null
var _air_player: Node = null
var _prop_player: Node = null
var _is_local_rig: bool = false

# Кэш фильтров целевой шины
var _cached_eq_fx: AudioEffectEQ6 = null
var _cached_lowpass_fx: AudioEffectLowPassFilter = null
var _cached_delay_fx: AudioEffectDelay = null
var _cached_fx_bus: StringName = &""

# Состояние полёта и физическая телеметрия
var _throttle_target: float = 0.0
var _prev_throttle_target: float = 0.0
var _rpm: float = 0.0
var _speed: float = 0.0
var _velocity_vec: Vector3 = Vector3.ZERO
var _drone_basis: Basis = Basis.IDENTITY
var _ang_rates_deg: Vector3 = Vector3.ZERO
var _prev_ang_rates_deg: Vector3 = Vector3.ZERO
var _rotor_rpms: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _rotor_mix_diff: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _rotor_mix_targets: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _maneuver_intensity: float = 0.0
var _d_term_kick: float = 0.0
var _snap_punch: float = 0.0
var _brake_chop: float = 0.0
var _propwash_intensity: float = 0.0
var _propwash_phase: float = 0.0
var _knife_edge_factor: float = 0.0
var _pitch_offset: float = 1.0
var _jitter: float = 0.0
var _rotor_jitters: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _is_stopped: bool = true
var _out_of_range: bool = false

# Окружение (стена / за спиной) и кэш для FPS
var _is_occluded: bool = false
var _occlusion_gain_db: float = 0.0
var _rear_gain_db: float = 0.0
var _occlusion_timer: float = 0.0
var _prox_radar_timer: float = 0.0
var _cam_refresh_timer: float = 0.0
var _cached_cam: Camera3D = null
var _ray_query: PhysicsRayQueryParameters3D = null

# Акустический радар локального дрона (пол, стены, ворота)
var _prox_ray_query: PhysicsRayQueryParameters3D = null
var _prox_ray_cursor: int = 0
var _prox_radar_interval: float = PROX_RADAR_INTERVAL
var _prox_rays_per_step: int = 2
var _prox_ray_dirs: Array[Vector3] = [Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.FORWARD]
var _prox_distances: Array[float] = [PROX_MAX_DIST, PROX_MAX_DIST, PROX_MAX_DIST, PROX_MAX_DIST, PROX_MAX_DIST]
var _prox_closing_rates: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _manual_proximity_override: bool = false
var _ground_effect: float = 0.0
var _wall_reflex_intensity: float = 0.0
var _wall_reflex_pan: float = 0.0
var _wall_min_dist: float = PROX_MAX_DIST
var _tunnel_squeeze: float = 0.0
var _near_miss_slap: float = 0.0

# Пространственная динамика чужих дронов в 4v4 (Доплер, Flyby, фильтрация)
var _prev_velocity_vec: Vector3 = Vector3.ZERO
var _linear_accel_load: float = 0.0
var _remote_dist: float = 10.0
var _remote_doppler_pitch: float = 1.0
var _remote_flyby_boost: float = 0.0
var _remote_filter_hz: float = 4200.0
var _prev_cam_pos: Vector3 = Vector3.ZERO
var _has_prev_cam_pos: bool = false
var _manual_remote_observer: bool = false
var _sim_cam_pos: Vector3 = Vector3.ZERO
var _sim_cam_fwd: Vector3 = Vector3.FORWARD
var _sim_cam_vel: Vector3 = Vector3.ZERO


# ==============================================================================
# СОВМЕСТИМОСТЬ СО СТАРЫМ API ПАКЕТОВ ЗВУКА
# ==============================================================================

static func set_active_sound_pack(pack_path: String) -> bool:
	var clean := pack_path.strip_edges()
	if clean.is_empty():
		clean = DEFAULT_AUDIO_DIR
	if not clean.ends_with("/"):
		clean += "/"
	_active_pack_path = clean
	_ensure_builtin_streams()
	return true

static func get_active_sound_pack() -> String:
	return _active_pack_path

static func is_using_synth_fallback() -> bool:
	return false

static func validate_sound_pack(_dir_path: String) -> Dictionary:
	return {"valid": true, "error": ""}


# ==============================================================================
# ЖИЗНЕННЫЙ ЦИКЛ
# ==============================================================================

func _ready() -> void:
	_ensure_builtin_streams()
	_ensure_bus_filters()

	_pitch_offset = 1.0 + randf_range(-pitch_variation, pitch_variation)
	# Разносим фазы raycast между дронами, чтобы они не проверялись в один кадр
	_occlusion_timer = randf_range(0.0, OCCLUSION_INTERVAL)

	_setup_players()
	set_relation(relation)


func _exit_tree() -> void:
	if not is_inside_tree():
		return
	var ss := get_node_or_null("/root/SettingsService")
	if ss:
		if ss.flight_sound_profile_changed.is_connected(_on_flight_sound_profile_changed):
			ss.flight_sound_profile_changed.disconnect(_on_flight_sound_profile_changed)
		if ss.display_settings_changed.is_connected(_sync_proximity_quality_from_settings):
			ss.display_settings_changed.disconnect(_sync_proximity_quality_from_settings)


func _sync_settings_subscription() -> void:
	if not is_inside_tree():
		return
	var ss := get_node_or_null("/root/SettingsService")
	if ss == null:
		return
	var should_listen: bool = (not is_preview_mode and relation == Relation.LOCAL)
	if should_listen:
		if ss.has_method("get_flight_sound_profile"):
			apply_sound_config(ss.get_flight_sound_profile())
		if not ss.flight_sound_profile_changed.is_connected(_on_flight_sound_profile_changed):
			ss.flight_sound_profile_changed.connect(_on_flight_sound_profile_changed)
		_sync_proximity_quality_from_settings()
		if not ss.display_settings_changed.is_connected(_sync_proximity_quality_from_settings):
			ss.display_settings_changed.connect(_sync_proximity_quality_from_settings)
	else:
		if ss.flight_sound_profile_changed.is_connected(_on_flight_sound_profile_changed):
			ss.flight_sound_profile_changed.disconnect(_on_flight_sound_profile_changed)
		if ss.display_settings_changed.is_connected(_sync_proximity_quality_from_settings):
			ss.display_settings_changed.disconnect(_sync_proximity_quality_from_settings)


func _sync_proximity_quality_from_settings() -> void:
	var ss := get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	var tier: int = 2
	if ss:
		if ss.has_method("get_graphics_tier"):
			tier = int(ss.get_graphics_tier())
		elif "graphics_quality_preset" in ss:
			tier = int(ss.graphics_quality_preset)
	if tier <= 0:
		_prox_radar_interval = 0.10
		_prox_rays_per_step = 1
	elif tier == 1:
		_prox_radar_interval = 0.06
		_prox_rays_per_step = 1
	else:
		_prox_radar_interval = PROX_RADAR_INTERVAL
		_prox_rays_per_step = 2


func _on_flight_sound_profile_changed(prof: Dictionary) -> void:
	if not is_preview_mode and relation == Relation.LOCAL:
		apply_sound_config(prof)


func _free_player_node(p: Node) -> void:
	if is_instance_valid(p):
		if p.get_parent() == self:
			remove_child(p)
		p.queue_free()


func _clear_players() -> void:
	var prop_is_rotor := false
	for p in _rotor_players:
		if p == _prop_player:
			prop_is_rotor = true
		_free_player_node(p)
	_rotor_players.clear()

	_free_player_node(_body_player)
	_body_player = null

	_free_player_node(_air_player)
	_air_player = null

	if not prop_is_rotor:
		_free_player_node(_prop_player)
	_prop_player = null


func _setup_players() -> void:
	_clear_players()
	_ensure_builtin_streams()

	var want_local: bool = (relation == Relation.LOCAL or is_preview_mode)
	_is_local_rig = want_local

	if want_local:
		for i in range(ROTOR_COUNT):
			var rp := _make_player(ROTOR_NAMES[i], _single_rotor_stream, false)
			if rp is AudioStreamPlayer3D:
				(rp as AudioStreamPlayer3D).position = ROTOR_LOCAL_POSITIONS[i]
			_rotor_players.append(rp)
		_prop_player = _rotor_players[0]
		_body_player = _make_player("Frame_Body_Scream", _frame_body_stream, false)
		_air_player = _make_player("Aero_Propwash_Proximity", _aero_propwash_stream, false)
	else:
		_prop_player = _make_player("Remote_Composite_Motor", _remote_composite_stream, true)


func _make_player(node_name: String, stream: AudioStreamWAV, _enable_doppler: bool) -> Node:
	var bus_name: StringName = _get_target_bus()
	if is_preview_mode:
		var p := AudioStreamPlayer.new()
		p.name = node_name
		p.stream = stream
		p.bus = bus_name
		p.volume_db = -80.0
		add_child(p)
		return p
	else:
		var p3 := AudioStreamPlayer3D.new()
		p3.name = node_name
		p3.stream = stream
		p3.unit_size = unit_size
		p3.max_distance = max_distance
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		# Доплер считается плавно аналитически в _process (чтобы избежать рывков при _process-движении RemoteDroneProxy)
		p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p3.bus = bus_name
		p3.volume_db = -80.0
		add_child(p3)
		return p3


func _get_target_bus() -> StringName:
	if is_preview_mode:
		return &"DronePreview" if AudioServer.get_bus_index(&"DronePreview") != -1 else &"Master"
	if relation != Relation.LOCAL and _is_occluded:
		return BUS_OCCLUDED if AudioServer.get_bus_index(BUS_OCCLUDED) != -1 else &"Master"
	var bus_name: StringName = BUS_NAMES.get(relation, &"Master")
	return bus_name if AudioServer.get_bus_index(bus_name) != -1 else &"Master"


func _random_seek(player: Node) -> void:
	if player and player.has_method("seek") and player.get("stream") is AudioStreamWAV:
		var len_s: float = (player.stream as AudioStreamWAV).get_length()
		if len_s > 0.2:
			player.seek(randf_range(0.0, len_s - 0.1))


# ==============================================================================
# УПРАВЛЕНИЕ
# ==============================================================================

func set_throttle(value: float) -> void:
	_throttle_target = clampf(value, 0.0, 1.0)

func set_speed(speed_val: float) -> void:
	_speed = maxf(speed_val, 0.0)

func set_flight_state(throttle_val: float, speed_val: float) -> void:
	_throttle_target = clampf(throttle_val, 0.0, 1.0)
	_speed = maxf(speed_val, 0.0)
	if _velocity_vec.length_squared() < 0.001:
		_velocity_vec = Vector3(0.0, 0.0, -_speed)

func set_flight_dynamics(throttle_val: float, maneuver_val: float = 0.0, vertical_speed: float = 0.0) -> void:
	_throttle_target = clampf(throttle_val, 0.0, 1.0)
	_ang_rates_deg = Vector3(maneuver_val * 550.0, maneuver_val * 350.0, 0.0)
	_velocity_vec.y = vertical_speed

func update_full_telemetry(thr: float, vel: Vector3, drone_basis: Basis, ang_rates_deg: Vector3) -> void:
	_throttle_target = clampf(thr, 0.0, 1.0)
	_velocity_vec = vel
	_speed = vel.length()
	_drone_basis = drone_basis
	_ang_rates_deg = ang_rates_deg


func set_proximity_distances(d_down: float, d_left: float, d_right: float, d_up: float = PROX_MAX_DIST, d_fwd: float = PROX_MAX_DIST) -> void:
	_manual_proximity_override = true
	var incoming: Array[float] = [d_down, d_left, d_right, d_up, d_fwd]
	for i in range(PROX_RAY_COUNT):
		var clamped_d: float = clampf(incoming[i], 0.15, PROX_MAX_DIST)
		_prox_closing_rates[i] = maxf(0.0, (_prox_distances[i] - clamped_d) / 0.016)
		_prox_distances[i] = clamped_d


func clear_proximity_override() -> void:
	_manual_proximity_override = false


func simulate_remote_observer(cam_pos: Vector3, cam_fwd: Vector3, cam_vel: Vector3 = Vector3.ZERO, occluded: bool = false) -> void:
	_manual_remote_observer = true
	_sim_cam_pos = cam_pos
	_sim_cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.0001 else Vector3.FORWARD
	_sim_cam_vel = cam_vel
	_set_occluded(occluded)


func clear_remote_observer() -> void:
	_manual_remote_observer = false


func set_relation(new_relation: Relation) -> void:
	relation = new_relation
	_ensure_bus_filters()
	_cached_fx_bus = &""

	var want_local: bool = (relation == Relation.LOCAL or is_preview_mode)
	if want_local != _is_local_rig or not is_instance_valid(_prop_player):
		_setup_players()

	var bus_name: StringName = _get_target_bus()
	var is_local_flight: bool = (relation == Relation.LOCAL and not is_preview_mode)

	if _is_local_rig:
		for i in range(_rotor_players.size()):
			var rp := _rotor_players[i]
			if is_instance_valid(rp):
				rp.bus = bus_name
				if rp is AudioStreamPlayer3D:
					var p3 := rp as AudioStreamPlayer3D
					p3.position = ROTOR_LOCAL_POSITIONS[i]
					p3.panning_strength = 0.22 if is_local_flight else 1.0
					p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		for p in [_body_player, _air_player]:
			if is_instance_valid(p):
				p.bus = bus_name
				if p is AudioStreamPlayer3D:
					var p3 := p as AudioStreamPlayer3D
					p3.panning_strength = 0.06 if is_local_flight else 1.0
					p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	else:
		if is_instance_valid(_prop_player):
			_prop_player.bus = bus_name
			if _prop_player is AudioStreamPlayer3D:
				var p3 := _prop_player as AudioStreamPlayer3D
				p3.panning_strength = 1.0
				p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED

	if is_local_flight:
		position = Vector3(0.0, -0.05, -0.1)
		if _prox_ray_query == null:
			_prox_ray_query = PhysicsRayQueryParameters3D.new()
			_prox_ray_query.collision_mask = OCCLUSION_COLLISION_MASK
			_prox_ray_query.collide_with_areas = false
			_prox_ray_query.collide_with_bodies = true
	else:
		position = Vector3.ZERO
		if _ray_query == null and not is_preview_mode:
			_ray_query = PhysicsRayQueryParameters3D.new()
			_ray_query.collision_mask = OCCLUSION_COLLISION_MASK
			_ray_query.collide_with_areas = false
			_ray_query.collide_with_bodies = true

	_sync_settings_subscription()
	if not _is_stopped and not _out_of_range:
		_play_players()


func start_sound() -> void:
	_is_stopped = false
	if not _out_of_range:
		_play_players()
	_apply(0.016)


func stop_sound() -> void:
	_is_stopped = true
	_throttle_target = 0.0
	_prev_throttle_target = 0.0
	_rpm = 0.0
	_speed = 0.0
	_velocity_vec = Vector3.ZERO
	_drone_basis = Basis.IDENTITY
	_ang_rates_deg = Vector3.ZERO
	_prev_ang_rates_deg = Vector3.ZERO
	_maneuver_intensity = 0.0
	_d_term_kick = 0.0
	_snap_punch = 0.0
	_brake_chop = 0.0
	_propwash_intensity = 0.0
	_propwash_phase = 0.0
	_knife_edge_factor = 0.0
	_ground_effect = 0.0
	_wall_reflex_intensity = 0.0
	_wall_reflex_pan = 0.0
	_wall_min_dist = PROX_MAX_DIST
	_tunnel_squeeze = 0.0
	_near_miss_slap = 0.0
	_manual_proximity_override = false
	_prev_velocity_vec = Vector3.ZERO
	_linear_accel_load = 0.0
	_remote_dist = 10.0
	_remote_doppler_pitch = 1.0
	_remote_flyby_boost = 0.0
	_remote_filter_hz = 4200.0
	_has_prev_cam_pos = false
	_manual_remote_observer = false
	for i in range(PROX_RAY_COUNT):
		_prox_distances[i] = PROX_MAX_DIST
		_prox_closing_rates[i] = 0.0
	for i in range(ROTOR_COUNT):
		_rotor_rpms[i] = 0.0
		_rotor_mix_diff[i] = 0.0
	_update_delay_reflection(6.0, -60.0, 0.0)
	_stop_players()


func _play_players() -> void:
	if not is_inside_tree():
		return
	if _is_local_rig:
		var len_s: float = _single_rotor_stream.get_length() if _single_rotor_stream != null else 1.6
		var safe_len: float = maxf(len_s - 0.1, 0.1)
		for i in range(_rotor_players.size()):
			var rp := _rotor_players[i]
			if is_instance_valid(rp) and not rp.playing:
				rp.play()
				if rp.has_method("seek"):
					var phase_offset: float = fmod(float(i) * 0.37 + randf_range(0.0, 0.08), safe_len)
					rp.seek(phase_offset)
		if is_instance_valid(_body_player) and not _body_player.playing:
			_body_player.play()
			_random_seek(_body_player)
		if is_instance_valid(_air_player) and not _air_player.playing:
			_air_player.play()
			_random_seek(_air_player)
	else:
		if is_instance_valid(_prop_player) and not _prop_player.playing:
			_prop_player.play()
			_random_seek(_prop_player)


func _stop_players() -> void:
	for rp in _rotor_players:
		if is_instance_valid(rp) and rp.playing:
			rp.stop()
	if is_instance_valid(_body_player) and _body_player.playing:
		_body_player.stop()
	if is_instance_valid(_air_player) and _air_player.playing:
		_air_player.stop()
	if not _is_local_rig and is_instance_valid(_prop_player) and _prop_player.playing:
		_prop_player.stop()


# ==============================================================================
# ОБНОВЛЕНИЕ В КАДРЕ (С МИНИМАЛЬНОЙ НАГРУЗКОЙ НА FPS)
# ==============================================================================

func _process(delta: float) -> void:
	if _is_stopped:
		return

	# Плавные обороты: вверх мягко, вниз чуть быстрее
	if _rpm < _throttle_target:
		_rpm = lerpf(_rpm, _throttle_target, 1.0 - exp(-maxf(smoothing, 4.0) * delta))
	else:
		_rpm = lerpf(_rpm, _throttle_target, 1.0 - exp(-maxf(smoothing * 1.8, 10.0) * delta))

	_jitter = lerpf(_jitter, randf_range(-1.0, 1.0), 1.0 - exp(-6.0 * delta))
	if _is_local_rig:
		for i in range(ROTOR_COUNT):
			var rate: float = 5.5 + float(i) * 1.15
			_rotor_jitters[i] = lerpf(_rotor_jitters[i], randf_range(-1.0, 1.0), 1.0 - exp(-rate * delta))

	_update_flight_dynamics(delta)
	if _is_local_rig:
		_update_proximity_radar(delta)

	# Для чужих дронов: отсечка по дальности, аналитический Доплер, Flyby и редкая проверка преград/спины
	if relation != Relation.LOCAL and not is_preview_mode:
		var has_observer := false
		var cam_pos := Vector3.ZERO
		var cam_fwd := Vector3.FORWARD
		var cam_vel := Vector3.ZERO
		if _manual_remote_observer:
			has_observer = true
			cam_pos = _sim_cam_pos
			cam_fwd = _sim_cam_fwd
			cam_vel = _sim_cam_vel
		else:
			var cam := _get_active_camera(delta)
			if cam != null:
				has_observer = true
				cam_pos = cam.global_position
				cam_fwd = -cam.global_transform.basis.z
				cam_vel = (cam_pos - _prev_cam_pos) / maxf(delta, 0.004) if _has_prev_cam_pos else Vector3.ZERO
				_prev_cam_pos = cam_pos
				_has_prev_cam_pos = true

		if has_observer:
			var to_drone: Vector3 = global_position - cam_pos
			var dist_sq: float = to_drone.length_squared()

			if _out_of_range:
				if dist_sq < START_HEAR_DIST_SQ:
					_out_of_range = false
					_play_players()
				else:
					return
			else:
				if dist_sq > STOP_HEAR_DIST_SQ:
					_out_of_range = true
					_stop_players()
					return

			var dist: float = sqrt(maxf(dist_sq, 0.0001))
			_remote_dist = dist
			var dir: Vector3 = to_drone / dist
			var dot_fwd: float = cam_fwd.dot(dir)
			var target_rear_db: float = -3.2 if dot_fwd < -0.15 else 0.0
			_rear_gain_db = lerpf(_rear_gain_db, target_rear_db, 1.0 - exp(-10.0 * delta))

			# Аналитический Доплер (положительная v_radial при сближении)
			var rel_vel: Vector3 = _velocity_vec - cam_vel
			var rel_speed: float = rel_vel.length()
			var v_radial: float = -rel_vel.dot(dir)
			if doppler_mode <= 0:
				_remote_doppler_pitch = lerpf(_remote_doppler_pitch, 1.0, 1.0 - exp(-14.0 * delta))
			else:
				var doppler_scale: float = 1.0 if doppler_mode == 1 else 1.55
				var target_doppler: float = clampf(1.0 + (v_radial / 135.0) * doppler_scale, 0.72, 1.38)
				_remote_doppler_pitch = lerpf(_remote_doppler_pitch, target_doppler, 1.0 - exp(-16.0 * delta))

			# Акцент близкого пролёта (Flyby Whoosh < 12 м)
			var close_f: float = clampf(1.0 - dist / 12.0, 0.0, 1.0)
			var sp_f: float = clampf((rel_speed - 4.0) / 18.0, 0.0, 1.35)
			var flyby_target: float = clampf(close_f * sp_f, 0.0, 1.0)
			var fb_rate: float = 24.0 if flyby_target > _remote_flyby_boost else 9.0
			_remote_flyby_boost = lerpf(_remote_flyby_boost, flyby_target, 1.0 - exp(-fb_rate * delta))

			# Проверка стены (редкий raycast ~7 раз в секунду)
			if not _manual_remote_observer:
				_occlusion_timer -= delta
				if _occlusion_timer <= 0.0:
					_occlusion_timer = OCCLUSION_INTERVAL
					if dist_sq <= OCCLUSION_CHECK_DIST_SQ and dist > 1.2:
						_update_occlusion(cam_pos, global_position, dir, dist)
					else:
						_set_occluded(false)

			# Плавный фильтр ВЧ по дистанции, положению за спиной и окклюзии
			var dist_t: float = clampf((dist - 2.0) / maxf(max_distance, 30.0), 0.0, 1.0)
			var muffle_k: float = lerpf(1.0, 0.30, clampf(distance_muffle, 0.0, 1.0))
			var target_hz: float = lerpf(6200.0, 6200.0 * muffle_k, dist_t) + _remote_flyby_boost * 2200.0
			if dot_fwd < -0.15:
				target_hz *= 0.68
			if _is_occluded:
				target_hz = minf(target_hz, 820.0)
			_remote_filter_hz = lerpf(_remote_filter_hz, clampf(target_hz, 600.0, 9500.0), 1.0 - exp(-12.0 * delta))

	var target_occ_db: float = -8.5 if _is_occluded else 0.0
	_occlusion_gain_db = lerpf(_occlusion_gain_db, target_occ_db, 1.0 - exp(-10.0 * delta))

	_apply(delta)


func _get_active_camera(delta: float) -> Camera3D:
	_cam_refresh_timer -= delta
	if _cached_cam == null or not is_instance_valid(_cached_cam) or not _cached_cam.current or _cam_refresh_timer <= 0.0:
		_cam_refresh_timer = 0.5
		var vp := get_viewport()
		_cached_cam = vp.get_camera_3d() if vp else null
	return _cached_cam


func _update_occlusion(cam_pos: Vector3, drone_pos: Vector3, dir: Vector3, dist: float) -> void:
	if _ray_query == null:
		return
	var w3d := get_world_3d()
	if w3d == null:
		return
	var space := w3d.direct_space_state
	if space == null:
		return

	# Сдвигаем начало/конец луча, чтобы не зацепить свой дрон или корпус цели
	_ray_query.from = cam_pos + dir * 0.45
	_ray_query.to = drone_pos - dir * minf(0.40, dist * 0.25)
	var hit: Dictionary = space.intersect_ray(_ray_query)
	_set_occluded(not hit.is_empty())


func _set_occluded(occluded: bool) -> void:
	if _is_occluded == occluded:
		return
	_is_occluded = occluded
	var bus_name: StringName = _get_target_bus()
	if is_instance_valid(_prop_player):
		_prop_player.bus = bus_name


func _update_flight_dynamics(delta: float) -> void:
	var safe_dt: float = maxf(delta, 0.004)

	# 1. Snap Throttle (резкий пинок вверх) и Active Braking (сброс газа)
	var thr_rate: float = (_throttle_target - _prev_throttle_target) / safe_dt
	_prev_throttle_target = _throttle_target
	if thr_rate > 1.6:
		_snap_punch = clampf(_snap_punch + (thr_rate - 1.4) * delta * 3.8, 0.0, 1.0)
	else:
		_snap_punch = lerpf(_snap_punch, 0.0, 1.0 - exp(-13.0 * delta))

	if thr_rate < -1.6:
		_brake_chop = clampf(_brake_chop + (-thr_rate - 1.4) * delta * 3.2, 0.0, 1.0)
	else:
		_brake_chop = lerpf(_brake_chop, 0.0, 1.0 - exp(-7.5 * delta))

	# 2. Угловые скорости, D-term kick и микшер Betaflight Quad-X (FL, FR, BL, BR)
	var r_cmd: float = clampf(_ang_rates_deg.x / 650.0, -1.0, 1.0)
	var p_cmd: float = clampf(_ang_rates_deg.y / 650.0, -1.0, 1.0)
	var y_cmd: float = clampf(_ang_rates_deg.z / 480.0, -1.0, 1.0)
	var ang_acc: float = (_ang_rates_deg - _prev_ang_rates_deg).length() / (safe_dt * 3500.0)
	_prev_ang_rates_deg = _ang_rates_deg

	var d_target: float = clampf(ang_acc, 0.0, 1.0)
	var d_rate: float = 35.0 if d_target > _d_term_kick else 12.0
	_d_term_kick = lerpf(_d_term_kick, d_target, 1.0 - exp(-d_rate * delta))

	var lin_acc: float = (_velocity_vec - _prev_velocity_vec).length() / safe_dt
	_prev_velocity_vec = _velocity_vec
	var acc_target: float = clampf((lin_acc - 5.0) / 32.0, 0.0, 1.0)
	_linear_accel_load = lerpf(_linear_accel_load, acc_target, 1.0 - exp(-14.0 * delta))

	var raw_maneuver: float = clampf(Vector2(r_cmd, p_cmd).length() * 0.85 + absf(y_cmd) * 0.45 + _d_term_kick * 0.35 + _linear_accel_load * 0.45, 0.0, 1.0)
	_maneuver_intensity = lerpf(_maneuver_intensity, raw_maneuver, 1.0 - exp(-16.0 * delta))

	_rotor_mix_targets[0] = -p_cmd + r_cmd - y_cmd * 0.6
	_rotor_mix_targets[1] = -p_cmd - r_cmd + y_cmd * 0.6
	_rotor_mix_targets[2] = p_cmd + r_cmd + y_cmd * 0.6
	_rotor_mix_targets[3] = p_cmd - r_cmd - y_cmd * 0.6
	var mix_alpha: float = 1.0 - exp(-18.0 * delta)
	var rpm_alpha: float = 1.0 - exp(-maxf(smoothing * 1.4, 8.0) * delta)
	var base_rpm: float = maxf(_throttle_target, _maneuver_intensity * 0.48)
	for i in range(ROTOR_COUNT):
		var mix_val: float = _rotor_mix_targets[i]
		_rotor_mix_diff[i] = lerpf(_rotor_mix_diff[i], clampf(mix_val, -1.0, 1.0), mix_alpha)
		var target_m_rpm: float = clampf(base_rpm + mix_val * 0.28, 0.0, 1.0)
		_rotor_rpms[i] = lerpf(_rotor_rpms[i], target_m_rpm, rpm_alpha)

	# 3. Propwash (вихревое кольцо при оседании в собственную струю)
	var has_basis: bool = absf(_drone_basis.determinant()) > 0.0001
	var up_dir: Vector3 = _drone_basis.y.normalized() if has_basis else Vector3.UP
	var v_axial: float = _velocity_vec.dot(up_dir)
	var pw_target: float = 0.0
	if v_axial < -1.8:
		var load_f: float = clampf((_rpm + _maneuver_intensity * 0.75) / 0.50, 0.0, 1.0)
		pw_target = clampf((-v_axial - 1.8) / 9.0, 0.0, 1.0) * load_f
	var pw_rate: float = 18.0 if pw_target > _propwash_intensity else 6.5
	_propwash_intensity = lerpf(_propwash_intensity, pw_target, 1.0 - exp(-pw_rate * delta))
	_propwash_phase = fmod(_propwash_phase + TAU * lerpf(20.0, 30.0, _propwash_intensity) * delta, TAU)

	# 4. Knife-Edge / Airframe Drag (поперечное скольжение рамы)
	var right_dir: Vector3 = _drone_basis.x.normalized() if has_basis else Vector3.RIGHT
	var v_lat: float = absf(_velocity_vec.dot(right_dir))
	var ke_target: float = clampf((v_lat - 2.5) / 15.0, 0.0, 1.0)
	_knife_edge_factor = lerpf(_knife_edge_factor, ke_target, 1.0 - exp(-10.0 * delta))


func _update_proximity_radar(delta: float) -> void:
	var has_b: bool = absf(_drone_basis.determinant()) > 0.0001
	var up_dir: Vector3 = _drone_basis.y.normalized() if has_b else Vector3.UP
	var right_dir: Vector3 = _drone_basis.x.normalized() if has_b else Vector3.RIGHT
	var fwd_dir: Vector3 = (-_drone_basis.z).normalized() if has_b else Vector3.FORWARD

	# 1. Round-Robin Raycast: короткие лучи по кругу (на низких пресетах частота ниже)
	_prox_radar_timer += delta
	if _manual_proximity_override:
		var decay: float = 1.0 - exp(-8.0 * delta)
		for i in range(PROX_RAY_COUNT):
			_prox_closing_rates[i] = lerpf(_prox_closing_rates[i], 0.0, decay)
	elif _prox_radar_timer >= _prox_radar_interval and not is_preview_mode and _prox_ray_query != null and is_inside_tree():
		var ray_dt: float = _prox_radar_timer
		_prox_radar_timer = 0.0
		var w3d := get_world_3d()
		var space := w3d.direct_space_state if w3d else null
		if space != null:
			_prox_ray_dirs[0] = (Vector3.DOWN * 0.65 - up_dir * 0.35).normalized()
			_prox_ray_dirs[1] = -right_dir
			_prox_ray_dirs[2] = right_dir
			_prox_ray_dirs[3] = (Vector3.UP * 0.65 + up_dir * 0.35).normalized()
			_prox_ray_dirs[4] = fwd_dir
			var origin: Vector3 = global_position
			var rays_step: int = maxi(_prox_rays_per_step, 1)
			var step_dt: float = maxf(ray_dt * (float(PROX_RAY_COUNT) / float(rays_step)), 0.008)
			for ray_step in range(rays_step):
				var idx: int = (_prox_ray_cursor + ray_step) % PROX_RAY_COUNT
				var d_vec: Vector3 = _prox_ray_dirs[idx]
				_prox_ray_query.from = origin + d_vec * PROX_ORIGIN_OFFSET
				_prox_ray_query.to = origin + d_vec * PROX_MAX_DIST
				var hit: Dictionary = space.intersect_ray(_prox_ray_query)
				var new_d: float = PROX_MAX_DIST
				if not hit.is_empty():
					new_d = clampf(origin.distance_to(hit["position"]), 0.15, PROX_MAX_DIST)
				var close_v: float = maxf(0.0, (_prox_distances[idx] - new_d) / step_dt)
				_prox_closing_rates[idx] = lerpf(_prox_closing_rates[idx], close_v, 0.5)
				_prox_distances[idx] = new_d
			_prox_ray_cursor = (_prox_ray_cursor + rays_step) % PROX_RAY_COUNT

	# 2. Расчёт акустических факторов окружения по кэшированным дистанциям
	var d_down: float = _prox_distances[0]
	var d_left: float = _prox_distances[1]
	var d_right: float = _prox_distances[2]
	var d_up: float = _prox_distances[3]
	var d_fwd: float = _prox_distances[4]

	# Ground Effect (< 1.8 м до пола)
	var up_y: float = clampf(up_dir.y, 0.25, 1.0)
	var ge_raw: float = pow(clampf(1.0 - d_down / 1.8, 0.0, 1.0), 2.0) * up_y * clampf(0.35 + maxf(_rpm, _maneuver_intensity * 0.5) * 0.9, 0.0, 1.0)
	_ground_effect = lerpf(_ground_effect, ge_raw, 1.0 - exp(-14.0 * delta))

	# Направленное давление стен (< 3.0 м)
	var prox_l: float = pow(clampf(1.0 - d_left / 3.0, 0.0, 1.0), 1.35)
	var prox_r: float = pow(clampf(1.0 - d_right / 3.0, 0.0, 1.0), 1.35)
	var prox_u: float = pow(clampf(1.0 - d_up / 2.6, 0.0, 1.0), 1.4)
	var prox_d: float = pow(clampf(1.0 - d_down / 2.2, 0.0, 1.0), 1.4)
	var pan_target: float = clampf((prox_r - prox_l) * 0.85, -0.85, 0.85)
	_wall_reflex_pan = lerpf(_wall_reflex_pan, pan_target, 1.0 - exp(-16.0 * delta))
	var min_d: float = minf(minf(d_left, d_right), minf(d_up, d_down))
	_wall_min_dist = lerpf(_wall_min_dist, min_d, 1.0 - exp(-18.0 * delta))
	var wall_target: float = clampf(maxf(maxf(prox_l, prox_r), maxf(prox_u * 0.8, prox_d * 0.7)), 0.0, 1.0)
	_wall_reflex_intensity = lerpf(_wall_reflex_intensity, wall_target, 1.0 - exp(-15.0 * delta))

	# Туннельный резонанс / Venturi (одновременное зажатие слева+справа или сверху+снизу)
	var horiz_sq: float = clampf(1.0 - (d_left + d_right) / 4.5, 0.0, 1.0)
	var vert_sq: float = clampf(1.0 - (d_up + d_down) / 3.8, 0.0, 1.0)
	var tun_target: float = clampf(horiz_sq + vert_sq * 0.85, 0.0, 1.0)
	_tunnel_squeeze = lerpf(_tunnel_squeeze, tun_target, 1.0 - exp(-16.0 * delta))

	# Near-Miss Air Slap (хлёсткий пролёт мимо препятствия или сквозь ворота на скорости)
	var min_side_d: float = minf(minf(d_left, d_right), minf(d_up, d_fwd))
	var prox_f: float = pow(clampf(1.0 - min_side_d / 2.2, 0.0, 1.0), 1.5)
	var max_close_v: float = maxf(maxf(_prox_closing_rates[1], _prox_closing_rates[2]), maxf(_prox_closing_rates[3], _prox_closing_rates[4]))
	var speed_f: float = clampf((maxf(_speed, max_close_v) - 5.0) / 20.0, 0.0, 1.2)
	var slap_target: float = clampf(prox_f * speed_f * (1.0 + _tunnel_squeeze * 0.6), 0.0, 1.0)
	var slap_rate: float = 28.0 if slap_target > _near_miss_slap else 9.0
	_near_miss_slap = lerpf(_near_miss_slap, slap_target, 1.0 - exp(-slap_rate * delta))


func _apply(_delta: float) -> void:
	if not is_instance_valid(_prop_player):
		return

	var rpm: float = clampf(_rpm, 0.0, 1.0)
	var eff_rpm: float = clampf(maxf(rpm, _maneuver_intensity * 0.48), 0.0, 1.0)
	var speed_factor: float = clampf(_speed / 32.0, 0.0, 1.0)
	var activity: float = clampf(maxf(eff_rpm, speed_factor * 0.72), 0.0, 1.0)

	var freq_ratio: float = clampf(current_base_freq / 112.5, 0.68, 1.55)
	var base_pitch: float = lerpf(min_pitch, max_pitch, pow(activity, 0.9)) * pitch_multiplier * freq_ratio * _pitch_offset * test_doppler_offset

	var dist_db := 0.0
	if is_preview_mode and test_distance > 1.0:
		dist_db = maxf(-20.0 * log(test_distance) / log(10.0), -45.0)

	if _is_local_rig:
		_apply_local_rig(activity, eff_rpm, base_pitch, dist_db)
	else:
		_apply_remote_rig(activity, base_pitch, dist_db)


func _apply_local_rig(activity: float, eff_rpm: float, base_pitch: float, dist_db: float) -> void:
	var m_db: float = linear_to_db(maxf(motor_volume, 0.0001))
	var act_pow: float = pow(activity, 0.85)
	var local_curve: float = lerpf(-16.0, -7.0, act_pow)
	var motor_off: bool = (not enable_motor or motor_volume <= 0.001)
	var detune_span: float = clampf(0.045 + motor_detune * 0.85, 0.02, 0.11)
	var ge_pitch_mod: float = 1.0 + _ground_effect * 0.024
	var tun_pitch_mod: float = 1.0 + _tunnel_squeeze * 0.015

	# 4 независимых роторных плеера (компенсация суммы -7.5 dB + живой микшер флипов, Propwash и стен)
	for i in range(_rotor_players.size()):
		var rp := _rotor_players[i]
		if not is_instance_valid(rp):
			continue
		var kv_pitch: float = 1.0 + ROTOR_KV_OFFSETS[i]
		var jit: float = 1.0 + rpm_jitter * _rotor_jitters[i] * (0.4 + activity)
		var maneuver_pitch_mod: float = 1.0 + tanh(_rotor_mix_diff[i] * 1.35) * detune_span
		var pw_osc: float = sin(_propwash_phase + float(i) * PI * 0.5)
		var pw_pitch_mod: float = 1.0 + _propwash_intensity * 0.048 * pw_osc
		var trans_pitch_mod: float = 1.0 + _snap_punch * 0.055 - _brake_chop * 0.035
		rp.pitch_scale = clampf(
			base_pitch * kv_pitch * jit * maneuver_pitch_mod * pw_pitch_mod * trans_pitch_mod * ge_pitch_mod * tun_pitch_mod,
			0.4,
			4.0
		)
		if motor_off:
			rp.volume_db = -80.0
		else:
			var side_wall_db: float = (maxf(0.0, -_wall_reflex_pan) if (i == 0 or i == 2) else maxf(0.0, _wall_reflex_pan)) * _wall_reflex_intensity * 1.8
			var dyn_db: float = (
				_rotor_mix_diff[i] * 2.4
				+ _snap_punch * 2.2
				- _brake_chop * 3.2
				+ _propwash_intensity * (1.5 + 1.8 * pw_osc)
				+ side_wall_db
				+ _tunnel_squeeze * 1.2
			)
			rp.volume_db = base_volume_db + m_db + local_curve + ROTOR_SUM_COMP_DB + dyn_db + dist_db

	# Плеер 5: плотное тело карбоновой рамы, Transient Punch и Ground Effect
	if is_instance_valid(_body_player):
		if motor_off or subbass_volume <= 0.001:
			_body_player.volume_db = -80.0
		else:
			var sub_db: float = linear_to_db(maxf(subbass_volume, 0.0001))
			var freq_ratio: float = clampf(current_base_freq / 112.5, 0.68, 1.55)
			var body_pitch: float = lerpf(0.90, 1.36, act_pow) * pitch_multiplier * freq_ratio * _pitch_offset * test_doppler_offset
			body_pitch *= (1.0 + _snap_punch * 0.08) * (1.0 + _propwash_intensity * 0.03 * sin(_propwash_phase))
			_body_player.pitch_scale = clampf(body_pitch, 0.4, 3.0)
			var body_dyn_db: float = _snap_punch * 4.2 + _maneuver_intensity * 1.8 + _propwash_intensity * 2.5 - _brake_chop * 2.5 + _ground_effect * 3.2 + _tunnel_squeeze * 1.8
			_body_player.volume_db = base_volume_db + m_db + sub_db + lerpf(-18.5, -10.5, pow(activity, 0.75)) + body_dyn_db + dist_db

	# Плеер 6: аэродинамический поток воздуха, Active Braking, Propwash, Venturi и Near-Miss Slap
	if is_instance_valid(_air_player):
		if not enable_wind or wind_volume <= 0.001:
			_air_player.volume_db = -80.0
		else:
			var sim_speed: float = _speed
			if is_preview_mode and sim_speed <= 0.1:
				sim_speed = eff_rpm * 32.0
			sim_speed *= (1.0 + 0.38 * _tunnel_squeeze)
			var base_air_t: float = clampf((sim_speed * wind_speed_scale - 5.0) / 28.0, 0.0, 1.0)
			var air_t: float = clampf(
				base_air_t + _knife_edge_factor * 0.45 + _propwash_intensity * 0.55 + _brake_chop * 0.35 + _maneuver_intensity * 0.25 + _ground_effect * 0.32 + _wall_reflex_intensity * 0.22 + _tunnel_squeeze * 0.42 + _near_miss_slap * 0.55,
				0.0,
				1.0
			)
			if air_t <= 0.01:
				_air_player.volume_db = -80.0
			else:
				var w_db: float = linear_to_db(maxf(wind_volume, 0.0001))
				var air_pitch: float = (
					lerpf(0.90, 1.18, air_t)
					* (1.0 + _knife_edge_factor * 0.14 + _propwash_intensity * 0.06 * sin(_propwash_phase))
					* (1.0 + _near_miss_slap * 0.18 + _tunnel_squeeze * 0.08 + _ground_effect * 0.05)
					* test_doppler_offset
				)
				_air_player.pitch_scale = clampf(air_pitch, 0.6, 1.8)
				var air_dyn_db: float = (
					_propwash_intensity * (4.5 + 1.5 * sin(_propwash_phase * 2.0))
					+ _knife_edge_factor * 3.8 * whoosh_volume
					+ _brake_chop * 3.2
					+ _ground_effect * 2.8
					+ _wall_reflex_intensity * 1.8
					+ _tunnel_squeeze * 3.2
					+ _near_miss_slap * 4.8 * whoosh_volume
				)
				_air_player.volume_db = base_volume_db + w_db + lerpf(-26.0, -11.5, pow(air_t, 1.10)) + air_dyn_db + dist_db

	# Динамическое раскрытие LowPass и ранние отражения Delay на шине DroneLocal / DronePreview
	var soft: float = clampf(softness, 0.0, 1.0)
	var idle_hz: float = lerpf(1800.0, 2600.0, soft)
	var peak_hz: float = clampf(lerpf(4200.0, 7800.0, soft) * (bus_lowpass_hz / 3600.0), 2400.0, 9500.0)
	var eff_cutoff: float = lerpf(idle_hz, peak_hz, pow(activity, 1.1))
	eff_cutoff += _snap_punch * 2400.0 + _maneuver_intensity * 1100.0 + _propwash_intensity * 1300.0 * (0.5 + 0.5 * sin(_propwash_phase)) - _brake_chop * 650.0
	eff_cutoff += _tunnel_squeeze * 1800.0 + _near_miss_slap * 2100.0 + _wall_reflex_intensity * 750.0 + _ground_effect * 450.0
	if is_preview_mode:
		var max_drop: float = lerpf(1.0, 0.28, clampf(distance_muffle, 0.0, 1.0))
		var dist_t: float = clampf((test_distance - 1.0) / 90.0, 0.0, 1.0)
		eff_cutoff *= lerpf(1.0, max_drop, dist_t)
		if test_rear_muffle:
			eff_cutoff *= 0.65
	_update_lowpass_cutoff(eff_cutoff)

	var delay_ms: float = clampf(_wall_min_dist * 5.8, 2.2, 18.0)
	var level_db: float = -60.0
	if _wall_reflex_intensity > 0.01 or _tunnel_squeeze > 0.01:
		var comb_t: float = clampf(maxf(_wall_reflex_intensity, _tunnel_squeeze), 0.0, 1.0)
		level_db = clampf(lerpf(-30.0, -7.2, pow(comb_t, 0.85)) + _tunnel_squeeze * 2.0 + _near_miss_slap * 1.5, -60.0, -4.5)
	_update_delay_reflection(delay_ms, level_db, _wall_reflex_pan)


func _apply_remote_rig(activity: float, base_pitch: float, dist_db: float) -> void:
	var j: float = 1.0 + rpm_jitter * _jitter * (0.4 + activity)
	var enemy_tone: float = 1.03 if relation == Relation.ENEMY else 0.99
	var dyn_pitch: float = (
		1.0
		+ _maneuver_intensity * 0.075
		+ _snap_punch * 0.05
		+ _remote_flyby_boost * 0.04
		+ _propwash_intensity * 0.03 * sin(_propwash_phase)
		- _brake_chop * 0.03
	) * _remote_doppler_pitch * enemy_tone
	_prop_player.pitch_scale = clampf(base_pitch * j * dyn_pitch, 0.4, 4.0)

	if _prop_player is AudioStreamPlayer3D:
		var p3 := _prop_player as AudioStreamPlayer3D
		p3.attenuation_filter_cutoff_hz = _remote_filter_hz
		p3.attenuation_filter_db = -18.0

	if not enable_motor or motor_volume <= 0.001:
		_prop_player.volume_db = -80.0
	else:
		var m_db: float = linear_to_db(maxf(motor_volume, 0.0001))
		var remote_curve: float = lerpf(-8.0, 1.5, pow(activity, 0.85))
		var enemy_boost_db: float = 0.8 if relation == Relation.ENEMY else 0.0
		var remote_dyn_db: float = _maneuver_intensity * 2.0 + _snap_punch * 2.0 + _remote_flyby_boost * 4.2 + _propwash_intensity * 1.5 - _brake_chop * 1.8 + enemy_boost_db
		_prop_player.volume_db = base_volume_db + m_db + remote_curve + remote_dyn_db + _occlusion_gain_db + _rear_gain_db + dist_db


# ==============================================================================
# КОНФИГУРАЦИЯ И ПРЕДПРОСЛУШИВАНИЕ
# ==============================================================================

func apply_sound_config(cfg: Dictionary) -> void:
	if cfg.is_empty():
		return
	min_pitch = float(cfg.get("min_pitch", min_pitch))
	max_pitch = float(cfg.get("max_pitch", max_pitch))
	pitch_multiplier = float(cfg.get("pitch_multiplier", pitch_multiplier))
	softness = float(cfg.get("softness", softness))
	smoothing = float(cfg.get("smoothing", smoothing))
	rpm_jitter = float(cfg.get("rpm_jitter", rpm_jitter))
	bus_lowpass_hz = float(cfg.get("bus_lowpass_hz", bus_lowpass_hz))
	pitch_variation = float(cfg.get("pitch_variation", pitch_variation))
	distance_muffle = float(cfg.get("distance_muffle", distance_muffle))
	max_distance = float(cfg.get("max_distance", max_distance))
	doppler_mode = int(cfg.get("doppler_mode", doppler_mode))
	current_base_freq = float(cfg.get("base_freq", current_base_freq))

	motor_volume = float(cfg.get("motor_volume", motor_volume))
	wind_volume = float(cfg.get("wind_volume", cfg.get("whoosh_volume", wind_volume)))
	whoosh_volume = float(cfg.get("whoosh_volume", whoosh_volume))
	air_volume = float(cfg.get("air_volume", air_volume))
	subbass_volume = float(cfg.get("subbass_volume", subbass_volume))
	motor_detune = float(cfg.get("motor_detune", motor_detune))
	motor_brightness = float(cfg.get("motor_brightness", motor_brightness))
	motor_rasp = float(cfg.get("motor_rasp", motor_rasp))
	wind_speed_scale = float(cfg.get("wind_speed_scale", wind_speed_scale))
	enable_motor = bool(cfg.get("enable_motor", enable_motor))
	enable_wind = bool(cfg.get("enable_wind", enable_wind))

	_update_local_eq_character()
	_apply(0.016)


func set_test_position(dist_m: float, pan: float, is_behind: bool = false, doppler: float = 1.0) -> void:
	test_distance = clampf(dist_m, 1.0, 150.0)
	test_pan = clampf(pan, -1.0, 1.0)
	test_rear_muffle = is_behind
	test_doppler_offset = clampf(doppler, 0.4, 2.5)

	var p_bus_idx: int = AudioServer.get_bus_index(&"DronePreview")
	if p_bus_idx >= 0:
		for e in AudioServer.get_bus_effect_count(p_bus_idx):
			var fx := AudioServer.get_bus_effect(p_bus_idx, e)
			if fx is AudioEffectPanner:
				fx.pan = test_pan
				break

	_apply(0.016)


func _update_lowpass_cutoff(hz: float) -> void:
	var bus_name: StringName = &"DronePreview" if is_preview_mode else BUS_NAMES.get(relation, &"Master")
	if _cached_lowpass_fx == null or _cached_fx_bus != bus_name:
		_refresh_cached_bus_effects(bus_name)
	if _cached_lowpass_fx != null:
		_cached_lowpass_fx.cutoff_hz = clampf(hz, 500.0, 12000.0)


func _update_delay_reflection(delay_ms: float, level_db: float, pan: float) -> void:
	var bus_name: StringName = &"DronePreview" if is_preview_mode else BUS_NAMES.get(relation, &"Master")
	if _cached_delay_fx == null or _cached_fx_bus != bus_name:
		_refresh_cached_bus_effects(bus_name)
	if _cached_delay_fx != null:
		_cached_delay_fx.tap1_delay_ms = clampf(delay_ms, 2.0, 20.0)
		_cached_delay_fx.tap1_level_db = clampf(level_db, -60.0, -3.0)
		_cached_delay_fx.tap1_pan = clampf(pan, -1.0, 1.0)


func _refresh_cached_bus_effects(bus_name: StringName) -> void:
	_cached_fx_bus = bus_name
	_cached_eq_fx = null
	_cached_lowpass_fx = null
	_cached_delay_fx = null
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	for e in AudioServer.get_bus_effect_count(idx):
		var fx := AudioServer.get_bus_effect(idx, e)
		if fx is AudioEffectEQ6 and _cached_eq_fx == null:
			_cached_eq_fx = fx as AudioEffectEQ6
		elif fx is AudioEffectLowPassFilter and _cached_lowpass_fx == null:
			_cached_lowpass_fx = fx as AudioEffectLowPassFilter
		elif fx is AudioEffectDelay and _cached_delay_fx == null:
			_cached_delay_fx = fx as AudioEffectDelay


func _update_local_eq_character() -> void:
	if not _is_local_rig:
		return
	var bus_name: StringName = &"DronePreview" if is_preview_mode else BUS_NAMES.get(relation, &"Master")
	if _cached_eq_fx == null or _cached_fx_bus != bus_name:
		_refresh_cached_bus_effects(bus_name)
	if _cached_eq_fx != null:
		_cached_eq_fx.set_band_gain_db(1, clampf(1.5 + (subbass_volume - 0.5) * 4.0, -3.0, 5.0))
		_cached_eq_fx.set_band_gain_db(2, clampf(2.5 + motor_rasp * 3.0, 0.0, 6.0))
		_cached_eq_fx.set_band_gain_db(3, clampf(-1.0 + motor_rasp * 2.8 + (motor_brightness - 2.6) * 1.1, -3.5, 3.5))
		_cached_eq_fx.set_band_gain_db(4, -6.0)
		_cached_eq_fx.set_band_gain_db(5, clampf(-1.5 + (motor_brightness - 2.6) * 1.4, -4.5, 2.5))


func _ensure_bus_filters() -> void:
	if _buses_initialized and not is_preview_mode:
		return

	var setups := [
		[&"DroneLocal", 3200.0, false, true, false],
		[&"DroneAlly", 3600.0, false, false, true],
		[&"DroneEnemy", 3600.0, false, false, true],
		[BUS_OCCLUDED, 680.0, false, false, false],
	]
	if is_preview_mode:
		setups.append([&"DronePreview", bus_lowpass_hz, true, true, false])

	var has_motors: bool = AudioServer.get_bus_index(&"Motors") != -1
	var drone_send: StringName = &"Motors" if has_motors else &"Master"

	for item in setups:
		var bname: StringName = item[0]
		var cutoff: float = float(item[1])
		var add_panner: bool = bool(item[2])
		var add_local_fx: bool = bool(item[3])
		var add_remote_eq: bool = bool(item[4])
		var target_send: StringName = &"Master" if bname == &"DronePreview" else drone_send
		var idx: int = AudioServer.get_bus_index(bname)
		if idx == -1:
			idx = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bname)
			AudioServer.set_bus_send(idx, target_send)
		elif target_send == &"Motors":
			var m_idx: int = AudioServer.get_bus_index(&"Motors")
			if m_idx >= 0 and m_idx < idx and AudioServer.get_bus_send(idx) != &"Motors":
				AudioServer.set_bus_send(idx, &"Motors")

		if add_local_fx:
			_ensure_local_bus_chain(idx, cutoff, add_panner)
		else:
			_ensure_basic_bus_chain(idx, cutoff, add_panner, add_remote_eq)

	_cached_fx_bus = &""
	if not is_preview_mode:
		_buses_initialized = true


func _extract_and_clear_bus_effects(idx: int) -> Dictionary:
	var saved_lim: AudioEffectLimiter = null
	var saved_lim_enabled := true
	var saved_pan: AudioEffectPanner = null
	for e in range(AudioServer.get_bus_effect_count(idx) - 1, -1, -1):
		var fx := AudioServer.get_bus_effect(idx, e)
		if fx is AudioEffectLimiter and saved_lim == null:
			saved_lim = fx as AudioEffectLimiter
			saved_lim_enabled = AudioServer.is_bus_effect_enabled(idx, e)
		elif fx is AudioEffectPanner and saved_pan == null:
			saved_pan = fx as AudioEffectPanner
		AudioServer.remove_bus_effect(idx, e)
	return {"limiter": saved_lim, "lim_enabled": saved_lim_enabled, "panner": saved_pan}


func _append_limiter_and_panner(idx: int, saved: Dictionary, add_panner: bool) -> void:
	var saved_lim: AudioEffectLimiter = saved.get("limiter", null)
	var saved_lim_enabled: bool = bool(saved.get("lim_enabled", true))
	var saved_pan: AudioEffectPanner = saved.get("panner", null)

	var lim := saved_lim if saved_lim != null else AudioEffectLimiter.new()
	lim.ceiling_db = -1.0
	lim.threshold_db = -2.0
	var lim_idx: int = AudioServer.get_bus_effect_count(idx)
	AudioServer.add_bus_effect(idx, lim)
	AudioServer.set_bus_effect_enabled(idx, lim_idx, saved_lim_enabled)

	if add_panner:
		var pan_fx := saved_pan if saved_pan != null else AudioEffectPanner.new()
		AudioServer.add_bus_effect(idx, pan_fx)


func _ensure_local_bus_chain(idx: int, cutoff: float, add_panner: bool) -> void:
	var has_eq := false
	var has_lp := false
	var has_delay := false
	var has_lim := false
	var has_pan := false

	for e in AudioServer.get_bus_effect_count(idx):
		var fx := AudioServer.get_bus_effect(idx, e)
		if fx is AudioEffectEQ6:
			has_eq = true
		elif fx is AudioEffectLowPassFilter:
			has_lp = true
		elif fx is AudioEffectDelay:
			has_delay = true
		elif fx is AudioEffectLimiter:
			has_lim = true
		elif fx is AudioEffectPanner:
			has_pan = true

	# Если шина создаётся заново или не хватает EQ/Delay — пересобираем в чистом порядке:
	# EQ6 -> LowPass -> Delay -> Limiter (-> Panner)
	if not has_eq or not has_delay or not has_lp or not has_lim or (add_panner and not has_pan):
		var saved := _extract_and_clear_bus_effects(idx)

		var eq := AudioEffectEQ6.new()
		eq.set_band_gain_db(0, 0.0)   # 32 Hz
		eq.set_band_gain_db(1, 1.5)   # 100 Hz
		eq.set_band_gain_db(2, 3.0)   # 320 Hz (тело рамы)
		eq.set_band_gain_db(3, -1.0)  # 1000 Hz
		eq.set_band_gain_db(4, -6.0)  # 3200 Hz (вырез ядовитой зоны)
		eq.set_band_gain_db(5, -1.5)  # 10000 Hz
		AudioServer.add_bus_effect(idx, eq)

		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = clampf(cutoff, 500.0, 12000.0)
		lp.resonance = 0.48
		AudioServer.add_bus_effect(idx, lp)

		var delay_fx := AudioEffectDelay.new()
		delay_fx.dry = 1.0
		delay_fx.tap1_active = true
		delay_fx.tap1_delay_ms = 6.0
		delay_fx.tap1_level_db = -60.0
		delay_fx.tap1_pan = 0.0
		delay_fx.tap2_active = false
		delay_fx.feedback_active = false
		AudioServer.add_bus_effect(idx, delay_fx)

		_append_limiter_and_panner(idx, saved, add_panner)


func _ensure_basic_bus_chain(idx: int, cutoff: float, add_panner: bool, add_remote_eq: bool = false) -> void:
	var has_eq := false
	var has_lp := false
	var has_lim := false
	var has_pan := false
	for e in AudioServer.get_bus_effect_count(idx):
		var fx := AudioServer.get_bus_effect(idx, e)
		if fx is AudioEffectEQ6:
			has_eq = true
		elif fx is AudioEffectLowPassFilter:
			has_lp = true
		elif fx is AudioEffectLimiter:
			has_lim = true
		elif fx is AudioEffectPanner:
			has_pan = true

	if (add_remote_eq and not has_eq) or not has_lp or not has_lim or (add_panner and not has_pan):
		var saved := _extract_and_clear_bus_effects(idx)

		if add_remote_eq:
			var eq := AudioEffectEQ6.new()
			eq.set_band_gain_db(0, -12.0) # 32 Hz (убираем гудящий саб-низ)
			eq.set_band_gain_db(1, -7.5)  # 100 Hz
			eq.set_band_gain_db(2, -1.5)  # 320 Hz
			eq.set_band_gain_db(3, 2.5)   # 1000 Hz (читаемая середина 600-2800 Гц)
			eq.set_band_gain_db(4, -4.5)  # 3200 Hz (комфортный спад)
			eq.set_band_gain_db(5, -3.0)  # 10000 Hz
			AudioServer.add_bus_effect(idx, eq)

		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = cutoff
		lp.resonance = 0.45
		AudioServer.add_bus_effect(idx, lp)

		_append_limiter_and_panner(idx, saved, add_panner)


func update_motor_tone(base_freq: float, brightness: float, rasp: float = -1.0, detune: float = -1.0) -> void:
	current_base_freq = clampf(base_freq, 60.0, 240.0)
	motor_brightness = clampf(brightness, 0.5, 5.0)
	if rasp >= 0.0:
		motor_rasp = clampf(rasp, 0.0, 1.0)
	if detune >= 0.0:
		motor_detune = clampf(detune, 0.0, 0.12)
	_update_local_eq_character()
	_apply(0.016)


# ==============================================================================
# ГЕНЕРАЦИЯ РАЗДЕЛЬНЫХ ПРОЦЕДУРНЫХ ПОТОКОВ («АЭРОДИНАМИЧЕСКИЙ БАРХАТ»)
# ==============================================================================

static func _ensure_builtin_streams() -> void:
	if _single_rotor_stream == null:
		_single_rotor_stream = _build_single_rotor_stream()
	if _frame_body_stream == null:
		_frame_body_stream = _build_frame_body_stream()
	if _aero_propwash_stream == null:
		_aero_propwash_stream = _build_aero_propwash_stream()
	if _remote_composite_stream == null:
		_remote_composite_stream = _build_remote_composite_stream()
	_prop_stream = _single_rotor_stream
	_air_stream = _aero_propwash_stream


static func _build_single_rotor_stream() -> AudioStreamWAV:
	const SAMPLE_RATE: int = 44100
	const DURATION: float = 1.6
	const N: int = int(SAMPLE_RATE * DURATION)
	const FADE: int = 3600
	# 112.5 Hz * 1.6 s = 180.0 целых периодов лопастей (= 60 целых оборотов 3-лопастного вала)
	const BASE_BPF: float = 112.5

	var rng := RandomNumberGenerator.new()
	rng.seed = 202611

	var tone_buf := PackedFloat32Array()
	var vortex_buf := PackedFloat32Array()
	tone_buf.resize(N + FADE)
	vortex_buf.resize(N + FADE)

	var phase_blade: float = 0.0
	var phase_shaft: float = 0.0
	var base_step: float = TAU * BASE_BPF / float(SAMPLE_RATE)

	# Полосовой фильтр шума (300..2800 Hz)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp1: float = 0.0
	var prev_lp2: float = 0.0

	for i in range(N + FADE):
		var t_sec: float = float(i) / float(SAMPLE_RATE)
		# Целое число циклов (2 цикла за 1.6 с -> 1.25 Гц), чтобы фаза на стыке N совпадала с 0
		var wob: float = 1.0 + 0.0022 * sin(TAU * 1.25 * t_sec)
		var step: float = base_step * wob
		phase_blade += step
		phase_shaft += step / 3.0

		# Субгармоника вала + асимметричный импульс 3-лопастного винта с мягким tanh
		var raw_pulse: float = (
			sin(phase_blade + 0.24 * sin(phase_blade))
			+ 0.34 * sin(2.0 * phase_blade + 0.45)
			+ 0.14 * sin(3.0 * phase_blade + 1.10)
			+ 0.05 * sin(4.0 * phase_blade)
		)
		var shaped_tone: float = tanh(1.35 * raw_pulse) * exp(-0.22 * (1.0 - cos(phase_blade)))
		tone_buf[i] = shaped_tone + 0.12 * sin(phase_shaft)

		# Циклостационарный вихревой шум позади кромки лопасти (Vortex Shedding)
		var n_in: float = rng.randf_range(-1.0, 1.0)
		lp1 += 0.32 * (n_in - lp1)
		lp2 += 0.32 * (lp1 - lp2)
		hp1 = 0.958 * (hp1 + lp2 - prev_lp2)
		prev_lp2 = lp2
		var blade_env: float = 0.32 + 0.68 * pow(maxf(0.0, sin(phase_blade - 1.05)), 1.6)
		vortex_buf[i] = hp1 * blade_env

	_remove_dc_offset(tone_buf)
	_remove_dc_offset(vortex_buf)

	# Балансируем энергию: 45% тонального ядра + 55% циклостационарного вихревого шелеста
	var tone_rms: float = _compute_rms(tone_buf)
	var vortex_rms: float = _compute_rms(vortex_buf)
	var vortex_scale: float = (0.55 / 0.45) * (tone_rms / maxf(vortex_rms, 0.0001))

	var raw := PackedFloat32Array()
	raw.resize(N + FADE)
	for i in range(N + FADE):
		raw[i] = tone_buf[i] + vortex_buf[i] * vortex_scale

	# Встроенный биквадратный вырез ядовитой зоны ~3.15 кГц + лёгкое сглаживание самого верха
	_apply_biquad_notch(raw, float(SAMPLE_RATE), 3150.0, 1.8)
	_apply_soft_high_rolloff(raw, 0.68)

	var buf := _crossfade_loop(raw, N, FADE)
	return _to_wav(buf, 0.72)


static func _build_frame_body_stream() -> AudioStreamWAV:
	const SAMPLE_RATE: int = 44100
	const DURATION: float = 1.6
	const N: int = int(SAMPLE_RATE * DURATION)
	const FADE: int = 3600
	# 105.0 Hz * 1.6 s = 168.0 целых периодов
	const BODY_FREQ: float = 105.0

	var rng := RandomNumberGenerator.new()
	rng.seed = 30719
	var raw := PackedFloat32Array()
	raw.resize(N + FADE)

	var phase: float = 0.0
	var step: float = TAU * BODY_FREQ / float(SAMPLE_RATE)

	# Низкочастотный резонанс потока в проёмах рамы (120..380 Гц)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp1: float = 0.0
	var prev_lp2: float = 0.0

	for i in range(N + FADE):
		phase += step
		var body_tone: float = tanh(1.15 * (sin(phase) * 0.68 + sin(phase * 2.0 + 0.3) * 0.28 + sin(phase * 3.0) * 0.08))

		var n_in: float = rng.randf_range(-1.0, 1.0)
		lp1 += 0.055 * (n_in - lp1)
		lp2 += 0.055 * (lp1 - lp2)
		hp1 = 0.982 * (hp1 + lp2 - prev_lp2)
		prev_lp2 = lp2

		raw[i] = body_tone * 0.62 + hp1 * 1.85

	_remove_dc_offset(raw)
	var buf := _crossfade_loop(raw, N, FADE)
	return _to_wav(buf, 0.70)


static func _build_aero_propwash_stream() -> AudioStreamWAV:
	const SAMPLE_RATE: int = 44100
	const DURATION: float = 2.0
	const N: int = int(SAMPLE_RATE * DURATION)
	const FADE: int = 4410

	var rng := RandomNumberGenerator.new()
	rng.seed = 40499
	var raw := PackedFloat32Array()
	raw.resize(N + FADE)

	# Полоса 1: плотный поток обтекания (~180..650 Гц)
	var l_lp1: float = 0.0
	var l_lp2: float = 0.0
	var l_hp: float = 0.0
	var prev_l_lp2: float = 0.0

	# Полоса 2: упругий воздушный шелест (~700..2400 Гц)
	var h_lp1: float = 0.0
	var h_lp2: float = 0.0
	var h_hp: float = 0.0
	var prev_h_lp2: float = 0.0

	for i in range(N + FADE):
		var t_sec: float = float(i) / float(SAMPLE_RATE)
		var x1: float = rng.randf_range(-1.0, 1.0)
		l_lp1 += 0.095 * (x1 - l_lp1)
		l_lp2 += 0.095 * (l_lp1 - l_lp2)
		l_hp = 0.974 * (l_hp + l_lp2 - prev_l_lp2)
		prev_l_lp2 = l_lp2

		var x2: float = rng.randf_range(-1.0, 1.0)
		h_lp1 += 0.28 * (x2 - h_lp1)
		h_lp2 += 0.28 * (h_lp1 - h_lp2)
		h_hp = 0.905 * (h_hp + h_lp2 - prev_h_lp2)
		prev_h_lp2 = h_lp2

		# Медленная естественная модуляция турбулентности
		var turb_mod: float = 0.88 + 0.12 * sin(TAU * 2.5 * t_sec) * cos(TAU * 1.0 * t_sec)
		raw[i] = (l_hp * 1.45 + h_hp * 0.72) * turb_mod

	_apply_biquad_notch(raw, float(SAMPLE_RATE), 3150.0, 1.4)
	_remove_dc_offset(raw)
	var buf := _crossfade_loop(raw, N, FADE)
	return _to_wav(buf, 0.70)


static func _build_remote_composite_stream() -> AudioStreamWAV:
	const SAMPLE_RATE: int = 44100
	const DURATION: float = 1.6
	const N: int = int(SAMPLE_RATE * DURATION)
	const FADE: int = 3600
	# Все частоты дают целое число периодов за 1.6 с (174, 177, 183, 189)
	const FREQS: Array[float] = [108.75, 110.625, 114.375, 118.125]

	var rng := RandomNumberGenerator.new()
	rng.seed = 55109
	var raw := PackedFloat32Array()
	raw.resize(N + FADE)

	for m in range(FREQS.size()):
		var f: float = FREQS[m]
		var phase: float = rng.randf() * TAU
		var step: float = TAU * f / float(SAMPLE_RATE)
		for i in range(N + FADE):
			phase += step
			var p_raw: float = (
				sin(phase + 0.22 * sin(phase))
				+ 0.36 * sin(2.0 * phase + 0.4)
				+ 0.16 * sin(3.0 * phase + 1.0)
			)
			raw[i] += tanh(1.30 * p_raw) * 0.25

	# Синхронный полосовой шелест лопастей
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(N + FADE):
		var n_in: float = rng.randf_range(-1.0, 1.0)
		lp1 += 0.26 * (n_in - lp1)
		lp2 += 0.26 * (lp1 - lp2)
		raw[i] += lp2 * 0.48

	# Убираем гудящий саб-низ (< 190 Гц), чтобы 7 чужих дронов в 4v4 не создавали кашу
	_apply_highpass_1pole(raw, float(SAMPLE_RATE), 190.0)
	_apply_biquad_notch(raw, float(SAMPLE_RATE), 3150.0, 1.6)
	_apply_soft_high_rolloff(raw, 0.55)
	_remove_dc_offset(raw)

	var buf := _crossfade_loop(raw, N, FADE)
	return _to_wav(buf, 0.72)


static func _apply_biquad_notch(buf: PackedFloat32Array, sample_rate: float, center_hz: float, q_val: float) -> void:
	var w0: float = TAU * center_hz / sample_rate
	var cos_w0: float = cos(w0)
	var alpha: float = sin(w0) / (2.0 * maxf(q_val, 0.1))

	var b0: float = 1.0
	var b1: float = -2.0 * cos_w0
	var b2: float = 1.0
	var a0: float = 1.0 + alpha
	var a1: float = -2.0 * cos_w0
	var a2: float = 1.0 - alpha

	b0 /= a0
	b1 /= a0
	b2 /= a0
	a1 /= a0
	a2 /= a0

	var x1: float = 0.0
	var x2: float = 0.0
	var y1: float = 0.0
	var y2: float = 0.0
	for i in range(buf.size()):
		var x0: float = buf[i]
		var y0: float = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		buf[i] = y0
		x2 = x1
		x1 = x0
		y2 = y1
		y1 = y0


static func _apply_highpass_1pole(buf: PackedFloat32Array, sample_rate: float, cutoff_hz: float) -> void:
	var rc: float = 1.0 / (TAU * cutoff_hz)
	var dt: float = 1.0 / sample_rate
	var alpha: float = rc / (rc + dt)
	var prev_x: float = 0.0
	var prev_y: float = 0.0
	for i in range(buf.size()):
		var x: float = buf[i]
		var y: float = alpha * (prev_y + x - prev_x)
		buf[i] = y
		prev_x = x
		prev_y = y


static func _apply_soft_high_rolloff(buf: PackedFloat32Array, alpha: float) -> void:
	var lp: float = 0.0
	for i in range(buf.size()):
		lp += alpha * (buf[i] - lp)
		buf[i] = lp


static func _remove_dc_offset(buf: PackedFloat32Array) -> void:
	if buf.is_empty():
		return
	var sum: float = 0.0
	for v in buf:
		sum += v
	var mean: float = sum / float(buf.size())
	for i in range(buf.size()):
		buf[i] -= mean


static func _compute_rms(buf: PackedFloat32Array) -> float:
	if buf.is_empty():
		return 0.0
	var sum_sq: float = 0.0
	for v in buf:
		sum_sq += v * v
	return sqrt(sum_sq / float(buf.size()))


static func _crossfade_loop(raw: PackedFloat32Array, loop_len: int, fade_len: int) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(loop_len)
	for i in range(loop_len):
		if i < fade_len:
			var k: float = 0.5 - 0.5 * cos(PI * float(i) / float(fade_len))
			buf[i] = raw[i] * k + raw[loop_len + i] * (1.0 - k)
		else:
			buf[i] = raw[i]
	return buf


static func _to_wav(buf: PackedFloat32Array, peak_target: float) -> AudioStreamWAV:
	var peak: float = 0.0001
	for v in buf:
		peak = maxf(peak, absf(v))
	var scale_k: float = peak_target / peak

	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in range(buf.size()):
		bytes.encode_s16(i * 2, int(clampf(buf[i] * scale_k, -1.0, 1.0) * 32767.0))

	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 44100
	s.stereo = false
	s.data = bytes
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = buf.size()
	return s
