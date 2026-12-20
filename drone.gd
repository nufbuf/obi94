extends CharacterBody3D

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const DroneFlightStats = preload("res://scripts/resources/drone_flight_stats.gd")
const DroneControlProfile = preload("res://scripts/resources/drone_control_profile.gd")
const DroneVisualModelScript = preload("res://scripts/world/drone_mesh_model.gd")
const DroneModelBuilderScript = preload("res://scripts/drone/drone_model_builder.gd")
const CombatVfxScript = preload("res://scripts/world/combat_vfx.gd")
const NetScoreboardScript = preload("res://scripts/ui/net_scoreboard.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const PlayerInfoScript = preload("res://scripts/resources/player_info.gd")
const FlightModel = preload("res://core/flight_model.gd")
const KillFeedScript = preload("res://ui/kill_feed.gd")
const DamageModel = preload("res://core/damage_model.gd")
const CalibrationWizard = preload("res://ui/calibration_wizard.gd")
const PlayerState = preload("res://game/player_state.gd")
const GameRules = preload("res://autoload/game_rules.gd")
const BotFactory = preload("res://scripts/bots/bot_factory.gd")
const DroneReplayScript = preload("res://scripts/drone/drone_replay.gd")
const DroneChatScript = preload("res://scripts/drone/drone_chat.gd")
const DroneCalibrationScript = preload("res://scripts/drone/drone_calibration.gd")
const DroneHudDebugScript = preload("res://scripts/drone/drone_hud_debug.gd")
const DemoRecorderScript = preload("res://scripts/demo/demo_recorder.gd")
const DroneSoundScript = preload("res://scripts/drone/drone_sound.gd")
const DroneCollisionHullScript = preload("res://scripts/drone/drone_collision_hull.gd")
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const FreezeIceSphereScript = preload("res://scripts/world/freeze_ice_sphere.gd")
const DroneFreezeSpectatorScript = preload("res://scripts/drone/drone_freeze_spectator.gd")
const FreezeTagHudScript = preload("res://scripts/ui/freeze_tag_hud.gd")
const FreezeSoloControllerScript = preload("res://scripts/world/freeze_solo_controller.gd")
const FreezeNetBridgeScript = preload("res://scripts/world/freeze_net_bridge.gd")
const DAMAGE_SCREEN_SHADER = preload("res://shaders/damage_screen_fx.gdshader")
const HEAVINESS_SHADER = preload("res://shaders/heaviness_overlay.gdshader")
const BATTERY_LOW_SHADER = preload("res://shaders/battery_low_overlay.gdshader")
const LensPostFXScript = preload("res://scripts/fx/lens_post_fx.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")
var mod_replay
var mod_chat
var mod_calib
var mod_hud
var mod_demo: DemoRecorder = null
var _drone_sound: DroneSound = null
var _lens_fx: CanvasLayer = null
var mod_freeze_spec = null

var _i18n_cache_locale: String = ""
var _hud_txt_ball_arrow: String = ""
var _hud_txt_ball: String = ""
var _hud_txt_pass_open_fmt: String = ""
var _hud_txt_pass_cd_fmt: String = ""
var _hud_txt_leave_pocket_fmt: String = ""
var _hud_txt_respawn_fmt: String = ""
var _hud_txt_center_fmt: String = ""
var _hud_txt_duel_opp_dead_sec_fmt: String = ""
var _hud_txt_duel_opp_dead_wait: String = ""
var _hud_txt_ab_gk_shrunk_fmt: String = ""
var _hud_txt_ab_gk_ok: String = ""
var _hud_txt_ab_paused: String = ""
var _hud_txt_ab_4sec_fmt: String = ""
var _hud_txt_ab_overload_fmt: String = ""
var _hud_txt_ab_shrunk_fmt: String = ""
var _hud_txt_ab_foul_fmt: String = ""
var _last_death_timer_sec: int = -1

func _ensure_hud_i18n_cache() -> void:
	var loc: String = TranslationServer.get_locale()
	if loc == _i18n_cache_locale:
		return
	_i18n_cache_locale = loc
	_hud_txt_ball_arrow = I18nScript.t("BALL ->")
	_hud_txt_ball = I18nScript.t("BALL")
	_hud_txt_pass_open_fmt = I18nScript.t("PASS OPEN [%s] (%.1f s)")
	_hud_txt_pass_cd_fmt = I18nScript.t("PASS COOLDOWN (%.1f s)")
	_hud_txt_leave_pocket_fmt = I18nScript.t("LEAVE THE GOAL POCKET! (%.1f s)")
	_hud_txt_respawn_fmt = I18nScript.t("Respawn in: %d s")
	_hud_txt_center_fmt = I18nScript.t("%s CENTER (0,0): %d m")
	_hud_txt_duel_opp_dead_sec_fmt = I18nScript.t("OPPONENT CRASHED • RESPAWN: %d s")
	_hud_txt_duel_opp_dead_wait = I18nScript.t("OPPONENT CRASHED • WAITING FOR RESPAWN")
	_hud_txt_ab_gk_shrunk_fmt = I18nScript.t("GK 1/1 • STEAL SHRUNK (%d in zone)")
	_hud_txt_ab_gk_ok = I18nScript.t("GK 1/1")
	_hud_txt_ab_paused = I18nScript.t("GOAL BOX • PAUSED (BALL NEAR)")
	_hud_txt_ab_4sec_fmt = I18nScript.t("4-SEC RULE! EXIT ZONE (%.1f s)")
	_hud_txt_ab_overload_fmt = I18nScript.t("GOAL BOX OVERLOAD! EXIT (%.1f s)")
	_hud_txt_ab_shrunk_fmt = I18nScript.t("GOAL BOX (%d) • STEAL SHRUNK (0.55 m)")
	_hud_txt_ab_foul_fmt = I18nScript.t("GOAL BOX FOUL • STEAL DISABLED (%.1f s)")
	_last_death_timer_sec = -1
var freeze_hud: Control = null
var local_ice_sphere: Node3D = null
var freeze_tag_manager: Node = null
var freeze_solo_controller: Node = null
var freeze_net_bridge: Node = null

# --- FPV Acro Physics Settings (GEPRC MARK5 6S) ---
const MAX_THRUST: float = GameRules.FLIGHT_MAX_THRUST  # 102.6 м/с² (10.5g) по характеристикам GEPRC MARK5 6S
const DRAG: float = 0.018          # Сопротивление воздуха
const GRAVITY: float = GameRules.FLIGHT_GRAVITY  # Совпадает с гравитацией полёта (9.81 м/с²)
const BOUNCE: float = GameRules.DRONE_BOUNCE                # Коэффициент упругости при ударе о стену/блок
const WALL_FRICTION: float = GameRules.DRONE_WALL_FRICTION  # Гашение скорости по касательной при ударе

var flight_model: FlightModel = null

# --- Профиль рейтов (Betaflight / Liftoff-style) ---
var current_rate_profile: RateProfile
var settings_service: Node = null
var _stats_service: Node = null
var _stats_service_checked: bool = false

# --- Настройки осей радиопульта / геймпада (по умолчанию Mode 2) ---
var axis_throttle: int = 1
var inv_throttle: bool = true
var throttle_half_range: bool = false
var _tilt_dirty: bool = false

var axis_yaw: int = 0
var inv_yaw: bool = false

var axis_pitch: int = 3
var inv_pitch: bool = true

var axis_roll: int = 2
var inv_roll: bool = true

var current_throttle: float = 0.0

# FOV (Угол обзора камеры 60° - 120°)
var fov_angle: float = SettingsServiceScript.FOV_DEFAULT
const MIN_FOV: float = SettingsServiceScript.FOV_MIN
const MAX_FOV: float = SettingsServiceScript.FOV_MAX

# Угол наклона FPV камеры (в градусах)
var camera_tilt_angle: float = 25.0
const MIN_TILT: float = 0.0
const MAX_TILT: float = 80.0
const TILT_SPEED: float = 25.0

# Камера первого лица (в центре сферы коллизии, чтобы не просвечивала сквозь стены)
const FIRST_PERSON_POS = Vector3(0.0, 0.0, 0.0)

# Состояние паузы
var is_paused: bool = false
var is_frozen: bool = false
var spawn_transform: Transform3D = Transform3D.IDENTITY

# Команда ("blue" или "orange")
var current_team: String = "blue"
const TEAM_COLORS: Dictionary = {
	"blue":   Color(0.15, 0.75, 1.00),
	"orange": Color(1.00, 0.52, 0.08)
}

# --- Состояние игрока и FPV-футбола (ДОК v0.2 + ТЗ) ---
var player_state: PlayerState = null
var current_class = null

# --- Здоровье, урон и возрождение дрона ---
const MAX_HP: float = GameRules.MAX_HP
var current_hp: float = GameRules.MAX_HP
var force_infinite_hp: bool = false
var simple_flight_hud: bool = false:
	set(value):
		if simple_flight_hud == value:
			return
		simple_flight_hud = value
		if is_node_ready():
			_apply_simple_flight_hud()
var allow_chat_in_simple_hud: bool = false:
	set(value):
		if allow_chat_in_simple_hud == value:
			return
		allow_chat_in_simple_hud = value
		if is_node_ready():
			_apply_simple_flight_hud()
var simple_flight_exit_hint: String = "Esc — menu / exit":
	set(value):
		simple_flight_exit_hint = value
		if is_node_ready():
			_update_simple_flight_exit_hint()
var _simple_flight_exit_panel: PanelContainer = null
var _simple_flight_exit_lbl: Label = null
var is_dead: bool = false
var _last_tick_num: int = 0
var respawn_timer: float = 0.0
const RESPAWN_DELAY: float = GameRules.RESPAWN_DELAY_SEC
var death_replay_started: bool = false
const SAFE_IMPACT_SPEED: float = GameRules.DRONE_SAFE_TOUCH_SPEED
var spawn_protection_time: float = 0.0
const SPAWN_PROTECTION_DURATION: float = GameRules.RESPAWN_INVULNERABILITY_SEC

# --- Домашняя база: стартовая зона (ремонт HP за 5 с) ---
var is_in_home_base: bool = false
const BASE_REGEN_RATE: float = 20.0
const BASE_ZONE_X: float = 8.5
const BASE_ZONE_Y: float = 4.0
const BASE_ZONE_Z: float = 190.0

# --- Легаси свойства для совместимости ---
signal energy_changed(current_energy: int, max_energy: int)
var energy_max: int = 0
var energy_current: int = 0
@export var control_profile: DroneControlProfile = null
var target_difficulty_factor: float = 0.0
var current_difficulty_factor: float = 0.0
var active_flight_stats: DroneFlightStats = null

var is_channeling: bool = false
var channeling_target: Node = null
var channeling_duration: float = 5.0
var channeling_time: float = 0.0

# Переходные флаги комнат (для надежной сдачи очков и рейдов)
var _in_blue_room_prev: bool = false
var _in_orange_room_prev: bool = false
var _cached_ts: Node = null
var _ball_ref: Node = null
var _ball_search_time: int = 0
var _fb_ui_acc: float = 0.0
var _fb_ui_tick: int = 0
var _last_hp_shown: int = -1
var _last_hp_dead_shown: bool = false
var _last_hp_low_shown: bool = false
var _last_timer_sec: int = -9999
var _cached_sfx: Node = null
var _cached_nm: Node = null
var _cached_mode_id: int = -1
var _cached_carrier_slowdown: float = 0.15
var _last_pad_map_router: Node = null
var _last_pad_axis_thr: int = -999
var _last_pad_inv_thr: bool = false
var _last_pad_thr_half: bool = false
var _last_pad_axis_yaw: int = -999
var _last_pad_inv_yaw: bool = false
var _last_pad_axis_pit: int = -999
var _last_pad_inv_pit: bool = false
var _last_pad_axis_rol: int = -999
var _last_pad_inv_rol: bool = false
var _flyby_check_acc: float = 0.0
var _flyby_inside: Dictionary = {}
var _flyby_cooldowns: Dictionary = {}

func _get_nm() -> Node:
	if _cached_nm != null and is_instance_valid(_cached_nm):
		return _cached_nm
	if not is_inside_tree():
		return null
	_cached_nm = get_node_or_null("/root/NetworkManager")
	return _cached_nm

func _get_sfx() -> Node:
	if _cached_sfx != null and is_instance_valid(_cached_sfx):
		return _cached_sfx
	if not is_inside_tree():
		return null
	_cached_sfx = get_node_or_null("/root/SfxService")
	return _cached_sfx

func _get_stats_service() -> Node:
	if _stats_service != null and is_instance_valid(_stats_service):
		return _stats_service
	if _stats_service_checked:
		return null
	if not is_inside_tree():
		return null
	_stats_service_checked = true
	_stats_service = get_node_or_null("/root/StatsService")
	if _stats_service != null and _stats_service.has_method("refresh_active_map"):
		_stats_service.refresh_active_map()
	return _stats_service

func _get_ball() -> Node:
	if GameRules.is_duel():
		return null
	if _ball_ref != null and is_instance_valid(_ball_ref) and _ball_ref.is_inside_tree():
		return _ball_ref
	var now: int = Time.get_ticks_msec()
	if now - _ball_search_time < 500:
		return null
	_ball_search_time = now
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree == null:
		return null
	var search_root: Node = tree.current_scene if tree.current_scene else tree.root
	_ball_ref = search_root.find_child("FootballBall", true, false)
	if _ball_ref == null and search_root != tree.root:
		_ball_ref = tree.root.find_child("FootballBall", true, false)
	return _ball_ref

# Оверлей угла наклона камеры (стрелочки вверх/вниз)
var _tilt_overlay_panel: PanelContainer = null
var _tilt_overlay_label: Label = null
var _tilt_overlay_timer: float = 0.0

# Стрелка/индикатор направления на футбольный мяч (ДОК §4)
var _ball_pointer_label: Label = null

# --- Армирование (Liftoff-стиль) ---
# Дрон стартует disarmed. Чтобы вооружить — опусти газ в 0, затем дай газ.
const ARM_LOW: float = 0.15   # газ ниже этого → «готов к армированию»
const ARM_HIGH: float = 0.20  # газ выше этого после «готов» → ARMED
var is_armed: bool = false        # моторы включены?
var arm_ready: bool = false       # газ уже побывал в нуле после спавна?
var _disarmed_time: float = 0.0
var _kbm_was_ui_blocked: bool = false
var _last_use_kbm: bool = false
var _dbg_thr: float = 0.0
var _dbg_yaw: float = 0.0
var _dbg_pit: float = 0.0
var _dbg_rol: float = 0.0
var _arm_hint_label: Label = null
var _fade_rect: ColorRect = null

# TZ v0.9 §5.1-5.2 / TZ v0.10 / TZ v12 E2: Послеголевой баннер и блокировка дрона
var _goal_banner_overlay: Control = null
var _post_goal_locked: bool = false
var _goal_sequence_active: bool = false
var _post_goal_lock_timeout: float = 7.0
var _is_teleporting_post_goal: bool = false
var _spawn_stand_active: bool = false
var _spawn_stand_transform: Transform3D = Transform3D.IDENTITY
## ТЗ v12 E2: Кэш payload гола от сети (используется в _on_goal_sequence_changed для клиентов)
var _net_goal_payload: Dictionary = {}
var _gl_ref: Node = null
var _flight_bb_counter: int = 0

func _get_gl() -> Node:
	if _gl_ref == null and is_inside_tree():
		_gl_ref = get_node_or_null("/root/GameLog")
	return _gl_ref

func _log_flight_info(event: String, data: Dictionary = {}) -> void:
	var gl := _get_gl()
	if gl and gl.is_active(&"FLIGHT", 1):
		gl.info(&"FLIGHT", event, data)

func _log_flight_error(event: String, data: Dictionary = {}, bb_reason: String = "") -> void:
	var gl := _get_gl()
	if gl:
		gl.error(&"FLIGHT", event, data)
		if not bb_reason.is_empty():
			gl.dump_blackbox(bb_reason, true)

# E1 (TZ v0.8): HUD индикаторы стиков (два квадрата внизу экрана)
var _stick_left_dot: Control:
	get: return mod_hud._stick_left_dot if mod_hud else null
var _stick_right_dot: Control:
	get: return mod_hud._stick_right_dot if mod_hud else null
var _system_info_panel: CanvasItem:
	get: return mod_hud._system_info_panel if mod_hud else null
var _system_hint_label: Label:
	get: return mod_hud._system_hint_label if mod_hud else null
var _fps_line_label: Label:
	get: return mod_hud._fps_line_label if mod_hud else null

func _apply_system_info_visibility() -> void:
	if mod_hud and mod_hud.has_method("_apply_system_info_visibility"):
		mod_hud._apply_system_info_visibility()

func _is_kbd_debug() -> bool:
	if mod_hud and mod_hud.has_method("_is_kbd_debug"):
		return mod_hud._is_kbd_debug()
	return false

func _update_stick_hud(p_raw_thr: float, p_raw_yaw: float, p_raw_pit: float, p_raw_rol: float) -> void:
	if mod_hud:
		mod_hud._update_stick_hud(p_raw_thr, p_raw_yaw, p_raw_pit, p_raw_rol)

# Оверлеи батареи и утяжеления
var _battery_overlay: ColorRect = null
var _battery_shader_mat: ShaderMaterial = null
var _heaviness_overlay: ColorRect = null
var _heaviness_shader_mat: ShaderMaterial = null
var _carry_vig_rect: ColorRect = null
var _carry_vig_mat: ShaderMaterial = null
var _carry_vig_tw: Tween = null
var _carry_vig_on: bool = false
var max_vignette_opacity: float = 0.45
var max_chromatic_aberration: float = 0.015

# Экранные эффекты урона и травма камеры
var _damage_fx_overlay: ColorRect = null
var _damage_shader_mat: ShaderMaterial = null
var _damage_fx_tween: Tween = null
var _camera_trauma: float = 0.0
var _camera_shake_decay: float = 3.2
var _camera_shake_time: float = 0.0


@onready var camera = $Camera3D
@onready var tilt_label = $HUD/Label
@onready var pause_menu: Control = get_node_or_null("HUD/PauseMenu")
@onready var trail: GPUParticles3D = get_node_or_null("DroneTrail")

@onready var damage_flash: ColorRect = get_node_or_null("HUD/DamageFlash")
@onready var death_screen: Control = get_node_or_null("HUD/DeathScreen")
@onready var lbl_death_timer: Label = get_node_or_null("HUD/DeathScreen/CenterContainer/VBox/LblDeathTimer")
@onready var hp_bar: ProgressBar = get_node_or_null("HUD/HealthBarUI/HPBar")
@onready var lbl_hp: Label = get_node_or_null("HUD/HealthBarUI/LblHP")

var _hp_bottom_widget: Control = null
var _hp_bottom_label: Label = null
var _hp_bottom_prop: Control = null
var _hp_seg_bar: Control = null
var _hp_prop_angle: float = 0.0
var _hud_frame_overlay: Control = null

# Energy System UI Nodes
@onready var energy_cargo_ui: Control = get_node_or_null("HUD/EnergyCargoUI")
@onready var lbl_energy_cargo: Label = get_node_or_null("HUD/EnergyCargoUI/LblEnergyCargo")
@onready var bar_energy_cargo: ProgressBar = get_node_or_null("HUD/EnergyCargoUI/EnergyBar")

@onready var team_score_ui: Control = get_node_or_null("HUD/TeamScoreUI")
@onready var lbl_score_blue: Label = get_node_or_null("HUD/TeamScoreUI/LblScoreBlue")
@onready var lbl_score_timer: Label = get_node_or_null("HUD/TeamScoreUI/LblScoreTimer")
@onready var lbl_score_orange: Label = get_node_or_null("HUD/TeamScoreUI/LblScoreOrange")
var _duel_prev_self_score: int = -1
var _duel_prev_opp_score: int = -1
var _duel_self_gain_timer: float = 0.0
var _duel_self_loss_timer: float = 0.0
var _duel_opp_gain_timer: float = 0.0
var _duel_opp_loss_timer: float = 0.0
var _duel_role_swap_guard: float = 0.0
var _duel_zone_warn_cd: float = 0.0
var _duel_hud_root: Control = null
var _duel_timer_panel: PanelContainer = null
var _duel_bounty_is_right: bool = false
var _duel_self_panel: PanelContainer = null
var _duel_self_style: ChamferStyleBox = null
var _duel_self_role_lbl: Label = null
var _duel_self_role_bar: ColorRect = null
var _duel_self_icon: TextureRect = null
var _duel_self_score_lbl: Label = null
var _duel_opp_panel: PanelContainer = null
var _duel_opp_style: ChamferStyleBox = null
var _duel_opp_role_lbl: Label = null
var _duel_opp_role_bar: ColorRect = null
var _duel_opp_icon: TextureRect = null
var _duel_opp_score_lbl: Label = null
var _duel_timer_lbl: Label = null
var _duel_zone_mesh: MeshInstance3D = null
var _duel_zone_mat: ShaderMaterial = null
var _open_center_lbl: Label = null
var _duel_zone_fog_rect: ColorRect = null
var _duel_role_banner: PanelContainer = null
var _duel_role_banner_style: ChamferStyleBox = null
var _duel_role_banner_icon: TextureRect = null
var _duel_role_banner_title: Label = null
var _duel_role_banner_sub: Label = null
var _duel_role_banner_tween: Tween = null
var _pending_duel_role_banner_team: String = ""
var _duel_opp_dead_banner: PanelContainer = null
var _duel_opp_dead_lbl: Label = null
var _duel_opp_dead_timer: float = 0.0
var _duel_bounty_panel: PanelContainer = null
var _duel_bounty_style: ChamferStyleBox = null
var _duel_bounty_title_lbl: Label = null
var _duel_bounty_lbl: Label = null
var _duel_prev_bounty: int = -1
var _duel_slowdown_panel: PanelContainer = null
var _duel_slowdown_style: ChamferStyleBox = null
var _duel_slowdown_pct_lbl: Label = null
var _duel_slowdown_track: Control = null
var _duel_slowdown_vis_progress: float = 0.0
var _duel_slowdown_drawn_progress: float = -1.0
var _duel_slowdown_shown_pct: int = -1
var _duel_slowdown_fatigue_state: int = 0
var _duel_slowdown_rest_ratio: float = 0.0
var _duel_slowdown_drawn_state: int = -1
var _duel_slowdown_drawn_rest_ratio: float = -1.0

var _anti_bus_panel: PanelContainer = null
var _anti_bus_lbl: Label = null
var _anti_bus_bar: ProgressBar = null
var _anti_bus_style: ChamferStyleBox = null
var _anti_bus_fill_style: ChamferStyleBox = null

@onready var channeling_ui: Control = get_node_or_null("HUD/ChannelingUI")
@onready var lbl_channeling: Label = get_node_or_null("HUD/ChannelingUI/LblChanneling")
@onready var bar_channeling: ProgressBar = get_node_or_null("HUD/ChannelingUI/ChannelingBar")

@onready var toast_notification: Label = get_node_or_null("HUD/ToastNotification")

# Match End UI Nodes
var match_end_ui: Control = null
var lbl_match_end_title: Label = null
var lbl_match_end_scores: Label = null
var lbl_match_end_sub: Label = null
var btn_match_end_restart: Button = null

# Match Statistics (За матч)
var stat_energy_delivered: int = 0
var stat_energy_raided: int = 0
var stat_energy_collected: int = 0
var stat_deaths: int = 0
var stat_raids_count: int = 0

# Stat UI Labels in End Screen
var lbl_stat_delivered: Label = null
var lbl_stat_raided: Label = null
var lbl_stat_deaths: Label = null
var lbl_stat_collected: Label = null
var lbl_stat_raids_count: Label = null

# Game State
var is_game_started: bool = false
var btn_quit_to_menu: Button = null

# 3D Visual Model
var drone_visual_model: Node3D = null

# Multiplayer & Network State
var is_local_player: bool = true
var net_peer_id: int = 1
var in_game_scoreboard: NetScoreboard = null
var end_game_scoreboard: NetScoreboard = null
var remote_drones: Dictionary = {} # peer_id -> RemoteDroneProxy
var _last_synced_carrier_pid: int = -999
var _last_synced_is_free: bool = false
var _proxy_check_timer: float = 0.0
var stat_time_in_enemy_base: float = 0.0
var stat_kills: int = 0
var stat_assists: int = 0
var _steal_request_cooldown: float = 0.0
var _ask_pass_cd: float = 0.0
var _ask_pass_marks: Dictionary = {}
var _hold_t: float = -1.0
var _hold_fired: bool = false
var _col_react_cd: float = 0.0
var _rot_query: PhysicsShapeQueryParameters3D = null
var _rot_col: KinematicCollision3D = null
## ТЗ v12 §3.3-Б: Подтверждение управления в WARMUP
var _warmup_flight_confirmed: bool = false
var _warmup_armed_time: float = 0.0
var _phase_kind: int = -1
var _phase_deadline_ms: int = 0
var _last_cd_num: int = -1
var _warmup_confirmed: int = 0
var _warmup_total: int = 0

# Этап 5: KillFeed
var kill_feed: Control = null

# Этап 8: HUD ники союзников
var teammate_nicks_container: Control = null
var _teammate_labels: Dictionary = {} # peer_id -> Label
var team_select_screen = null

@onready var bar_thr = get_node_or_null("%BarThr")
@onready var bar_yaw = get_node_or_null("%BarYaw")
@onready var bar_pit = get_node_or_null("%BarPit")
@onready var bar_rol = get_node_or_null("%BarRol")


# Wizard UI Nodes
@onready var calibration_wizard = get_node_or_null("%CalibrationWizard")


func get_settings() -> Node:
	if settings_service != null and is_instance_valid(settings_service):
		return settings_service
	if has_node("/root/SettingsService"):
		settings_service = get_node("/root/SettingsService")
		return settings_service
	var root = get_tree().root if get_tree() else null
	if root and root.has_node("SettingsService"):
		settings_service = root.get_node("SettingsService")
		return settings_service
	# Fallback if editor has not reloaded autoload yet
	settings_service = SettingsServiceScript.new()
	settings_service.name = "SettingsService"
	if root:
		root.call_deferred("add_child", settings_service)
	return settings_service

func get_aligned_spawn_transform(t: Transform3D) -> Transform3D:
	var aligned = t
	# Выравниваем ориентацию: сохраняем рыскание (Yaw) точки спавна, сбрасывая крен и тангаж в 0
	var yaw = t.basis.get_euler().y
	aligned.basis = Basis(Vector3.UP, yaw)
	return aligned


func get_spawn_pitch_deg() -> float:
	var ss: Node = get_settings()
	if ss != null and "spawn_pitch_deg" in ss:
		return clampf(float(ss.spawn_pitch_deg), 0.0, 60.0)
	return 0.0


func get_launch_spawn_transform(t: Transform3D, check_clearance: bool = true) -> Transform3D:
	var aligned: Transform3D = get_aligned_spawn_transform(t)
	var pitch_deg: float = get_spawn_pitch_deg()
	if pitch_deg <= 0.01:
		return aligned
	var pitch_rad: float = deg_to_rad(pitch_deg)
	aligned.basis = (aligned.basis * Basis(Vector3.RIGHT, -pitch_rad)).orthonormalized()
	if check_clearance and is_inside_tree():
		var world3d: World3D = get_world_3d()
		if world3d != null:
			var space: PhysicsDirectSpaceState3D = world3d.direct_space_state
			var hull_half_y: float = GameRules.DRONE_HULL_RADIUS * sin(pitch_rad) + (GameRules.DRONE_HULL_HEIGHT * 0.5) * cos(pitch_rad) + 0.02
			var exclude_rids: Array[RID] = [get_rid()]
			var ray_down := PhysicsRayQueryParameters3D.create(
				aligned.origin + Vector3.UP * 0.25,
				aligned.origin + Vector3.DOWN * (hull_half_y + 0.15),
				collision_mask,
				exclude_rids
			)
			ray_down.collide_with_bodies = true
			ray_down.collide_with_areas = false
			var hit_down: Dictionary = space.intersect_ray(ray_down)
			if not hit_down.is_empty():
				var hit_pos: Vector3 = hit_down.get("position", aligned.origin)
				var min_y: float = hit_pos.y + hull_half_y
				if aligned.origin.y < min_y:
					var max_lift: float = 0.35
					var ray_up := PhysicsRayQueryParameters3D.create(
						aligned.origin,
						aligned.origin + Vector3.UP * (hull_half_y + 0.25),
						collision_mask,
						exclude_rids
					)
					ray_up.collide_with_bodies = true
					ray_up.collide_with_areas = false
					var hit_up: Dictionary = space.intersect_ray(ray_up)
					if not hit_up.is_empty():
						var ceil_pos: Vector3 = hit_up.get("position", aligned.origin + Vector3.UP * max_lift)
						max_lift = maxf(0.0, ceil_pos.y - hull_half_y - aligned.origin.y)
					aligned.origin.y += minf(min_y - aligned.origin.y, max_lift)
			if _rot_query != null:
				_rot_query.collision_mask = collision_mask
				_rot_query.margin = safe_margin
				var total_shift: Vector3 = Vector3.ZERO
				for _step in 10:
					_rot_query.transform = aligned
					var rest: Dictionary = space.get_rest_info(_rot_query)
					if rest.is_empty():
						break
					var n: Vector3 = rest.get("normal", Vector3.ZERO)
					if n.length_squared() <= 1e-6:
						break
					var push: Vector3 = n.normalized() * 0.025
					if (total_shift + push).length() > 0.25:
						break
					total_shift += push
					aligned.origin += push
	return aligned


func _apply_spawn_pose(raw_t: Transform3D) -> void:
	var launch_t: Transform3D = get_launch_spawn_transform(raw_t, true)
	transform = launch_t
	position = launch_t.origin
	basis = launch_t.basis
	if is_inside_tree():
		global_transform = launch_t
		global_position = launch_t.origin
		global_basis = launch_t.basis
	velocity = Vector3.ZERO
	if flight_model:
		flight_model.basis = launch_t.basis
		flight_model.velocity = Vector3.ZERO
		flight_model.actual_throttle = 0.0
	_spawn_stand_transform = launch_t
	_spawn_stand_active = (get_spawn_pitch_deg() > 0.01)


func _hold_spawn_stand() -> void:
	transform = _spawn_stand_transform
	if is_inside_tree():
		global_transform = _spawn_stand_transform
	velocity = Vector3.ZERO
	if flight_model:
		flight_model.basis = _spawn_stand_transform.basis
		flight_model.velocity = Vector3.ZERO
		flight_model.actual_throttle = 0.0
	if trail:
		trail.set_active(Vector3.ZERO)


func _on_gameplay_options_changed() -> void:
	if not is_dead and not is_armed and is_inside_tree():
		if global_position.distance_to(spawn_transform.origin) < 1.2:
			_apply_spawn_pose(spawn_transform)

func _ready() -> void:
	_drone_sound = DroneSoundScript.new()
	_drone_sound.name = "DroneSound"
	add_child(_drone_sound)
	_drone_sound.set_relation(DroneSound.Relation.LOCAL)
	if camera:
		camera.current = true

	mod_replay = DroneReplayScript.new(self)
	mod_chat = DroneChatScript.new(self)
	mod_calib = DroneCalibrationScript.new(self)
	mod_hud = DroneHudDebugScript.new(self)
	mod_freeze_spec = DroneFreezeSpectatorScript.new(self)
	local_ice_sphere = FreezeIceSphereScript.new()
	local_ice_sphere.name = "LocalFreezeIceSphere"
	add_child(local_ice_sphere)
	var col_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col_shape != null:
		col_shape.shape = DroneCollisionHullScript.get_hull_shape()
	max_slides = 4
	safe_margin = GameRules.DRONE_SAFE_MARGIN
	wall_min_slide_angle = 0.0
	_rot_query = DroneCollisionHullScript.create_rotation_query(self)
	_rot_col = KinematicCollision3D.new()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if pause_menu:
		pause_menu.visible = false
		pause_menu.queue_free()
		pause_menu = null

	_ensure_spawn_points()
	var init_team: String = current_team
	var gr_r = get_node_or_null("/root/GameRules")
	var nm_r = get_node_or_null("/root/NetworkManager")
	var is_net_r: bool = nm_r != null and nm_r.is_network_active
	if gr_r and gr_r.has_method("is_duel") and gr_r.is_duel() and not is_net_r:
		init_team = "orange"
		current_team = "orange"
	spawn_transform = _find_spawn_transform(init_team, 0)
	global_transform = spawn_transform

	# Дрон стартует на полу с выровненным корпусом и DISARMED
	# Чтобы взлететь — сначала опусти газ в 0, потом дай газ (Liftoff-стиль)
	is_armed = false
	arm_ready = false
	current_throttle = 0.0
	if _anti_bus_panel and is_instance_valid(_anti_bus_panel):
		_anti_bus_panel.visible = false

	# Инициализация настроек из SettingsService
	settings_service = get_settings()
	if settings_service:
		current_rate_profile = settings_service.rate_profile
		settings_service.profile_changed.connect(mod_calib._on_profile_changed)
		settings_service.calibration_changed.connect(sync_from_settings_service)
		settings_service.fov_changed.connect(_on_settings_fov_changed)
		if settings_service.has_signal("camera_angle_changed"):
			settings_service.camera_angle_changed.connect(_on_settings_camera_angle_changed)
		settings_service.display_settings_changed.connect(_on_display_settings_changed)
		if settings_service.has_signal("gameplay_options_changed"):
			settings_service.gameplay_options_changed.connect(_on_gameplay_options_changed)
		if settings_service.has_signal("zone_settings_changed"):
			settings_service.zone_settings_changed.connect(_apply_duel_zone_settings)
		sync_from_settings_service()
	else:
		current_rate_profile = RateProfile.new()
	_apply_spawn_pose(spawn_transform)
	_apply_low_latency_mode()

	update_camera_position()
	update_camera_tilt()
	mod_calib.setup_calibration_ui()
	mod_calib.setup_rates_ui()
	mod_calib.setup_wizard_ui()
	# Инициализация состояния игрока по умолчанию
	player_state = PlayerState.new()
	current_hp = player_state.current_hp
	spawn_protection_time = player_state.invulnerability_timer

	setup_hp_ui()
	setup_football_hud()
	_setup_drone_visual_model()
	_setup_net_ui()
	_connect_network_signals()
	if trail:
		trail.visible = false

	_lens_fx = LensPostFXScript.new()
	_lens_fx.name = "LensPostFX"
	add_child(_lens_fx)
	if has_node("/root/DroneStateSync"):
		get_node("/root/DroneStateSync").set_local_drone(self)
	if is_inside_tree():
		get_tree().call_group("role_doors", "_refresh_visuals")

	active_flight_stats = DroneFlightStats.new()

	mod_hud._setup_system_panel()

	var router = get_node_or_null("/root/InputRouter")
	var r_id = router.device_id if router else -1
	mod_hud.update_telemetry_hud(r_id, 0.0, true)

	# Подсказка по армированию по центру экрана
	if not _arm_hint_label:
		var hud = get_node_or_null("HUD")
		if hud:
			_arm_hint_label = Label.new()
			_arm_hint_label.name = "ArmHintLabel"
			_arm_hint_label.anchors_preset = Control.PRESET_CENTER_BOTTOM
			_arm_hint_label.anchor_left = 0.5
			_arm_hint_label.anchor_right = 0.5
			_arm_hint_label.anchor_top = 1.0
			_arm_hint_label.anchor_bottom = 1.0
			_arm_hint_label.offset_left = -300.0
			_arm_hint_label.offset_right = 300.0
			_arm_hint_label.offset_top = -145.0
			_arm_hint_label.offset_bottom = -105.0
			_arm_hint_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
			_arm_hint_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
			_arm_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_arm_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_arm_hint_label.add_theme_font_size_override("font_size", 14)
			_arm_hint_label.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
			var sb := _make_hud_chamfer_style(UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, false, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.88))
			sb.content_margin_left = 12.0
			sb.content_margin_right = 12.0
			sb.content_margin_top = 6.0
			sb.content_margin_bottom = 6.0
			_arm_hint_label.add_theme_stylebox_override("normal", sb)
			_arm_hint_label.visible = false
			hud.add_child(_arm_hint_label)

	# Инициализация новой модели дрона с командной раскраской
	_setup_drone_visual_model()

	# Инициализация вкладки настроек экрана и графики
	setup_display_settings_ui()

	# E1 (TZ v0.8): Инициализация HUD индикаторов стиков
	mod_hud._setup_stick_hud()
	mod_chat._setup_chat_ui()
	_setup_freeze_tag_hud()

	# Определяем режим запуска: сетевая или одиночная игра
	_init_game_mode()
	if simple_flight_hud:
		_apply_simple_flight_hud()
	_log_flight_info("drone_ready", {
		"team": init_team,
		"class": str(current_class),
		"device_id": r_id,
		"spawn": str(spawn_transform.origin.snappedf(0.01)),
		"net": is_net_r,
	})

	# Инициализация и старт записи демки матча (0 лагов)
	mod_demo = DemoRecorderScript.new(self)
	mod_demo.start_recording()


	# Инициализация состояния нахождения в комнатах на старте
	var init_p = global_position
	var z_b_init = _get_base_zone("blue")
	var z_o_init = _get_base_zone("orange")
	if z_b_init and z_o_init:
		_in_blue_room_prev = _is_point_in_base_zone(init_p, z_b_init)
		_in_orange_room_prev = _is_point_in_base_zone(init_p, z_o_init)
	else:
		_in_blue_room_prev = init_p.z <= -BASE_ZONE_Z and abs(init_p.x) <= BASE_ZONE_X and abs(init_p.y) <= BASE_ZONE_Y
		_in_orange_room_prev = init_p.z >= BASE_ZONE_Z and abs(init_p.x) <= BASE_ZONE_X and abs(init_p.y) <= BASE_ZONE_Y
	is_in_home_base = false if GameRules.is_freeze_tag() else ((current_team == "blue" and _in_blue_room_prev) or (current_team == "orange" and _in_orange_room_prev))

func _sync_flight_model_from_settings() -> void:
	if flight_model == null or settings_service == null:
		return
	flight_model.throttle_start = float(settings_service.throttle_start) / 100.0
	flight_model.throttle_end = float(settings_service.throttle_end) / 100.0
	flight_model.throttle_mid = float(settings_service.throttle_mid) / 100.0
	flight_model.throttle_expo = float(settings_service.throttle_expo) / 100.0
	flight_model.throttle_idle = float(settings_service.throttle_idle)
	if settings_service.has_method("get_gyro_filter_tau"):
		flight_model.gyro_filter_tau = settings_service.get_gyro_filter_tau()


func sync_from_settings_service() -> void:
	if not settings_service:
		return
	current_rate_profile = settings_service.rate_profile
	axis_throttle = settings_service.axis_throttle
	inv_throttle = settings_service.inv_throttle
	throttle_half_range = settings_service.throttle_half_range
	axis_yaw = settings_service.axis_yaw
	inv_yaw = settings_service.inv_yaw
	axis_pitch = settings_service.axis_pitch
	inv_pitch = settings_service.inv_pitch
	axis_roll = settings_service.axis_roll
	inv_roll = settings_service.inv_roll
	fov_angle = settings_service.fov_angle
	camera_tilt_angle = settings_service.camera_angle
	if camera:
		camera.fov = fov_angle
	update_camera_tilt()
	_sync_flight_model_from_settings()
	mod_calib.sync_calibration_ui()
	var router_sync: Node = _get_input_router()
	if router_sync and router_sync.has_method("sync_settings"):
		router_sync.sync_settings(settings_service)


func _on_settings_fov_changed(val: float) -> void:
	fov_angle = clampf(val, MIN_FOV, MAX_FOV)
	if camera:
		camera.fov = fov_angle


func _on_settings_camera_angle_changed(val: float) -> void:
	camera_tilt_angle = clampf(val, MIN_TILT, MAX_TILT)
	update_camera_tilt()


func set_lens_fx_enabled(enabled: bool) -> void:
	if _lens_fx and is_instance_valid(_lens_fx) and _lens_fx.has_method("set_active_override"):
		_lens_fx.set_active_override(enabled)

func _on_display_settings_changed() -> void:
	_apply_low_latency_mode()
	_apply_camera_clip_planes()

func _apply_camera_clip_planes() -> void:
	if not camera:
		return
	camera.near = 0.012
	var cm_io = preload("res://scripts/maps/custom_map_io.gd")
	var is_open: bool = (cm_io.active_world_mode == cm_io.WORLD_MODE_OPEN)
	if settings_service:
		if is_open and settings_service.has_method("get_open_world_camera_far"):
			camera.far = settings_service.get_open_world_camera_far()
		elif not is_open and settings_service.has_method("get_arena_camera_far"):
			camera.far = settings_service.get_arena_camera_far()
		else:
			camera.far = 4800.0 if is_open else 1200.0
	else:
		camera.far = 4800.0 if is_open else 1200.0

func _apply_low_latency_mode() -> void:
	var low_lat: bool = bool(settings_service.low_latency_mode) if (settings_service and "low_latency_mode" in settings_service) else false
	var target_mode: Node.PhysicsInterpolationMode = Node.PHYSICS_INTERPOLATION_MODE_OFF if low_lat else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	var changed: bool = (physics_interpolation_mode != target_mode)
	physics_interpolation_mode = target_mode
	if camera:
		if camera.physics_interpolation_mode != target_mode:
			changed = true
		camera.physics_interpolation_mode = target_mode
	if changed and not low_lat and is_inside_tree():
		reset_physics_interpolation()
		if camera:
			camera.reset_physics_interpolation()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if mod_chat and mod_chat.is_chat_open():
		if event.keycode == KEY_ESCAPE:
			mod_chat._close_chat()
			if get_viewport():
				get_viewport().set_input_as_handled()
		return
	if pause_menu and pause_menu.visible:
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner() if get_viewport() else null
	if focus_owner and focus_owner.is_visible_in_tree() and (focus_owner is LineEdit or focus_owner is TextEdit):
		return
	if event.keycode == KEY_F3 or event.keycode == KEY_H or event.physical_keycode == KEY_H:
		_toggle_system_panel_mode(false)
		if get_viewport():
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_F4:
		_toggle_system_panel_mode(true)
		if get_viewport():
			get_viewport().set_input_as_handled()
		return
	var is_chat_key: bool = (event.keycode == KEY_Y or event.physical_keycode == KEY_Y or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER)
	if is_chat_key and mod_chat and (not is_dead or GameRules.is_freeze_tag()) and (not simple_flight_hud or allow_chat_in_simple_hud):
		mod_chat._open_chat()
		if mod_chat.is_chat_open() and get_viewport():
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if mod_chat and mod_chat.is_chat_open():
		return
	if mod_freeze_spec and mod_freeze_spec.handle_input(event):
		if get_viewport():
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if event.keycode == KEY_TAB:
			_show_in_game_scoreboard(event.pressed)
	if GameRules.has_ball_and_goals():
		if event.is_action_pressed("action_throw") and not event.is_echo():
			_try_throw_ball()
		if event.is_action_pressed("action_pass") and not event.is_echo():
			if mod_replay._replay_active or is_dead or _check_i_am_carrier():
				_try_toggle_pass()
			else:
				_hold_begin()
		if event.is_action_pressed("action_throw") and not event.is_echo() and not _check_i_am_carrier():
			_hold_begin()
		if event.is_action_pressed("action_ask_pass") and not event.is_echo():
			_try_ask_pass()

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_BACKSPACE:
			var is_multiplayer = has_node("/root/NetworkManager") and get_node("/root/NetworkManager").is_network_active
			var freeze_locked: bool = GameRules.is_freeze_tag() and (is_frozen or is_dead or freeze_tag_manager != null)
			if not is_multiplayer and not freeze_locked:
				emergency_reset_drone(false)
		elif event.keycode == KEY_SPACE:
			if mod_replay and mod_replay._replay_active:
				mod_replay._replay_try_skip()
			elif end_game_scoreboard and end_game_scoreboard.visible:
				_on_restart_match_pressed()
			elif match_end_ui and match_end_ui.visible:
				_on_restart_match_pressed()
		elif event.keycode == KEY_ESCAPE:
			if end_game_scoreboard and end_game_scoreboard.visible:
				_on_restart_match_pressed()
			elif match_end_ui and match_end_ui.visible:
				_on_restart_match_pressed()
			else:
				var nm_esc = get_node_or_null("/root/NetworkManager")
				var is_net_esc: bool = (nm_esc != null and nm_esc.is_network_active)
				if (pause_menu == null or not is_instance_valid(pause_menu)) and get_tree() and get_tree().root:
					pause_menu = get_tree().root.find_child("PauseMenu", true, false) as Control
				if pause_menu and not pause_menu.visible:
					if pause_menu.has_method("open"):
						pause_menu.open(is_net_esc)
					else:
						pause_menu.visible = true
						Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
						if not is_net_esc:
							get_tree().paused = true
					get_viewport().set_input_as_handled()

## TZ v0.9 §13.4: Бросок мяча — гость использует RPC через NetworkManager
func _try_throw_ball() -> void:
	if not _check_i_am_carrier() or is_dead:
		return
	var cam = get_node_or_null("Camera3D")
	var throw_dir = -cam.global_transform.basis.z if cam else -global_transform.basis.z
	var nm_throw = get_node_or_null("/root/NetworkManager")
	if nm_throw and nm_throw.is_network_active:
		# Все участники (хост и гость) используют авторитетный путь через NM
		nm_throw.request_throw_ball(throw_dir, velocity)
		# Старое меню паузы отключено — управление через PauseMenu (ТЗ 5.4)
		return
	# Одиночная игра: прямой вызов
	var ball = get_tree().root.find_child("FootballBall", true, false) if get_tree() else null
	if ball and ball.has_method("throw_ball"):
		ball.throw_ball(throw_dir, velocity)

## Кнопка паса: открыть/закрыть окно паса (решает хост)
func _try_toggle_pass() -> void:
	if mod_replay._replay_active:
		mod_replay._replay_try_skip()
		return
	if is_dead or not _check_i_am_carrier():
		return
	var mode_cfg = GameRules.get_mode_cfg(GameRules.current_mode)
	if not mode_cfg.get("pass_enabled", false):
		show_toast_message(I18nScript.t("Passing is not available in this mode"), Color(1.0, 0.8, 0.3))
		return
	var nm_pass = get_node_or_null("/root/NetworkManager")
	if nm_pass and nm_pass.is_network_active:
		nm_pass.request_toggle_pass()
		return
	var ball = get_tree().root.find_child("FootballBall", true, false) if get_tree() else null
	if ball and ball.has_method("handle_pass_toggle"):
		ball.handle_pass_toggle(net_peer_id)

## Просьба паса (отключено)
func _try_ask_pass() -> void:
	pass

func _hold_begin() -> void:
	_hold_t = 0.0
	_hold_fired = false

func _hold_tick(delta: float) -> void:
	if _hold_t < 0.0:
		return
	if is_dead or _check_i_am_carrier() or not (Input.is_action_pressed("action_pass") or Input.is_action_pressed("action_throw")):
		_hold_t = -1.0
		return
	_hold_t += delta
	var ss_h = get_node_or_null("/root/SettingsService")
	var need: float = float(ss_h.ask_pass_hold_sec) if ss_h and "ask_pass_hold_sec" in ss_h else 0.4
	if _hold_t >= need and not _hold_fired:
		_hold_fired = true
		_try_ask_pass()

## Хост прислал: союзник (или я сам) просит пас (отключено)
func _on_ask_pass_received(_asker_id: int) -> void:
	pass

## Углы (рад., 0 = вверх, по часовой) на просящих союзников для меток вокруг прицела (отключено)
func _get_ask_pass_angles() -> Array:
	return []

func toggle_pause_menu() -> void:
	pass

func _on_resume_pressed() -> void:
	pass

func _on_settings_pressed() -> void:
	pass

func _on_back_pressed() -> void:
	pass

func select_team(team: String, do_teleport: bool = true, force: bool = false) -> void:
	if is_game_started and not force:
		show_toast_message(I18nScript.t("You cannot switch teams during a match!"), Color(1.0, 0.4, 0.4))
		return
	current_team = team
	if is_inside_tree():
		get_tree().call_group("role_doors", "_refresh_visuals")
	var col = TEAM_COLORS.get(team, Color(0.15, 0.75, 1.0))
	if trail and trail.has_method("set_team_color"):
		trail.set_team_color(col)
	if drone_visual_model and drone_visual_model.has_method("set_team_color"):
		drone_visual_model.set_team_color(col)
	var hud_node = get_node_or_null("HUD")
	if hud_node:
		var xh_node = hud_node.get_node_or_null("Reticle/CrosshairView")
		if xh_node and xh_node.has_method("set_duel_team"):
			xh_node.set_duel_team("" if simple_flight_hud else team)

	var ts = get_team_score_manager()
	if ts:
		_on_team_scores_changed(ts.blue_score, ts.orange_score)

	spawn_transform = _find_spawn_transform(team)
	if do_teleport:
		_apply_spawn_pose(spawn_transform)
		if is_inside_tree():
			reset_physics_interpolation()  # ТЗ 4.1: сброс интерполяции при смене базы

	if is_game_started and not is_paused:
		_apply_mouse_capture()


func toggle_team_select() -> void:
	if is_game_started or simple_flight_hud:
		return
	if team_select_screen:
		team_select_screen.visible = not team_select_screen.visible

func setup_hp_ui() -> void:
	_ensure_stylish_hp_bar()
	_style_death_screen()
	_ensure_damage_fx_overlay()
	update_hp_display()


var _hud_is_hidden: bool = false
var _hidden_hud_nodes: Array[CanvasItem] = []


func _style_death_screen() -> void:
	if not death_screen:
		return
	death_screen.theme = HUD_UI_THEME
	if not death_screen.visibility_changed.is_connected(_on_death_screen_visibility_changed):
		death_screen.visibility_changed.connect(_on_death_screen_visibility_changed)
	var center := death_screen.get_node_or_null("CenterContainer")
	var vbox := death_screen.get_node_or_null("CenterContainer/VBox")
	if center and vbox and vbox.get_parent() == center:
		var panel := PanelContainer.new()
		panel.name = "DeathPanel"
		var p_st := _make_hud_chamfer_style(UI.STATE_DANGER, 2.5, UI.CUT_PANEL, true, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.92))
		p_st.content_margin_left = 48.0
		p_st.content_margin_right = 48.0
		p_st.content_margin_top = 32.0
		p_st.content_margin_bottom = 32.0
		panel.add_theme_stylebox_override("panel", p_st)
		center.remove_child(vbox)
		panel.add_child(vbox)
		center.add_child(panel)
		var lbl_title := vbox.get_node_or_null("LblDeathTitle") as Label
		if lbl_title:
			lbl_title.theme_type_variation = &"LabelTitle"
			lbl_title.add_theme_font_size_override("font_size", 42)
			lbl_title.add_theme_color_override("font_color", UI.STATE_DANGER)
		if lbl_death_timer:
			lbl_death_timer.theme_type_variation = &"LabelValue"
			lbl_death_timer.add_theme_font_size_override("font_size", 22)
			lbl_death_timer.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)


func _on_death_screen_visibility_changed() -> void:
	if not death_screen:
		return
	if death_screen.visible:
		_set_gameplay_hud_hidden(true)
	elif _goal_banner_overlay == null or not is_instance_valid(_goal_banner_overlay):
		_set_gameplay_hud_hidden(false)


func _set_gameplay_hud_hidden(hide: bool) -> void:
	var hud := get_node_or_null("HUD")
	if not hud:
		return
	if hide:
		if _hud_is_hidden:
			return
		_hud_is_hidden = true
		_hidden_hud_nodes.clear()
		const KEEP_NAMES := [
			"DamageFlash", "HeavinessOverlay", "BatteryLowOverlay",
			"DeathScreen", "GoalBannerOverlay", "CountdownOverlay",
			"PauseMenu", "CalibrationWizard", "MatchEndUI",
			"InGameScoreboard", "EndGameScoreboard", "TeamSelectScreen",
		]
		for ch in hud.get_children():
			if ch is CanvasItem and ch.visible and not (ch.name in KEEP_NAMES):
				ch.visible = false
				_hidden_hud_nodes.append(ch)
	else:
		if not _hud_is_hidden:
			return
		_hud_is_hidden = false
		for ch in _hidden_hud_nodes:
			if is_instance_valid(ch):
				ch.visible = true
		_hidden_hud_nodes.clear()
		if mod_hud and mod_hud.has_method("_apply_system_info_visibility"):
			mod_hud._apply_system_info_visibility()
		if simple_flight_hud:
			_apply_simple_flight_hud()

func _ensure_simple_flight_exit_hint(hud: Node) -> void:
	if _simple_flight_exit_panel != null and is_instance_valid(_simple_flight_exit_panel):
		return
	var panel := PanelContainer.new()
	panel.name = "SimpleFlightExitHint"
	panel.theme = HUD_UI_THEME
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -16.0
	panel.offset_right = -16.0
	panel.offset_top = 14.0
	panel.offset_bottom = 44.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	var sb := _make_hud_chamfer_style(Color(UI.BORDER_DEFAULT.r, UI.BORDER_DEFAULT.g, UI.BORDER_DEFAULT.b, 0.75), 1.5, UI.CUT_SM, true, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.78))
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.name = "LblExitHint"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(lbl)

	hud.add_child(panel)
	_simple_flight_exit_panel = panel
	_simple_flight_exit_lbl = lbl

func _update_simple_flight_exit_hint() -> void:
	var hud := get_node_or_null("HUD")
	if hud == null:
		return
	if not simple_flight_hud or simple_flight_exit_hint.strip_edges().is_empty():
		if _simple_flight_exit_panel and is_instance_valid(_simple_flight_exit_panel):
			_simple_flight_exit_panel.visible = false
		return
	_ensure_simple_flight_exit_hint(hud)
	if _simple_flight_exit_lbl and is_instance_valid(_simple_flight_exit_lbl):
		_simple_flight_exit_lbl.text = I18nScript.t(simple_flight_exit_hint)
	if _simple_flight_exit_panel and is_instance_valid(_simple_flight_exit_panel):
		_simple_flight_exit_panel.visible = true
		var min_sz: Vector2 = _simple_flight_exit_panel.get_combined_minimum_size()
		var margin_r: float = 16.0
		var margin_t: float = 14.0
		var h: float = maxf(30.0, min_sz.y)
		_simple_flight_exit_panel.anchor_left = 1.0
		_simple_flight_exit_panel.anchor_right = 1.0
		_simple_flight_exit_panel.anchor_top = 0.0
		_simple_flight_exit_panel.anchor_bottom = 0.0
		_simple_flight_exit_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_simple_flight_exit_panel.offset_right = -margin_r
		_simple_flight_exit_panel.offset_left = -margin_r - min_sz.x
		_simple_flight_exit_panel.offset_top = margin_t
		_simple_flight_exit_panel.offset_bottom = margin_t + h

func _apply_simple_flight_hud() -> void:
	var hud := get_node_or_null("HUD")
	if hud == null:
		return
	if mod_hud and mod_hud.has_method("set_simple_flight_mode"):
		mod_hud.set_simple_flight_mode(simple_flight_hud)
	var xh_node := hud.get_node_or_null("Reticle/CrosshairView")
	if xh_node and xh_node.has_method("set_duel_team"):
		xh_node.set_duel_team("" if simple_flight_hud else current_team)
	var wp_node := hud.get_node_or_null("BaseWaypointMarkers")
	if wp_node:
		var wp_vis: bool = (not simple_flight_hud) and GameRules.has_ball_and_goals()
		wp_node.visible = wp_vis
		wp_node.set_process(wp_vis)
	_apply_hud_frame_visibility()
	_update_simple_flight_exit_hint()
	if not simple_flight_hud:
		if _hp_bottom_widget and is_instance_valid(_hp_bottom_widget):
			_hp_bottom_widget.visible = true
		if team_score_ui and is_instance_valid(team_score_ui) and team_score_ui.get_parent():
			team_score_ui.get_parent().visible = GameRules.is_football()
		if _duel_hud_root and is_instance_valid(_duel_hud_root):
			_duel_hud_root.visible = GameRules.is_duel()
		if kill_feed and is_instance_valid(kill_feed):
			kill_feed.visible = true
		if mod_chat and "_chat_root" in mod_chat and is_instance_valid(mod_chat._chat_root) and mod_chat.has_method("_apply_chat_settings"):
			mod_chat._apply_chat_settings()
		return
	var hp_container := hud.get_node_or_null("HealthBarUI")
	if hp_container:
		hp_container.visible = false
	if _hp_bottom_widget and is_instance_valid(_hp_bottom_widget):
		_hp_bottom_widget.visible = true
	if energy_cargo_ui and is_instance_valid(energy_cargo_ui):
		energy_cargo_ui.visible = false
	if lbl_energy_cargo and is_instance_valid(lbl_energy_cargo):
		lbl_energy_cargo.visible = false
	if bar_energy_cargo and is_instance_valid(bar_energy_cargo):
		bar_energy_cargo.visible = false
	if _ball_pointer_label and is_instance_valid(_ball_pointer_label):
		_ball_pointer_label.visible = false
	if team_score_ui and is_instance_valid(team_score_ui) and team_score_ui.get_parent():
		team_score_ui.get_parent().visible = false
	if _duel_hud_root and is_instance_valid(_duel_hud_root):
		_duel_hud_root.visible = false
	if _duel_role_banner and is_instance_valid(_duel_role_banner):
		_duel_role_banner.visible = false
	if _duel_opp_dead_banner and is_instance_valid(_duel_opp_dead_banner):
		_duel_opp_dead_banner.visible = false
	if _duel_slowdown_panel and is_instance_valid(_duel_slowdown_panel):
		_duel_slowdown_panel.visible = false
	if _duel_zone_fog_rect and is_instance_valid(_duel_zone_fog_rect):
		_duel_zone_fog_rect.visible = false
	if _duel_zone_mesh and is_instance_valid(_duel_zone_mesh):
		_duel_zone_mesh.visible = false
	if channeling_ui and is_instance_valid(channeling_ui):
		channeling_ui.visible = false
	if _anti_bus_panel and is_instance_valid(_anti_bus_panel):
		_anti_bus_panel.visible = false
	if match_end_ui and is_instance_valid(match_end_ui):
		match_end_ui.visible = false
	if team_select_screen and is_instance_valid(team_select_screen):
		team_select_screen.visible = false
	if in_game_scoreboard and is_instance_valid(in_game_scoreboard):
		in_game_scoreboard.visible = false
	if end_game_scoreboard and is_instance_valid(end_game_scoreboard):
		end_game_scoreboard.visible = false
	if kill_feed and is_instance_valid(kill_feed):
		kill_feed.visible = false
	if _heaviness_overlay and is_instance_valid(_heaviness_overlay):
		_heaviness_overlay.visible = false
	if _battery_overlay and is_instance_valid(_battery_overlay):
		_battery_overlay.visible = false
	if _carry_vig_rect and is_instance_valid(_carry_vig_rect):
		_carry_vig_rect.visible = false
	if teammate_nicks_container and is_instance_valid(teammate_nicks_container):
		teammate_nicks_container.visible = false
	if _open_center_lbl and is_instance_valid(_open_center_lbl):
		_open_center_lbl.visible = false
	if mod_chat and "_chat_root" in mod_chat and is_instance_valid(mod_chat._chat_root):
		if allow_chat_in_simple_hud and mod_chat.has_method("_apply_chat_settings"):
			mod_chat._apply_chat_settings()
		else:
			mod_chat._chat_root.visible = false
	var carry_ring := hud.get_node_or_null("Reticle/CarryRing")
	if carry_ring:
		carry_ring.visible = false
	var ball_arrow := hud.get_node_or_null("Reticle/BallDirArrow")
	if ball_arrow:
		ball_arrow.set("active", false)
		ball_arrow.visible = false
	for banner_name in ["WarmupBanner", "GoalBannerOverlay", "CountdownOverlay", "HalfTimeTopBanner"]:
		var b_node := hud.get_node_or_null(banner_name)
		if b_node:
			b_node.visible = false

func _ensure_stylish_hp_bar() -> void:
	var hud = get_node_or_null("HUD")
	if not hud:
		return

	# Скрываем старую полоску здоровья справа сверху
	var hp_container = hud.get_node_or_null("HealthBarUI")
	if hp_container:
		hp_container.visible = false
	if hp_bar:
		hp_bar.visible = false
	if lbl_hp:
		lbl_hp.visible = false

	_setup_hp_bottom_widget()
	_ensure_hud_frame_overlay()

func _ensure_hud_frame_overlay() -> void:
	var hud = get_node_or_null("HUD")
	if not hud or _hud_frame_overlay:
		return
	_hud_frame_overlay = Control.new()
	_hud_frame_overlay.name = "HudFrameOverlay"
	_hud_frame_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_frame_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_frame_overlay.draw.connect(_on_draw_hud_frame)
	hud.add_child(_hud_frame_overlay)
	hud.move_child(_hud_frame_overlay, 0)
	_apply_hud_frame_visibility()
	var ss = get_node_or_null("/root/SettingsService")
	if ss and ss.has_signal("hud_visual_settings_changed"):
		if not ss.hud_visual_settings_changed.is_connected(_apply_hud_frame_visibility):
			ss.hud_visual_settings_changed.connect(_apply_hud_frame_visibility)

func _apply_hud_frame_visibility() -> void:
	if not _hud_frame_overlay or not is_instance_valid(_hud_frame_overlay):
		return
	if simple_flight_hud:
		_hud_frame_overlay.visible = false
		return
	var ss = get_node_or_null("/root/SettingsService")
	_hud_frame_overlay.visible = ss.hud_frame_enabled if ss else true
	if _hud_frame_overlay.visible:
		_hud_frame_overlay.queue_redraw()

func _on_draw_hud_frame() -> void:
	if not _hud_frame_overlay:
		return
	var sz: Vector2 = _hud_frame_overlay.size
	var w: float = sz.x
	var h: float = sz.y
	if w < 100.0 or h < 100.0:
		return
	var pad: float = 14.0
	var arm_len: float = 68.0
	var arm_short: float = 52.0
	var col_gray := Color(0.55, 0.60, 0.68, 0.42)
	var col_dark := Color(0.18, 0.21, 0.26, 0.65)
	var col_lime := Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.90)
	var font: Font = _hud_frame_overlay.get_theme_default_font()

	# 4 угловых техно-элемента (верх-лево, верх-право, низ-лево, низ-право)
	var corners := [
		{"origin": Vector2(pad, pad), "sx": 1.0, "sy": 1.0, "tag": "SYS: OK"},
		{"origin": Vector2(w - pad, pad), "sx": -1.0, "sy": 1.0, "tag": "FPV-01"},
		{"origin": Vector2(pad, h - pad), "sx": 1.0, "sy": -1.0, "tag": "H-04"},
		{"origin": Vector2(w - pad, h - pad), "sx": -1.0, "sy": -1.0, "tag": "ACID VOLT"},
	]
	for c in corners:
		var o: Vector2 = c["origin"]
		var sx: float = c["sx"]
		var sy: float = c["sy"]
		var p_diag_a := o + Vector2(sx * 14.0, 0.0)
		var p_diag_b := o + Vector2(0.0, sy * 14.0)
		var poly := PackedVector2Array([
			o + Vector2(sx * arm_len, 0.0),
			o + Vector2(sx * (arm_len - 8.0), sy * 7.0),
			o + Vector2(sx * 16.0, sy * 7.0),
			o + Vector2(sx * 7.0, sy * 16.0),
			o + Vector2(sx * 7.0, sy * (arm_short - 8.0)),
			o + Vector2(0.0, sy * arm_short),
			p_diag_b,
			p_diag_a,
		])
		_hud_frame_overlay.draw_colored_polygon(poly, col_dark)
		_hud_frame_overlay.draw_polyline(PackedVector2Array([
			o + Vector2(sx * arm_len, 0.0),
			p_diag_a,
			p_diag_b,
			o + Vector2(0.0, sy * arm_short),
		]), col_gray, 1.5)
		# Лаймовый угловой треугольник и штрихи
		var tri := PackedVector2Array([o, o + Vector2(sx * 7.0, 0.0), o + Vector2(0.0, sy * 7.0)])
		_hud_frame_overlay.draw_colored_polygon(tri, col_lime)
		_hud_frame_overlay.draw_line(o + Vector2(sx * (arm_len + 8.0), 0.0), o + Vector2(sx * (arm_len + 20.0), 0.0), col_lime, 2.0)
		_hud_frame_overlay.draw_line(o + Vector2(0.0, sy * (arm_short + 8.0)), o + Vector2(0.0, sy * (arm_short + 20.0)), col_lime, 2.0)
		if font:
			var tag: String = c["tag"]
			var t_sz := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
			var tx: float = o.x + 18.0 if sx > 0.0 else o.x - 18.0 - t_sz.x
			var ty: float = o.y + 22.0 if sy > 0.0 else o.y - 12.0
			_hud_frame_overlay.draw_string(font, Vector2(tx, ty), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.80, 0.86, 0.45))

	# 4 центральных маркера по краям (верх, низ, лево, право)
	var cx: float = w * 0.5
	var cy: float = h * 0.5
	# Верх
	_hud_frame_overlay.draw_colored_polygon(PackedVector2Array([Vector2(cx, pad + 10.0), Vector2(cx - 4.5, pad + 17.0), Vector2(cx + 4.5, pad + 17.0)]), col_lime)
	# Низ
	_hud_frame_overlay.draw_colored_polygon(PackedVector2Array([Vector2(cx, h - pad - 10.0), Vector2(cx - 4.5, h - pad - 17.0), Vector2(cx + 4.5, h - pad - 17.0)]), col_lime)
	# Лево
	_hud_frame_overlay.draw_colored_polygon(PackedVector2Array([Vector2(pad + 17.0, cy), Vector2(pad + 10.0, cy - 4.5), Vector2(pad + 10.0, cy + 4.5)]), col_lime)
	# Право
	_hud_frame_overlay.draw_colored_polygon(PackedVector2Array([Vector2(w - pad - 17.0, cy), Vector2(w - pad - 10.0, cy - 4.5), Vector2(w - pad - 10.0, cy + 4.5)]), col_lime)

func _setup_hp_bottom_widget() -> void:
	var hud = get_node_or_null("HUD")
	if not hud or _hp_bottom_widget:
		return

	var panel = PanelContainer.new()
	panel.name = "HealthWidgetBottomRight"
	panel.theme = HUD_UI_THEME
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -274.0
	panel.offset_right = -24.0
	panel.offset_top = -140.0
	panel.offset_bottom = -28.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p_style := _make_hud_chamfer_style(UI.BORDER_DEFAULT, 1.5, 10.0, true)
	p_style.content_margin_left = 10.0
	p_style.content_margin_right = 10.0
	p_style.content_margin_top = 8.0
	p_style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", p_style)
	hud.add_child(panel)
	_hp_bottom_widget = panel

	var root_vb = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 5)
	root_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(root_vb)

	var top_hb = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 10)
	top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vb.add_child(top_hb)

	# Слева — иконка квадрокоптера с вращающимися пропеллерами
	var prop_box = PanelContainer.new()
	prop_box.custom_minimum_size = Vector2(62, 62)
	prop_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prop_st := _make_hud_chamfer_style(Color(UI.BORDER_DEFAULT.r, UI.BORDER_DEFAULT.g, UI.BORDER_DEFAULT.b, 0.55), 1.0, 6.0, true, Color(0.05, 0.06, 0.08, 0.55))
	prop_st.content_margin_left = 3.0
	prop_st.content_margin_right = 3.0
	prop_st.content_margin_top = 3.0
	prop_st.content_margin_bottom = 3.0
	prop_box.add_theme_stylebox_override("panel", prop_st)
	top_hb.add_child(prop_box)

	_hp_bottom_prop = Control.new()
	_hp_bottom_prop.name = "PropellerIcon"
	_hp_bottom_prop.custom_minimum_size = Vector2(54, 54)
	_hp_bottom_prop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bottom_prop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hp_bottom_prop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bottom_prop.draw.connect(_on_draw_propeller)
	prop_box.add_child(_hp_bottom_prop)

	# Справа — крупная цифра здоровья на всю область и компактный бейдж HP сверху справа
	var right_box = Control.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_box.custom_minimum_size = Vector2(140, 68)
	right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hb.add_child(right_box)

	_hp_bottom_label = Label.new()
	_hp_bottom_label.name = "LblHpNum"
	_hp_bottom_label.text = "100"
	_hp_bottom_label.theme_type_variation = &"LabelHudNumber"
	_hp_bottom_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_bottom_label.offset_left = -8.0
	_hp_bottom_label.offset_top = -3.0
	_hp_bottom_label.offset_right = -12.0
	_hp_bottom_label.offset_bottom = 0.0
	_hp_bottom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_bottom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_bottom_label.add_theme_font_size_override("font_size", 64)
	_hp_bottom_label.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_hp_bottom_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_box.add_child(_hp_bottom_label)

	var hp_badge = PanelContainer.new()
	hp_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hp_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hp_badge.offset_left = -28.0
	hp_badge.offset_right = 0.0
	hp_badge.offset_top = -2.0
	hp_badge.offset_bottom = 14.0
	hp_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_st := ChamferStyleBox.new()
	badge_st.fill_color = UI.ACCENT_SECONDARY
	badge_st.border_width = 0.0
	badge_st.cut_size = UI.CUT_XS
	badge_st.corner_brackets = false
	badge_st.content_margin_left = 6.0
	badge_st.content_margin_right = 6.0
	badge_st.content_margin_top = 0.0
	badge_st.content_margin_bottom = 0.0
	hp_badge.add_theme_stylebox_override("panel", badge_st)
	var hp_badge_lbl = Label.new()
	hp_badge_lbl.text = "HP"
	hp_badge_lbl.add_theme_font_size_override("font_size", 10)
	hp_badge_lbl.add_theme_color_override("font_color", UI.TEXT_ON_ACCENT)
	hp_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_badge.add_child(hp_badge_lbl)
	right_box.add_child(hp_badge)

	# Подписи и сегментированная полоса HP снизу
	var meta_row = HBoxContainer.new()
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vb.add_child(meta_row)

	var lbl_hs = Label.new()
	lbl_hs.text = "HEALTH STATUS"
	lbl_hs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_hs.add_theme_font_size_override("font_size", 8)
	lbl_hs.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl_hs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(lbl_hs)

	var lbl_h04 = Label.new()
	lbl_h04.text = "H-04"
	lbl_h04.add_theme_font_size_override("font_size", 8)
	lbl_h04.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl_h04.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(lbl_h04)

	_hp_seg_bar = Control.new()
	_hp_seg_bar.name = "HpSegments"
	_hp_seg_bar.custom_minimum_size = Vector2(0, 12)
	_hp_seg_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_seg_bar.draw.connect(_on_draw_hp_segments)
	root_vb.add_child(_hp_seg_bar)

	var ss = get_node_or_null("/root/SettingsService")
	if ss and ss.has_signal("hud_hp_settings_changed"):
		if not ss.hud_hp_settings_changed.is_connected(_apply_hp_bottom_scale):
			ss.hud_hp_settings_changed.connect(_apply_hp_bottom_scale)
	if ss and ss.has_signal("hud_visual_settings_changed"):
		if not ss.hud_visual_settings_changed.is_connected(_apply_hud_alpha_settings):
			ss.hud_visual_settings_changed.connect(_apply_hud_alpha_settings)
	var vp := get_viewport()
	if vp and not vp.size_changed.is_connected(_apply_hud_alpha_settings):
		vp.size_changed.connect(_apply_hud_alpha_settings)
	_apply_hud_alpha_settings()

func _get_hud_viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp:
		var sz: Vector2 = vp.get_visible_rect().size
		if sz.x > 1.0 and sz.y > 1.0:
			return sz
	return Vector2(1920.0, 1080.0)

func _apply_hud_widget_layout(ctrl: Control, wid: String, ss: Node, vp_size: Vector2, base_l: float, base_r: float, base_t: float, base_b: float, anchor_x: float, anchor_y: float, pivot: Vector2) -> void:
	if not ctrl or not is_instance_valid(ctrl):
		return
	var cfg: Dictionary = ss.get_hud_widget_cfg(wid) if ss.has_method("get_hud_widget_cfg") else {"scale": 1.0, "alpha": 1.0, "offset": Vector2.ZERO}
	var sc: float = clampf(float(cfg.get("scale", 1.0)), 0.5, 2.0)
	var al: float = clampf(float(cfg.get("alpha", 1.0)), 0.1, 1.0)
	var off_raw: Vector2 = ss.virtual_offset_to_viewport(cfg.get("offset", Vector2.ZERO), vp_size) if ss.has_method("virtual_offset_to_viewport") else Vector2.ZERO
	var base_pos := Vector2(vp_size.x * anchor_x + base_l, vp_size.y * anchor_y + base_t)
	var base_size := Vector2(base_r - base_l, base_b - base_t)
	var off: Vector2 = ss.clamp_control_offset_to_viewport(base_pos, base_size, pivot, sc, off_raw, vp_size) if ss.has_method("clamp_control_offset_to_viewport") else Vector2.ZERO
	ctrl.modulate.a = al
	ctrl.pivot_offset = pivot
	ctrl.scale = Vector2(sc, sc)
	ctrl.offset_left = base_l + off.x
	ctrl.offset_right = base_r + off.x
	ctrl.offset_top = base_t + off.y
	ctrl.offset_bottom = base_b + off.y

func _apply_hud_alpha_settings() -> void:
	var ss = get_node_or_null("/root/SettingsService")
	if not ss:
		return
	var vp_size: Vector2 = _get_hud_viewport_size()
	_apply_hud_widget_layout(_hp_bottom_widget, "hp", ss, vp_size, -274.0, -24.0, -140.0, -28.0, 1.0, 1.0, Vector2(250.0, 112.0))
	if team_score_ui and is_instance_valid(team_score_ui) and team_score_ui.get_parent():
		var fb_panel := team_score_ui.get_parent() as Control
		_apply_hud_widget_layout(fb_panel, "football_score", ss, vp_size, 16.0, 116.0, -130.0, 130.0, 0.0, 0.5, Vector2(0.0, 130.0))
	if _duel_hud_root and is_instance_valid(_duel_hud_root):
		_duel_hud_root.modulate.a = 1.0
		_apply_hud_widget_layout(_duel_self_panel, "duel_self", ss, vp_size, -254.0, -90.0, -94.0, -32.0, 0.5, 1.0, Vector2(82.0, 31.0))
		_apply_hud_widget_layout(_duel_opp_panel, "duel_opp", ss, vp_size, 90.0, 254.0, -94.0, -32.0, 0.5, 1.0, Vector2(82.0, 31.0))
		_apply_hud_widget_layout(_duel_timer_panel, "duel_timer", ss, vp_size, -52.0, 52.0, -132.0, -102.0, 0.5, 1.0, Vector2(52.0, 15.0))
		if _duel_bounty_panel and is_instance_valid(_duel_bounty_panel):
			var b_cfg: Dictionary = ss.get_hud_widget_cfg("duel_bounty") if ss.has_method("get_hud_widget_cfg") else {"scale": 1.0, "alpha": ss.hud_alpha_duel_score, "offset": Vector2.ZERO}
			var b_off_v: Vector2 = b_cfg.get("offset", Vector2.ZERO)
			var use_right: bool = _duel_bounty_is_right or not b_off_v.is_zero_approx()
			var b_l: float = 98.0 if use_right else -200.0
			var b_r: float = 200.0 if use_right else -98.0
			_apply_hud_widget_layout(_duel_bounty_panel, "duel_bounty", ss, vp_size, b_l, b_r, -132.0, -100.0, 0.5, 1.0, Vector2(51.0, 16.0))
		_apply_hud_widget_layout(_duel_slowdown_panel, "duel_slowdown", ss, vp_size, -88.0, -16.0, -115.0, 115.0, 1.0, 0.5, Vector2(72.0, 115.0))

func _apply_hp_bottom_scale() -> void:
	_apply_hud_alpha_settings()

func _get_current_hp_color() -> Color:
	var ratio = clampf(current_hp / maxf(1.0, MAX_HP), 0.0, 1.0)
	var col_green = UI.ACCENT_PRIMARY
	var col_orange = Color(1.0, 0.65, 0.12)
	var col_red = Color(0.95, 0.22, 0.22)
	if ratio >= 0.5:
		var t = (ratio - 0.5) * 2.0
		return col_orange.lerp(col_green, t)
	else:
		var t = ratio * 2.0
		return col_red.lerp(col_orange, t)

func _on_draw_hp_segments() -> void:
	if not _hp_seg_bar:
		return
	var sz: Vector2 = _hp_seg_bar.size
	var num_segs: int = 12
	var gap: float = 3.5
	var skew: float = 4.0
	var seg_w: float = maxf(4.0, (sz.x - skew - gap * float(num_segs - 1)) / float(num_segs))
	var ratio: float = clampf(current_hp / maxf(1.0, MAX_HP), 0.0, 1.0)
	var filled_count: int = int(ceil(ratio * float(num_segs)))
	if current_hp <= 0.0:
		filled_count = 0
	var active_col: Color = _get_current_hp_color()
	var empty_col := Color(0.22, 0.25, 0.30, 0.45)

	for i in range(num_segs):
		var x0: float = float(i) * (seg_w + gap)
		var poly := PackedVector2Array([
			Vector2(x0 + skew, 0.0),
			Vector2(x0 + skew + seg_w, 0.0),
			Vector2(x0 + seg_w, sz.y),
			Vector2(x0, sz.y),
		])
		_hp_seg_bar.draw_colored_polygon(poly, active_col if i < filled_count else empty_col)

func _on_draw_propeller() -> void:
	if not _hp_bottom_prop:
		return
	var center: Vector2 = _hp_bottom_prop.size * 0.5
	var col: Color = _get_current_hp_color()
	var col_dark: Color = col.darkened(0.32)
	var duct_offset: float = 12.5
	var duct_r: float = 9.5

	# 4 октагональных защитных кольца квадрокоптера и X-рама
	var arm_dirs := [
		Vector2(-1, -1).normalized(),
		Vector2(1, -1).normalized(),
		Vector2(1, 1).normalized(),
		Vector2(-1, 1).normalized(),
	]
	for idx in range(4):
		var c_pos: Vector2 = center + arm_dirs[idx] * (duct_offset * 1.4142)
		# Октагональное защитное кольцо
		var oct_pts := PackedVector2Array()
		for k in range(8):
			var a: float = float(k) * (TAU / 8.0) + (TAU / 16.0)
			oct_pts.append(c_pos + Vector2(cos(a), sin(a)) * duct_r)
		oct_pts.append(oct_pts[0])
		_hp_bottom_prop.draw_polyline(oct_pts, col, 1.8)

		# Луч X-рамы к мотору
		_hp_bottom_prop.draw_line(center, c_pos, col_dark, 2.8)

		# Вращающийся 2-лопастной пропеллер внутри каждого кольца (чередуем направление вращения)
		var dir_sign: float = 1.0 if (idx % 2 == 0) else -1.0
		var p_ang: float = _hp_prop_angle * dir_sign + float(idx) * 0.7
		var blade_dir := Vector2(cos(p_ang), sin(p_ang))
		var blade_r: float = duct_r * 0.78
		_hp_bottom_prop.draw_line(c_pos - blade_dir * blade_r, c_pos + blade_dir * blade_r, col.lightened(0.25), 2.4)
		_hp_bottom_prop.draw_circle(c_pos, 2.0, Color(0.95, 0.98, 1.0))

	# Центральный узел рамы дрона
	_hp_bottom_prop.draw_circle(center, 5.2, col)
	_hp_bottom_prop.draw_circle(center, 2.4, Color(0.08, 0.10, 0.12))

func update_hp_display() -> void:
	var hp_int = int(round(current_hp))
	var low_hp: bool = (current_hp <= 30.0 and current_hp > 0.0 and not is_dead)
	_last_hp_shown = hp_int
	_last_hp_dead_shown = is_dead
	_last_hp_low_shown = low_hp
	var col = _get_current_hp_color()

	if _hp_bottom_label:
		_hp_bottom_label.text = "%d" % hp_int
		var text_col: Color = UI.TEXT_PRIMARY if current_hp > 30.0 else col
		_hp_bottom_label.add_theme_color_override("font_color", text_col)
	if _hp_bottom_prop and _hp_bottom_prop.is_inside_tree():
		_hp_bottom_prop.queue_redraw()
	if _hp_seg_bar and _hp_seg_bar.is_inside_tree():
		_hp_seg_bar.queue_redraw()

	if lbl_hp:
		lbl_hp.visible = false
	if hp_bar:
		hp_bar.visible = false

	# Пульсация критического урона при HP < 30%
	if low_hp:
		_set_damage_fx_low_hp(clampf((30.0 - current_hp) / 30.0, 0.25, 1.0))
	else:
		_set_damage_fx_low_hp(0.0)

# ==============================================================================
# Экранные эффекты урона и FPV-помех
# ==============================================================================

func _ensure_damage_fx_overlay() -> void:
	if _damage_fx_overlay:
		return
	var hud = get_node_or_null("HUD")
	if not hud:
		return
	_damage_fx_overlay = ColorRect.new()
	_damage_fx_overlay.name = "DamageFxOverlay"
	_damage_fx_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_fx_overlay.anchor_right = 1.0
	_damage_fx_overlay.anchor_bottom = 1.0
	_damage_fx_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_fx_overlay.visible = true # Разогрев шейдера со старта без фриза при ударе/смерти (шейдер сам делает discard при 0)

	if DAMAGE_SCREEN_SHADER:
		_damage_shader_mat = ShaderMaterial.new()
		_damage_shader_mat.shader = DAMAGE_SCREEN_SHADER
		_damage_shader_mat.set_shader_parameter("vignette_intensity", 0.0)
		_damage_shader_mat.set_shader_parameter("glitch_intensity", 0.0)
		_damage_shader_mat.set_shader_parameter("low_hp_pulse", 0.0)
		_damage_fx_overlay.material = _damage_shader_mat

	hud.add_child(_damage_fx_overlay)
	var flash_idx = damage_flash.get_index() if damage_flash else 0
	hud.move_child(_damage_fx_overlay, flash_idx + 1)
	if get_tree():
		get_tree().create_timer(0.1).timeout.connect(func() -> void:
			if is_instance_valid(self):
				_check_damage_fx_visibility()
		)

func _check_damage_fx_visibility() -> void:
	if not _damage_fx_overlay or not _damage_shader_mat:
		return
	var vig := float(_damage_shader_mat.get_shader_parameter("vignette_intensity"))
	var glitch := float(_damage_shader_mat.get_shader_parameter("glitch_intensity"))
	var low_hp := float(_damage_shader_mat.get_shader_parameter("low_hp_pulse"))
	_damage_fx_overlay.visible = (vig > 0.0001 or glitch > 0.0001 or low_hp > 0.0001)

func _set_damage_fx_low_hp(strength: float) -> void:
	_ensure_damage_fx_overlay()
	if not _damage_shader_mat or not _damage_fx_overlay:
		return
	_damage_shader_mat.set_shader_parameter("low_hp_pulse", strength)
	_check_damage_fx_visibility()

func _trigger_damage_screen_effects(amount: float) -> void:
	# 1. Травма камеры (Camera Shake)
	var trauma_add = clampf(amount / 35.0, 0.25, 0.85)
	_camera_trauma = clampf(_camera_trauma + trauma_add, 0.0, 1.0)

	# 2. Шейдерные эффекты на экране
	_ensure_damage_fx_overlay()
	if not _damage_shader_mat or not _damage_fx_overlay:
		return

	_damage_fx_overlay.visible = true

	var vig_strength = clampf(amount / 40.0, 0.35, 1.0)
	var glitch_strength = clampf(amount / 30.0, 0.2, 1.0) if amount > 5.0 else 0.0

	_damage_shader_mat.set_shader_parameter("vignette_intensity", vig_strength)
	_damage_shader_mat.set_shader_parameter("glitch_intensity", glitch_strength)

	if _damage_fx_tween and _damage_fx_tween.is_valid():
		_damage_fx_tween.kill()

	_damage_fx_tween = create_tween()
	_damage_fx_tween.set_parallel(true)
	# FPV-глитч помех затухает быстрее (0.22с) — резкий аналоговый импульс
	_damage_fx_tween.tween_property(_damage_shader_mat, "shader_parameter/glitch_intensity", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Красная виньетка держится чуть дольше (0.38с)
	_damage_fx_tween.tween_property(_damage_shader_mat, "shader_parameter/vignette_intensity", 0.0, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_damage_fx_tween.chain().tween_callback(func():
		_check_damage_fx_visibility()
	)

func _process_camera_shake(delta: float) -> void:
	if not camera:
		return
	if is_dead or (mod_replay and mod_replay._replay_active):
		if camera.h_offset != 0.0 or camera.v_offset != 0.0 or camera.rotation_degrees.z != 0.0:
			camera.h_offset = 0.0
			camera.v_offset = 0.0
			camera.rotation_degrees.z = 0.0
			camera.rotation_degrees.x = camera_tilt_angle
		return

	if _camera_trauma <= 0.001:
		_camera_trauma = 0.0
		if camera.h_offset != 0.0 or camera.v_offset != 0.0 or camera.rotation_degrees.z != 0.0:
			camera.h_offset = 0.0
			camera.v_offset = 0.0
			camera.rotation_degrees.z = 0.0
			camera.rotation_degrees.x = camera_tilt_angle
		return

	_camera_trauma = maxf(0.0, _camera_trauma - _camera_shake_decay * delta)
	var shake = _camera_trauma * _camera_trauma
	_camera_shake_time += delta * 45.0

	var max_offset: float = 0.035
	var max_roll: float = 3.0
	var max_pitch: float = 1.8

	camera.h_offset = sin(_camera_shake_time * 1.3) * max_offset * shake
	camera.v_offset = cos(_camera_shake_time * 1.7) * max_offset * shake
	camera.rotation_degrees.z = sin(_camera_shake_time * 2.1) * max_roll * shake
	camera.rotation_degrees.x = camera_tilt_angle + cos(_camera_shake_time * 1.9) * max_pitch * shake

func setup_charge_ui() -> void:
	pass

func update_charge_display() -> void:
	pass

func set_class(_new_class = null) -> void:
	pass

func get_class_def() -> Resource:
	return null

func take_damage(amount: float, type: int = 0, impact_speed: float = -1.0) -> void:
	if is_dead or amount <= 0.0:
		return
	if GameRules.current_phase == GameRules.MatchPhase.GOAL_PAUSED:
		return
	# Тренировочная опция: бесконечный HP (ТЗ Задача 7)
	var ss = settings_service if settings_service else get_settings()
	if force_infinite_hp or (not GameRules.is_freeze_tag() and ss and ss.has_method("solo_opt") and ss.solo_opt("infinite_hp")):
		var sfx_inf = get_node_or_null("/root/SfxService")
		if sfx_inf and sfx_inf.has_method("play_damage"):
			sfx_inf.play_damage(impact_speed)
		_trigger_damage_screen_effects(amount)
		if damage_flash:
			damage_flash.color = Color(0.85, 0.1, 0.1, clamp(amount / 60.0, 0.12, 0.35))
			var tween = create_tween()
			tween.tween_property(damage_flash, "color:a", 0.0, 0.25)
		return
	if player_state:
		player_state.is_in_home_base = is_in_home_base
		player_state.invulnerability_timer = spawn_protection_time
		var hp_before: float = player_state.current_hp
		var killed = player_state.take_damage(amount, type as PlayerState.DamageType)
		if player_state.current_hp < hp_before:
			var sfx_d = get_node_or_null("/root/SfxService")
			if sfx_d and sfx_d.has_method("play_damage"):
				sfx_d.play_damage(impact_speed)
		current_hp = player_state.current_hp
		update_hp_display()
		_trigger_damage_screen_effects(amount)
		if damage_flash:
			damage_flash.color = Color(0.85, 0.1, 0.1, clamp(amount / 60.0, 0.18, 0.5))
			var tween = create_tween()
			tween.tween_property(damage_flash, "color:a", 0.0, 0.25)
		if killed or current_hp <= 0.0:
			die()
	else:
		if spawn_protection_time > 0.0 or is_in_home_base:
			return
		current_hp = max(0.0, current_hp - amount)
		update_hp_display()
		_trigger_damage_screen_effects(amount)
		if damage_flash:
			damage_flash.color = Color(0.85, 0.1, 0.1, clamp(amount / 60.0, 0.18, 0.5))
			var tween = create_tween()
			tween.tween_property(damage_flash, "color:a", 0.0, 0.25)
		if current_hp <= 0.0:
			die()

func die() -> void:
	if is_dead:
		return
	is_dead = true
	_spawn_stand_active = false
	velocity = Vector3.ZERO
	if _drone_sound:
		_drone_sound.stop_sound()
	_sfx("play_death")
	_trigger_damage_screen_effects(80.0)
	_set_damage_fx_low_hp(0.0)
	DroneModelBuilderScript.spawn_explosion(get_parent() if get_parent() else self, global_position, false)
	var is_duel_mode: bool = GameRules.is_duel()
	var resp_delay: float = GameRules.FREE_FLIGHT_RESPAWN_SEC if GameRules.is_free_flight() else (GameRules.get_duel_respawn_delay() if is_duel_mode else GameRules.RESPAWN_DELAY_SEC)
	if player_state:
		player_state.die(resp_delay)
		stat_deaths = player_state.deaths
	else:
		stat_deaths += 1
	if is_inside_tree() and has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		if nm.players.has(nm.my_peer_id):
			nm.players[nm.my_peer_id].stat_deaths = stat_deaths
		if nm.is_network_active:
			if nm.has_method("notify_player_died"):
				nm.notify_player_died(nm.my_peer_id, 0)
			else:
				nm.rpc("rpc_player_died", nm.my_peer_id, 0)
		elif kill_feed:
			kill_feed.add_event(-1, net_peer_id, "wall")
	current_hp = 0.0
	respawn_timer = resp_delay
	death_replay_started = false
	if mod_replay and not is_duel_mode and not GameRules.is_free_flight():
		mod_replay._on_drone_crashed()
	if mod_demo:
		mod_demo.add_event("death", net_peer_id, -1, global_position, I18nScript.t("Drone crash"))
	update_hp_display()
	if GameRules.is_freeze_tag():
		respawn_timer = 0.0
		var nm_ft = get_node_or_null("/root/NetworkManager")
		var is_net_ft: bool = (nm_ft != null and nm_ft.is_network_active)
		if not is_net_ft and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager) and freeze_tag_manager.has_method("mark_player_dead"):
			freeze_tag_manager.mark_player_dead(net_peer_id)
		if trail:
			trail.emitting = false
		if mod_freeze_spec:
			mod_freeze_spec.enter_dead()
		return

	var had_ball: bool = (player_state != null and player_state.has_ball)
	if player_state:
		player_state.lose_ball()

	var is_mp = has_node("/root/NetworkManager") and get_node("/root/NetworkManager").is_network_active
	if not is_mp and is_duel_mode and current_team == "orange":
		var ts_d = get_team_score_manager()
		if ts_d and ts_d.has_method("handle_duel_offline_runner_died"):
			ts_d.handle_duel_offline_runner_died()
	if not is_mp and had_ball:
		if get_tree():
			var ball = get_tree().root.find_child("FootballBall", true, false)
			if ball and ball.has_method("drop_at"):
				ball.drop_at(global_position)

	if trail:
		trail.emitting = false
	if _anti_bus_panel and is_instance_valid(_anti_bus_panel):
		_anti_bus_panel.visible = false

	if death_screen:
		death_screen.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if lbl_death_timer:
		_ensure_hud_i18n_cache()
		_last_death_timer_sec = int(ceil(respawn_timer))
		lbl_death_timer.text = _hud_txt_respawn_fmt % _last_death_timer_sec

func respawn() -> void:
	is_dead = false
	death_replay_started = false
	if mod_replay and mod_replay._replay_active:
		mod_replay._replay_stop()
	if _drone_sound:
		_drone_sound.start_sound()
	_sfx("play_respawn")
	if player_state:
		player_state.respawn()
		current_hp = player_state.current_hp
		spawn_protection_time = player_state.invulnerability_timer
	else:
		current_hp = MAX_HP
		spawn_protection_time = GameRules.RESPAWN_INVULNERABILITY_SEC
	respawn_timer = 0.0
	update_hp_display()
	if GameRules.is_duel() and not _pending_duel_role_banner_team.is_empty():
		_pending_duel_role_banner_team = ""
		_show_duel_role_banner(current_team, I18nScript.t("ROLE SWAP"))

	# Сброс эффектов урона и камеры
	_camera_trauma = 0.0
	_camera_shake_time = 0.0
	if camera:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		camera.rotation_degrees.z = 0.0
		camera.rotation_degrees.x = camera_tilt_angle
	if _damage_fx_tween and _damage_fx_tween.is_valid():
		_damage_fx_tween.kill()
	_set_damage_fx_low_hp(0.0)
	if _damage_shader_mat:
		_damage_shader_mat.set_shader_parameter("vignette_intensity", 0.0)
		_damage_shader_mat.set_shader_parameter("glitch_intensity", 0.0)
	if _damage_fx_overlay:
		_damage_fx_overlay.visible = false

	var hud = get_node_or_null("HUD")
	if hud:
		hud.visible = true

	if death_screen:
		death_screen.visible = false

	if not is_paused:
		_apply_mouse_capture()

	# В мультиплеере возрождение на свободной из 5 точек базы
	spawn_transform = _find_free_spawn_transform(current_team)
	if GameRules.is_duel():
		spawn_transform = _ensure_duel_safe_spawn(spawn_transform)
	_log_flight_info("drone_respawn", {
		"team": current_team,
		"spawn": str(spawn_transform.origin.snappedf(0.01)),
		"hp": current_hp,
	})
	reset_drone()

func _find_free_spawn_transform(team: String) -> Transform3D:
	var nm = get_node_or_null("/root/NetworkManager")
	var pref_idx: int = 0
	if nm and nm.is_network_active and nm.players.has(nm.my_peer_id):
		pref_idx = int(nm.players[nm.my_peer_id].spawn_index)
	var pref_t = _find_spawn_transform(team, pref_idx)
	if not _is_spawn_occupied(pref_t.origin):
		return pref_t
	for idx in range(5):
		if idx == pref_idx:
			continue
		var t = _find_spawn_transform(team, idx)
		if not _is_spawn_occupied(t.origin):
			return t
	return pref_t

func _is_spawn_occupied(pos: Vector3, min_dist: float = 1.5) -> bool:
	for pid in remote_drones:
		var proxy = remote_drones[pid]
		if is_instance_valid(proxy) and proxy.global_position.distance_to(pos) < min_dist:
			return true
	return false

func _on_duel_zone_synced_spawn_check(z_center: Vector3, z_rad: float, _z_r0: float = 0.0, z_active: bool = true) -> void:
	if not GameRules.is_duel() or not z_active or z_rad <= 1.0 or is_dead:
		return
	var ts = get_team_score_manager()
	if ts != null and ts.match_time > 2.5:
		return
	if global_position.distance_to(z_center) > z_rad - 1.0:
		var safe_t := _ensure_duel_safe_spawn(global_transform)
		spawn_transform = safe_t
		global_transform = safe_t
		velocity = Vector3.ZERO
		if is_inside_tree():
			reset_physics_interpolation()

func _ensure_duel_safe_spawn(orig_t: Transform3D) -> Transform3D:
	var ts = get_team_score_manager()
	if ts == null:
		return orig_t
	var shrink_active: bool = ts.duel_zone_active and ts.duel_zone_radius > 1.0
	var wall_active: bool = ("duel_wall_zone_active" in ts) and bool(ts.duel_wall_zone_active)
	if not shrink_active and not wall_active:
		return orig_t

	if wall_active:
		if CustomMapIOScript.is_point_inside_bounds(orig_t.origin, 1.0):
			return orig_t
		var h: Vector3 = CustomMapIOScript.active_bounds_size * 0.5
		var xf_b: Transform3D = CustomMapIOScript.active_bounds_transform
		var space_w: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if (is_inside_tree() and get_world_3d()) else null
		var query_w := PhysicsShapeQueryParameters3D.new()
		var sphere_w := SphereShape3D.new()
		sphere_w.radius = 0.26
		query_w.shape = sphere_w
		query_w.collide_with_areas = false
		var hx_w: float = maxf(0.5, h.x - 1.2)
		var hy_w: float = maxf(0.5, h.y - 1.2)
		var hz_w: float = maxf(0.5, h.z - 1.2)
		for _attempt_w in range(48):
			var cand_w: Vector3 = xf_b * Vector3(randf_range(-hx_w, hx_w), randf_range(-hy_w, hy_w), randf_range(-hz_w, hz_w))
			if cand_w.y < 1.0 or not CustomMapIOScript.is_point_inside_bounds(cand_w, 0.8):
				continue
			if _is_spawn_occupied(cand_w, 1.5):
				continue
			if space_w:
				query_w.transform = Transform3D(Basis.IDENTITY, cand_w)
				if not space_w.intersect_shape(query_w, 1).is_empty():
					continue
			return Transform3D(orig_t.basis, cand_w)
		var fb_w: Vector3 = CustomMapIOScript.clamp_point_inside_bounds(orig_t.origin, 1.5)
		fb_w.y = maxf(fb_w.y, 1.5)
		return Transform3D(orig_t.basis, fb_w)

	var z_center: Vector3 = ts.duel_zone_center
	var z_rad: float = ts.duel_zone_radius
	if orig_t.origin.distance_to(z_center) <= z_rad - 1.0:
		return orig_t

	var amin: Vector3 = CustomMapIOScript.active_arena_min + Vector3(1.0, 1.0, 1.0)
	var amax: Vector3 = CustomMapIOScript.active_arena_max - Vector3(1.0, 1.0, 1.0)
	var has_bounds: bool = (amin.x < amax.x and amin.y < amax.y and amin.z < amax.z)
	var search_r: float = minf(z_rad * 0.88, maxf(0.5, z_rad - 0.8))

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if (is_inside_tree() and get_world_3d()) else null
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.26
	query.shape = sphere
	query.collide_with_areas = false

	for _attempt in range(64):
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
		if dir.length_squared() < 0.001:
			dir = Vector3.UP
		else:
			dir = dir.normalized()
		var cand: Vector3 = z_center + dir * randf_range(0.0, search_r)
		if has_bounds:
			cand = cand.clamp(amin, amax)
		if cand.distance_to(z_center) > z_rad - 0.5:
			continue
		if _is_spawn_occupied(cand, 1.5):
			continue
		if space:
			query.transform = Transform3D(Basis.IDENTITY, cand)
			if not space.intersect_shape(query, 1).is_empty():
				continue
		return Transform3D(orig_t.basis, cand)

	# Резервные попытки с меньшим радиусом дрона, чтобы точка всегда была случайной
	sphere.radius = 0.18
	for _attempt2 in range(32):
		var dir2 := Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 1.0), randf_range(-1.0, 1.0)).normalized()
		var cand2: Vector3 = z_center + dir2 * randf_range(0.0, maxf(0.4, z_rad * 0.75))
		if space:
			query.transform = Transform3D(Basis.IDENTITY, cand2)
			if not space.intersect_shape(query, 1).is_empty():
				continue
		return Transform3D(orig_t.basis, cand2)

	var jitter := Vector3(randf_range(-1.0, 1.0), randf_range(0.0, 1.0), randf_range(-1.0, 1.0)) * minf(1.5, z_rad * 0.35)
	var fallback: Vector3 = z_center + jitter
	if has_bounds:
		fallback = fallback.clamp(amin, amax)
	return Transform3D(orig_t.basis, fallback)

func reset_drone(restore_hp: bool = true) -> void:
	# Ставим дрон на пол базы с выровненным корпусом (и наклоном стартовой подставки, если задан)
	_apply_spawn_pose(spawn_transform)
	if player_state:
		player_state.is_dead = false
		player_state.is_frozen = false
		player_state.respawn_timer = 0.0
		player_state.time_since_damage = 0.0
		player_state.invulnerability_timer = SPAWN_PROTECTION_DURATION
		player_state.is_in_home_base = false
		if restore_hp:
			player_state.current_hp = player_state.max_hp
			player_state.lose_ball()
			current_hp = player_state.current_hp
	elif restore_hp:
		current_hp = MAX_HP
	is_dead = false
	if _drone_sound:
		_drone_sound.start_sound()
	update_hp_display()
	if trail:
		if trail.has_method("clear_trail"):
			trail.clear_trail()
		elif trail.has_method("set_active"):
			trail.set_active(Vector3.ZERO)
		else:
			trail.emitting = false
	respawn_timer = 0.0
	spawn_protection_time = SPAWN_PROTECTION_DURATION
	var hud = get_node_or_null("HUD")
	if hud:
		hud.visible = true

	if death_screen:
		death_screen.visible = false
	if mod_freeze_spec:
		mod_freeze_spec.reset_all()
	if local_ice_sphere and local_ice_sphere.has_method("reset_visuals"):
		local_ice_sphere.reset_visuals()
	if GameRules.is_freeze_tag() and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager) and freeze_tag_manager.has_method("is_hunter"):
		apply_freeze_role_color(freeze_tag_manager.is_hunter(net_peer_id))
	update_hp_display()
	# Сбросить состояние армирования — нужно снова опустить газ в 0
	is_armed = false
	arm_ready = false
	current_throttle = 0.0
	if _anti_bus_panel and is_instance_valid(_anti_bus_panel):
		_anti_bus_panel.visible = false
	_disarmed_time = 0.0
	var router_reset: Node = _get_input_router()
	if router_reset and router_reset.has_method("reset_kbm_state"):
		router_reset.reset_kbm_state(false)
	# ТЗ 4.1: сброс интерполяции после телепортации, чтобы камера не «пролетала» от старой позиции
	if is_inside_tree():
		reset_physics_interpolation()

	# Синхронизация нахождения на базе при сбросе позиции
	_zone_blue_search_ms = -10000
	_zone_orange_search_ms = -10000
	_ball_search_time = 0
	var p_reset = global_position if is_inside_tree() else position
	var z_b_reset = _get_base_zone("blue")
	var z_o_reset = _get_base_zone("orange")
	if z_b_reset and z_o_reset:
		_in_blue_room_prev = _is_point_in_base_zone(p_reset, z_b_reset)
		_in_orange_room_prev = _is_point_in_base_zone(p_reset, z_o_reset)
	else:
		_in_blue_room_prev = p_reset.z <= -BASE_ZONE_Z and abs(p_reset.x) <= BASE_ZONE_X and abs(p_reset.y) <= BASE_ZONE_Y
		_in_orange_room_prev = p_reset.z >= BASE_ZONE_Z and abs(p_reset.x) <= BASE_ZONE_X and abs(p_reset.y) <= BASE_ZONE_Y
	is_in_home_base = false if GameRules.is_freeze_tag() else ((current_team == "blue" and _in_blue_room_prev) or (current_team == "orange" and _in_orange_room_prev))
	_log_flight_info("drone_reset", {
		"team": current_team,
		"pos": str(p_reset.snappedf(0.01)),
		"restore_hp": restore_hp,
	})

# ====================================================
# --- СИСТЕМА ЭНЕРГИИ (ENERGY SYSTEM) ---
# ====================================================

func get_team_score_manager() -> Node:
	if _cached_ts and is_instance_valid(_cached_ts):
		return _cached_ts
	if not is_inside_tree():
		return null
	if has_node("/root/TeamScoreManager"):
		_cached_ts = get_node("/root/TeamScoreManager")
		return _cached_ts
	var root = get_tree().root if get_tree() else null
	if root and root.has_node("TeamScoreManager"):
		_cached_ts = root.get_node("TeamScoreManager")
		return _cached_ts
	# Fallback: instantiate autoload dynamically if not present
	var ts_script = load("res://scripts/autoload/team_score_manager.gd")
	if ts_script and root:
		var new_ts = ts_script.new()
		new_ts.name = "TeamScoreManager"
		root.call_deferred("add_child", new_ts)
		_cached_ts = new_ts
		return new_ts
	return null

func setup_energy_ui() -> void:
	setup_football_hud()

func setup_football_hud() -> void:
	_ensure_energy_hud_nodes()
	update_energy_display()

	var ts = get_team_score_manager()
	if ts:
		if not ts.score_changed.is_connected(_on_team_scores_changed):
			ts.score_changed.connect(_on_team_scores_changed)
		if not ts.timer_changed.is_connected(_on_team_timer_changed):
			ts.timer_changed.connect(_on_team_timer_changed)
		if not ts.score_event_notified.is_connected(_on_score_event_notified):
			ts.score_event_notified.connect(_on_score_event_notified)
		if not ts.match_ended.is_connected(_on_match_ended):
			ts.match_ended.connect(_on_match_ended)
		if ts.has_signal("halftime_warning_triggered") and not ts.halftime_warning_triggered.is_connected(_on_halftime_warning):
			ts.halftime_warning_triggered.connect(_on_halftime_warning)
		if ts.has_signal("halftime_swap_triggered") and not ts.halftime_swap_triggered.is_connected(_on_halftime_swap):
			ts.halftime_swap_triggered.connect(_on_halftime_swap)
		if ts.has_signal("duel_local_roles_swapped") and not ts.duel_local_roles_swapped.is_connected(_on_duel_local_roles_swapped):
			ts.duel_local_roles_swapped.connect(_on_duel_local_roles_swapped)
		_on_team_scores_changed(ts.blue_score, ts.orange_score)
		_on_team_timer_changed(ts.match_duration - ts.match_time)
	var nm_duel = get_node_or_null("/root/NetworkManager")
	if nm_duel and nm_duel.has_signal("duel_roles_swapped") and not nm_duel.duel_roles_swapped.is_connected(_on_duel_net_roles_swapped):
		nm_duel.duel_roles_swapped.connect(_on_duel_net_roles_swapped)
	if nm_duel and nm_duel.has_signal("duel_zone_synced") and not nm_duel.duel_zone_synced.is_connected(_on_duel_zone_synced_spawn_check):
		nm_duel.duel_zone_synced.connect(_on_duel_zone_synced_spawn_check)



const HUD_UI_THEME = preload("res://ui/theme/ui_theme.tres")


func _toggle_system_panel_mode(want_detailed: bool) -> void:
	if not mod_hud:
		return
	var ss = get_node_or_null("/root/SettingsService")
	var currently_visible: bool = (ss.show_system_info if ss and "show_system_info" in ss else (mod_hud._system_info_panel.visible if mod_hud._system_info_panel else false))
	if currently_visible and mod_hud.detailed_mode != want_detailed:
		mod_hud.detailed_mode = want_detailed
		var router = get_node_or_null("/root/InputRouter")
		mod_hud.update_telemetry_hud(router.device_id if router else -1, 0.0, true)
		return
	mod_hud.detailed_mode = want_detailed
	if ss and "show_system_info" in ss:
		ss.show_system_info = not ss.show_system_info
	elif mod_hud._system_info_panel:
		mod_hud._system_info_panel.visible = not mod_hud._system_info_panel.visible
	mod_hud._apply_system_info_visibility()


func _make_hud_chamfer_style(border_col: Color = UI.BORDER_DEFAULT, border_w: float = 1.5, cut: float = UI.CUT_SM, brackets: bool = true, bg_col: Color = UI.HUD_PLATE_BG_SOLID) -> ChamferStyleBox:
	var st := ChamferStyleBox.new()
	st.fill_color = bg_col
	st.border_color = border_col
	st.border_width = border_w
	st.cut_size = cut
	st.corner_brackets = brackets
	return st


func _ensure_energy_hud_nodes() -> void:
	var hud = get_node_or_null("HUD")
	if not hud:
		return

	# --- 0. Оверлей эффекта утяжеления от энергии (виньетка + хроматическая аберрация) ---
	if not _heaviness_overlay:
		_heaviness_overlay = ColorRect.new()
		_heaviness_overlay.name = "HeavinessOverlay"
		_heaviness_overlay.anchors_preset = Control.PRESET_FULL_RECT
		_heaviness_overlay.anchor_right = 1.0
		_heaviness_overlay.anchor_bottom = 1.0
		_heaviness_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_heaviness_overlay.visible = true # Разогрев шейдера при старте

		if HEAVINESS_SHADER:
			_heaviness_shader_mat = ShaderMaterial.new()
			_heaviness_shader_mat.shader = HEAVINESS_SHADER
			_heaviness_shader_mat.set_shader_parameter("difficulty_factor", 0.0)
			_heaviness_shader_mat.set_shader_parameter("max_vignette_opacity", max_vignette_opacity)
			_heaviness_shader_mat.set_shader_parameter("max_chromatic_aberration", max_chromatic_aberration)
			_heaviness_overlay.material = _heaviness_shader_mat

		hud.add_child(_heaviness_overlay)
		hud.move_child(_heaviness_overlay, 0)
		if get_tree():
			get_tree().create_timer(0.1).timeout.connect(func() -> void:
				if is_instance_valid(_heaviness_overlay) and is_instance_valid(_heaviness_shader_mat):
					var df := float(_heaviness_shader_mat.get_shader_parameter("difficulty_factor"))
					_heaviness_overlay.visible = (df > 0.0001)
			)

	# --- Battery Low Overlay (виньетка при разряде батареи, ТЗ v3 Задача 5) ---
	if not _battery_overlay:
		_battery_overlay = ColorRect.new()
		_battery_overlay.name = "BatteryLowOverlay"
		_battery_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_battery_overlay.anchor_right = 1.0
		_battery_overlay.anchor_bottom = 1.0
		_battery_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_battery_overlay.visible = false

		if BATTERY_LOW_SHADER:
			_battery_shader_mat = ShaderMaterial.new()
			_battery_shader_mat.shader = BATTERY_LOW_SHADER
			_battery_shader_mat.set_shader_parameter("charge_pct", 1.0)
			_battery_overlay.material = _battery_shader_mat

		hud.add_child(_battery_overlay)
		hud.move_child(_battery_overlay, 0)

	# --- 1. Шкала Энергии (Правый верхний угол, под HP) ---
	if not energy_cargo_ui:
		energy_cargo_ui = HBoxContainer.new()
		energy_cargo_ui.name = "EnergyCargoUI"
		energy_cargo_ui.anchors_preset = Control.PRESET_TOP_RIGHT
		energy_cargo_ui.anchor_left = 1.0
		energy_cargo_ui.anchor_right = 1.0
		energy_cargo_ui.offset_left = -310.0
		energy_cargo_ui.offset_top = 86.0
		energy_cargo_ui.offset_right = -20.0
		energy_cargo_ui.offset_bottom = 118.0
		energy_cargo_ui.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		energy_cargo_ui.add_theme_constant_override("separation", 10)
		energy_cargo_ui.alignment = BoxContainer.ALIGNMENT_END
		energy_cargo_ui.visible = false

		lbl_energy_cargo = Label.new()
		lbl_energy_cargo.name = "LblEnergyCargo"
		lbl_energy_cargo.visible = false
		lbl_energy_cargo.text = I18nScript.t("FREE BALL")
		lbl_energy_cargo.add_theme_font_size_override("font_size", 15)
		lbl_energy_cargo.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
		lbl_energy_cargo.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
		lbl_energy_cargo.add_theme_constant_override("outline_size", 4)
		energy_cargo_ui.add_child(lbl_energy_cargo)

		bar_energy_cargo = ProgressBar.new()
		bar_energy_cargo.name = "HotBallBar"
		bar_energy_cargo.custom_minimum_size = Vector2(180, 18)
		bar_energy_cargo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar_energy_cargo.max_value = 20.0
		bar_energy_cargo.value = 0
		bar_energy_cargo.show_percentage = false
		bar_energy_cargo.visible = false

		var nrg_bg := _make_hud_chamfer_style(UI.BORDER_DEFAULT, 1.5, UI.CUT_XS, false)
		bar_energy_cargo.add_theme_stylebox_override("background", nrg_bg)

		var nrg_fill := _make_hud_chamfer_style(Color.TRANSPARENT, 0.0, UI.CUT_XS, false, UI.STATE_DANGER)
		bar_energy_cargo.add_theme_stylebox_override("fill", nrg_fill)

		energy_cargo_ui.add_child(bar_energy_cargo)
		hud.add_child(energy_cargo_ui)

	if not _ball_pointer_label:
		_ball_pointer_label = Label.new()
		_ball_pointer_label.name = "BallPointerLabel"
		_ensure_hud_i18n_cache()
		_ball_pointer_label.text = _hud_txt_ball_arrow
		_ball_pointer_label.add_theme_font_size_override("font_size", 20)
		_ball_pointer_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		_ball_pointer_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		_ball_pointer_label.add_theme_constant_override("outline_size", 4)
		_ball_pointer_label.visible = false
		hud.add_child(_ball_pointer_label)

	# --- 2. Левая сторона: Вертикальный индикатор BLUE / TIME / ORANGE ---
	if not team_score_ui:
		# Внешняя панель — полупрозрачный фон
		var side_panel = PanelContainer.new()
		side_panel.name = "TeamScoreSidePanel"
		side_panel.theme = HUD_UI_THEME
		side_panel.anchor_left = 0.0
		side_panel.anchor_top = 0.5
		side_panel.anchor_right = 0.0
		side_panel.anchor_bottom = 0.5
		side_panel.offset_left = 16.0
		side_panel.offset_top = -130.0
		side_panel.offset_right = 116.0
		side_panel.offset_bottom = 130.0
		side_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		side_panel.modulate.a = 1.0
		side_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		side_panel.visible = not GameRules.is_duel()

		var sp_style := _make_hud_chamfer_style(UI.BORDER_DEFAULT, 2.0, UI.CUT_BTN, true)
		sp_style.content_margin_left = 12.0
		sp_style.content_margin_right = 12.0
		sp_style.content_margin_top = 12.0
		sp_style.content_margin_bottom = 12.0
		side_panel.add_theme_stylebox_override("panel", sp_style)

		# Вертикальный контейнер внутри панели
		team_score_ui = VBoxContainer.new()
		team_score_ui.name = "TeamScoreUI"
		team_score_ui.alignment = BoxContainer.ALIGNMENT_CENTER
		team_score_ui.add_theme_constant_override("separation", 8)

		# --- BLUE сверху ---
		var blue_section = VBoxContainer.new()
		blue_section.alignment = BoxContainer.ALIGNMENT_CENTER
		blue_section.add_theme_constant_override("separation", 4)

		var lbl_blue_header = Label.new()
		lbl_blue_header.text = "BLUE"
		lbl_blue_header.theme_type_variation = &"LabelHudCaption"
		lbl_blue_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_blue_header.add_theme_font_size_override("font_size", 14)
		lbl_blue_header.add_theme_color_override("font_color", Color("#33B5FF"))
		blue_section.add_child(lbl_blue_header)

		var blue_bar = ColorRect.new()
		blue_bar.custom_minimum_size = Vector2(0, 3)
		blue_bar.color = Color("#33B5FF")
		blue_section.add_child(blue_bar)

		lbl_score_blue = Label.new()
		lbl_score_blue.name = "LblScoreBlue"
		lbl_score_blue.text = "0"
		lbl_score_blue.theme_type_variation = &"LabelHudNumber"
		if GameRules.is_duel():
			lbl_score_blue.custom_minimum_size.x = 108.0
		lbl_score_blue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_score_blue.add_theme_font_size_override("font_size", 36)
		lbl_score_blue.add_theme_color_override("font_color", Color("#33B5FF"))
		blue_section.add_child(lbl_score_blue)
		team_score_ui.add_child(blue_section)

		# --- Разделитель ---
		var sep1 = ColorRect.new()
		sep1.custom_minimum_size = Vector2(0, 1)
		sep1.color = UI.BORDER_DEFAULT
		team_score_ui.add_child(sep1)

		# --- Таймер в середине ---
		var timer_section = VBoxContainer.new()
		timer_section.alignment = BoxContainer.ALIGNMENT_CENTER
		timer_section.add_theme_constant_override("separation", 2)

		var lbl_time_header = Label.new()
		lbl_time_header.text = "TIME"
		lbl_time_header.theme_type_variation = &"LabelHudCaption"
		lbl_time_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_time_header.add_theme_font_size_override("font_size", 11)
		lbl_time_header.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		timer_section.add_child(lbl_time_header)

		var timer_row = HBoxContainer.new()
		timer_row.alignment = BoxContainer.ALIGNMENT_CENTER
		timer_row.add_theme_constant_override("separation", 6)

		var tick_l = ColorRect.new()
		tick_l.custom_minimum_size = Vector2(2, 18)
		tick_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tick_l.color = UI.ACCENT_PRIMARY
		timer_row.add_child(tick_l)

		lbl_score_timer = Label.new()
		lbl_score_timer.name = "LblScoreTimer"
		lbl_score_timer.theme_type_variation = &"LabelHudNumber"
		var ss = get_node_or_null("/root/SettingsService")
		if ss and ss.is_solo_mode:
			lbl_score_timer.text = "∞"
		else:
			lbl_score_timer.text = "10:00"
		lbl_score_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_score_timer.add_theme_font_size_override("font_size", 24)
		lbl_score_timer.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		timer_row.add_child(lbl_score_timer)

		var tick_r = ColorRect.new()
		tick_r.custom_minimum_size = Vector2(2, 18)
		tick_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tick_r.color = UI.ACCENT_PRIMARY
		timer_row.add_child(tick_r)

		timer_section.add_child(timer_row)
		team_score_ui.add_child(timer_section)

		# --- Разделитель ---
		var sep2 = ColorRect.new()
		sep2.custom_minimum_size = Vector2(0, 1)
		sep2.color = UI.BORDER_DEFAULT
		team_score_ui.add_child(sep2)

		# --- ORANGE снизу ---
		var orange_section = VBoxContainer.new()
		orange_section.alignment = BoxContainer.ALIGNMENT_CENTER
		orange_section.add_theme_constant_override("separation", 4)

		lbl_score_orange = Label.new()
		lbl_score_orange.name = "LblScoreOrange"
		lbl_score_orange.text = "0"
		lbl_score_orange.theme_type_variation = &"LabelHudNumber"
		if GameRules.is_duel():
			lbl_score_orange.custom_minimum_size.x = 108.0
		lbl_score_orange.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_score_orange.add_theme_font_size_override("font_size", 36)
		lbl_score_orange.add_theme_color_override("font_color", Color("#FF8C1A"))
		orange_section.add_child(lbl_score_orange)

		var orange_bar = ColorRect.new()
		orange_bar.custom_minimum_size = Vector2(0, 3)
		orange_bar.color = Color("#FF8C1A")
		orange_section.add_child(orange_bar)

		var lbl_orange_header = Label.new()
		lbl_orange_header.text = "ORANGE"
		lbl_orange_header.theme_type_variation = &"LabelHudCaption"
		lbl_orange_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_orange_header.add_theme_font_size_override("font_size", 14)
		lbl_orange_header.add_theme_color_override("font_color", Color("#FF8C1A"))
		orange_section.add_child(lbl_orange_header)
		team_score_ui.add_child(orange_section)

		side_panel.add_child(team_score_ui)
		hud.add_child(side_panel)
		_apply_hud_alpha_settings()

	if not simple_flight_hud and GameRules.is_duel() and not _duel_hud_root:
		_ensure_duel_hud_nodes(hud)

	if not channeling_ui:
		channeling_ui = VBoxContainer.new()
		channeling_ui.name = "ChannelingUI"
		channeling_ui.anchors_preset = Control.PRESET_CENTER
		channeling_ui.anchor_left = 0.5
		channeling_ui.anchor_top = 0.65
		channeling_ui.anchor_right = 0.5
		channeling_ui.anchor_bottom = 0.65
		channeling_ui.offset_left = -160.0
		channeling_ui.offset_top = -25.0
		channeling_ui.offset_right = 160.0
		channeling_ui.offset_bottom = 25.0
		channeling_ui.grow_horizontal = Control.GROW_DIRECTION_BOTH
		channeling_ui.grow_vertical = Control.GROW_DIRECTION_BOTH
		channeling_ui.alignment = BoxContainer.ALIGNMENT_CENTER
		channeling_ui.visible = false

		lbl_channeling = Label.new()
		lbl_channeling.name = "LblChanneling"
		lbl_channeling.text = I18nScript.t("COLLECTING BLUE ENERGY: 0.0s / 5.0s")
		lbl_channeling.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_channeling.add_theme_font_size_override("font_size", 15)
		lbl_channeling.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
		channeling_ui.add_child(lbl_channeling)

		bar_channeling = ProgressBar.new()
		bar_channeling.name = "ChannelingBar"
		bar_channeling.custom_minimum_size = Vector2(300, 16)
		bar_channeling.max_value = 5.0
		bar_channeling.value = 0.0
		bar_channeling.show_percentage = false
		bar_channeling.add_theme_stylebox_override("background", _make_hud_chamfer_style(UI.BORDER_DEFAULT, 1.5, UI.CUT_XS, false))
		bar_channeling.add_theme_stylebox_override("fill", _make_hud_chamfer_style(Color.TRANSPARENT, 0.0, UI.CUT_XS, false, UI.ACCENT_PRIMARY))
		channeling_ui.add_child(bar_channeling)
		hud.add_child(channeling_ui)

	if not toast_notification:
		toast_notification = Label.new()
		toast_notification.name = "ToastNotification"
		toast_notification.theme = HUD_UI_THEME
		toast_notification.anchors_preset = Control.PRESET_CENTER_TOP
		toast_notification.anchor_left = 0.5
		toast_notification.anchor_right = 0.5
		toast_notification.offset_left = -300.0
		toast_notification.offset_top = 65.0
		toast_notification.offset_right = 300.0
		toast_notification.offset_bottom = 104.0
		toast_notification.grow_horizontal = Control.GROW_DIRECTION_BOTH
		toast_notification.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toast_notification.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		toast_notification.add_theme_font_size_override("font_size", 18)
		toast_notification.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		var toast_st := _make_hud_chamfer_style(UI.ACCENT_PRIMARY, 1.5, UI.CUT_SM, true, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.88))
		toast_st.content_margin_left = 20.0
		toast_st.content_margin_right = 20.0
		toast_st.content_margin_top = 8.0
		toast_st.content_margin_bottom = 8.0
		toast_notification.add_theme_stylebox_override("normal", toast_st)
		toast_notification.visible = false
		hud.add_child(toast_notification)

	# 5. Match End Screen Overlay (Панель итогов матча)
	if not match_end_ui:
		match_end_ui = PanelContainer.new()
		match_end_ui.name = "MatchEndUI"
		match_end_ui.anchors_preset = Control.PRESET_FULL_RECT
		match_end_ui.anchor_left = 0.0
		match_end_ui.anchor_top = 0.0
		match_end_ui.anchor_right = 1.0
		match_end_ui.anchor_bottom = 1.0
		match_end_ui.grow_horizontal = Control.GROW_DIRECTION_BOTH
		match_end_ui.grow_vertical = Control.GROW_DIRECTION_BOTH

		var end_style = StyleBoxFlat.new()
		end_style.bg_color = Color(UI.BG_MAIN.r, UI.BG_MAIN.g, UI.BG_MAIN.b, 0.90)
		match_end_ui.add_theme_stylebox_override("panel", end_style)
		match_end_ui.visible = false

		var center_box = CenterContainer.new()
		center_box.name = "CenterBox"
		center_box.anchors_preset = Control.PRESET_FULL_RECT
		match_end_ui.add_child(center_box)

		var vbox = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 16)
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		center_box.add_child(vbox)

		lbl_match_end_title = Label.new()
		lbl_match_end_title.name = "LblMatchEndTitle"
		lbl_match_end_title.text = I18nScript.t("MATCH ENDED!")
		lbl_match_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_match_end_title.add_theme_font_size_override("font_size", 36)
		lbl_match_end_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		vbox.add_child(lbl_match_end_title)

		lbl_match_end_scores = Label.new()
		lbl_match_end_scores.name = "LblMatchEndScores"
		lbl_match_end_scores.text = I18nScript.t("FINAL SCORE:\nBLUE: 0  |  ORANGE: 0")
		lbl_match_end_scores.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_match_end_scores.add_theme_font_size_override("font_size", 24)
		lbl_match_end_scores.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		vbox.add_child(lbl_match_end_scores)

		lbl_match_end_sub = Label.new()
		lbl_match_end_sub.name = "LblMatchEndSub"
		lbl_match_end_sub.text = ""
		lbl_match_end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_match_end_sub.add_theme_font_size_override("font_size", 18)
		lbl_match_end_sub.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		vbox.add_child(lbl_match_end_sub)

		# Таб-таблица статистики матча
		var stats_panel = PanelContainer.new()
		stats_panel.name = "StatsPanel"
		var st_style := _make_hud_chamfer_style(UI.BORDER_DEFAULT, 2.0, UI.CUT_PANEL, true, UI.BG_PANEL)
		st_style.content_margin_left = 24
		st_style.content_margin_right = 24
		st_style.content_margin_top = 14
		st_style.content_margin_bottom = 14
		stats_panel.add_theme_stylebox_override("panel", st_style)

		var stats_vbox = VBoxContainer.new()
		stats_vbox.add_theme_constant_override("separation", 10)
		stats_panel.add_child(stats_vbox)

		var stats_title = Label.new()
		stats_title.text = I18nScript.t("PLAYER MATCH STATS")
		stats_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats_title.add_theme_font_size_override("font_size", 16)
		stats_title.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
		stats_vbox.add_child(stats_title)

		var grid = GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 30)
		grid.add_theme_constant_override("v_separation", 8)
		stats_vbox.add_child(grid)

		lbl_stat_delivered = _create_stat_row(grid, I18nScript.t("Delivered to own base:"), I18nScript.t("+0 units"), Color(0.3, 0.85, 1.0))
		lbl_stat_raided = _create_stat_row(grid, I18nScript.t("Raided from opponents:"), I18nScript.t("-0 pts"), Color(1.0, 0.6, 0.15))
		lbl_stat_deaths = _create_stat_row(grid, I18nScript.t("Drone deaths:"), "0", Color(0.95, 0.35, 0.35))
		lbl_stat_collected = _create_stat_row(grid, I18nScript.t("Total energy spheres collected:"), I18nScript.t("0 units"), Color(1.0, 0.9, 0.3))
		lbl_stat_raids_count = _create_stat_row(grid, I18nScript.t("Successful raids:"), "0", Color(0.4, 0.95, 0.5))

		vbox.add_child(stats_panel)

		var btn_box = HBoxContainer.new()
		btn_box.alignment = BoxContainer.ALIGNMENT_CENTER
		btn_box.add_theme_constant_override("separation", 16)
		vbox.add_child(btn_box)

		btn_match_end_restart = Button.new()
		btn_match_end_restart.name = "BtnMatchEndRestart"
		btn_match_end_restart.text = I18nScript.t("Start new round [SPACE]")
		UIIcons.set_button_icon(btn_match_end_restart, "play", 16)
		btn_match_end_restart.custom_minimum_size = Vector2(260, 48)
		btn_match_end_restart.add_theme_font_size_override("font_size", 16)
		btn_match_end_restart.pressed.connect(_on_restart_match_pressed)
		btn_box.add_child(btn_match_end_restart)



		var btn_end_menu = Button.new()
		btn_end_menu.name = "BtnMatchEndQuitToMenu"
		btn_end_menu.text = I18nScript.t("Main Menu")
		UIIcons.set_button_icon(btn_end_menu, "door", 16)
		btn_end_menu.custom_minimum_size = Vector2(200, 48)
		btn_end_menu.add_theme_font_size_override("font_size", 16)
		btn_end_menu.pressed.connect(quit_to_main_menu)
		btn_box.add_child(btn_end_menu)

		hud.add_child(match_end_ui)



	# 6. Base Waypoint Markers (метки баз/ворот сквозь стены — только в футболе)
	if not simple_flight_hud and GameRules.is_football():
		var waypoints = hud.get_node_or_null("BaseWaypointMarkers")
		if not waypoints:
			var wp_script = load("res://scripts/ui/base_waypoint_markers.gd")
			if wp_script:
				var wp_node = Control.new()
				wp_node.name = "BaseWaypointMarkers"
				wp_node.set_script(wp_script)
				hud.add_child(wp_node)

	# --- 7. Прицел (центр экрана, FPV reticle, ТЗ v3 Задача 2) ---
	if not hud.has_node("Reticle"):
		var reticle := Control.new()
		reticle.name = "Reticle"
		reticle.set_anchors_preset(Control.PRESET_CENTER)
		reticle.offset_left   = 0.0
		reticle.offset_top    = 0.0
		reticle.offset_right  = 0.0
		reticle.offset_bottom = 0.0
		reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var xh := Control.new()
		xh.name = "CrosshairView"
		xh.set_script(preload("res://scripts/ui/crosshair_view.gd"))
		xh.position = Vector2(-80, -80)
		xh.size = Vector2(160, 160)
		xh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		reticle.add_child(xh)
		if xh.has_method("set_duel_team"):
			xh.set_duel_team("" if simple_flight_hud else current_team)

		var ring := Control.new()
		ring.name = "CarryRing"
		ring.set_script(preload("res://scripts/ui/carry_ring.gd"))
		ring.position = Vector2(-32, -32)
		ring.size = Vector2(64, 64)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.visible = false
		reticle.add_child(ring)

		var ball_arrow := Control.new()
		ball_arrow.name = "BallDirArrow"
		ball_arrow.set_script(preload("res://scripts/ui/ball_dir_arrow.gd"))
		ball_arrow.position = Vector2(-130, -130)
		ball_arrow.size = Vector2(260, 260)
		ball_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ball_arrow.visible = false
		reticle.add_child(ball_arrow)

		hud.add_child(reticle)

func _drop_green_energy(pos: Vector3, amount: int) -> void:
	var green_scene = load("res://scenes/world/energy_green.tscn")
	if not green_scene:
		return
	var orb = green_scene.instantiate()
	orb.position = pos
	orb.set("stored_energy", amount)
	if get_parent():
		get_parent().add_child(orb)
	elif get_tree() and get_tree().current_scene:
		get_tree().current_scene.add_child(orb)

func can_collect_energy() -> bool:
	if is_dead:
		return false
	return energy_current < energy_max

func try_add_energy(amount: int) -> bool:
	if is_dead:
		return false
	if energy_current >= energy_max:
		show_cargo_full_hint()
		return false

	var space_left = energy_max - energy_current
	var added = mini(amount, space_left)
	energy_current += added
	stat_energy_collected += added
	energy_changed.emit(energy_current, energy_max)
	_trigger_yellow_collect_effect()
	return true

func _trigger_yellow_collect_effect() -> void:
	pass

func _on_energy_changed(_cur: int, _max: int) -> void:
	pass

## ТЗ v0.11 §3.1: Проверка является ли данный дрон носителем мяча (учитывая сеть)
func _check_i_am_carrier(nm: Node = null) -> bool:
	if nm == null:
		nm = get_node_or_null("/root/NetworkManager")
	if nm == null or not nm.is_network_active:
		return player_state != null and player_state.has_ball
	var ball = _get_ball()
	if ball == null:
		return player_state != null and player_state.has_ball
	var cpid = ball.get("carrier_peer_id") if "carrier_peer_id" in ball else 0
	if cpid != null and int(cpid) == nm.my_peer_id and int(cpid) != 0:
		return true
	var c = ball.get("carrier") if "carrier" in ball else null
	if c == self or (is_instance_valid(c) and c.get("net_peer_id") == nm.my_peer_id):
		return true
	return player_state != null and player_state.has_ball

## Создаёт виньетку заранее (интенсивность 0), чтобы шейдер скомпилировался до первого подбора мяча.
func _ensure_carry_vignette(hud_v: Node) -> void:
	if _carry_vig_rect != null and is_instance_valid(_carry_vig_rect):
		return
	_carry_vig_rect = ColorRect.new()
	_carry_vig_rect.name = "CarryVignette"
	_carry_vig_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_carry_vig_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_carry_vig_mat = ShaderMaterial.new()
	_carry_vig_mat.shader = load("res://shaders/yellow_vignette.gdshader")
	_carry_vig_mat.set_shader_parameter("intensity", 0.0)
	_carry_vig_mat.set_shader_parameter("inner_radius", 0.5)
	_carry_vig_mat.set_shader_parameter("outer_radius", 0.95)
	_carry_vig_rect.material = _carry_vig_mat
	hud_v.add_child(_carry_vig_rect)
	hud_v.move_child(_carry_vig_rect, 0)

func _set_carry_vignette(on: bool) -> void:
	if on == _carry_vig_on:
		return
	var hud_v = get_node_or_null("HUD")
	if hud_v == null:
		return
	_carry_vig_on = on
	_ensure_carry_vignette(hud_v)
	if _carry_vig_tw and _carry_vig_tw.is_valid():
		_carry_vig_tw.kill()
	_carry_vig_tw = create_tween()
	_carry_vig_tw.tween_property(_carry_vig_mat, "shader_parameter/intensity", 0.55 if on else 0.0, 0.3)

func update_football_ui(delta: float) -> void:
	var hud = get_node_or_null("HUD")
	if not hud or not is_inside_tree():
		return

	if simple_flight_hud:
		var _bda_s = hud.get_node_or_null("Reticle/BallDirArrow")
		if _bda_s:
			_bda_s.active = false
			_bda_s.visible = false
		var carry_ring_s = hud.get_node_or_null("Reticle/CarryRing")
		if carry_ring_s:
			carry_ring_s.visible = false
		if _carry_vig_rect and is_instance_valid(_carry_vig_rect):
			_carry_vig_rect.visible = false
		if bar_energy_cargo:
			bar_energy_cargo.visible = false
		if lbl_energy_cargo:
			lbl_energy_cargo.visible = false
		if _ball_pointer_label:
			_ball_pointer_label.visible = false
		if channeling_ui:
			channeling_ui.visible = false
		if _duel_zone_fog_rect and is_instance_valid(_duel_zone_fog_rect):
			_duel_zone_fog_rect.visible = false
		if _duel_zone_mesh and is_instance_valid(_duel_zone_mesh):
			_duel_zone_mesh.visible = false
		if _open_center_lbl and is_instance_valid(_open_center_lbl):
			_open_center_lbl.visible = false
		return

	var ball: Node = _get_ball()
	var _bda_hide = hud.get_node_or_null("Reticle/BallDirArrow")
	if _bda_hide:
		_bda_hide.active = false
	if ball and ball.has_signal("post_goal_teleport_due") and not ball.post_goal_teleport_due.is_connected(post_goal_teleport):
		ball.post_goal_teleport_due.connect(post_goal_teleport)
	if ball and ball.has_signal("ball_stolen") and not ball.ball_stolen.is_connected(_on_ball_stolen):
		ball.ball_stolen.connect(_on_ball_stolen)
	## ТЗ v12 E2: Подключить сигнал последовательности гола (если ещё не подключён)
	if ball and ball.has_signal("goal_sequence_changed") and not ball.goal_sequence_changed.is_connected(_on_goal_sequence_changed):
		ball.goal_sequence_changed.connect(_on_goal_sequence_changed)

	var mode_cfg = GameRules.get_mode_cfg(GameRules.current_mode)
	var hot_warn = mode_cfg.get("hot_ball_warn", 14.0)
	var hot_drop = mode_cfg.get("hot_ball_drop", 20.0)

	# Проверка: если локальный дрон или клиент является носителем мяча (ТЗ v0.11 §3.1)
	var nm = get_node_or_null("/root/NetworkManager")
	var is_me_carrier = _check_i_am_carrier(nm)

	# ТЗ v0.11 §3.2: Обновление таймера владения мячом только для сетевого гостя (в соло и на хосте BallController сам обновляет p_state)
	var is_net_guest = nm != null and nm.is_network_active and not nm.is_host
	if is_net_guest and is_me_carrier and player_state and delta > 0.0:
		player_state.update_ball_possession(delta)

	if is_me_carrier:
		_set_carry_vignette(true)
		var throw_hint = settings_service.get_throw_binding_hint() if (settings_service and settings_service.has_method("get_throw_binding_hint")) else "R"
		if lbl_energy_cargo:
			lbl_energy_cargo.visible = false

		var carry_ring = hud.get_node_or_null("Reticle/CarryRing")
		if carry_ring and player_state:
			carry_ring.visible = true
			carry_ring.set_state(1.0 - clampf(player_state.hot_ball_timer / hot_drop, 0.0, 1.0), player_state.hot_ball_timer >= hot_warn)
			# set_marks вызывается в _process carry_ring для плавности 60+ fps

		# Окно передачи союзнику v0.3
		var is_solo = (settings_service and settings_service.is_solo_mode and not (nm and nm.is_network_active) and settings_service.solo_bots_own == 0)
		if channeling_ui and bar_channeling and lbl_channeling and player_state:
			if not is_solo and player_state.pass_window_active:
				channeling_ui.visible = true
				_ensure_hud_i18n_cache()
				lbl_channeling.text = _hud_txt_pass_open_fmt % [throw_hint, player_state.pass_window_timer]
				bar_channeling.max_value = GameRules.PASS_WINDOW_DURATION
				bar_channeling.value = player_state.pass_window_timer
			elif not is_solo and player_state.pass_button_cooldown > 0.0:
				channeling_ui.visible = true
				_ensure_hud_i18n_cache()
				lbl_channeling.text = _hud_txt_pass_cd_fmt % player_state.pass_button_cooldown
				bar_channeling.max_value = GameRules.PASS_BUTTON_COOLDOWN
				bar_channeling.value = player_state.pass_button_cooldown
			elif not (player_state.in_goal_room and player_state.room_stay_timer >= GameRules.ROOM_WARN_STAY_SEC):
				channeling_ui.visible = false

		if _ball_pointer_label:
			_ball_pointer_label.visible = false
		return

	# 2. Если дрон не владеет мячом
	if _carry_vig_rect == null:
		_ensure_carry_vignette(hud)
	_set_carry_vignette(false)
	var carry_ring_off = hud.get_node_or_null("Reticle/CarryRing")
	if carry_ring_off:
		carry_ring_off.visible = false
	if bar_energy_cargo:
		bar_energy_cargo.visible = false

	# Предупреждение о кармане ворот (v0.6)
	if player_state and player_state.in_goal_room and player_state.room_stay_timer >= GameRules.ROOM_WARN_STAY_SEC:
		if channeling_ui and bar_channeling and lbl_channeling:
			channeling_ui.visible = true
			_ensure_hud_i18n_cache()
			lbl_channeling.text = _hud_txt_leave_pocket_fmt % maxf(0.0, GameRules.ROOM_MAX_STAY_SEC - player_state.room_stay_timer)
			bar_channeling.max_value = GameRules.ROOM_MAX_STAY_SEC
			bar_channeling.value = player_state.room_stay_timer
	elif channeling_ui:
		channeling_ui.visible = false

	var _bda = hud.get_node_or_null("Reticle/BallDirArrow")
	_update_open_center_marker()
	if GameRules.is_duel():
		_update_duel_zone_visual()
		if _duel_role_swap_guard > 0.0:
			_duel_role_swap_guard = maxf(0.0, _duel_role_swap_guard - delta)
		if _duel_zone_warn_cd > 0.0:
			_duel_zone_warn_cd = maxf(0.0, _duel_zone_warn_cd - delta)
		var need_recolor: bool = false
		if _duel_self_gain_timer > 0.0:
			_duel_self_gain_timer = maxf(0.0, _duel_self_gain_timer - delta)
			if _duel_self_gain_timer <= 0.0:
				need_recolor = true
		if _duel_self_loss_timer > 0.0:
			_duel_self_loss_timer = maxf(0.0, _duel_self_loss_timer - delta)
			if _duel_self_loss_timer <= 0.0:
				need_recolor = true
		if _duel_opp_gain_timer > 0.0:
			_duel_opp_gain_timer = maxf(0.0, _duel_opp_gain_timer - delta)
			if _duel_opp_gain_timer <= 0.0:
				need_recolor = true
		if _duel_opp_loss_timer > 0.0:
			_duel_opp_loss_timer = maxf(0.0, _duel_opp_loss_timer - delta)
			if _duel_opp_loss_timer <= 0.0:
				need_recolor = true
		if need_recolor:
			_apply_duel_score_colors()
		if _duel_bounty_lbl and is_instance_valid(_duel_bounty_lbl) and _cached_ts != null and "duel_bounty_pool" in _cached_ts:
			var b_val: int = int(_cached_ts.duel_bounty_pool)
			if b_val != _duel_prev_bounty:
				_duel_prev_bounty = b_val
				_duel_bounty_lbl.text = "+%d" % b_val
		_update_duel_slowdown_hud(delta)
		if _bda and camera:
			var duel_opp: Node3D = null
			var opp_is_dead: bool = false
			for pid in remote_drones:
				var p = remote_drones[pid]
				if is_instance_valid(p) and p is Node3D:
					if bool(p.get("is_dead")):
						opp_is_dead = true
					else:
						duel_opp = p as Node3D
					break
			if duel_opp != null:
				_bda.setup(camera, duel_opp, 2)
			_update_duel_opp_dead_banner(opp_is_dead, delta)
		else:
			var opp_dead_fallback: bool = false
			for pid in remote_drones:
				var p = remote_drones[pid]
				if is_instance_valid(p) and bool(p.get("is_dead")):
					opp_dead_fallback = true
					break
			_update_duel_opp_dead_banner(opp_dead_fallback, delta)
		if lbl_energy_cargo:
			lbl_energy_cargo.visible = false
		if _ball_pointer_label:
			_ball_pointer_label.visible = false
		return

	if not ball:
		if lbl_energy_cargo:
			lbl_energy_cargo.visible = false
		if _ball_pointer_label:
			_ball_pointer_label.visible = false
		return

	var target_3d_pos = ball.global_position
	var b_carrier = ball.get("carrier")
	if b_carrier and is_instance_valid(b_carrier):
		target_3d_pos = b_carrier.global_position
	if lbl_energy_cargo:
		lbl_energy_cargo.visible = false

	# Стрелка направления мяча у прицела
	if _bda and camera and settings_service and settings_service.show_ball_dir_arrow:
		var _kind: int = 0
		var _tgt = ball
		var _self_c: bool = false
		if b_carrier and is_instance_valid(b_carrier):
			_self_c = b_carrier == self or (nm != null and nm.is_network_active and int(ball.get("carrier_peer_id")) == nm.my_peer_id)
			_tgt = b_carrier
			_kind = 1 if ball.get("carrier_team") == current_team else 2
		if not _self_c:
			_bda.setup(camera, _tgt, _kind)

	# 3. Индикатор-стрелка на HUD, указывающая на мяч / носителя (ДОК §4)
	if false and camera and _ball_pointer_label:
		var vp = get_viewport()
		if vp:
			var vp_size = vp.get_visible_rect().size
			var is_behind = camera.is_position_behind(target_3d_pos)
			var screen_pos = camera.unproject_position(target_3d_pos)

			var margin = 40.0
			var screen_center = vp_size * 0.5
			if is_behind or screen_pos.x < margin or screen_pos.x > vp_size.x - margin or screen_pos.y < margin or screen_pos.y > vp_size.y - margin:
				var dir = (screen_pos - screen_center)
				if is_behind:
					dir = -dir
				if dir.length_squared() < 0.001:
					dir = Vector2.UP
				dir = dir.normalized()

				var half_w = screen_center.x - margin
				var half_h = screen_center.y - margin
				var scale_f = minf(absf(half_w / (dir.x if absf(dir.x) > 0.0001 else 0.0001)), absf(half_h / (dir.y if absf(dir.y) > 0.0001 else 0.0001)))
				var edge_pos = screen_center + dir * scale_f

				_ball_pointer_label.position = edge_pos - Vector2(20.0, 12.0)
				_ensure_hud_i18n_cache()
				if _ball_pointer_label.text != _hud_txt_ball_arrow:
					_ball_pointer_label.text = _hud_txt_ball_arrow
				_ball_pointer_label.rotation = dir.angle()
				_ball_pointer_label.visible = true
			else:
				_ball_pointer_label.position = screen_pos - Vector2(16.0, 32.0)
				_ensure_hud_i18n_cache()
				if _ball_pointer_label.text != _hud_txt_ball:
					_ball_pointer_label.text = _hud_txt_ball
				_ball_pointer_label.rotation = 0.0
				_ball_pointer_label.visible = true

func update_energy_display() -> void:
	update_football_ui(0.0)

func show_cargo_full_hint() -> void:
	pass

func start_channeling(_target: Node, _duration: float) -> void:
	pass

func set_channeling_progress(_ratio: float, _cur_time: float, _total_duration: float) -> void:
	pass

func cancel_channeling(_reason: String = "") -> void:
	pass

func finish_channeling() -> void:
	pass

func on_enter_room(_room_team: String, _raid_multiplier: float = 1.0) -> void:
	pass


const _TEX_DUEL_PREY_128: Texture2D = preload("res://ui/icons/modes/duel_prey_128.png")
const _TEX_DUEL_HUNTER_128: Texture2D = preload("res://ui/icons/modes/duel_hunter_128.png")
const _TEX_DUEL_PREY_64: Texture2D = preload("res://ui/icons/modes/duel_prey_64.png")
const _TEX_DUEL_HUNTER_64: Texture2D = preload("res://ui/icons/modes/duel_hunter_64.png")
const _FONT_DUEL_BOLD: FontFile = preload("res://ui/fonts/Oswald-Bold.ttf")

func _make_duel_score_box(panel_name: String, is_left: bool) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var st := _make_hud_chamfer_style(UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, true)
	st.content_margin_left = 8.0
	st.content_margin_right = 8.0
	st.content_margin_top = 4.0
	st.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", st)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var role_bar := ColorRect.new()
	role_bar.custom_minimum_size = Vector2(0, 3)
	role_bar.color = UI.BORDER_DEFAULT
	role_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(role_bar)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(hbox)

	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(46, 46)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture = _TEX_DUEL_PREY_128 if is_left else _TEX_DUEL_HUNTER_128
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl_score := Label.new()
	lbl_score.text = "10000"
	lbl_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_score.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_score.add_theme_font_override("font", _FONT_DUEL_BOLD)
	lbl_score.add_theme_font_size_override("font_size", 28)
	lbl_score.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	lbl_score.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	lbl_score.add_theme_constant_override("outline_size", 3)
	lbl_score.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if is_left:
		hbox.add_child(icon_rect)
		hbox.add_child(lbl_score)
	else:
		hbox.add_child(lbl_score)
		hbox.add_child(icon_rect)

	return {"panel": panel, "style": st, "role": null, "role_bar": role_bar, "icon": icon_rect, "score": lbl_score}

func _ensure_duel_hud_nodes(hud: Node) -> void:
	if _duel_hud_root:
		return
	_duel_hud_root = Control.new()
	_duel_hud_root.name = "DuelScoreHUD"
	_duel_hud_root.theme = HUD_UI_THEME
	_duel_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_duel_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_duel_hud_root)

	# Свои очки — слева от индикаторов стиков
	var self_d := _make_duel_score_box("DuelSelfScorePanel", true)
	_duel_self_panel = self_d["panel"]
	_duel_self_style = self_d["style"]
	_duel_self_role_lbl = self_d["role"]
	_duel_self_role_bar = self_d["role_bar"]
	_duel_self_icon = self_d["icon"]
	_duel_self_score_lbl = self_d["score"]
	_duel_self_panel.offset_left = -254.0
	_duel_self_panel.offset_right = -90.0
	_duel_self_panel.offset_top = -94.0
	_duel_self_panel.offset_bottom = -32.0
	_duel_hud_root.add_child(_duel_self_panel)

	# Очки соперника — справа от индикаторов стиков
	var opp_d := _make_duel_score_box("DuelOppScorePanel", false)
	_duel_opp_panel = opp_d["panel"]
	_duel_opp_style = opp_d["style"]
	_duel_opp_role_lbl = opp_d["role"]
	_duel_opp_role_bar = opp_d["role_bar"]
	_duel_opp_icon = opp_d["icon"]
	_duel_opp_score_lbl = opp_d["score"]
	_duel_opp_panel.offset_left = 90.0
	_duel_opp_panel.offset_right = 254.0
	_duel_opp_panel.offset_top = -94.0
	_duel_opp_panel.offset_bottom = -32.0
	_duel_hud_root.add_child(_duel_opp_panel)

	# Таймер — компактный бейдж по центру над стиками
	var t_panel := PanelContainer.new()
	t_panel.name = "DuelTimerPanel"
	t_panel.anchor_left = 0.5
	t_panel.anchor_right = 0.5
	t_panel.anchor_top = 1.0
	t_panel.anchor_bottom = 1.0
	t_panel.offset_left = -52.0
	t_panel.offset_right = 52.0
	t_panel.offset_top = -132.0
	t_panel.offset_bottom = -102.0
	t_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_timer_panel = t_panel
	var t_st := _make_hud_chamfer_style(UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, true)
	t_st.content_margin_left = 8.0
	t_st.content_margin_right = 8.0
	t_st.content_margin_top = 2.0
	t_st.content_margin_bottom = 2.0
	t_panel.add_theme_stylebox_override("panel", t_st)
	var t_hb := HBoxContainer.new()
	t_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	t_hb.add_theme_constant_override("separation", 6)
	t_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t_tick_l := ColorRect.new()
	t_tick_l.custom_minimum_size = Vector2(2, 16)
	t_tick_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t_tick_l.color = UI.ACCENT_PRIMARY
	t_tick_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_hb.add_child(t_tick_l)
	_duel_timer_lbl = Label.new()
	_duel_timer_lbl.text = "05:00"
	_duel_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_duel_timer_lbl.add_theme_font_size_override("font_size", 18)
	_duel_timer_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_duel_timer_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_duel_timer_lbl.add_theme_constant_override("outline_size", 3)
	_duel_timer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_hb.add_child(_duel_timer_lbl)
	var t_tick_r := ColorRect.new()
	t_tick_r.custom_minimum_size = Vector2(2, 16)
	t_tick_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t_tick_r.color = UI.ACCENT_PRIMARY
	t_tick_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_hb.add_child(t_tick_r)
	t_panel.add_child(t_hb)
	_duel_hud_root.add_child(t_panel)

	# Плашка бонуса поимки (Bounty) — компактный счётчик без текста над соответствующим блоком
	_duel_bounty_panel = PanelContainer.new()
	_duel_bounty_panel.name = "DuelBountyPanel"
	_duel_bounty_panel.anchor_left = 0.5
	_duel_bounty_panel.anchor_right = 0.5
	_duel_bounty_panel.anchor_top = 1.0
	_duel_bounty_panel.anchor_bottom = 1.0
	_duel_bounty_panel.offset_left = -200.0
	_duel_bounty_panel.offset_right = -98.0
	_duel_bounty_panel.offset_top = -132.0
	_duel_bounty_panel.offset_bottom = -100.0
	_duel_bounty_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b_st := _make_hud_chamfer_style(Color(0.95, 0.78, 0.22, 0.75), 1.5, UI.CUT_SM, true)
	b_st.content_margin_left = 10.0
	b_st.content_margin_right = 10.0
	b_st.content_margin_top = 2.0
	b_st.content_margin_bottom = 2.0
	_duel_bounty_style = b_st
	_duel_bounty_panel.add_theme_stylebox_override("panel", b_st)
	_duel_bounty_title_lbl = null
	_duel_bounty_lbl = Label.new()
	_duel_bounty_lbl.text = "+0"
	_duel_bounty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_duel_bounty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_duel_bounty_lbl.add_theme_font_override("font", _FONT_DUEL_BOLD)
	_duel_bounty_lbl.add_theme_font_size_override("font_size", 18)
	_duel_bounty_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	_duel_bounty_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_duel_bounty_lbl.add_theme_constant_override("outline_size", 3)
	_duel_bounty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_bounty_panel.add_child(_duel_bounty_lbl)
	_duel_hud_root.add_child(_duel_bounty_panel)

	_duel_opp_dead_banner = PanelContainer.new()
	_duel_opp_dead_banner.name = "DuelOppDeadBanner"
	_duel_opp_dead_banner.anchor_left = 0.5
	_duel_opp_dead_banner.anchor_right = 0.5
	_duel_opp_dead_banner.anchor_top = 0.0
	_duel_opp_dead_banner.anchor_bottom = 0.0
	_duel_opp_dead_banner.offset_left = -195.0
	_duel_opp_dead_banner.offset_right = 195.0
	_duel_opp_dead_banner.offset_top = 12.0
	_duel_opp_dead_banner.offset_bottom = 48.0
	_duel_opp_dead_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_opp_dead_banner.visible = false
	var od_st := _make_hud_chamfer_style(UI.STATE_DANGER, 2.0, UI.CUT_SM, true, Color(0.14, 0.03, 0.04, 0.88))
	od_st.content_margin_left = 14.0
	od_st.content_margin_right = 14.0
	od_st.content_margin_top = 4.0
	od_st.content_margin_bottom = 4.0
	_duel_opp_dead_banner.add_theme_stylebox_override("panel", od_st)
	_duel_opp_dead_lbl = Label.new()
	_duel_opp_dead_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_duel_opp_dead_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_duel_opp_dead_lbl.add_theme_font_size_override("font_size", 15)
	_duel_opp_dead_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.85))
	_duel_opp_dead_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_duel_opp_dead_lbl.add_theme_constant_override("outline_size", 3)
	_duel_opp_dead_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_opp_dead_banner.add_child(_duel_opp_dead_lbl)
	_duel_hud_root.add_child(_duel_opp_dead_banner)

	# Вертикальная шкала замедления добычи — справа по центру (для обоих игроков)
	_duel_slowdown_panel = PanelContainer.new()
	_duel_slowdown_panel.name = "DuelSlowdownPanel"
	_duel_slowdown_panel.anchor_left = 1.0
	_duel_slowdown_panel.anchor_right = 1.0
	_duel_slowdown_panel.anchor_top = 0.5
	_duel_slowdown_panel.anchor_bottom = 0.5
	_duel_slowdown_panel.offset_left = -88.0
	_duel_slowdown_panel.offset_right = -16.0
	_duel_slowdown_panel.offset_top = -115.0
	_duel_slowdown_panel.offset_bottom = 115.0
	_duel_slowdown_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_duel_slowdown_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_duel_slowdown_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_slowdown_style = _make_hud_chamfer_style(UI.BORDER_DEFAULT, 2.0, UI.CUT_SM, true)
	_duel_slowdown_style.content_margin_left = 8.0
	_duel_slowdown_style.content_margin_right = 8.0
	_duel_slowdown_style.content_margin_top = 8.0
	_duel_slowdown_style.content_margin_bottom = 8.0
	_duel_slowdown_panel.add_theme_stylebox_override("panel", _duel_slowdown_style)

	var sd_vb := VBoxContainer.new()
	sd_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	sd_vb.add_theme_constant_override("separation", 5)
	sd_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_slowdown_panel.add_child(sd_vb)

	var sd_icon := TextureRect.new()
	sd_icon.custom_minimum_size = Vector2(36, 36)
	sd_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sd_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sd_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sd_icon.texture = _TEX_DUEL_PREY_128
	sd_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sd_vb.add_child(sd_icon)

	_duel_slowdown_pct_lbl = Label.new()
	_duel_slowdown_pct_lbl.text = "0%"
	_duel_slowdown_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_duel_slowdown_pct_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_duel_slowdown_pct_lbl.add_theme_font_override("font", _FONT_DUEL_BOLD)
	_duel_slowdown_pct_lbl.add_theme_font_size_override("font_size", 24)
	_duel_slowdown_pct_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_duel_slowdown_pct_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_duel_slowdown_pct_lbl.add_theme_constant_override("outline_size", 3)
	_duel_slowdown_pct_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sd_vb.add_child(_duel_slowdown_pct_lbl)

	_duel_slowdown_track = Control.new()
	_duel_slowdown_track.name = "DuelSlowdownTrack"
	_duel_slowdown_track.custom_minimum_size = Vector2(28, 128)
	_duel_slowdown_track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_duel_slowdown_track.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_duel_slowdown_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_slowdown_track.draw.connect(_draw_duel_slowdown_track)
	sd_vb.add_child(_duel_slowdown_track)

	var sd_enabled: bool = _cached_ts != null and _cached_ts.has_method("is_duel_slowdown_enabled") and _cached_ts.is_duel_slowdown_enabled()
	_duel_slowdown_panel.visible = sd_enabled
	_duel_hud_root.add_child(_duel_slowdown_panel)
	_reset_duel_slowdown_hud()
	_apply_hud_alpha_settings()

func _draw_duel_slowdown_track() -> void:
	if _duel_slowdown_track == null or not is_instance_valid(_duel_slowdown_track):
		return
	var sz: Vector2 = _duel_slowdown_track.size
	if sz.x <= 6.0 or sz.y <= 10.0:
		return
	var cut: float = minf(5.0, minf(sz.x, sz.y) * 0.35)
	var x0: float = 0.0
	var y0: float = 0.0
	var x1: float = sz.x
	var y1: float = sz.y
	var bg_poly := PackedVector2Array([
		Vector2(x0 + cut, y0), Vector2(x1 - cut, y0),
		Vector2(x1, y0 + cut), Vector2(x1, y1 - cut),
		Vector2(x1 - cut, y1), Vector2(x0 + cut, y1),
		Vector2(x0, y1 - cut), Vector2(x0, y0 + cut),
	])
	_duel_slowdown_track.draw_colored_polygon(bg_poly, Color(0.04, 0.05, 0.07, 0.90))

	var prog: float = clampf(_duel_slowdown_vis_progress, 0.0, 1.0)
	var fill_col := Color("#FF8C1A")
	var cap_col := Color(1.0, 0.88, 0.55, 0.95)
	var border_col: Color = UI.BORDER_DEFAULT.lerp(Color(1.0, 0.58, 0.16, 0.92), prog * 0.75)
	if _duel_slowdown_fatigue_state == GameRules.DuelFatigueState.RECOVERING:
		fill_col = Color("#35E07A")
		cap_col = Color(0.76, 1.0, 0.84, 0.98)
		border_col = Color(0.24, 0.90, 0.50, 0.95)
	elif _duel_slowdown_fatigue_state == GameRules.DuelFatigueState.REST_DELAY:
		var r_t: float = clampf(_duel_slowdown_rest_ratio, 0.0, 1.0)
		fill_col = Color("#FF8C1A").lerp(Color("#4DD8C8"), 0.25 + r_t * 0.45)
		cap_col = Color(0.55, 0.96, 0.92, 0.96)
		border_col = UI.BORDER_DEFAULT.lerp(Color(0.32, 0.88, 0.80, 0.92), 0.35 + r_t * 0.55)
	elif _duel_slowdown_fatigue_state == GameRules.DuelFatigueState.PAUSED:
		if prog > 0.002:
			fill_col = Color("#CC7A29")
			cap_col = Color(0.95, 0.84, 0.62, 0.88)
			border_col = UI.BORDER_DEFAULT.lerp(Color(0.85, 0.56, 0.24, 0.88), prog * 0.65)
		else:
			border_col = UI.BORDER_DEFAULT

	if prog > 0.002:
		var pad: float = 2.5
		var ix0: float = x0 + pad
		var iy0: float = y0 + pad
		var ix1: float = x1 - pad
		var iy1: float = y1 - pad
		var icut: float = maxf(1.0, cut - 1.5)
		var fill_h: float = (iy1 - iy0) * prog
		var y_fill: float = clampf(iy1 - fill_h, iy0, iy1)
		if iy1 - y_fill > 0.5:
			var ys: Array[float] = [y_fill]
			if iy0 + icut > y_fill + 0.05 and iy0 + icut < iy1 - 0.05:
				ys.append(iy0 + icut)
			if iy1 - icut > y_fill + 0.05 and iy1 - icut < iy1 - 0.05:
				ys.append(iy1 - icut)
			ys.append(iy1)

			var dx_at := func(y: float) -> float:
				if y < iy0 + icut:
					return (iy0 + icut) - y
				if y > iy1 - icut:
					return y - (iy1 - icut)
				return 0.0

			var fill_poly := PackedVector2Array()
			for y in ys:
				fill_poly.append(Vector2(ix1 - dx_at.call(y), y))
			for idx in range(ys.size() - 1, -1, -1):
				var y: float = ys[idx]
				fill_poly.append(Vector2(ix0 + dx_at.call(y), y))
			_duel_slowdown_track.draw_colored_polygon(fill_poly, fill_col)
			var dx_top: float = dx_at.call(y_fill)
			_duel_slowdown_track.draw_line(
				Vector2(ix0 + dx_top, y_fill),
				Vector2(ix1 - dx_top, y_fill),
				cap_col,
				1.8
			)

	if _duel_slowdown_fatigue_state == GameRules.DuelFatigueState.REST_DELAY and _duel_slowdown_rest_ratio > 0.01:
		var bar_pad: float = 2.5
		var b_cut: float = maxf(1.0, cut - 1.5)
		var bx0: float = x0 + bar_pad + b_cut
		var bx1: float = x1 - bar_pad - b_cut
		if bx1 > bx0 + 2.0:
			var by: float = y0 + bar_pad + 2.0
			_duel_slowdown_track.draw_line(
				Vector2(bx0, by),
				Vector2(bx0 + (bx1 - bx0) * clampf(_duel_slowdown_rest_ratio, 0.0, 1.0), by),
				Color(0.42, 0.96, 0.84, 0.92),
				2.5
			)

	var outline_pts := PackedVector2Array(bg_poly)
	outline_pts.append(bg_poly[0])
	_duel_slowdown_track.draw_polyline(outline_pts, border_col, 1.5, true)

func _reset_duel_slowdown_hud() -> void:
	_duel_slowdown_vis_progress = 0.0
	_duel_slowdown_drawn_progress = 0.0
	_duel_slowdown_shown_pct = 0
	_duel_slowdown_fatigue_state = 0
	_duel_slowdown_rest_ratio = 0.0
	_duel_slowdown_drawn_state = 0
	_duel_slowdown_drawn_rest_ratio = 0.0
	if _duel_slowdown_pct_lbl and is_instance_valid(_duel_slowdown_pct_lbl):
		_duel_slowdown_pct_lbl.text = "0%"
		_duel_slowdown_pct_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	if _duel_slowdown_style:
		_duel_slowdown_style.border_color = UI.BORDER_DEFAULT
	if _duel_slowdown_track and is_instance_valid(_duel_slowdown_track):
		_duel_slowdown_track.queue_redraw()

func _update_duel_slowdown_hud(delta: float) -> void:
	if _duel_slowdown_panel == null or not is_instance_valid(_duel_slowdown_panel):
		return
	var enabled: bool = _cached_ts != null and _cached_ts.has_method("is_duel_slowdown_enabled") and _cached_ts.is_duel_slowdown_enabled()
	if not enabled:
		if _duel_slowdown_panel.visible:
			_duel_slowdown_panel.visible = false
			_reset_duel_slowdown_hud()
		return
	if not _duel_slowdown_panel.visible:
		_duel_slowdown_panel.visible = true

	var target_prog: float = clampf(float(_cached_ts.duel_slowdown_progress), 0.0, 1.0)
	var target_pct_f: float = maxf(0.0, float(_cached_ts.duel_slowdown_pct))
	if target_prog <= 0.0001:
		_duel_slowdown_vis_progress = 0.0
	else:
		_duel_slowdown_vis_progress = lerpf(_duel_slowdown_vis_progress, target_prog, minf(1.0, delta * 14.0))

	var cur_state: int = int(_cached_ts.duel_fatigue_state) if "duel_fatigue_state" in _cached_ts else 0
	var cur_rest_ratio: float = 0.0
	if cur_state == GameRules.DuelFatigueState.REST_DELAY and "duel_rest_hold_sec" in _cached_ts:
		cur_rest_ratio = clampf(float(_cached_ts.duel_rest_hold_sec) / GameRules.DUEL_FATIGUE_REST_DELAY_SEC, 0.0, 1.0)
	_duel_slowdown_rest_ratio = cur_rest_ratio

	var shown_pct: int = int(round(target_pct_f))
	if shown_pct != _duel_slowdown_shown_pct or cur_state != _duel_slowdown_fatigue_state:
		_duel_slowdown_shown_pct = shown_pct
		if _duel_slowdown_pct_lbl and is_instance_valid(_duel_slowdown_pct_lbl):
			_duel_slowdown_pct_lbl.text = "%d%%" % shown_pct
			var pct_col := Color(1.0, 1.0, 1.0)
			if cur_state == GameRules.DuelFatigueState.RECOVERING:
				pct_col = Color("#5CFF9D")
			elif cur_state == GameRules.DuelFatigueState.REST_DELAY:
				pct_col = Color(0.72, 0.96, 0.90)
			elif shown_pct > 0:
				pct_col = Color(1.0, 0.78, 0.34)
			_duel_slowdown_pct_lbl.add_theme_color_override("font_color", pct_col)
	_duel_slowdown_fatigue_state = cur_state

	if _duel_slowdown_style:
		var target_border: Color = UI.BORDER_DEFAULT.lerp(Color(1.0, 0.55, 0.14, 0.92), _duel_slowdown_vis_progress)
		if cur_state == GameRules.DuelFatigueState.RECOVERING:
			target_border = Color(0.24, 0.90, 0.50, 0.95)
		elif cur_state == GameRules.DuelFatigueState.REST_DELAY:
			target_border = UI.BORDER_DEFAULT.lerp(Color(0.32, 0.88, 0.80, 0.92), 0.35 + cur_rest_ratio * 0.55)
		if not _duel_slowdown_style.border_color.is_equal_approx(target_border):
			_duel_slowdown_style.border_color = target_border

	var need_redraw: bool = (
		absf(_duel_slowdown_vis_progress - _duel_slowdown_drawn_progress) > 0.001
		or cur_state != _duel_slowdown_drawn_state
		or (cur_state == GameRules.DuelFatigueState.REST_DELAY and absf(cur_rest_ratio - _duel_slowdown_drawn_rest_ratio) > 0.01)
	)
	if need_redraw:
		_duel_slowdown_drawn_progress = _duel_slowdown_vis_progress
		_duel_slowdown_drawn_state = cur_state
		_duel_slowdown_drawn_rest_ratio = cur_rest_ratio
		if _duel_slowdown_track and is_instance_valid(_duel_slowdown_track):
			_duel_slowdown_track.queue_redraw()

func _ensure_anti_bus_hud(hud: Node) -> void:
	if _anti_bus_panel != null and is_instance_valid(_anti_bus_panel):
		return
	var panel := PanelContainer.new()
	panel.name = "AntiBusHUD"
	panel.theme = HUD_UI_THEME
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchors_preset = Control.PRESET_CENTER
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.74
	panel.anchor_bottom = 0.74
	panel.offset_left = -195.0
	panel.offset_right = 195.0
	panel.offset_top = -26.0
	panel.offset_bottom = 26.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.visible = false

	_anti_bus_style = _make_hud_chamfer_style(UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, true, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.86))
	_anti_bus_style.content_margin_left = 12.0
	_anti_bus_style.content_margin_right = 12.0
	_anti_bus_style.content_margin_top = 6.0
	_anti_bus_style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", _anti_bus_style)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var lbl := Label.new()
	lbl.name = "LblAntiBus"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(lbl)

	var bar := ProgressBar.new()
	bar.name = "BarAntiBus"
	bar.custom_minimum_size = Vector2(320, 10)
	bar.max_value = 1.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.visible = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", _make_hud_chamfer_style(UI.BORDER_DEFAULT, 1.0, UI.CUT_XS, false))
	_anti_bus_fill_style = _make_hud_chamfer_style(Color.TRANSPARENT, 0.0, UI.CUT_XS, false, UI.ACCENT_PRIMARY)
	bar.add_theme_stylebox_override("fill", _anti_bus_fill_style)
	vbox.add_child(bar)

	hud.add_child(panel)
	_anti_bus_panel = panel
	_anti_bus_lbl = lbl
	_anti_bus_bar = bar

func set_anti_bus_hud_state(state: Dictionary) -> void:
	var hud := get_node_or_null("HUD")
	if hud == null:
		return
	var status: int = int(state.get("status", GameRules.AntiBusStatus.NONE))
	if simple_flight_hud or not GameRules.is_football() or is_dead or status == GameRules.AntiBusStatus.NONE:
		if _anti_bus_panel and is_instance_valid(_anti_bus_panel):
			_anti_bus_panel.visible = false
		return
	_ensure_anti_bus_hud(hud)
	if _anti_bus_panel == null or not is_instance_valid(_anti_bus_panel):
		return

	var mode: int = int(state.get("mode", GameRules.anti_bus_mode))
	var progress: float = clampf(float(state.get("progress", 0.0)), 0.0, 1.0)
	var remaining: float = maxf(0.0, float(state.get("remaining", 0.0)))
	var defenders: int = int(state.get("defenders", 0))
	var shrunk: bool = bool(state.get("shrunk", false))

	var text_str: String = ""
	var col: Color = Color(0.35, 0.88, 1.0)
	var show_bar: bool = false

	_ensure_hud_i18n_cache()
	match status:
		GameRules.AntiBusStatus.GK_OK:
			if shrunk:
				text_str = _hud_txt_ab_gk_shrunk_fmt % defenders
				col = Color(1.0, 0.78, 0.25)
			else:
				text_str = _hud_txt_ab_gk_ok
				col = Color(0.35, 0.90, 1.0)
		GameRules.AntiBusStatus.PAUSED_BALL:
			text_str = _hud_txt_ab_paused
			col = Color(0.32, 0.92, 0.75)
			show_bar = progress > 0.01
		GameRules.AntiBusStatus.WARNING:
			if mode == GameRules.AntiBusMode.FOUR_SEC_RULE:
				text_str = _hud_txt_ab_4sec_fmt % remaining
			else:
				text_str = _hud_txt_ab_overload_fmt % remaining
			col = Color(1.0, 0.56, 0.16)
			show_bar = true
		GameRules.AntiBusStatus.SHRUNK:
			text_str = _hud_txt_ab_shrunk_fmt % defenders
			col = Color(1.0, 0.78, 0.25)
		GameRules.AntiBusStatus.FOUL:
			text_str = _hud_txt_ab_foul_fmt % remaining
			col = Color(1.0, 0.26, 0.26)
			show_bar = true

	_anti_bus_panel.visible = true
	if _anti_bus_lbl:
		_anti_bus_lbl.text = text_str
		_anti_bus_lbl.add_theme_color_override("font_color", col)
	if _anti_bus_style:
		_anti_bus_style.border_color = Color(col.r, col.g, col.b, 0.9)
	if _anti_bus_bar:
		_anti_bus_bar.visible = show_bar
		_anti_bus_bar.value = progress
	if _anti_bus_fill_style:
		_anti_bus_fill_style.fill_color = col

func apply_anti_bus_push(impulse: Vector3) -> void:
	if is_dead or not is_armed:
		return
	var out_spd: float = impulse.length()
	if out_spd <= 0.01:
		return
	var out_dir: Vector3 = impulse / out_spd
	var cur_along: float = velocity.dot(out_dir)
	if cur_along < out_spd:
		velocity += out_dir * (out_spd - cur_along)
	var sfx_w = get_node_or_null("/root/SfxService")
	if sfx_w and sfx_w.has_method("play_warn"):
		sfx_w.play_warn()

func _update_duel_opp_dead_banner(opp_is_dead: bool, delta: float) -> void:
	if _duel_opp_dead_banner == null or not is_instance_valid(_duel_opp_dead_banner):
		return
	if not opp_is_dead:
		_duel_opp_dead_banner.visible = false
		_duel_opp_dead_timer = 0.0
		return
	if not _duel_opp_dead_banner.visible:
		_duel_opp_dead_timer = GameRules.get_duel_respawn_delay()
		_duel_opp_dead_banner.visible = true
	else:
		_duel_opp_dead_timer = maxf(0.0, _duel_opp_dead_timer - delta)
	if _duel_opp_dead_lbl:
		_ensure_hud_i18n_cache()
		if _duel_opp_dead_timer > 0.05:
			_duel_opp_dead_lbl.text = _hud_txt_duel_opp_dead_sec_fmt % int(ceil(_duel_opp_dead_timer))
		else:
			_duel_opp_dead_lbl.text = _hud_txt_duel_opp_dead_wait

func _pulse_duel_label(lbl: Label) -> void:
	if not is_instance_valid(lbl):
		return
	lbl.pivot_offset = lbl.size * 0.5
	lbl.scale = Vector2(1.12, 1.12)
	var tw := create_tween()
	tw.tween_property(lbl, "scale", Vector2.ONE, 0.14)

func _on_team_scores_changed(blue_s: int, orange_s: int) -> void:
	if GameRules.is_duel():
		var my_s: int = blue_s if current_team == "blue" else orange_s
		var opp_s: int = orange_s if current_team == "blue" else blue_s
		if _duel_prev_self_score >= 0 and _duel_role_swap_guard <= 0.0:
			if my_s > _duel_prev_self_score:
				_duel_self_gain_timer = 0.45
				_duel_self_loss_timer = 0.0
				_pulse_duel_label(_duel_self_score_lbl)
			elif my_s < _duel_prev_self_score:
				_duel_self_loss_timer = 0.45
				_duel_self_gain_timer = 0.0
				_pulse_duel_label(_duel_self_score_lbl)
			if opp_s > _duel_prev_opp_score:
				_duel_opp_gain_timer = 0.45
				_duel_opp_loss_timer = 0.0
				_pulse_duel_label(_duel_opp_score_lbl)
			elif opp_s < _duel_prev_opp_score:
				_duel_opp_loss_timer = 0.45
				_duel_opp_gain_timer = 0.0
				_pulse_duel_label(_duel_opp_score_lbl)
		_duel_prev_self_score = my_s
		_duel_prev_opp_score = opp_s
		if _duel_self_score_lbl:
			_duel_self_score_lbl.text = "%d" % my_s
		if _duel_opp_score_lbl:
			_duel_opp_score_lbl.text = "%d" % opp_s
		_apply_duel_score_colors()
		return

	if lbl_score_blue:
		lbl_score_blue.text = "%d" % blue_s
		if current_team == "blue":
			lbl_score_blue.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
		else:
			lbl_score_blue.add_theme_color_override("font_color", Color(0.3, 0.72, 1.0))

	if lbl_score_orange:
		lbl_score_orange.text = "%d" % orange_s
		if current_team == "orange":
			lbl_score_orange.add_theme_color_override("font_color", Color(1.0, 0.80, 0.35))
		else:
			lbl_score_orange.add_theme_color_override("font_color", Color(1.0, 0.62, 0.18))

func _apply_duel_score_colors() -> void:
	var white_col := Color(1.0, 1.0, 1.0)
	var gain_col := Color(0.25, 0.95, 0.35)
	var loss_col := Color(1.0, 0.25, 0.25)
	var orange_col := Color(1.0, 0.68, 0.22)
	var blue_col := Color(0.38, 0.84, 1.0)
	var lead_border := Color(1.0, 0.85, 0.15, 1.0)
	var norm_border := Color(0.2, 0.24, 0.3, 0.65)

	var self_is_prey: bool = (current_team == "orange")
	var self_role_col: Color = orange_col if self_is_prey else blue_col
	var opp_role_col: Color = blue_col if self_is_prey else orange_col
	if _duel_self_icon:
		_duel_self_icon.texture = _TEX_DUEL_PREY_128 if self_is_prey else _TEX_DUEL_HUNTER_128
	if _duel_opp_icon:
		_duel_opp_icon.texture = _TEX_DUEL_HUNTER_128 if self_is_prey else _TEX_DUEL_PREY_128
	if _duel_self_role_bar:
		_duel_self_role_bar.color = self_role_col
	if _duel_opp_role_bar:
		_duel_opp_role_bar.color = opp_role_col

	if _duel_self_score_lbl:
		var c_self: Color = white_col
		if _duel_self_loss_timer > 0.0:
			c_self = loss_col
		elif _duel_self_gain_timer > 0.0:
			c_self = gain_col
		_duel_self_score_lbl.add_theme_color_override("font_color", c_self)

	if _duel_opp_score_lbl:
		var c_opp: Color = white_col
		if _duel_opp_loss_timer > 0.0:
			c_opp = loss_col
		elif _duel_opp_gain_timer > 0.0:
			c_opp = gain_col
		_duel_opp_score_lbl.add_theme_color_override("font_color", c_opp)

	var self_leads: bool = _duel_prev_self_score > _duel_prev_opp_score and _duel_prev_self_score >= 0
	var opp_leads: bool = _duel_prev_opp_score > _duel_prev_self_score and _duel_prev_opp_score >= 0
	if _duel_self_style:
		_duel_self_style.border_color = lead_border if self_leads else norm_border
		_duel_self_style.border_width = 3.0 if self_leads else 2.0
	if _duel_opp_style:
		_duel_opp_style.border_color = lead_border if opp_leads else norm_border
		_duel_opp_style.border_width = 3.0 if opp_leads else 2.0

	if _duel_bounty_panel:
		var is_runner_role: bool = (current_team == "orange")
		if _duel_bounty_is_right != is_runner_role:
			_duel_bounty_is_right = is_runner_role
			_apply_hud_alpha_settings()
		if _duel_bounty_style:
			_duel_bounty_style.border_color = Color(1.0, 0.52, 0.14, 0.90) if is_runner_role else Color(0.22, 0.72, 1.0, 0.90)
		if _duel_bounty_lbl:
			_duel_bounty_lbl.add_theme_color_override("font_color", Color.WHITE)

func _show_duel_role_banner(role_team: String, reason_text: String = "") -> void:
	if simple_flight_hud or not GameRules.is_duel():
		return
	var hud = get_node_or_null("HUD")
	if hud == null:
		return
	_ensure_duel_hud_nodes(hud)
	if _duel_role_banner == null:
		_duel_role_banner = PanelContainer.new()
		_duel_role_banner.name = "DuelRoleBanner"
		_duel_role_banner.anchor_left = 0.5
		_duel_role_banner.anchor_right = 0.5
		_duel_role_banner.anchor_top = 0.0
		_duel_role_banner.anchor_bottom = 0.0
		_duel_role_banner.offset_left = -180.0
		_duel_role_banner.offset_right = 180.0
		_duel_role_banner.offset_top = 56.0
		_duel_role_banner.offset_bottom = 112.0
		_duel_role_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE

		_duel_role_banner_style = _make_hud_chamfer_style(UI.BORDER_DEFAULT, 2.5, UI.CUT_BTN, true)
		_duel_role_banner_style.content_margin_left = 14.0
		_duel_role_banner_style.content_margin_right = 18.0
		_duel_role_banner_style.content_margin_top = 6.0
		_duel_role_banner_style.content_margin_bottom = 6.0
		_duel_role_banner.add_theme_stylebox_override("panel", _duel_role_banner_style)

		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 12)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_duel_role_banner.add_child(hb)

		_duel_role_banner_icon = TextureRect.new()
		_duel_role_banner_icon.custom_minimum_size = Vector2(40, 40)
		_duel_role_banner_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_duel_role_banner_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_duel_role_banner_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(_duel_role_banner_icon)

		_duel_role_banner_title = Label.new()
		_duel_role_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_duel_role_banner_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_duel_role_banner_title.add_theme_font_override("font", _FONT_DUEL_BOLD)
		_duel_role_banner_title.add_theme_font_size_override("font_size", 24)
		_duel_role_banner_title.add_theme_color_override("font_color", Color.WHITE)
		_duel_role_banner_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		_duel_role_banner_title.add_theme_constant_override("outline_size", 3)
		_duel_role_banner_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(_duel_role_banner_title)

		_duel_hud_root.add_child(_duel_role_banner)

	var is_runner: bool = (role_team == "orange")
	var bg_col := Color(0.55, 0.25, 0.03, 0.92) if is_runner else Color(0.05, 0.26, 0.52, 0.92)
	var border_col := Color(1.0, 0.56, 0.12, 1.0) if is_runner else Color(0.22, 0.72, 1.0, 1.0)

	_duel_role_banner_style.fill_color = bg_col
	_duel_role_banner_style.border_color = border_col
	if _duel_role_banner_icon:
		_duel_role_banner_icon.texture = _TEX_DUEL_PREY_64 if is_runner else _TEX_DUEL_HUNTER_64
	_duel_role_banner_title.text = I18nScript.t("YOU ARE PREY") if is_runner else I18nScript.t("YOU ARE HUNTER")
	_duel_role_banner_title.add_theme_color_override("font_color", Color.WHITE)

	if _duel_role_banner_tween and is_instance_valid(_duel_role_banner_tween):
		_duel_role_banner_tween.kill()
	_duel_role_banner.visible = true
	_duel_role_banner.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_duel_role_banner_tween = create_tween()
	_duel_role_banner_tween.tween_interval(0.95)
	_duel_role_banner_tween.tween_property(_duel_role_banner, "modulate:a", 0.0, 0.35)
	_duel_role_banner_tween.tween_callback(func():
		if is_instance_valid(_duel_role_banner):
			_duel_role_banner.visible = false
	)

func _trigger_duel_touch_kill_fx(contact_pos: Vector3, is_participant: bool) -> void:
	var fx_parent: Node = get_parent() if get_parent() else self
	CombatVfxScript.spawn_duel_touch_kill(fx_parent, contact_pos)
	var sfx: Node = get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("play_duel_touch_kill"):
		sfx.play_duel_touch_kill(contact_pos, is_participant)

func _on_duel_local_roles_swapped() -> void:
	if not GameRules.is_duel():
		return
	var is_touch_kill: bool = false
	var contact_pos: Vector3 = global_position
	var ts_fx: Node = get_team_score_manager()
	if ts_fx != null and "duel_last_touch_msec" in ts_fx and int(ts_fx.duel_last_touch_msec) > 0 and (Time.get_ticks_msec() - int(ts_fx.duel_last_touch_msec)) <= 600:
		is_touch_kill = true
		contact_pos = ts_fx.duel_last_touch_pos
		ts_fx.duel_last_touch_msec = 0
	else:
		for pid in remote_drones:
			var proxy_chk = remote_drones[pid]
			if is_instance_valid(proxy_chk) and proxy_chk is Node3D:
				var p3d: Node3D = proxy_chk as Node3D
				if global_position.distance_to(p3d.global_position) <= GameRules.get_player_touch_radius() + 3.5:
					is_touch_kill = true
					var runner_pos: Vector3 = global_position if current_team == "orange" else p3d.global_position
					var hunter_pos: Vector3 = p3d.global_position if current_team == "orange" else global_position
					contact_pos = runner_pos.lerp(hunter_pos, 0.35)
					break
	_duel_role_swap_guard = 0.25
	_duel_self_gain_timer = 0.0
	_duel_self_loss_timer = 0.0
	_duel_opp_gain_timer = 0.0
	_duel_opp_loss_timer = 0.0
	var new_team := "orange" if current_team == "blue" else "blue"
	select_team(new_team, false, true)
	for pid in remote_drones:
		var proxy = remote_drones[pid]
		if is_instance_valid(proxy):
			var new_p_team := "orange" if new_team == "blue" else "blue"
			if proxy.has_method("apply_team_swap"):
				proxy.apply_team_swap(new_p_team, false)
	_apply_duel_score_colors()
	_reset_duel_slowdown_hud()
	if is_dead:
		_pending_duel_role_banner_team = new_team
	else:
		_show_duel_role_banner(new_team, I18nScript.t("ROLE SWAP"))
	if is_touch_kill:
		_trigger_duel_touch_kill_fx(contact_pos, true)
	elif has_node("/root/SfxService"):
		get_node("/root/SfxService").play_duel_role_swap(new_team == "orange")
	if mod_demo:
		mod_demo.add_event("role_swap", net_peer_id, -1, global_position, I18nScript.t("Role swap"))

func _on_duel_net_roles_swapped(roles: Dictionary) -> void:
	if not GameRules.is_duel():
		return
	_duel_role_swap_guard = 0.25
	_duel_self_gain_timer = 0.0
	_duel_self_loss_timer = 0.0
	_duel_opp_gain_timer = 0.0
	_duel_opp_loss_timer = 0.0
	var nm = get_node_or_null("/root/NetworkManager")
	var my_pid: int = nm.my_peer_id if nm else 1
	var is_touch_kill: bool = false
	var contact_pos: Vector3 = global_position
	var ts_fx: Node = get_team_score_manager()
	if ts_fx != null and "duel_last_touch_msec" in ts_fx and int(ts_fx.duel_last_touch_msec) > 0 and (Time.get_ticks_msec() - int(ts_fx.duel_last_touch_msec)) <= 900:
		is_touch_kill = true
		contact_pos = ts_fx.duel_last_touch_pos
		ts_fx.duel_last_touch_msec = 0
	else:
		var prev_runner_node: Node3D = null
		var prev_hunter_node: Node3D = null
		for raw_pid in roles:
			var r_pid: int = int(raw_pid)
			var new_role: String = str(roles[raw_pid])
			var node_p: Node3D = self if (r_pid == my_pid) else (remote_drones.get(r_pid) as Node3D)
			if node_p != null and is_instance_valid(node_p):
				if new_role == "blue":
					prev_runner_node = node_p
				elif new_role == "orange":
					prev_hunter_node = node_p
		if prev_runner_node != null and prev_hunter_node != null:
			var dist_swap: float = prev_runner_node.global_position.distance_to(prev_hunter_node.global_position)
			if dist_swap <= GameRules.get_player_touch_radius() + 6.0:
				is_touch_kill = true
				contact_pos = prev_runner_node.global_position.lerp(prev_hunter_node.global_position, 0.35)
	if roles.has(my_pid):
		var new_team := str(roles[my_pid])
		if new_team != current_team:
			select_team(new_team, false, true)
	for pid in remote_drones:
		var proxy = remote_drones[pid]
		if is_instance_valid(proxy) and roles.has(pid):
			var new_p_team := str(roles[pid])
			if proxy.has_method("apply_team_swap"):
				proxy.apply_team_swap(new_p_team, false)
	_apply_duel_score_colors()
	_reset_duel_slowdown_hud()
	if is_dead:
		_pending_duel_role_banner_team = current_team
	else:
		_show_duel_role_banner(current_team, I18nScript.t("ROLE SWAP"))
	if is_touch_kill:
		_trigger_duel_touch_kill_fx(contact_pos, roles.has(my_pid))
	elif has_node("/root/SfxService"):
		get_node("/root/SfxService").play_duel_role_swap(current_team == "orange")
	if mod_demo:
		mod_demo.add_event("role_swap", my_pid, -1, global_position, I18nScript.t("Role swap"))

func _on_team_timer_changed(time_remaining: float) -> void:
	var ts_n = get_node_or_null("/root/TeamScoreManager")
	var gr_n = get_node_or_null("/root/GameRules")
	var is_inf_no_swap: bool = time_remaining < 0.0 or (ts_n != null and ts_n.is_infinite_mode and (not ts_n.side_swap_enabled or (gr_n != null and gr_n.has_method("is_duel") and gr_n.is_duel())))
	if is_inf_no_swap:
		if lbl_score_timer:
			lbl_score_timer.text = "∞"
			lbl_score_timer.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
		if _duel_timer_lbl:
			_duel_timer_lbl.text = "∞"
			_duel_timer_lbl.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
		return
	var sec_key: int = int(ceil(time_remaining))
	if sec_key == _last_timer_sec:
		return
	_last_timer_sec = sec_key
	var total_sec = int(ceil(time_remaining))
	var mins = total_sec / 60
	var secs = total_sec % 60
	var txt := "%02d:%02d" % [mins, secs]
	var t_col := Color(1.0, 1.0, 1.0)
	if total_sec <= 60:
		t_col = Color(1.0, 0.3, 0.3)
	elif total_sec <= 120:
		t_col = Color(1.0, 0.85, 0.2)
	if lbl_score_timer:
		lbl_score_timer.text = txt
		lbl_score_timer.add_theme_color_override("font_color", t_col)
	if _duel_timer_lbl:
		_duel_timer_lbl.text = txt
		_duel_timer_lbl.add_theme_color_override("font_color", t_col)
	if gr_n != null and gr_n.has_method("is_duel") and gr_n.is_duel():
		if total_sec >= 1 and total_sec <= 5 and has_node("/root/SfxService"):
			get_node("/root/SfxService").play_duel_countdown_tick(total_sec)
	elif not _post_goal_locked and total_sec >= 1 and total_sec <= 10:
		if has_node("/root/SfxService"):
			var pitch_t: float = 1.0 + (3 - total_sec) * 0.06 if total_sec <= 3 else 1.0
			get_node("/root/SfxService").play_countdown_tick(pitch_t)

func _update_open_center_marker() -> void:
	if simple_flight_hud:
		if _open_center_lbl and is_instance_valid(_open_center_lbl):
			_open_center_lbl.visible = false
		return
	var cm_io = preload("res://scripts/maps/custom_map_io.gd")
	if cm_io.active_world_bounded:
		if _open_center_lbl and is_instance_valid(_open_center_lbl):
			_open_center_lbl.visible = false
		return
	var dist_xz: float = Vector2(global_position.x, global_position.z).length()
	if dist_xz <= 300.0:
		if _open_center_lbl and is_instance_valid(_open_center_lbl):
			_open_center_lbl.visible = false
		return
	if _open_center_lbl == null or not is_instance_valid(_open_center_lbl):
		var hud := get_node_or_null("HUD")
		if hud == null:
			return
		_open_center_lbl = Label.new()
		_open_center_lbl.name = "OpenCenterMarker"
		_open_center_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_open_center_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_open_center_lbl.offset_top = 48.0
		_open_center_lbl.offset_bottom = 78.0
		_open_center_lbl.add_theme_font_size_override("font_size", 18)
		_open_center_lbl.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0, 0.92))
		_open_center_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(_open_center_lbl)
	var to_center := Vector2(-global_position.x, -global_position.z).normalized()
	var fwd3 := -global_transform.basis.z
	var fwd := Vector2(fwd3.x, fwd3.z)
	if fwd.length_squared() < 0.001:
		fwd = Vector2(0.0, -1.0)
	else:
		fwd = fwd.normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var ang := atan2(to_center.dot(right), to_center.dot(fwd))
	var arrows := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
	var idx := posmod(int(round(ang / (PI * 0.25))), 8)
	_ensure_hud_i18n_cache()
	_open_center_lbl.text = _hud_txt_center_fmt % [arrows[idx], int(round(dist_xz))]
	_open_center_lbl.visible = true

func _update_duel_zone_visual() -> void:
	var ts = get_team_score_manager()
	var nm_z = get_node_or_null("/root/NetworkManager")
	var in_net_warmup: bool = nm_z != null and nm_z.is_network_active and (GameRules.current_phase == GameRules.MatchPhase.READY_CHECK or GameRules.current_phase == GameRules.MatchPhase.PRE_MATCH_COUNTDOWN)
	var shrink_active: bool = ts != null and ts.is_match_active and not in_net_warmup and ts.duel_zone_active and ts.duel_zone_radius > 0.05
	var wall_active: bool = ts != null and ts.is_match_active and not in_net_warmup and ("duel_wall_zone_active" in ts) and bool(ts.duel_wall_zone_active)
	if not shrink_active:
		if _duel_zone_mesh and is_instance_valid(_duel_zone_mesh):
			_duel_zone_mesh.visible = false
	if not shrink_active and not wall_active:
		if _duel_zone_fog_rect and is_instance_valid(_duel_zone_fog_rect):
			_duel_zone_fog_rect.visible = false
		return
	if shrink_active:
		if _duel_zone_mesh == null or not is_instance_valid(_duel_zone_mesh):
			var parent_node: Node = get_parent() if get_parent() else (get_tree().current_scene if get_tree() else null)
			if parent_node == null:
				return
			_duel_zone_mesh = MeshInstance3D.new()
			_duel_zone_mesh.name = "DuelZoneSphere"
			_duel_zone_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sm := SphereMesh.new()
			sm.radius = 1.0
			sm.height = 2.0
			sm.radial_segments = 48
			sm.rings = 24
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://shaders/duel_zone.gdshader")
			_duel_zone_mat = mat
			sm.material = mat
			_duel_zone_mesh.mesh = sm
			parent_node.add_child(_duel_zone_mesh)
			_apply_duel_zone_settings()
		_duel_zone_mesh.visible = true
		_duel_zone_mesh.global_position = ts.duel_zone_center
		_duel_zone_mesh.scale = Vector3.ONE * ts.duel_zone_radius

	var out_depth: float = 0.0
	if not is_dead:
		if ts.has_method("get_duel_zone_outside_depth"):
			out_depth = ts.get_duel_zone_outside_depth(global_position)
		elif shrink_active:
			out_depth = maxf(0.0, global_position.distance_to(ts.duel_zone_center) - ts.duel_zone_radius)
	if out_depth > 0.0:
		if _duel_zone_fog_rect == null or not is_instance_valid(_duel_zone_fog_rect):
			var hud_node = get_node_or_null("HUD")
			if hud_node:
				_duel_zone_fog_rect = ColorRect.new()
				_duel_zone_fog_rect.name = "DuelZoneFog"
				_duel_zone_fog_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
				_duel_zone_fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hud_node.add_child(_duel_zone_fog_rect)
				hud_node.move_child(_duel_zone_fog_rect, 0)
		if _duel_zone_fog_rect and is_instance_valid(_duel_zone_fog_rect):
			var fog_a: float = clampf(0.18 + (out_depth / 15.0) * 0.42, 0.18, 0.62)
			var zc: Color = settings_service.zone_color if (settings_service and "zone_color" in settings_service) else Color(0.12, 0.48, 0.92, 1.0)
			_duel_zone_fog_rect.color = Color(zc.r * 0.25, zc.g * 0.29, zc.b * 0.52, fog_a)
			_duel_zone_fog_rect.visible = true
		if _duel_zone_warn_cd <= 0.0:
			_duel_zone_warn_cd = 1.1
			if has_node("/root/SfxService"):
				get_node("/root/SfxService").play_duel_zone_warning()
	elif _duel_zone_fog_rect and is_instance_valid(_duel_zone_fog_rect):
		_duel_zone_fog_rect.visible = false


func _apply_duel_zone_settings() -> void:
	if _duel_zone_mat == null or not is_instance_valid(_duel_zone_mat):
		return
	var ss_z: Node = get_settings()
	var z_col: Color = Color(0.12, 0.48, 0.92, 1.0)
	var z_alpha: float = 0.28
	var z_vis_dist: float = 0.0
	var z_always: bool = false
	if ss_z != null:
		if "zone_color" in ss_z:
			z_col = Color(ss_z.zone_color.r, ss_z.zone_color.g, ss_z.zone_color.b, 1.0)
		if "zone_alpha" in ss_z:
			z_alpha = clampf(float(ss_z.zone_alpha), 0.15, 1.0)
		if "zone_vis_distance" in ss_z:
			z_vis_dist = float(ss_z.zone_vis_distance)
		if "zone_always_visible" in ss_z:
			z_always = bool(ss_z.zone_always_visible)
	_duel_zone_mat.set_shader_parameter("zone_color", z_col)
	_duel_zone_mat.set_shader_parameter("alpha_base", z_alpha)
	_duel_zone_mat.set_shader_parameter("fade_near", 3.0)
	_duel_zone_mat.set_shader_parameter("fade_far", clampf(z_vis_dist, 5.0, 250.0) if z_vis_dist > 0.01 else 0.0)
	_duel_zone_mat.set_shader_parameter("always_visible", 1.0 if z_always else 0.0)

## Предупреждение за 30 секунд до смены сторон (5 минут 30 сек)
func _on_halftime_warning() -> void:
	if simple_flight_hud:
		return
	_sfx("play_warn")
	var hud = get_node_or_null("HUD")
	if not hud:
		return
	var old = hud.get_node_or_null("HalfTimeTopBanner")
	if old and is_instance_valid(old):
		old.queue_free()

	var banner = PanelContainer.new()
	banner.name = "HalfTimeTopBanner"
	banner.theme = HUD_UI_THEME
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	banner.offset_left = 60.0
	banner.offset_right = -60.0
	banner.offset_top = 45.0
	banner.offset_bottom = 105.0

	var sb := _make_hud_chamfer_style(UI.STATE_WARNING, 2.0, UI.CUT_SM, true, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.92))
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	banner.add_theme_stylebox_override("panel", sb)

	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(vbox)

	var lbl1 = Label.new()
	lbl1.text = I18nScript.t("WARNING: SIDES SWAP IN 30 SECONDS!")
	lbl1.theme_type_variation = &"LabelSection"
	lbl1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl1.add_theme_font_size_override("font_size", 20)
	lbl1.add_theme_color_override("font_color", UI.STATE_WARNING)
	vbox.add_child(lbl1)

	var lbl2 = Label.new()
	lbl2.text = I18nScript.t("Blue becomes Orange, and vice versa.")
	lbl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl2.add_theme_font_size_override("font_size", 14)
	lbl2.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	vbox.add_child(lbl2)

	hud.add_child(banner)
	banner.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, UI.ANIM_OPEN).set_ease(Tween.EASE_OUT)

	get_tree().create_timer(8.0).timeout.connect(func():
		if is_instance_valid(banner):
			banner.queue_free()
	)

## Смена сторон на 5-й минуте матча
func _on_halftime_swap() -> void:
	if simple_flight_hud:
		return
	var hud = get_node_or_null("HUD")
	if hud:
		var warn_b = hud.get_node_or_null("HalfTimeTopBanner")
		if warn_b and is_instance_valid(warn_b):
			warn_b.queue_free()

	is_armed = false
	arm_ready = false
	current_throttle = 0.0
	if _anti_bus_panel and is_instance_valid(_anti_bus_panel):
		_anti_bus_panel.visible = false
	velocity = Vector3.ZERO
	_post_goal_locked = true
	_post_goal_lock_timeout = 16.0

	var ts = get_team_score_manager()
	if ts and ts.has_method("pause_clock"):
		ts.pause_clock()

	var new_team = "orange" if current_team == "blue" else "blue"
	select_team(new_team, false, true)

	for pid in remote_drones:
		var proxy = remote_drones[pid]
		if is_instance_valid(proxy):
			var new_p_team = "orange" if proxy.team == "blue" else "blue"
			if proxy.has_method("apply_team_swap"):
				proxy.apply_team_swap(new_p_team, new_p_team == new_team)
			else:
				proxy.team = new_p_team
				if proxy.has_method("set_team_color"):
					var col = RemoteDroneProxy.TEAM_COLORS.get(new_p_team, Color(0.15, 0.75, 1.0))
					proxy.set_team_color(col)
				if proxy.has_method("set_is_teammate"):
					proxy.set_is_teammate(new_p_team == new_team)
			var brain = proxy.get_node_or_null("BotBrain")
			if brain:
				brain.team = new_p_team

	# Обновляем цвета плашек союзников в 2D HUD
	for pid in _teammate_labels:
		var lbl = _teammate_labels[pid]
		if is_instance_valid(lbl) and remote_drones.has(pid):
			var p = remote_drones[pid]
			var p_col = TEAM_COLORS.get(p.team, Color(0.15, 0.75, 1.0))
			lbl.add_theme_color_override("font_color", p_col)

	# Сразу телепортируем и фиксируем игрока и всех ботов на новых позициях спавна
	_perform_halftime_respawns(new_team)

	var ball = null
	if get_tree().current_scene:
		ball = get_tree().current_scene.find_child("FootballBall", true, false)
	if not ball:
		ball = get_node_or_null("/root/FootballBall")
	if ball and is_instance_valid(ball):
		var center_spawn = Vector3(0.0, GameRules.BALL_CENTER_Y, 0.0)
		var sc = get_tree().current_scene
		if sc and sc.has_method("get_ball_spawn"):
			center_spawn = sc.get_ball_spawn("center")
		if ball.has_method("drop_at"):
			ball.drop_at(center_spawn)
		ball.global_position = center_spawn
		ball.velocity = Vector3.ZERO

	if hud:
		var overlay = Control.new()
		overlay.name = "HalfTimeSwapOverlay"
		overlay.theme = HUD_UI_THEME
		overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var bg = ColorRect.new()
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.color = UI.OVERLAY_DIM
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_child(bg)

		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_child(center)

		var team_col := Color("#33B5FF") if new_team == "blue" else Color("#FF8C1A")

		var card = PanelContainer.new()
		card.custom_minimum_size = Vector2(560, 0)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := _make_hud_chamfer_style(team_col, 3.0, UI.CUT_PANEL, true, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.94))
		sb.content_margin_left = 44.0
		sb.content_margin_right = 44.0
		sb.content_margin_top = 26.0
		sb.content_margin_bottom = 26.0
		card.add_theme_stylebox_override("panel", sb)
		center.add_child(card)

		var vbox = VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 10)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(vbox)

		var top_bar := ColorRect.new()
		top_bar.custom_minimum_size = Vector2(0, 4)
		top_bar.color = team_col
		top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(top_bar)

		var lbl_title = Label.new()
		lbl_title.text = I18nScript.t("SIDE SWAP")
		lbl_title.theme_type_variation = &"LabelTitle"
		lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_title.add_theme_font_size_override("font_size", 48)
		lbl_title.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		vbox.add_child(lbl_title)

		var team_title_text = I18nScript.t("NOW YOU ARE BLUE") if new_team == "blue" else I18nScript.t("NOW YOU ARE ORANGE")
		var lbl_team = Label.new()
		lbl_team.text = team_title_text
		lbl_team.theme_type_variation = &"LabelSection"
		lbl_team.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_team.add_theme_font_size_override("font_size", 30)
		lbl_team.add_theme_color_override("font_color", team_col)
		vbox.add_child(lbl_team)

		var sep := ColorRect.new()
		sep.custom_minimum_size = Vector2(0, 1)
		sep.color = UI.BORDER_DEFAULT
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(sep)

		var b_sc = ts.blue_score if ts else 0
		var o_sc = ts.orange_score if ts else 0
		var lbl_score = Label.new()
		lbl_score.text = "%d  :  %d" % [b_sc, o_sc]
		lbl_score.theme_type_variation = &"LabelHudNumber"
		lbl_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_score.add_theme_font_size_override("font_size", 44)
		lbl_score.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		vbox.add_child(lbl_score)

		var lbl_sub = Label.new()
		lbl_sub.text = I18nScript.t("Scores kept · Bases swapped! Attack the opposite goal.")
		lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_sub.add_theme_font_size_override("font_size", 15)
		lbl_sub.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		vbox.add_child(lbl_sub)

		hud.add_child(overlay)
		overlay.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(overlay, "modulate:a", 1.0, UI.ANIM_OPEN).set_ease(Tween.EASE_OUT)

		get_tree().create_timer(4.0).timeout.connect(func():
			if is_instance_valid(overlay):
				overlay.queue_free()
			_start_halftime_countdown(hud, 10)
		)

func _perform_halftime_respawns(new_team: String) -> void:
	var my_sp_idx: int = 0
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.is_network_active and nm.players.has(nm.my_peer_id):
		my_sp_idx = int(nm.players[nm.my_peer_id].spawn_index)
	var my_trans = _find_spawn_transform(new_team, my_sp_idx)
	spawn_transform = my_trans
	_apply_spawn_pose(my_trans)
	is_armed = false
	arm_ready = false
	current_throttle = 0.0
	if _anti_bus_panel and is_instance_valid(_anti_bus_panel):
		_anti_bus_panel.visible = false
	_post_goal_locked = true
	_post_goal_lock_timeout = 16.0
	reset_physics_interpolation()

	for pid in remote_drones:
		var proxy = remote_drones[pid]
		if is_instance_valid(proxy):
			var p_idx: int = 0
			var brain = proxy.get_node_or_null("BotBrain")
			if brain and "spawn_idx" in brain:
				p_idx = int(brain.spawn_idx)
			elif nm and nm.players.has(pid):
				p_idx = int(nm.players[pid].spawn_index)
			var p_trans = _find_spawn_transform(proxy.team, p_idx)
			if proxy.has_method("set_initial_transform"):
				proxy.set_initial_transform(p_trans)
			else:
				proxy.global_transform = p_trans
				proxy.target_pos = p_trans.origin
				proxy.target_rot = p_trans.basis.get_rotation_quaternion()
			proxy.target_vel = Vector3.ZERO
			if brain and brain.has_method("teleport_to"):
				brain.teleport_to(p_trans.origin)

func _start_halftime_countdown(hud: Node, seconds_left: int) -> void:
	if GameRules.current_phase == GameRules.MatchPhase.ENDED or (end_game_scoreboard and end_game_scoreboard.visible):
		if hud:
			_clear_all_goal_overlays(hud)
		return
	is_armed = false
	velocity = Vector3.ZERO
	_post_goal_locked = true
	_post_goal_lock_timeout = float(seconds_left) + 2.0
	if seconds_left > 0:
		_update_countdown_overlay(hud, float(seconds_left))
		get_tree().create_timer(1.0).timeout.connect(func():
			_start_halftime_countdown(hud, seconds_left - 1)
		)
	else:
		_clear_all_goal_overlays(hud)
		_sfx("play_match_start")
		var ts = get_team_score_manager()
		if ts and ts.has_method("resume_clock"):
			ts.resume_clock()
		_post_goal_locked = false
		_post_goal_lock_timeout = 0.0
		is_armed = true
		arm_ready = true

func _on_match_ended(winner: String, b_score: int, o_score: int, end_reason: String = "", is_tech_win: bool = false) -> void:
	if simple_flight_hud:
		return
	if end_game_scoreboard and end_game_scoreboard.visible:
		return
	var hud_end = get_node_or_null("HUD")
	if hud_end:
		_clear_all_goal_overlays(hud_end)
	if mod_freeze_spec:
		mod_freeze_spec.reset_all()
	if freeze_hud and is_instance_valid(freeze_hud) and freeze_hud.has_method("hide_for_match_end"):
		freeze_hud.hide_for_match_end()
	var nm_e = get_node_or_null("/root/NetworkManager")
	if nm_e and nm_e.is_network_active and nm_e.is_host:
		nm_e.collect_player_stats()
	var outcome: int = 0
	if winner == current_team:
		outcome = 1
	elif winner == "blue" or winner == "orange":
		outcome = -1
	var sfx_e = get_node_or_null("/root/SfxService")
	if sfx_e and sfx_e.has_method("play_match_end"):
		sfx_e.play_match_end(outcome)
	_post_goal_locked = true
	_post_goal_lock_timeout = 999999.0
	velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_tech_win and not end_reason.is_empty():
		show_toast_message("⚡ " + end_reason, Color(0.45, 1.0, 0.55))
	if end_game_scoreboard:
		var p_dict: Dictionary = {}
		if nm_e and nm_e.is_network_active:
			p_dict = nm_e.players
		else:
			p_dict = _get_singleplayer_stats_dict()
		end_game_scoreboard.update_data(p_dict, b_score, o_score, winner, false, end_reason, is_tech_win)
		end_game_scoreboard.visible = true
		end_game_scoreboard.move_to_front()
	if mod_demo:
		mod_demo.stop_and_save()

func _on_restart_match_pressed() -> void:
	if mod_demo:
		mod_demo.stop_and_save()
		mod_demo.start_recording()
	if match_end_ui:
		match_end_ui.visible = false
	if end_game_scoreboard:
		end_game_scoreboard.visible = false
	if freeze_hud and is_instance_valid(freeze_hud):
		freeze_hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Сброс статистики за матч
	stat_energy_delivered = 0
	stat_energy_raided = 0
	stat_energy_collected = 0
	stat_deaths = 0
	stat_raids_count = 0
	stat_time_in_enemy_base = 0.0
	stat_kills = 0
	stat_assists = 0
	var ts = get_team_score_manager()
	if ts:
		ts.reset_match()
	_post_goal_locked = false
	_post_goal_lock_timeout = 0.0
	if GameRules.is_freeze_tag() and freeze_solo_controller != null and is_instance_valid(freeze_solo_controller) and freeze_solo_controller.has_method("restart_match"):
		freeze_solo_controller.restart_match()
	else:
		reset_drone()


func _on_score_event_notified(_team: String, _action: String, _amount: int, message: String) -> void:
	if _action == "goal":
		return
	var col = Color(0.3, 0.95, 0.4) if _action == "deposit" else Color(1.0, 0.55, 0.15)
	show_toast_message(message, col)

func show_toast_message(text: String, col: Color = Color.WHITE) -> void:
	if not toast_notification:
		return
	toast_notification.text = text
	toast_notification.add_theme_color_override("font_color", col)
	toast_notification.visible = true
	toast_notification.modulate = Color(1, 1, 1, 1)

	var tween = create_tween()
	tween.tween_interval(2.5)
	tween.tween_property(toast_notification, "modulate:a", 0.0, 0.5)
	tween.tween_callback(func(): toast_notification.visible = false)


var _cached_zone_blue: Area3D = null
var _cached_zone_orange: Area3D = null
var _zone_blue_search_ms: int = -10000
var _zone_orange_search_ms: int = -10000

func _get_base_zone(team: String) -> Area3D:
	if GameRules.is_duel():
		return null
	var now: int = Time.get_ticks_msec()
	if team == "blue":
		if _cached_zone_blue and is_instance_valid(_cached_zone_blue) and _cached_zone_blue.is_inside_tree():
			return _cached_zone_blue
		if now - _zone_blue_search_ms < 1000:
			return null
		_zone_blue_search_ms = now
		var z = get_node_or_null("../Zones/base_blue")
		if not z and is_inside_tree() and get_tree() and get_tree().current_scene:
			z = get_tree().current_scene.get_node_or_null("Zones/base_blue")
		if not z and get_parent():
			z = get_parent().get_node_or_null("Zones/base_blue")
		_cached_zone_blue = z as Area3D
		return _cached_zone_blue
	else:
		if _cached_zone_orange and is_instance_valid(_cached_zone_orange) and _cached_zone_orange.is_inside_tree():
			return _cached_zone_orange
		if now - _zone_orange_search_ms < 1000:
			return null
		_zone_orange_search_ms = now
		var z = get_node_or_null("../Zones/base_orange")
		if not z and is_inside_tree() and get_tree() and get_tree().current_scene:
			z = get_tree().current_scene.get_node_or_null("Zones/base_orange")
		if not z and get_parent():
			z = get_parent().get_node_or_null("Zones/base_orange")
		_cached_zone_orange = z as Area3D
		return _cached_zone_orange

func _is_point_in_base_zone(point: Vector3, area: Area3D) -> bool:
	if not area or not is_instance_valid(area):
		return false
	var col = area.get_node_or_null("CollisionShape") as CollisionShape3D
	if not col:
		for child in area.get_children():
			if child is CollisionShape3D:
				col = child
				break
	if not col or not (col.shape is BoxShape3D):
		return false
	var box = col.shape as BoxShape3D
	var local_pt = col.global_transform.affine_inverse() * point
	var extents = box.size * 0.5
	return (absf(local_pt.x) <= extents.x + 0.5
		and absf(local_pt.y) <= extents.y + 0.5
		and absf(local_pt.z) <= extents.z + 0.5)

func get_axis_val(dev_id: int, axis_idx: int, invert: bool) -> float:
	if dev_id == -1:
		return 0.0
	var val = Input.get_joy_axis(dev_id, axis_idx)
	return -val if invert else val

func _get_input_router() -> Node:
	if _router_cached == null or not is_instance_valid(_router_cached):
		if is_inside_tree():
			_router_cached = get_node_or_null("/root/InputRouter")
	return _router_cached

func _read_axis(axis_idx: int, invert: bool) -> float:
	var router = _get_input_router()
	var v: float = router.get_axis(axis_idx) if router else 0.0
	return -v if invert else v


func _process(_delta: float) -> void:
	if mod_demo:
		mod_demo.record_tick(_delta)
	mod_replay._replay_update(_delta)
	if mod_freeze_spec:
		mod_freeze_spec.update(_delta)
	if freeze_hud and freeze_hud.visible and freeze_hud.has_method("update_from_drone"):
		freeze_hud.update_from_drone(self, _delta)
	_process_camera_shake(_delta)
	_hold_tick(_delta)
	mod_chat._update_chat_fade()
	if _hp_bottom_prop and _hp_bottom_prop.is_inside_tree():
		var hp_alive: bool = current_hp > 0.0 and not is_dead
		var hp_ratio = clampf(current_hp / maxf(1.0, MAX_HP), 0.0, 1.0)
		if hp_alive:
			var rot_speed = lerpf(1.5, 22.0, hp_ratio)
			_hp_prop_angle += rot_speed * _delta
			if _hp_prop_angle > TAU:
				_hp_prop_angle = fmod(_hp_prop_angle, TAU)
		_hp_prop_redraw_timer += _delta
		if hp_alive != _hp_prop_was_alive or (hp_alive and _hp_prop_redraw_timer >= 0.033):
			_hp_prop_redraw_timer = 0.0
			_hp_prop_was_alive = hp_alive
			_hp_bottom_prop.queue_redraw()
	var router = _get_input_router()
	var r_id = router.device_id if router else -1
	if mod_hud:
		mod_hud._update_stick_hud(_hud_stick_thr, _hud_stick_yaw, _hud_stick_pit, _hud_stick_rol)
		if mod_hud.has_method("update_kbm_square_hud"):
			mod_hud.update_kbm_square_hud(_delta)
		mod_hud.update_telemetry_hud(r_id, _delta)
	# HUD фазы и ники союзников — медленные данные, ~8 раз/с достаточно
	_slow_hud_timer += _delta
	if _slow_hud_timer >= 0.12:
		_slow_hud_timer = 0.0
		_update_phase_hud()
		_update_teammate_hud_nicks()

var _router_cached: Node = null
var _hud_stick_thr: float = -1.0
var _hud_stick_yaw: float = 0.0
var _hud_stick_pit: float = 0.0
var _hud_stick_rol: float = 0.0
var _slow_hud_timer: float = 0.0
var _hp_prop_redraw_timer: float = 0.0
var _hp_prop_was_alive: bool = true

func _update_phase_hud() -> void:
	var hud = get_node_or_null("HUD")
	if hud == null:
		return
	if simple_flight_hud:
		var wb = hud.get_node_or_null("WarmupBanner")
		if wb:
			wb.visible = false
		return
	if _phase_kind != GameRules.current_phase and GameRules.current_phase == GameRules.MatchPhase.READY_CHECK:
		_phase_kind = GameRules.current_phase
		_phase_deadline_ms = Time.get_ticks_msec() + int(GameRules.WARMUP_MAX_WAIT_SEC * 1000.0)
	var left: float = maxf(0.0, (_phase_deadline_ms - Time.get_ticks_msec()) / 1000.0)
	var banner = hud.get_node_or_null("WarmupBanner")
	if _phase_kind == GameRules.MatchPhase.READY_CHECK and GameRules.current_phase == GameRules.MatchPhase.READY_CHECK:
		if banner == null:
			var panel := PanelContainer.new()
			panel.name = "WarmupBanner"
			panel.theme = HUD_UI_THEME
			panel.anchor_left = 0.5
			panel.anchor_right = 0.5
			panel.offset_left = -210.0
			panel.offset_right = 210.0
			panel.offset_top = 34.0
			panel.offset_bottom = 68.0
			panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
			panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sb := _make_hud_chamfer_style(UI.ACCENT_PRIMARY, 1.5, UI.CUT_SM, true, UI.HUD_PLATE_BG)
			sb.content_margin_left = 18.0
			sb.content_margin_right = 18.0
			sb.content_margin_top = 6.0
			sb.content_margin_bottom = 6.0
			panel.add_theme_stylebox_override("panel", sb)
			var lbl := Label.new()
			lbl.name = "WarmupLabel"
			lbl.theme_type_variation = &"LabelHudCaption"
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.add_theme_font_size_override("font_size", 15)
			lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.add_child(lbl)
			hud.add_child(panel)
			banner = panel
		banner.visible = true
		var warmup_lbl := banner.get_node_or_null("WarmupLabel") as Label
		if warmup_lbl:
			warmup_lbl.text = I18nScript.t("WARMUP  •  READY: %d/%d  •  %d S") % [_warmup_confirmed, _warmup_total, int(ceil(left))]
	elif banner != null:
		banner.visible = false
	if _phase_kind == GameRules.MatchPhase.PRE_MATCH_COUNTDOWN:
		var cd_num: int = int(ceil(left))
		if cd_num != _last_cd_num:
			_last_cd_num = cd_num
			_update_countdown_overlay(hud, left)

func _apply_safe_rotation(old_basis: Basis, target_basis: Basis, delta: float) -> Basis:
	if not is_inside_tree():
		return target_basis
	var world: World3D = get_world_3d()
	if world == null:
		return target_basis
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	if space_state == null:
		return target_basis
	if _rot_query == null:
		_rot_query = DroneCollisionHullScript.create_rotation_query(self)
	if _rot_col == null:
		_rot_col = KinematicCollision3D.new()
	var yaw_rate_deg_s: float = flight_model.current_yaw_rate if flight_model != null else 0.0
	var safe_basis: Basis = DroneCollisionHullScript.resolve_safe_rotation(
		self,
		space_state,
		_rot_query,
		_rot_col,
		old_basis,
		target_basis,
		yaw_rate_deg_s,
		delta
	)
	if flight_model != null and safe_basis.y.distance_squared_to(target_basis.y) > 1e-8:
		var target_tilt: float = old_basis.y.angle_to(target_basis.y)
		var safe_tilt: float = old_basis.y.angle_to(safe_basis.y)
		var ratio: float = clampf(safe_tilt / maxf(target_tilt, 1e-6), 0.0, 1.0)
		flight_model.current_roll_rate *= ratio
		flight_model.current_pitch_rate *= ratio
	return safe_basis

func _physics_process(delta: float) -> void:
	# ТЗ v12 §3.3-Г: Физическая заморозка при окончании матча
	if GameRules.current_phase == GameRules.MatchPhase.ENDED:
		velocity = Vector3.ZERO
		if trail:
			trail.set_active(Vector3.ZERO)
		return

	# ТЗ v12 §3.3-Б: Подтверждение управления в фазе WARMUP (READY_CHECK)
	if not _warmup_flight_confirmed:
		var nm_w := _get_nm()
		if nm_w != null and nm_w.is_network_active and GameRules.current_phase == GameRules.MatchPhase.READY_CHECK:
			if is_armed:
				_warmup_armed_time += delta
				if _warmup_armed_time >= 0.5:
					_warmup_flight_confirmed = true
					nm_w.notify_flight_confirmed()

	# Периодическая проверка наличия прокси для всех сетевых игроков
	_proxy_check_timer += delta
	if _proxy_check_timer >= 1.0:
		_proxy_check_timer = 0.0
		var nm := _get_nm()
		if nm and nm.is_network_active and nm.is_game_started:
			_ensure_all_proxies_spawned(nm)

	# Ники союзников обновляются в _process

	# Таймер неуязвимости после спавна
	if spawn_protection_time > 0.0:
		spawn_protection_time = maxf(0.0, spawn_protection_time - delta)

	# Логика смерти и таймера возрождения (в Дуэли 1–10 с без реплея; в Заморозке без автореспауна; в футболе 10 с: 2 с экран + 8 с реплей)
	if is_dead:
		if GameRules.is_freeze_tag():
			velocity = Vector3.ZERO
			return
		respawn_timer -= delta
		if GameRules.is_duel():
			if death_screen and not death_screen.visible:
				death_screen.visible = true
			if lbl_death_timer:
				_ensure_hud_i18n_cache()
				var d_sec: int = int(ceil(max(0.0, respawn_timer)))
				if d_sec != _last_death_timer_sec:
					_last_death_timer_sec = d_sec
					lbl_death_timer.text = _hud_txt_respawn_fmt % d_sec
		elif respawn_timer > GameRules.REPLAY_TOTAL_SEC:
			if death_screen and not death_screen.visible:
				death_screen.visible = true
			if lbl_death_timer:
				_ensure_hud_i18n_cache()
				var d_sec: int = int(ceil(max(0.0, respawn_timer)))
				if d_sec != _last_death_timer_sec:
					_last_death_timer_sec = d_sec
					lbl_death_timer.text = _hud_txt_respawn_fmt % d_sec
		elif not death_replay_started and respawn_timer > 0.0:
			death_replay_started = true
			if death_screen:
				death_screen.visible = false
			if mod_replay:
				mod_replay._crash_replay_start(respawn_timer)
		elif death_replay_started and respawn_timer > 0.0:
			if mod_replay and mod_replay._replay_active:
				mod_replay._crash_replay_update_countdown(int(ceil(max(0.0, respawn_timer))))
			elif death_screen and not death_screen.visible:
				# Если игрок нажал пропуск реплея, возвращаем экран ожидания
				death_screen.visible = true
			if death_screen and death_screen.visible and lbl_death_timer:
				_ensure_hud_i18n_cache()
				var d_sec: int = int(ceil(max(0.0, respawn_timer)))
				if d_sec != _last_death_timer_sec:
					_last_death_timer_sec = d_sec
					lbl_death_timer.text = _hud_txt_respawn_fmt % d_sec

		if respawn_timer <= 0.0:
			if mod_replay and mod_replay._replay_active:
				mod_replay._replay_stop()
			respawn()
			return
		velocity = Vector3.ZERO
		return

	# --- Проверка нахождения в карманах ворот и базах (v0.6) ---
	var p = global_position
	var in_blue_room = GameRules.is_goal_scored(p, "blue") or GameRules.is_point_in_goal_pocket(p, "blue")
	var in_orange_room = GameRules.is_goal_scored(p, "orange") or GameRules.is_point_in_goal_pocket(p, "orange")

	var in_any_goal_room = in_blue_room or in_orange_room
	if player_state:
		# Во время праздничной паузы и реплея гола кулдаун и лимит кармана приостановлены (ТЗ v0.7 P6)
		if GameRules.current_phase == GameRules.MatchPhase.GOAL_PAUSED or _goal_sequence_active or _post_goal_locked:
			player_state.room_stay_timer = 0.0
		elif in_any_goal_room:
			if player_state.room_reentry_cooldown > 0.0:
				show_toast_message(I18nScript.t("Goal pocket entry cooldown (%.1f s)!") % player_state.room_reentry_cooldown, Color(1.0, 0.3, 0.3))
				emergency_reset_drone()
			else:
				if not player_state.in_goal_room:
					player_state.enter_goal_room()
				# ТЗ v0.10 §1.3.3 / ТЗ v0.11 §3.6: Забивание гола гостем через RPC запрос
				var opp_room = (current_team == "orange" and in_blue_room) or (current_team == "blue" and in_orange_room)
				if opp_room and GameRules.is_drone_goal_allowed():
					var nm_inst := _get_nm()
					if _check_i_am_carrier(nm_inst):
						if nm_inst and nm_inst.is_network_active and not nm_inst.is_host:
							nm_inst.request_score_goal("blue" if in_blue_room else "orange")
		elif not in_any_goal_room and player_state.in_goal_room:
			player_state.exit_goal_room()

		# Проверка лимита в кармане ворот (T1) — отключена во время празднования и реплея гола
		if not _goal_sequence_active and not _post_goal_locked and GameRules.current_phase != GameRules.MatchPhase.GOAL_PAUSED and player_state.in_goal_room and player_state.room_stay_timer >= GameRules.ROOM_MAX_STAY_SEC:
			show_toast_message(I18nScript.t("Goal pocket time limit reached! Returning to base."), Color(1.0, 0.4, 0.2))
			player_state.room_reentry_cooldown = GameRules.ROOM_REENTRY_COOLDOWN
			emergency_reset_drone()

	# Безопасная зона: дрон на СВОЕЙ базе (ремонт)
	var z_blue = _get_base_zone("blue")
	var z_orange = _get_base_zone("orange")
	var in_blue_base = _is_point_in_base_zone(p, z_blue) if z_blue else false
	var in_orange_base = _is_point_in_base_zone(p, z_orange) if z_orange else false
	is_in_home_base = false if GameRules.is_freeze_tag() else ((current_team == "blue" and in_blue_base) or (current_team == "orange" and in_orange_base))

	# 1. Регулировка угла камеры при зажатии стрелок + оверлей
	var tilt_changed = false
	if Input.is_key_pressed(KEY_UP):
		camera_tilt_angle = clamp(camera_tilt_angle + TILT_SPEED * delta, MIN_TILT, MAX_TILT)
		tilt_changed = true
	elif Input.is_key_pressed(KEY_DOWN):
		camera_tilt_angle = clamp(camera_tilt_angle - TILT_SPEED * delta, MIN_TILT, MAX_TILT)
		tilt_changed = true

	if tilt_changed:
		update_camera_tilt()
		_show_tilt_overlay()
		_tilt_dirty = true
		# Сразу кладём угол в настройки (только в памяти): любое сохранение будет с верным значением
		if settings_service:
			settings_service.camera_angle = camera_tilt_angle
	elif _tilt_dirty:
		# Стрелку отпустили — один раз пишем на диск
		_tilt_dirty = false
		if settings_service:
			settings_service.save_settings()

	# Таймер скрытия оверлея угла камеры (2 секунды)
	if _tilt_overlay_timer > 0.0:
		_tilt_overlay_timer -= delta
		if _tilt_overlay_timer <= 0.0 and _tilt_overlay_panel:
			_tilt_overlay_panel.visible = false

	var router = _get_input_router()
	var kbm_ui_blocked: bool = is_paused \
		or (pause_menu != null and is_instance_valid(pause_menu) and pause_menu.visible) \
		or (mod_chat != null and mod_chat.is_chat_open()) \
		or (mod_replay != null and mod_replay._replay_active) \
		or is_dead \
		or is_frozen \
		or (calibration_wizard != null and is_instance_valid(calibration_wizard) and calibration_wizard.visible) \
		or (end_game_scoreboard != null and is_instance_valid(end_game_scoreboard) and end_game_scoreboard.visible) \
		or (match_end_ui != null and is_instance_valid(match_end_ui) and match_end_ui.visible)
	if router and router.has_method("set_kbm_capture_blocked"):
		router.set_kbm_capture_blocked(kbm_ui_blocked)
		if _kbm_was_ui_blocked and not kbm_ui_blocked and router.has_method("on_pause_resumed"):
			router.on_pause_resumed()
	_kbm_was_ui_blocked = kbm_ui_blocked

	# Если мастер калибровки открыт — обрабатываем его и блокируем физику
	if calibration_wizard and calibration_wizard.visible:
		var router_dev = router.device_id if router else -1
		mod_calib._process_wizard([router_dev] if router_dev != -1 else [])
		return

	var has_pad: bool = router.has_device() if router else false
	var kbd_debug: bool = mod_hud._is_kbd_debug()
	var use_kbm: bool = false
	var kbm_can_arm: bool = false
	var kbm_low_thr_seen: bool = false
	var raw_thr: float = -1.0
	var raw_yaw: float = 0.0
	var raw_pit: float = 0.0
	var raw_rol: float = 0.0
	var hud_rol: float = 0.0
	var norm_throttle: float = 0.0

	if router and router.has_method("sample_flight_channels"):
		if router.has_method("set_pad_axis_mapping"):
			if router != _last_pad_map_router \
				or _last_pad_axis_thr != axis_throttle or _last_pad_inv_thr != inv_throttle or _last_pad_thr_half != throttle_half_range \
				or _last_pad_axis_yaw != axis_yaw or _last_pad_inv_yaw != inv_yaw \
				or _last_pad_axis_pit != axis_pitch or _last_pad_inv_pit != inv_pitch \
				or _last_pad_axis_rol != axis_roll or _last_pad_inv_rol != inv_roll:
				router.set_pad_axis_mapping(axis_throttle, inv_throttle, throttle_half_range, axis_yaw, inv_yaw, axis_pitch, inv_pitch, axis_roll, inv_roll)
				_last_pad_map_router = router
				_last_pad_axis_thr = axis_throttle
				_last_pad_inv_thr = inv_throttle
				_last_pad_thr_half = throttle_half_range
				_last_pad_axis_yaw = axis_yaw
				_last_pad_inv_yaw = inv_yaw
				_last_pad_axis_pit = axis_pitch
				_last_pad_inv_pit = inv_pitch
				_last_pad_axis_rol = axis_roll
				_last_pad_inv_rol = inv_roll
		var sample: Dictionary = router.sample_flight_channels(delta, kbd_debug)
		use_kbm = bool(sample.get("use_kbm", false))
		has_pad = bool(sample.get("has_pad", has_pad))
		raw_thr = float(sample.get("throttle", -1.0))
		raw_yaw = float(sample.get("yaw", 0.0))
		raw_pit = float(sample.get("pitch", 0.0))
		raw_rol = float(sample.get("roll", 0.0))
		hud_rol = float(sample.get("hud_roll", raw_rol))
		norm_throttle = float(sample.get("throttle_unit", 0.0))
		kbm_can_arm = bool(sample.get("kbm_can_arm", false))
		kbm_low_thr_seen = bool(sample.get("kbm_low_throttle_seen", false))
	elif has_pad:
		raw_thr = _read_axis(axis_throttle, inv_throttle)
		raw_yaw = _read_axis(axis_yaw, inv_yaw)
		raw_pit = _read_axis(axis_pitch, inv_pitch)
		raw_rol = _read_axis(axis_roll, inv_roll)
		hud_rol = _read_axis(axis_roll, false)
		norm_throttle = clampf(raw_thr, 0.0, 1.0) if throttle_half_range else clampf((raw_thr + 1.0) * 0.5, 0.0, 1.0)

	_last_use_kbm = use_kbm
	_dbg_thr = raw_thr
	_dbg_yaw = raw_yaw
	_dbg_pit = raw_pit
	_dbg_rol = raw_rol
	current_throttle = norm_throttle
	if _drone_sound:
		if is_armed and not is_dead and not is_paused and not _post_goal_locked and not is_frozen:
			if _drone_sound._is_stopped:
				_drone_sound.start_sound()
		else:
			if not _drone_sound._is_stopped:
				_drone_sound.stop_sound()

	# Для HUD и превью приводим газ к диапазону -1..+1
	var hud_thr: float = norm_throttle * 2.0 - 1.0

	# E1 (TZ v0.8 / v0.9 §10): Фиксируем значения стиков для HUD (само обновление UI выполняется в _process)
	_hud_stick_thr = hud_thr
	_hud_stick_yaw = raw_yaw
	_hud_stick_pit = raw_pit
	_hud_stick_rol = hud_rol
	if mod_hud:
		mod_hud.last_stick_input = Vector4(hud_thr, raw_yaw, raw_pit, hud_rol)

	# Обновление шкалы сигнала и 3D превью-модели в меню
	if bar_thr: bar_thr.value = hud_thr
	if bar_yaw: bar_yaw.value = raw_yaw
	if bar_pit: bar_pit.value = raw_pit
	if bar_rol: bar_rol.value = raw_rol
	var idle_vis: float = settings_service.throttle_idle if settings_service else 0.0
	var motor_intensity: float = clampf(maxf(norm_throttle, idle_vis) * 0.75 + abs(raw_pit) * 0.35, 0.0, 1.0) if is_armed else 0.0
	if drone_visual_model and drone_visual_model.visible and drone_visual_model.has_method("spin_propellers"):
		drone_visual_model.spin_propellers(delta, motor_intensity)

	# --- Единая логика армирования (Liftoff-стиль) ---
	var freeze_start_locked: bool = _is_freeze_start_locked()
	var can_arm: bool = has_pad or kbd_debug or (use_kbm and kbm_can_arm)
	if can_arm and not is_armed and not _post_goal_locked:
		if norm_throttle <= ARM_LOW or (use_kbm and kbm_low_thr_seen):
			arm_ready = true
		if not freeze_start_locked and arm_ready and norm_throttle >= ARM_HIGH:
			is_armed = true
			_spawn_stand_active = false
			_disarmed_time = 0.0
			_sfx("play_drone_arm")

	if not is_armed and not is_dead:
		_disarmed_time += delta
	else:
		_disarmed_time = 0.0

	# Обновление состояния игрока (ремонт HP на своей базе)
	if player_state:
		player_state.is_in_home_base = is_in_home_base
		player_state.update(delta)
		current_hp = player_state.current_hp
		spawn_protection_time = player_state.invulnerability_timer
		var hp_int_now: int = int(round(current_hp))
		var low_hp_now: bool = (current_hp <= 30.0 and current_hp > 0.0 and not is_dead)
		if hp_int_now != _last_hp_shown or is_dead != _last_hp_dead_shown or low_hp_now != _last_hp_low_shown:
			update_hp_display()
		_flyby_check_acc += delta
		if _flyby_check_acc >= GameRules.DRONE_FLYBY_CHECK_INTERVAL:
			var dt_fb: float = _flyby_check_acc
			_flyby_check_acc = 0.0
			for cd_pid in _flyby_cooldowns.keys():
				var rem: float = float(_flyby_cooldowns[cd_pid]) - dt_fb
				if rem <= 0.0 or not remote_drones.has(cd_pid):
					_flyby_cooldowns.erase(cd_pid)
				else:
					_flyby_cooldowns[cd_pid] = rem
			for in_pid in _flyby_inside.keys():
				if not remote_drones.has(in_pid):
					_flyby_inside.erase(in_pid)
			var sfx_fb := _get_sfx()
			if sfx_fb and sfx_fb.has_method("play_drone_flyby"):
				var exit_dist_sq: float = GameRules.DRONE_FLYBY_EXIT_DIST * GameRules.DRONE_FLYBY_EXIT_DIST
				var enter_dist_sq: float = GameRules.DRONE_FLYBY_ENTER_DIST * GameRules.DRONE_FLYBY_ENTER_DIST
				for pid in remote_drones:
					var rp = remote_drones[pid]
					if not is_instance_valid(rp) or rp.is_dead or not rp.is_inside_tree():
						_flyby_inside.erase(pid)
						continue
					var dist_sq: float = global_position.distance_squared_to(rp.global_position)
					if dist_sq > exit_dist_sq:
						_flyby_inside[pid] = false
					elif dist_sq <= enter_dist_sq and not bool(_flyby_inside.get(pid, false)):
						_flyby_inside[pid] = true
						if float(_flyby_cooldowns.get(pid, 0.0)) <= 0.0:
							var rel_spd: float = (rp.target_vel - velocity).length()
							if rel_spd >= GameRules.DRONE_FLYBY_MIN_REL_SPEED:
								sfx_fb.play_drone_flyby(rp.global_position, rel_spd)
								_flyby_cooldowns[pid] = GameRules.DRONE_FLYBY_COOLDOWN_SEC
								break
		_fb_ui_acc += delta
		_fb_ui_tick += 1
		if _fb_ui_tick >= 4:
			update_football_ui(_fb_ui_acc)
			_fb_ui_acc = 0.0
			_fb_ui_tick = 0

	# Если открыто меню паузы — моторы отключены, но свободное падение и инерция продолжаются
	if is_paused:
		velocity += Vector3.DOWN * GameRules.FLIGHT_GRAVITY * delta
		velocity *= exp(-GameRules.DRONE_PAUSE_DAMPING_RATE * delta)
		move_and_slide()
		if trail:
			trail.set_active(Vector3.ZERO)
		return

	# Если идёт обратный отсчёт после гола или смены сторон — дрон заблокирован на спавне (ТЗ v0.9 §5.2 / ТЗ v0.10 §1.2)
	if _post_goal_locked:
		is_armed = false
		_post_goal_lock_timeout -= delta
		if _post_goal_lock_timeout <= 0.0:
			_post_goal_locked = false
		else:
			if _spawn_stand_active:
				_hold_spawn_stand()
			else:
				velocity = Vector3.ZERO
				if trail:
					trail.set_active(Vector3.ZERO)
			return

	# ТЗ v0.10 §1.3.2 / ТЗ v0.11 §3.4: Запрос на отбор/подбор мяча от гостя при физическом касании
	_steal_request_cooldown = maxf(0.0, _steal_request_cooldown - delta)
	var ball = _get_ball()
	if ball and is_instance_valid(ball) and _steal_request_cooldown <= 0.0:
		var nm_touch := _get_nm()
		if nm_touch and nm_touch.is_network_active and not nm_touch.is_host:
			var b_state = ball.get("current_state")
			if b_state == 0:
				if global_position.distance_to(ball.global_position) <= GameRules.PICKUP_RADIUS:
					nm_touch.request_steal_ball(global_position)
					_steal_request_cooldown = 0.15
			elif b_state == 1:
				var b_team = ball.get("carrier_team")
				if b_team != current_team and global_position.distance_to(ball.global_position) <= GameRules.get_player_touch_radius():
					nm_touch.request_steal_ball(global_position)
					_steal_request_cooldown = 0.15

	if is_frozen:
		if _spawn_stand_active:
			_hold_spawn_stand()
			return
		if mod_freeze_spec and mod_freeze_spec.is_local_frozen:
			global_position = mod_freeze_spec.frozen_position
			global_transform.basis = mod_freeze_spec.frozen_basis
		velocity = Vector3.ZERO
		if flight_model:
			flight_model.velocity = Vector3.ZERO
		if trail:
			trail.set_active(Vector3.ZERO)
		return

	if freeze_start_locked:
		is_armed = false
		if _spawn_stand_active:
			_hold_spawn_stand()
		else:
			velocity = Vector3.ZERO
			if flight_model:
				flight_model.velocity = Vector3.ZERO
			if trail:
				trail.set_active(Vector3.ZERO)
		return

	# --- DISARMED: дрон лежит на полу или стоит на стартовой подставке, ждёт армирования ---
	if not is_armed:
		if _spawn_stand_active:
			_hold_spawn_stand()
			return
		velocity.x = move_toward(velocity.x, 0.0, GameRules.DRONE_DISARMED_FLOOR_DECEL * delta)
		velocity.z = move_toward(velocity.z, 0.0, GameRules.DRONE_DISARMED_FLOOR_DECEL * delta)
		velocity.y -= GameRules.FLIGHT_GRAVITY * delta
		move_and_slide()
		var disarmed_cols: int = mini(get_slide_collision_count(), 4)
		for i in range(disarmed_cols):
			var cn: Vector3 = get_slide_collision(i).get_normal()
			if cn.length_squared() > 1e-6:
				var cnn: Vector3 = cn.normalized()
				if velocity.dot(cnn) < 0.0:
					velocity = velocity.slide(cnn)
				if cnn.y > GameRules.DRONE_FLOOR_NORMAL_MIN_Y and velocity.length_squared() < 0.01:
					velocity = Vector3.ZERO
					break
		if flight_model:
			flight_model.velocity = velocity
			flight_model.actual_throttle = 0.0
		if trail:
			trail.set_active(Vector3.ZERO)
		return

	# Если армирование включилось программно после отсчёта — удерживаем наклонную подставку до первого газа
	if _spawn_stand_active:
		if norm_throttle < ARM_HIGH:
			_hold_spawn_stand()
			return
		_spawn_stand_active = false

	# Телеметрия стиков (только при реальном управлении дроном в полёте)
	var stats_svc := _get_stats_service()
	if stats_svc != null and stats_svc.has_method("record_stick_sample"):
		var ui_blocks_stick: bool = (pause_menu and pause_menu.visible) \
			or (mod_chat and mod_chat.is_chat_open()) \
			or (mod_replay and mod_replay._replay_active) \
			or (use_kbm and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
		if not ui_blocks_stick:
			stats_svc.record_stick_sample(
				"kbm" if use_kbm else "pad",
				Vector2(raw_yaw, raw_thr),
				Vector2(raw_rol, raw_pit)
			)

	# Угловое вращение дрона (Rate Mode: скорость вращения deg/s через кривые рейтов)
	var deadband: float = current_rate_profile.stick_deadband if current_rate_profile else (settings_service.deadzone if settings_service else 0.05)
	var rate_type: int = current_rate_profile.rate_type if current_rate_profile else RateMath.RATE_TYPE_BETAFLIGHT
	var roll_cfg = current_rate_profile.roll if current_rate_profile else null
	var pitch_cfg = current_rate_profile.pitch if current_rate_profile else null
	var yaw_cfg = current_rate_profile.yaw if current_rate_profile else null

	var roll_rate_deg_s = (RateMath.evaluate_axis_typed(raw_rol, roll_cfg, deadband, rate_type) if roll_cfg else 0.0)
	var pitch_rate_deg_s = (RateMath.evaluate_axis_typed(raw_pit, pitch_cfg, deadband, rate_type) if pitch_cfg else 0.0)
	var yaw_rate_deg_s = (RateMath.evaluate_axis_typed(raw_yaw, yaw_cfg, deadband, rate_type) if yaw_cfg else 0.0)

	# Acro вращение работает всегда (физика GEPRC MARK5 6S)
	if flight_model == null:
		flight_model = FlightModel.new(MAX_THRUST, 1.0)
		flight_model.apply_mark5_profile()
		_sync_flight_model_from_settings()
	var prev_basis: Basis = transform.basis
	flight_model.basis = prev_basis
	var target_basis: Basis = flight_model.apply_acro_rotation(roll_rate_deg_s, pitch_rate_deg_s, yaw_rate_deg_s, delta)
	var safe_basis: Basis = _apply_safe_rotation(prev_basis, target_basis, delta)
	transform.basis = safe_basis
	flight_model.basis = safe_basis

	# --- Линейная физика дрона (замедление носителя мяча + замедление убегающего в Дуэли) ---
	if flight_model:
		if _cached_mode_id != GameRules.current_mode:
			_cached_mode_id = GameRules.current_mode
			var mode_cfg = GameRules.get_mode_cfg(_cached_mode_id)
			_cached_carrier_slowdown = float(mode_cfg.get("carrier_slowdown", 0.15))
		var slowdown: float = _cached_carrier_slowdown
		var base_speed_mult: float = player_state.get_speed_multiplier(slowdown) if player_state else 1.0
		var duel_thrust_mult: float = 1.0
		var duel_drag_linear_mult: float = 1.0
		var duel_drag_quad_mult: float = 1.0
		var duel_axial_loss_mult: float = 1.0
		var duel_speed_limit_mult: float = 1.0
		if GameRules.is_duel() and current_team == "orange":
			var ts_slow: Node = get_team_score_manager()
			if ts_slow != null and is_instance_valid(ts_slow):
				var cur_slowdown_pct: float = float(ts_slow.duel_slowdown_pct) if "duel_slowdown_pct" in ts_slow else (float(ts_slow.duel_fatigue_extra_pct) if "duel_fatigue_extra_pct" in ts_slow else 0.0)
				if cur_slowdown_pct > 0.0001:
					var phys: Dictionary = GameRules.calculate_duel_slowdown_physics(cur_slowdown_pct)
					duel_thrust_mult = float(phys.get("thrust_mult", 1.0))
					duel_drag_linear_mult = float(phys.get("drag_linear_mult", 1.0))
					duel_drag_quad_mult = float(phys.get("drag_quad_mult", 1.0))
					duel_axial_loss_mult = float(phys.get("axial_loss_mult", 1.0))
					duel_speed_limit_mult = float(phys.get("speed_limit_mult", 1.0))
		flight_model.speed_mult = base_speed_mult * duel_thrust_mult
		flight_model.drag_linear = GameRules.FLIGHT_DRAG_LINEAR * duel_drag_linear_mult
		flight_model.drag_quadratic = GameRules.FLIGHT_DRAG_QUAD * duel_drag_quad_mult
		flight_model.axial_thrust_loss = GameRules.FLIGHT_AXIAL_THRUST_LOSS * duel_axial_loss_mult
		flight_model.speed_limit_ceiling = GameRules.FLIGHT_SPEED_LIMIT * duel_speed_limit_mult
	flight_model.velocity = velocity
	velocity = flight_model.step_physics(delta, norm_throttle, 1.0)
	if _drone_sound and is_armed and not is_dead:
		var rates_deg := Vector3(flight_model.current_roll_rate, flight_model.current_pitch_rate, flight_model.current_yaw_rate)
		var sound_thr: float = maxf(flight_model.actual_throttle, settings_service.throttle_idle if settings_service else 0.0)
		_drone_sound.update_full_telemetry(sound_thr, velocity, global_transform.basis, rates_deg)

	# Сохраняем входящую скорость перед slide для точного расчёта импульса отскока
	var pre_velocity = velocity

	# Движение и обнаружение столкновений в свободном пространстве
	move_and_slide()

	# Проверка на NaN/Inf позиции, скорости или матрицы после шага физики
	if not velocity.is_finite() or not global_position.is_finite() or not transform.basis.is_finite():
		_log_flight_error("drone_physics_nan", {
			"vel_ok": velocity.is_finite(),
			"pos_ok": global_position.is_finite(),
			"basis_ok": transform.basis.is_finite(),
			"throttle": snappedf(norm_throttle, 0.001),
		}, "drone_physics_nan")
		velocity = Vector3.ZERO
		flight_model.velocity = Vector3.ZERO
		if not global_position.is_finite():
			global_transform = spawn_transform
		if not transform.basis.is_finite():
			transform.basis = Basis.IDENTITY
			flight_model.basis = Basis.IDENTITY

	# Blackbox телеметрия полёта (~20 Гц при 120 Гц физике -> ~60 сек истории)
	_flight_bb_counter += 1
	if _flight_bb_counter >= 6:
		_flight_bb_counter = 0
		var gl_bb := _get_gl()
		if gl_bb and gl_bb.enabled and gl_bb.is_category_enabled(&"FLIGHT"):
			gl_bb.blackbox(&"FLIGHT", "tick", "pos=(%.1f,%.1f,%.1f) vel=(%.1f,%.1f,%.1f) spd=%.1f thr=%.2f arm=%d" % [
				global_position.x,
				global_position.y,
				global_position.z,
				velocity.x,
				velocity.y,
				velocity.z,
				velocity.length(),
				flight_model.actual_throttle,
				1 if is_armed else 0,
			])

	# --- Упругий отскок от препятствий и расчет урона (F4) ---
	_col_react_cd = maxf(0.0, _col_react_cd - delta)
	var col_count = get_slide_collision_count()
	if col_count > 0:

		var normals: Array[Vector3] = []
		var plasma_normals: Array[Vector3] = []
		var max_contacts = mini(col_count, 4)
		for i in range(max_contacts):
			var col = get_slide_collision(i)
			var collider = col.get_collider()
			if collider is Node and (collider as Node).is_in_group("plasma_wall"):
				plasma_normals.append(col.get_normal())
			else:
				normals.append(col.get_normal())

		if not plasma_normals.is_empty():
			var pn_sum: Vector3 = Vector3.ZERO
			for n_pw in plasma_normals:
				pn_sum += n_pw
			var pn: Vector3 = pn_sum.normalized() if pn_sum.length_squared() > 1e-6 else plasma_normals[0]
			var into_wall: float = maxf(0.0, -pre_velocity.dot(pn))
			var bounce_spd: float = maxf(GameRules.PLASMA_BARRIER_MIN_BOUNCE_SPEED, into_wall * GameRules.PLASMA_BARRIER_BOUNCE_FACTOR)
			velocity = pre_velocity.slide(pn) * GameRules.PLASMA_BARRIER_TANGENTIAL_DAMP + pn * bounce_spd
			flight_model.velocity = velocity
			if _col_react_cd <= 0.0:
				_col_react_cd = GameRules.PLASMA_BARRIER_COOLDOWN_SEC
				_log_flight_info("plasma_wall_hit", {
					"into_wall": snappedf(into_wall, 0.01),
					"bounce_spd": snappedf(bounce_spd, 0.01),
				})
				var sfx_pw := _get_sfx()
				if sfx_pw and sfx_pw.has_method("play_duel_zone_warning"):
					sfx_pw.play_duel_zone_warning()

		if not normals.is_empty():
			var col_res = DamageModel.process_collision(pre_velocity, normals)
			if col_res["max_normal_speed"] >= DamageModel.BOUNCE_THRESHOLD_SPEED and (_col_react_cd <= 0.0 or col_res["damage"] > 0.0):
				_col_react_cd = GameRules.COLLISION_REACT_COOLDOWN_SEC
				velocity = col_res["rebound_velocity"]
				flight_model.velocity = velocity

				if col_res["damage"] > 0.0:
					_log_flight_info("collision_impact", {
						"dmg": snappedf(col_res["damage"], 0.1),
						"normal_spd": snappedf(col_res["max_normal_speed"], 0.01),
						"hp": snappedf(current_hp, 0.1),
					})
					take_damage(col_res["damage"], PlayerState.DamageType.IMPACT, col_res["max_normal_speed"])
				elif col_res["max_normal_speed"] > 1.2:
					if col_res["max_normal_speed"] > 5.0:
						_log_flight_info("collision_hard", {
							"normal_spd": snappedf(col_res["max_normal_speed"], 0.01),
						})
					var sfx_hit := _get_sfx()
					if sfx_hit and sfx_hit.has_method("play_damage_hit"):
						sfx_hit.play_damage_hit(col_res["max_normal_speed"])
			else:
				# При мягком касании (< BOUNCE_THRESHOLD_SPEED) гасим скорость в сторону поверхности,
				# чтобы гравитация не накапливала скорость в пол до порога отскока (бесконечный «прыг-скок»)
				for n in normals:
					if n.length_squared() > 1e-6:
						var nn: Vector3 = n.normalized()
						if velocity.dot(nn) < 0.0:
							velocity = velocity.slide(nn)

		# Трение о пол и посадка при нулевом газе (чтобы дрон не скользил по полу как шайба)
		if norm_throttle < GameRules.DRONE_FLOOR_BRAKE_THROTTLE:
			var on_floor_surface: bool = false
			for n in normals:
				if n.length_squared() > 1e-6 and n.normalized().y > GameRules.DRONE_FLOOR_NORMAL_MIN_Y:
					on_floor_surface = true
					break
			if on_floor_surface:
				velocity = velocity.move_toward(Vector3.ZERO, GameRules.DRONE_FLOOR_BRAKE_DECEL * delta)
				if velocity.length() < GameRules.DRONE_FLOOR_STOP_SPEED:
					velocity = Vector3.ZERO

		flight_model.velocity = velocity

	# Аналитическая страховка барьера плазмы в Футболе на открытых картах (на случай сверхскорости/стыков)
	if not is_dead and not GameRules.is_duel() and CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN and CustomMapIOScript.active_bounds_enabled:
		if not CustomMapIOScript.is_point_inside_bounds(global_position, GameRules.PLASMA_BARRIER_CHECK_MARGIN):
			var clamped_p: Vector3 = CustomMapIOScript.clamp_point_inside_bounds(global_position, GameRules.PLASMA_BARRIER_CLAMP_MARGIN)
			var to_in: Vector3 = clamped_p - global_position
			if to_in.length_squared() > 1e-8:
				var in_n: Vector3 = to_in.normalized()
				var into_out: float = maxf(0.0, -velocity.dot(in_n))
				if velocity.dot(in_n) < GameRules.PLASMA_BARRIER_MIN_BOUNCE_SPEED:
					velocity = velocity.slide(in_n) * GameRules.PLASMA_BARRIER_TANGENTIAL_DAMP + in_n * maxf(GameRules.PLASMA_BARRIER_MIN_BOUNCE_SPEED, into_out * GameRules.PLASMA_BARRIER_BOUNCE_FACTOR)
					flight_model.velocity = velocity
			global_position = clamped_p
			if _col_react_cd <= 0.0:
				_col_react_cd = GameRules.PLASMA_BARRIER_COOLDOWN_SEC
				var sfx_pw2 := _get_sfx()
				if sfx_pw2 and sfx_pw2.has_method("play_duel_zone_warning"):
					sfx_pw2.play_duel_zone_warning()

	# Обновление шлейфа за дроном
	if trail:
		trail.set_active(velocity)


func update_camera_position() -> void:
	if camera:
		_apply_camera_clip_planes()
		camera.position = FIRST_PERSON_POS
	if has_node("CSGBox3D"):
		$CSGBox3D.visible = false
	if drone_visual_model:
		drone_visual_model.visible = false

func update_camera_tilt() -> void:
	if camera:
		camera.rotation_degrees.x = camera_tilt_angle

func _show_tilt_overlay() -> void:
	if not _tilt_overlay_panel:
		var hud = get_node_or_null("HUD")
		if not hud:
			return
		_tilt_overlay_panel = PanelContainer.new()
		_tilt_overlay_panel.name = "TiltOverlayPanel"

		var style := _make_hud_chamfer_style(UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, true, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.90))
		style.content_margin_left = 14.0
		style.content_margin_right = 14.0
		style.content_margin_top = 6.0
		style.content_margin_bottom = 6.0
		_tilt_overlay_panel.add_theme_stylebox_override("panel", style)

		# Размещение: по центру экрана вверху под счетчиком
		_tilt_overlay_panel.anchors_preset = Control.PRESET_CENTER_TOP
		_tilt_overlay_panel.anchor_left = 0.5
		_tilt_overlay_panel.anchor_right = 0.5
		_tilt_overlay_panel.anchor_top = 0.0
		_tilt_overlay_panel.anchor_bottom = 0.0
		_tilt_overlay_panel.offset_left = -75.0
		_tilt_overlay_panel.offset_right = 75.0
		_tilt_overlay_panel.offset_top = 78.0
		_tilt_overlay_panel.offset_bottom = 110.0
		_tilt_overlay_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH

		_tilt_overlay_label = Label.new()
		_tilt_overlay_label.name = "TiltLabel"
		_tilt_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_tilt_overlay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_tilt_overlay_label.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		_tilt_overlay_label.add_theme_font_size_override("font_size", 15)
		_tilt_overlay_panel.add_child(_tilt_overlay_label)
		hud.add_child(_tilt_overlay_panel)

	if _tilt_overlay_label:
		_tilt_overlay_label.text = I18nScript.t("Camera tilt: %d°") % int(round(camera_tilt_angle))
	if _tilt_overlay_panel:
		_tilt_overlay_panel.visible = true
	_tilt_overlay_timer = 2.0


func _apply_heaviness_visuals(_delta: float, _norm_thr: float) -> void:
	if camera:
		camera.fov = fov_angle
		camera.rotation_degrees.x = camera_tilt_angle
		camera.rotation_degrees.z = 0.0

func _create_stat_row(parent: Node, label_text: String, default_val: String, val_color: Color) -> Label:
	var l = Label.new()
	l.text = label_text
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	parent.add_child(l)

	var v = Label.new()
	v.text = default_val
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", 14)
	v.add_theme_color_override("font_color", val_color)
	parent.add_child(v)
	return v

func _setup_room_exit_shields() -> void:
	pass

# _init_game_mode: определяет режим запуска игры при старте сцены арены
func _init_game_mode() -> void:
	var ir_init = get_node_or_null("/root/InputRouter")
	if ir_init:
		if ir_init.has_method("reset_kbm_state"):
			ir_init.reset_kbm_state(false)
		if ir_init.has_method("set_kbm_capture_blocked"):
			ir_init.set_kbm_capture_blocked(false)
		if ir_init.has_method("_refresh_device"):
			ir_init._refresh_device()
		if ir_init.has_method("has_device") and ir_init.has_device() and ir_init.has_method("prefer_pad_source"):
			ir_init.prefer_pad_source()
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.is_network_active and nm.is_game_started:
		# Сетевая игра — уже запущена хостом через лобби
		# _on_network_game_started был вызван до смены сцены через signal,
		# здесь подхватываем состояние из NetworkManager
		net_peer_id = nm.my_peer_id
		var my_info = nm.get_local_player_info()
		if my_info:
			select_team(my_info.team, true, true)
		else:
			select_team("blue", true, true)
		_sync_remote_drone_proxies(nm.players)
		if has_node("/root/DroneStateSync"):
			get_node("/root/DroneStateSync").set_local_drone(self)
		is_game_started = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if GameRules.is_free_flight():
			simple_flight_hud = true
			allow_chat_in_simple_hud = true
			force_infinite_hp = bool(nm.free_flight_god_mode) if "free_flight_god_mode" in nm else true
			show_toast_message(I18nScript.t("FREE FLIGHT!"), Color(0.3, 0.95, 0.5))
		elif GameRules.is_freeze_tag():
			force_infinite_hp = false
			is_in_home_base = false
			var f_parent_net: Node = get_parent() if get_parent() else self
			if freeze_net_bridge == null or not is_instance_valid(freeze_net_bridge):
				freeze_net_bridge = FreezeNetBridgeScript.new()
				freeze_net_bridge.name = "FreezeNetBridge"
				f_parent_net.add_child(freeze_net_bridge)
			freeze_net_bridge.setup(self, nm)
			show_toast_message(I18nScript.t("ONLINE FREEZE TAG!"), Color(0.3, 0.90, 1.0))
		elif GameRules.is_duel():
			_show_duel_role_banner(current_team, I18nScript.t("YOUR ROLE"))
		else:
			show_toast_message(I18nScript.t("ONLINE MATCH!"), Color(0.3, 0.95, 0.5))
		if nm.has_method("notify_map_ready"):
			nm.notify_map_ready()
		return

	# Одиночная игра — применяем выбор стороны/режима из меню или дефолты
	var chosen_team: String = "blue"
	var solo_selected: bool = false
	if settings_service and settings_service.has_method("consume_pending_solo"):
		var setup = settings_service.consume_pending_solo()
		solo_selected = bool(setup.get("selected", false))
		if setup.get("team", "") != "":
			chosen_team = setup.get("team", "blue")
		if setup.has("mode"):
			GameRules.current_mode = setup.get("mode", GameRules.GameMode.MODE_4V4)

	select_team(chosen_team, true, true)
	if settings_service and "solo_exploding_ball" in settings_service:
		GameRules.exploding_ball_enabled = bool(settings_service.solo_exploding_ball)
	if settings_service and "solo_knockout_ball" in settings_service:
		GameRules.knockout_ball_enabled = bool(settings_service.solo_knockout_ball)
	if settings_service and "solo_goal_scoring_mode" in settings_service:
		GameRules.goal_scoring_mode = GameRules.clamp_goal_scoring_mode(int(settings_service.solo_goal_scoring_mode))
	if settings_service and "solo_anti_bus_mode" in settings_service:
		GameRules.anti_bus_mode = GameRules.clamp_anti_bus_mode(int(settings_service.solo_anti_bus_mode))
	if settings_service:
		if GameRules.is_duel():
			if "duel_touch_radius" in settings_service:
				GameRules.player_touch_radius = GameRules.clamp_player_touch_radius(float(settings_service.duel_touch_radius))
			if "duel_respawn_delay_sec" in settings_service:
				GameRules.duel_respawn_delay_sec = GameRules.clamp_duel_respawn_delay(int(settings_service.duel_respawn_delay_sec))
		elif GameRules.is_freeze_tag():
			if "freeze_touch_radius" in settings_service:
				GameRules.player_touch_radius = GameRules.clamp_player_touch_radius(float(settings_service.freeze_touch_radius))
		elif "solo_touch_radius" in settings_service:
			GameRules.player_touch_radius = GameRules.clamp_player_touch_radius(float(settings_service.solo_touch_radius))
	if GameRules.is_free_flight():
		simple_flight_hud = true
		allow_chat_in_simple_hud = true
		force_infinite_hp = true
		is_game_started = true
	else:
		if GameRules.is_freeze_tag():
			force_infinite_hp = false
		if solo_selected:
			_spawn_solo_bots()
		is_game_started = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if has_node("/root/TeamScoreManager"):
		var ts = get_node("/root/TeamScoreManager")
		if not ts.is_match_active:
			ts.start_match()
	if GameRules.is_duel():
		_show_duel_role_banner(current_team, I18nScript.t("MATCH START"))

func _apply_mouse_capture() -> void:
	var pm = get_tree().root.find_child("PauseMenu", true, false) if get_tree() else null
	var need_cursor: bool = false
	if pm and pm.visible:
		need_cursor = true
	elif end_game_scoreboard and end_game_scoreboard.visible:
		need_cursor = true
	elif match_end_ui and match_end_ui.visible:
		need_cursor = true
	elif death_screen and death_screen.visible:
		need_cursor = true
	elif mod_freeze_spec and mod_freeze_spec.spectator_active:
		need_cursor = true
	elif mod_chat and mod_chat.is_chat_open():
		need_cursor = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if need_cursor else Input.MOUSE_MODE_CAPTURED

func emergency_reset_drone(restore_hp: bool = true) -> void:
	if _check_i_am_carrier():
		if player_state:
			player_state.lose_ball()
		if get_tree():
			var ball = get_tree().root.find_child("FootballBall", true, false)
			if ball and ball.has_method("drop_at"):
				ball.drop_at(global_position)

	reset_drone(restore_hp)

	if is_paused:
		is_paused = false
		if pause_menu:
			pause_menu.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	show_toast_message(I18nScript.t("Drone returned to base"), Color(0.4, 0.85, 1.0))

func quit_to_main_menu() -> void:
	if _drone_sound:
		_drone_sound.stop_sound()
	if mod_demo:
		mod_demo.stop_and_save()
	is_paused = false
	is_game_started = false
	_cleanup_network_session()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _exit_tree() -> void:
	var router_exit: Node = _get_input_router()
	if router_exit and router_exit.has_method("set_kbm_capture_blocked"):
		router_exit.set_kbm_capture_blocked(false)
	if settings_service and is_instance_valid(settings_service):
		if settings_service.has_signal("display_settings_changed") and settings_service.display_settings_changed.is_connected(_on_display_settings_changed):
			settings_service.display_settings_changed.disconnect(_on_display_settings_changed)
		if settings_service.has_signal("gameplay_options_changed") and settings_service.gameplay_options_changed.is_connected(_on_gameplay_options_changed):
			settings_service.gameplay_options_changed.disconnect(_on_gameplay_options_changed)
		if settings_service.has_signal("zone_settings_changed") and settings_service.zone_settings_changed.is_connected(_apply_duel_zone_settings):
			settings_service.zone_settings_changed.disconnect(_apply_duel_zone_settings)
	if not _stats_service_checked:
		_stats_service_checked = true
		_stats_service = get_node_or_null("/root/StatsService")
	if _stats_service != null and _stats_service.has_method("flush_free_sticks"):
		_stats_service.flush_free_sticks()
	if _drone_sound:
		_drone_sound.stop_sound()
	if mod_demo:
		mod_demo.stop_and_save()
	if mod_freeze_spec:
		mod_freeze_spec.reset_all()
	if freeze_hud and freeze_hud.has_method("unbind_manager"):
		freeze_hud.unbind_manager()
	if _duel_zone_mesh and is_instance_valid(_duel_zone_mesh):
		_duel_zone_mesh.queue_free()
		_duel_zone_mesh = null
	var nm_exit := get_node_or_null("/root/NetworkManager")
	if nm_exit and nm_exit.has_signal("free_flight_god_mode_changed") and nm_exit.free_flight_god_mode_changed.is_connected(_on_free_flight_god_mode_changed):
		nm_exit.free_flight_god_mode_changed.disconnect(_on_free_flight_god_mode_changed)

func _setup_drone_visual_model() -> void:
	var old_box = get_node_or_null("CSGBox3D")
	if old_box:
		old_box.visible = false

	if not drone_visual_model:
		var existing = get_node_or_null("DroneVisualModel")
		if existing:
			drone_visual_model = existing
		else:
			drone_visual_model = DroneModelBuilderScript.build("hybrid")
			drone_visual_model.name = "DroneVisualModel"
			add_child(drone_visual_model)

	if drone_visual_model:
		drone_visual_model.position.y = DroneModelBuilderScript.get_visual_center_offset_y(drone_visual_model.scale.y)

	var col = TEAM_COLORS.get(current_team, Color(0.15, 0.75, 1.0))
	if drone_visual_model and drone_visual_model.has_method("set_team_color"):
		drone_visual_model.set_team_color(col)

	# Для локального игрока при виде от первого лица скрываем, чтобы не перекрывать обзор (ТЗ 6.4)
	if camera:
		drone_visual_model.visible = false

func _setup_teammate_nicks_ui() -> void:
	var hud = get_node_or_null("HUD")
	if not hud:
		return
	if not teammate_nicks_container:
		teammate_nicks_container = Control.new()
		teammate_nicks_container.name = "TeammateNicksContainer"
		teammate_nicks_container.set_anchors_preset(Control.PRESET_FULL_RECT)
		teammate_nicks_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(teammate_nicks_container)

func _update_teammate_hud_nicks() -> void:
	if not _teammate_labels.is_empty():
		for l in _teammate_labels.values():
			if is_instance_valid(l):
				l.queue_free()
		_teammate_labels.clear()

	for pid in remote_drones:
		var proxy = remote_drones[pid]
		if not is_instance_valid(proxy):
			continue
		var is_tm = (proxy.team == current_team)
		if proxy.is_teammate != is_tm and proxy.has_method("set_is_teammate"):
			proxy.set_is_teammate(is_tm)

func setup_display_settings_ui() -> void:
	var tab_container = get_node_or_null("HUD/SettingsPanel/CenterContainer/MainVBox/TabContainer")
	if not tab_container or tab_container.has_node("DisplayAndGraphics"):
		return

	var disp_vbox = VBoxContainer.new()
	disp_vbox.name = "DisplayAndGraphics"
	disp_vbox.add_theme_constant_override("separation", 16)

	var title_lbl = Label.new()
	title_lbl.text = I18nScript.t("DISPLAY & VIDEO SETTINGS")
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	disp_vbox.add_child(title_lbl)

	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	disp_vbox.add_child(grid)

	# 1. Режим окна
	var lbl_mode = Label.new()
	lbl_mode.text = I18nScript.t("Display mode:")
	lbl_mode.add_theme_font_size_override("font_size", 15)
	grid.add_child(lbl_mode)

	var opt_win_mode = OptionButton.new()
	opt_win_mode.name = "OptWindowMode"
	opt_win_mode.custom_minimum_size = Vector2(260, 36)
	for i in range(SettingsServiceScript.WINDOW_MODE_NAMES.size()):
		opt_win_mode.add_item(SettingsServiceScript.WINDOW_MODE_NAMES[i], i)
	if settings_service:
		opt_win_mode.selected = settings_service.window_mode
	opt_win_mode.item_selected.connect(func(idx):
		if settings_service:
			settings_service.window_mode = idx
			settings_service.apply_display_settings()
			settings_service.save_settings()
	)
	grid.add_child(opt_win_mode)

	# 2. Разрешение экрана
	var lbl_res = Label.new()
	lbl_res.text = I18nScript.t("Screen resolution:")
	lbl_res.add_theme_font_size_override("font_size", 15)
	grid.add_child(lbl_res)

	var opt_res = OptionButton.new()
	opt_res.name = "OptResolution"
	opt_res.custom_minimum_size = Vector2(260, 36)
	for i in range(SettingsServiceScript.RESOLUTION_NAMES.size()):
		opt_res.add_item(SettingsServiceScript.RESOLUTION_NAMES[i], i)
	if settings_service:
		opt_res.selected = settings_service.resolution_index
	opt_res.item_selected.connect(func(idx):
		if settings_service:
			settings_service.resolution_index = idx
			settings_service.apply_display_settings()
			settings_service.save_settings()
	)
	grid.add_child(opt_res)

	# 3. Вертикальная синхронизация (V-Sync)
	var lbl_vsync = Label.new()
	lbl_vsync.text = I18nScript.t("Sync (V-Sync):")
	lbl_vsync.add_theme_font_size_override("font_size", 15)
	grid.add_child(lbl_vsync)

	var opt_vsync = OptionButton.new()
	opt_vsync.name = "OptVsyncMode"
	opt_vsync.custom_minimum_size = Vector2(260, 36)
	opt_vsync.tooltip_text = I18nScript.t("Off — lowest latency and highest FPS (recommended, especially at 60 Hz).\nFast (Mailbox) — smooth without tearing at 120+ FPS if supported by GPU (some GPUs/iGPUs fall back to regular V-Sync).\nOn — regular V-Sync, caps FPS to refresh rate and adds +16..33 ms latency at 60 Hz.")
	for i in range(SettingsServiceScript.VSYNC_MODE_NAMES.size()):
		opt_vsync.add_item(SettingsServiceScript.VSYNC_MODE_NAMES[i], i)
	if settings_service:
		opt_vsync.selected = clampi(settings_service.vsync_mode, 0, SettingsServiceScript.VSYNC_MODE_NAMES.size() - 1)
	opt_vsync.item_selected.connect(func(idx):
		if settings_service:
			settings_service.set_vsync_mode(idx)
	)
	grid.add_child(opt_vsync)

	# 4. Лимит FPS
	var lbl_fps = Label.new()
	lbl_fps.text = I18nScript.t("FPS limit:")
	lbl_fps.add_theme_font_size_override("font_size", 15)
	grid.add_child(lbl_fps)

	var opt_fps = OptionButton.new()
	opt_fps.name = "OptFpsLimit"
	opt_fps.custom_minimum_size = Vector2(260, 36)
	for i in range(SettingsServiceScript.FPS_LIMIT_LABELS.size()):
		opt_fps.add_item(SettingsServiceScript.FPS_LIMIT_LABELS[i], i)
	if settings_service:
		opt_fps.selected = settings_service.get_fps_limit_option_index()
	opt_fps.item_selected.connect(func(idx):
		if settings_service and idx >= 0 and idx < SettingsServiceScript.FPS_LIMIT_OPTIONS.size():
			settings_service.set_fps_limit(SettingsServiceScript.FPS_LIMIT_OPTIONS[idx])
	)
	grid.add_child(opt_fps)

	# 5. Низкая задержка (без интерполяции камеры)
	var lbl_low_lat = Label.new()
	lbl_low_lat.text = I18nScript.t("Camera response:")
	lbl_low_lat.add_theme_font_size_override("font_size", 15)
	grid.add_child(lbl_low_lat)

	var chk_low_lat = CheckBox.new()
	chk_low_lat.name = "ChkLowLatency"
	chk_low_lat.text = I18nScript.t("Low latency (disable camera interpolation)")
	chk_low_lat.tooltip_text = I18nScript.t("Removes +8.3 ms drone camera interpolation delay (does not change FPS, felt on stick response).\nApplies immediately without restart.")
	if settings_service:
		chk_low_lat.button_pressed = settings_service.low_latency_mode
	chk_low_lat.toggled.connect(func(t):
		if settings_service:
			settings_service.set_low_latency_mode(t)
	)
	grid.add_child(chk_low_lat)

	tab_container.add_child(disp_vbox)

# ==============================================================================
# --- MULTIPLAYER & NETWORK IMPLEMENTATION (ENET + ZEROTIER 4v4) ---
# ==============================================================================

func _ensure_spawn_points() -> void:
	var rooms_node: Node = get_node_or_null("../Rooms")
	if not rooms_node and get_tree() and get_tree().current_scene:
		rooms_node = get_tree().current_scene.get_node_or_null("Rooms")
	if not rooms_node and get_parent():
		rooms_node = get_parent().get_node_or_null("Rooms")
	if not rooms_node:
		return

	var r_blue: Node = rooms_node.get_node_or_null("RoomBlue")
	var r_orange: Node = rooms_node.get_node_or_null("RoomOrange")

	var offsets_x = [-2.25, -0.75, 0.75, 2.25]
	var offsets_z_blue = [0.5, -0.5, -0.5, 0.5]
	var offsets_z_orange = [-0.5, 0.5, 0.5, -0.5]

	if r_blue:
		for i in range(4):
			var sp_name = "SpawnPoint_%d" % (i + 1)
			if not r_blue.has_node(sp_name):
				var m = Marker3D.new()
				m.name = sp_name
				m.position = Vector3(offsets_x[i], -2.7, -196.0 + offsets_z_blue[i])
				m.rotation_degrees = Vector3(0.0, 180.0, 0.0)
				r_blue.add_child(m)

	if r_orange:
		for i in range(4):
			var sp_name = "SpawnPoint_%d" % (i + 1)
			if not r_orange.has_node(sp_name):
				var m = Marker3D.new()
				m.name = sp_name
				m.position = Vector3(offsets_x[i], -2.7, 196.0 + offsets_z_orange[i])
				m.rotation_degrees = Vector3(0.0, 0.0, 0.0)
				r_orange.add_child(m)

func _find_spawn_transform(team: String = "", spawn_idx: int = -1) -> Transform3D:
	var use_team = team if not team.is_empty() else current_team
	var is_freeze_mode: bool = GameRules.is_freeze_tag()
	var is_duel_mode: bool = (not is_freeze_mode) and GameRules.is_duel()
	if is_inside_tree() and get_tree() and is_duel_mode:
		var duel_grp := "duel_spawn_2" if use_team == "blue" else "duel_spawn_1"
		var duel_spawns := get_tree().get_nodes_in_group(duel_grp)
		if not duel_spawns.is_empty() and duel_spawns[0] is Node3D:
			var dsp := duel_spawns[0] as Node3D
			var d_t := dsp.global_transform if dsp.is_inside_tree() else dsp.transform
			return _ensure_duel_safe_spawn(get_aligned_spawn_transform(d_t))
	var room_name = "RoomBlue" if use_team == "blue" else "RoomOrange"

	var idx = spawn_idx
	if idx < 0:
		if is_inside_tree() and has_node("/root/NetworkManager"):
			var nm = get_node("/root/NetworkManager")
			if nm.is_network_active and nm.players.has(nm.my_peer_id):
				idx = nm.players[nm.my_peer_id].spawn_index
		if idx < 0:
			idx = 0

	var spawn_num = clamp(idx, 0, 3) + 1

	# 1. Поиск по контракту маркеров ТЗ 7.3: Spawns/blue_1..4 или Spawns/orange_1..4
	var contract_name = "%s_%d" % [use_team, spawn_num]
	var marker: Node = get_node_or_null("../Spawns/" + contract_name)
	if not marker and is_inside_tree() and get_tree() and get_tree().current_scene:
		marker = get_tree().current_scene.get_node_or_null("Spawns/" + contract_name)
	if not marker and get_parent():
		marker = get_parent().get_node_or_null("Spawns/" + contract_name)

	if marker is Node3D:
		var node_t = marker.global_transform if (is_inside_tree() and marker.is_inside_tree()) else marker.transform
		var res_t = get_aligned_spawn_transform(node_t)
		if is_freeze_mode:
			return FreezeSoloControllerScript.resolve_safe_spawn(get_tree() if is_inside_tree() else null, get_world_3d() if is_inside_tree() else null, use_team, idx, res_t)
		return _ensure_duel_safe_spawn(res_t) if is_duel_mode else res_t

	# 2. Обратная совместимость с легаси структурой Rooms/Room.../SpawnPoint
	var target_name = "SpawnPoint_%d" % spawn_num
	var sp: Node = get_node_or_null("../Rooms/" + room_name + "/" + target_name)
	if not sp and is_inside_tree() and get_tree() and get_tree().current_scene:
		sp = get_tree().current_scene.get_node_or_null("Rooms/" + room_name + "/" + target_name)
	if not sp and get_parent():
		sp = get_parent().get_node_or_null("Rooms/" + room_name + "/" + target_name)
	if not sp:
		var def_path = "../Rooms/" + room_name + "/SpawnPoint"
		sp = get_node_or_null(def_path)
		if not sp and is_inside_tree() and get_tree() and get_tree().current_scene:
			sp = get_tree().current_scene.get_node_or_null("Rooms/" + room_name + "/SpawnPoint")
		if not sp and get_parent():
			sp = get_parent().get_node_or_null("Rooms/" + room_name + "/SpawnPoint")

	if sp is Node3D:
		var node_t = sp.global_transform if (is_inside_tree() and sp.is_inside_tree()) else sp.transform
		var res_sp_t = get_aligned_spawn_transform(node_t)
		if is_freeze_mode:
			return FreezeSoloControllerScript.resolve_safe_spawn(get_tree() if is_inside_tree() else null, get_world_3d() if is_inside_tree() else null, use_team, idx, res_sp_t)
		return _ensure_duel_safe_spawn(res_sp_t) if is_duel_mode else res_sp_t

	var z_pos = -40.0 if (is_freeze_mode and use_team == "blue") else (40.0 if is_freeze_mode else (-178.0 if use_team == "blue" else 178.0))
	var rot_y = PI if use_team == "blue" else 0.0
	var x_coords = [-4.5, -1.5, 1.5, 4.5, 0.0] if is_freeze_mode else [-8.0, -4.0, 0.0, 4.0, 8.0]
	var ox = x_coords[clamp(idx, 0, 4)]
	var t = Transform3D()
	t.origin = Vector3(ox, 1.2 if is_freeze_mode else 0.4, z_pos)
	t.basis = Basis(Vector3.UP, rot_y)
	if is_freeze_mode:
		return FreezeSoloControllerScript.resolve_safe_spawn(get_tree() if is_inside_tree() else null, get_world_3d() if is_inside_tree() else null, use_team, idx, get_aligned_spawn_transform(t))
	return _ensure_duel_safe_spawn(t) if is_duel_mode else t

func _setup_net_ui() -> void:
	# Меню подключения и лобби теперь в main_menu.tscn.
	# Здесь настраиваем только внутриигровые сетевые UI-элементы.
	var hud = get_node_or_null("HUD")
	if not hud:
		return

	if not hud.has_node("TeamSelectScreen"):
		var tss = Control.new()
		tss.name = "TeamSelectScreen"
		tss.visible = false
		hud.add_child(tss)
		team_select_screen = tss

	# In-game Tab Scoreboard
	if not in_game_scoreboard:
		in_game_scoreboard = NetScoreboardScript.new(false)
		in_game_scoreboard.name = "InGameScoreboard"
		in_game_scoreboard.visible = false
		hud.add_child(in_game_scoreboard)

	# End-Game Scoreboard
	if not end_game_scoreboard:
		end_game_scoreboard = NetScoreboardScript.new(true)
		end_game_scoreboard.name = "EndGameScoreboard"
		end_game_scoreboard.visible = false
		end_game_scoreboard.restart_requested.connect(_on_restart_match_pressed)
		end_game_scoreboard.lobby_requested.connect(_on_lobby_requested)
		end_game_scoreboard.quit_requested.connect(quit_to_main_menu)
		hud.add_child(end_game_scoreboard)

	# Этап 5: KillFeed (top-right, max 5 записей, fade-out 5+0.5 с)
	if not kill_feed:
		kill_feed = KillFeedScript.new()
		kill_feed.name = "KillFeed"
		kill_feed.local_peer_id = net_peer_id
		hud.add_child(kill_feed)

func _connect_network_signals() -> void:
	if not has_node("/root/NetworkManager"):
		return
	var nm = get_node("/root/NetworkManager")
	if not nm.game_started.is_connected(_on_network_game_started):
		nm.game_started.connect(_on_network_game_started)
	if not nm.game_ended.is_connected(_on_network_game_ended):
		nm.game_ended.connect(_on_network_game_ended)
	if not nm.lobby_returned.is_connected(_on_network_lobby_returned):
		nm.lobby_returned.connect(_on_network_lobby_returned)
	if not nm.server_disconnected.is_connected(_on_network_server_disconnected):
		nm.server_disconnected.connect(_on_network_server_disconnected)
	if not nm.player_left.is_connected(_on_network_player_left):
		nm.player_left.connect(_on_network_player_left)
	# Этап 5: KillFeed — подписываемся на события убийств
	if nm.has_signal("kill_event_received"):
		if not nm.kill_event_received.is_connected(_on_kill_event_received):
			nm.kill_event_received.connect(_on_kill_event_received)

	# FPV-Футбол: сигналы мяча и голов
	if nm.has_signal("hot_ball_warning_received"):
		if not nm.hot_ball_warning_received.is_connected(_on_net_hot_ball_warning):
			nm.hot_ball_warning_received.connect(_on_net_hot_ball_warning)
	if nm.has_signal("goal_scored_received"):
		if not nm.goal_scored_received.is_connected(_on_net_goal_scored):
			nm.goal_scored_received.connect(_on_net_goal_scored)
	if nm.has_signal("post_goal_teleport_received"):
		if not nm.post_goal_teleport_received.is_connected(post_goal_teleport):
			nm.post_goal_teleport_received.connect(post_goal_teleport)
	if nm.has_signal("ask_pass_received"):
		if not nm.ask_pass_received.is_connected(_on_ask_pass_received):
			nm.ask_pass_received.connect(_on_ask_pass_received)
	if nm.has_signal("match_phase_changed"):
		if not nm.match_phase_changed.is_connected(_on_net_match_phase_changed):
			nm.match_phase_changed.connect(_on_net_match_phase_changed)
	if nm.has_signal("ball_state_synced"):
		if not nm.ball_state_synced.is_connected(_on_net_ball_state_synced):
			nm.ball_state_synced.connect(_on_net_ball_state_synced)
	if nm.has_signal("spawn_players_requested"):
		if not nm.spawn_players_requested.is_connected(_on_spawn_players_requested):
			nm.spawn_players_requested.connect(_on_spawn_players_requested)
	if nm.has_signal("ball_owner_changed"):
		if not nm.ball_owner_changed.is_connected(_on_net_ball_owner_changed):
			nm.ball_owner_changed.connect(_on_net_ball_owner_changed)
	if nm.has_signal("warmup_progress_updated"):
		if not nm.warmup_progress_updated.is_connected(_on_warmup_progress_updated):
			nm.warmup_progress_updated.connect(_on_warmup_progress_updated)
	if nm.has_signal("goal_sequence_received"):
		if not nm.goal_sequence_received.is_connected(_on_net_goal_sequence_received):
			nm.goal_sequence_received.connect(_on_net_goal_sequence_received)
	if nm.has_signal("pass_window_changed"):
		if not nm.pass_window_changed.is_connected(_on_net_pass_window_changed):
			nm.pass_window_changed.connect(_on_net_pass_window_changed)
	if nm.has_signal("anti_bus_state_received"):
		if not nm.anti_bus_state_received.is_connected(_on_net_anti_bus_state):
			nm.anti_bus_state_received.connect(_on_net_anti_bus_state)
	if nm.has_signal("anti_bus_push_received"):
		if not nm.anti_bus_push_received.is_connected(_on_net_anti_bus_push):
			nm.anti_bus_push_received.connect(_on_net_anti_bus_push)
	if nm.has_signal("free_flight_god_mode_changed"):
		if not nm.free_flight_god_mode_changed.is_connected(_on_free_flight_god_mode_changed):
			nm.free_flight_god_mode_changed.connect(_on_free_flight_god_mode_changed)

func _on_free_flight_god_mode_changed(enabled: bool) -> void:
	if GameRules.is_free_flight():
		force_infinite_hp = enabled

## ТЗ v0.11 §3.1: Синхронизация статуса владения мячом на клиенте
func _on_net_ball_state_synced(carrier_pid: int, _ball_pos: Vector3, is_free: bool, _ball_vel: Vector3 = Vector3.ZERO) -> void:
	if carrier_pid == _last_synced_carrier_pid and is_free == _last_synced_is_free:
		return
	_last_synced_carrier_pid = carrier_pid
	_last_synced_is_free = is_free

	var nm = get_node_or_null("/root/NetworkManager")
	var my_pid = nm.my_peer_id if nm else 1
	var i_am_carrier = (carrier_pid == my_pid and not is_free)
	if player_state:
		if i_am_carrier and not player_state.has_ball:
			player_state.pickup_ball()
		elif not i_am_carrier and player_state.has_ball:
			player_state.lose_ball()
	for pid in remote_drones:
		var p = remote_drones[pid]
		if is_instance_valid(p) and p.has_method("set_has_ball"):
			p.set_has_ball(not is_free and pid == carrier_pid)

## ТЗ v0.11 §4.3: Мгновенный спавн всех дронов на указанные спавн-точки
func _on_spawn_players_requested(assignments: Dictionary) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	var my_pid = nm.my_peer_id if nm else 1
	if assignments.has(my_pid):
		var my_data = assignments[my_pid]
		var team_val = my_data.get("team", current_team)
		var sp_idx = my_data.get("spawn_index", 0)
		select_team(team_val, true, true)
		var sp_trans = _find_spawn_transform(team_val, sp_idx)
		spawn_transform = sp_trans
		_apply_spawn_pose(sp_trans)
		is_armed = true
		arm_ready = true
		_post_goal_locked = true
		_post_goal_lock_timeout = GameRules.PRE_MATCH_COUNTDOWN_SEC
		is_dead = false
		respawn_timer = 0.0
		if player_state:
			player_state.exit_goal_room()
			player_state.lose_ball()
			player_state.current_hp = player_state.max_hp
			current_hp = player_state.current_hp
		else:
			current_hp = MAX_HP
		if death_screen:
			death_screen.visible = false
		update_hp_display()

	for pid_val in assignments:
		var pid = int(pid_val)
		if pid == my_pid:
			continue
		var p_data = assignments[pid_val]
		var r_team = p_data.get("team", "")
		var r_idx = int(p_data.get("spawn_index", 0))
		if remote_drones.has(pid) and is_instance_valid(remote_drones[pid]):
			var proxy = remote_drones[pid]
			if not r_team.is_empty() and proxy.get("team") != r_team and proxy.has_method("apply_team_swap"):
				proxy.apply_team_swap(r_team, r_team == current_team)
			var r_trans = _find_spawn_transform(r_team, r_idx)
			if proxy.has_method("set_initial_transform"):
				proxy.set_initial_transform(r_trans)
			else:
				proxy.global_transform = r_trans
				proxy.target_pos = r_trans.origin
				proxy.target_rot = r_trans.basis.get_rotation_quaternion()

## ТЗ v12 §4.2-В: Надёжное событие смены владельца мяча
func _on_net_ball_owner_changed(new_owner_pid: int, reason: String, _pos: Vector3) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	var my_pid = nm.my_peer_id if nm else 1
	var i_am_carrier = (new_owner_pid == my_pid)
	var was_carrier = player_state.has_ball if player_state else false

	if player_state:
		if i_am_carrier:
			player_state.pickup_ball()
		else:
			player_state.lose_ball()

	if was_carrier and not i_am_carrier and reason == "steal":
		notify_ball_stolen()

	if get_tree() and get_tree().current_scene:
		var proxies = get_tree().current_scene.find_children("", "RemoteDroneProxy", true, false)
		for p in proxies:
			if "peer_id" in p:
				p.set_has_ball(p.peer_id == new_owner_pid)

	if mod_demo:
		var desc := I18nScript.t("Ball owner changed")
		if reason == "steal": desc = I18nScript.t("Ball stolen")
		elif reason == "pass": desc = I18nScript.t("Pass to teammate")
		elif reason == "throw": desc = I18nScript.t("Ball throw")
		elif reason == "pickup": desc = I18nScript.t("Ball pickup")
		mod_demo.add_event(reason, new_owner_pid, -1, _pos, desc)

## ТЗ v12 §3.3-Б: Обновление прогресса разминки
func _on_warmup_progress_updated(confirmed: int, total: int) -> void:
	_warmup_confirmed = confirmed
	_warmup_total = total

func _on_kill_event_received(killer_id: int, victim_id: int, reason: String) -> void:
	if kill_feed:
		kill_feed.add_event(killer_id, victim_id, reason)
	if mod_demo:
		mod_demo.add_event("kill", killer_id, victim_id, global_position, reason)

## FPV-Футбол: Предупреждение горячего мяча (только если этот дрон несёт мяч)
func _on_net_hot_ball_warning(carrier_id: int, is_warning: bool) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	var my_id = nm.my_peer_id if nm else 1
	if carrier_id != my_id:
		return  # Не наш дрон — игнорируем
	if is_warning:
		var sfx_w = get_node_or_null("/root/SfxService")
		if sfx_w and sfx_w.has_method("play_warn"):
			sfx_w.play_warn()
		# Мигание красного — предупреждение
		if damage_flash:
			damage_flash.modulate = Color(1.0, 0.3, 0.1, 0.5)
			damage_flash.visible = true
		_show_toast(I18nScript.t("HOT BALL! Throw it or score in the goal!"), 3.0)
	else:
		# Мяч выбит — гасим flash
		if damage_flash:
			damage_flash.visible = false

func _on_net_anti_bus_state(status: int, mode: int, progress: float, remaining: float, defenders: int, shrunk: bool) -> void:
	set_anti_bus_hud_state({
		"status": status,
		"mode": mode,
		"progress": progress,
		"remaining": remaining,
		"defenders": defenders,
		"shrunk": shrunk,
	})

func _on_net_anti_bus_push(impulse: Vector3) -> void:
	apply_anti_bus_push(impulse)

## FPV-Футбол: Гол забит — показ крупного баннера ТЗ v0.9 §5.1
## FPV-Футбол: Гол забит — показ баннера (для клиентов, для хоста сигнал от ball_controller)
func _on_net_goal_scored(scoring_team: String, b_score: int, o_score: int, scorer_name: String = "") -> void:
	# ТЗ v12 E2: Для клиентов баннер будет показан через goal_sequence_changed сигнал
	# здесь только обновляем неуязвимость и храним данные для про \u0437апас
	_net_goal_payload = {
		"scoring_team": scoring_team,
		"conceding_team": "orange" if scoring_team == "blue" else "blue",
		"scorer_name": scorer_name,
		"blue": b_score,
		"orange": o_score
	}
	if player_state:
		player_state.invulnerability_timer = GameRules.GOAL_CELEBRATION_SEC + GameRules.GOAL_FADE_SEC

func show_goal_banner(scoring_team: String = "", b_score: int = -1, o_score: int = -1, scorer_name: String = "") -> void:
	if scoring_team.is_empty():
		if has_node("/root/TeamScoreManager"):
			var ts = get_node("/root/TeamScoreManager")
			b_score = ts.blue_score
			o_score = ts.orange_score
	if scorer_name.is_empty():
		if has_node("/root/SettingsService"):
			scorer_name = get_node("/root/SettingsService").player_name
		elif has_node("/root/NetworkManager"):
			scorer_name = get_node("/root/NetworkManager").my_player_name
	var hud = get_node_or_null("HUD")
	if hud:
		var payload = {
			"scoring_team": scoring_team,
			"conceding_team": "orange" if scoring_team == "blue" else "blue",
			"scorer_name": scorer_name,
			"blue": b_score,
			"orange": o_score
		}
		_create_goal_banner_overlay(hud, payload)

## Последовательность гола от хоста (только гости: хост получает её напрямую от BallController)
func _on_net_goal_sequence_received(seq: int, remaining: float, payload: Dictionary) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.is_host:
		return
	if seq == 1 and payload.has("blue") and int(payload.get("blue", -1)) >= 0:
		# Счёт обновляем на гостях по данным баннера (гарантированно)
		var ts = get_team_score_manager()
		if ts:
			ts.blue_score = int(payload["blue"])
			ts.orange_score = int(payload["orange"])
			ts.score_changed.emit(ts.blue_score, ts.orange_score)
	if seq == 2:
		post_goal_teleport()
	_on_goal_sequence_changed(seq, remaining, payload)

## Окно паса открыто/закрыто (от хоста)
func _on_net_pass_window_changed(carrier_id: int, is_open: bool, remaining_sec: float) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	var my_pid: int = nm.my_peer_id if nm else 1
	if carrier_id == my_pid:
		if player_state:
			player_state.pass_window_active = is_open
			player_state.pass_window_timer = remaining_sec if is_open else 0.0
		if is_open:
			_show_toast(I18nScript.t("PASS OPEN — a teammate must touch you"), 1.5)
			_sfx("play_pass_open")
	elif remote_drones.has(carrier_id) and is_instance_valid(remote_drones[carrier_id]):
		var rp = remote_drones[carrier_id]
		if rp.player_state:
			rp.player_state.pass_window_active = is_open
			rp.player_state.pass_window_timer = remaining_sec if is_open else 0.0

## ТЗ v12 E2: Единый обработчик последовательности гола от BallController
## Работает и в соло, и в сете (хост сигналит через BallController, клиент — через NetworkManager)
func _on_goal_sequence_changed(seq: int, remaining: float, payload: Dictionary) -> void:
	if not is_inside_tree():
		return
	var hud = get_node_or_null("HUD")
	if not hud:
		return

	# Используем перечисление GoalSeq через прямые значения (0=NONE,1=BANNER,2=SETUP,3=COUNTDOWN)
	match seq:
		1: # BANNER
			_goal_sequence_active = true
			# Первый вызов в BANNER: создать оверлей баннера
			if not hud.get_node_or_null("GoalBannerOverlay"):
				var pay = payload if not payload.is_empty() else _net_goal_payload
				_create_goal_banner_overlay(hud, pay)
				var sc_team = str(pay.get("scoring_team", ""))
				var sc_name_raw = str(pay.get("scorer_name", ""))
				var sc_is_self_fallback: bool = sc_name_raw.is_empty() and sc_team == current_team
				var sc_name = sc_name_raw
				if sc_name.is_empty():
					sc_name = I18nScript.t("You") if sc_team == current_team else (I18nScript.t("Blue team") if sc_team == "blue" else I18nScript.t("Orange team"))
				var conc_team = "orange" if sc_team == "blue" else "blue"
				if kill_feed and kill_feed.has_method("add_goal_event"):
					kill_feed.add_goal_event(sc_name, sc_team, conc_team)
				if mod_replay:
					mod_replay._on_goal_scored()
				if mod_demo:
					var sc_pid: int = int(pay.get("scorer_peer_id", -1))
					if sc_pid <= 0:
						if sc_is_self_fallback or (has_node("/root/SettingsService") and sc_name == get_node("/root/SettingsService").player_name) or sc_team == current_team:
							sc_pid = net_peer_id
					mod_demo.add_event("goal", sc_pid, -1, global_position, I18nScript.t("Goal scored by %s team (%s)!") % [sc_team, sc_name])
			_post_goal_locked = true
			_post_goal_lock_timeout = remaining + GameRules.REPLAY_TOTAL_SEC + GameRules.GOAL_COUNTDOWN_SEC + 2.0
			if player_state:
				player_state.invulnerability_timer = maxf(player_state.invulnerability_timer, remaining + GameRules.REPLAY_TOTAL_SEC + GameRules.GOAL_COUNTDOWN_SEC)
				player_state.room_stay_timer = 0.0

		4: # REPLAY
			var old_banner_r = hud.get_node_or_null("GoalBannerOverlay")
			if old_banner_r:
				old_banner_r.free()
			_goal_banner_overlay = null
			var pl_r = payload if not payload.is_empty() else _net_goal_payload
			var sp_r: int = int(pl_r.get("scorer_peer_id", -1))
			var follow_ball_r: bool = bool(pl_r.get("follow_ball", false))
			mod_replay._replay_start(sp_r == net_peer_id, sp_r, I18nScript.t("GOAL REPLAY"), GameRules.REPLAY_TOTAL_SEC, follow_ball_r)

		2: # SETUP — Удалить баннер, запустить отсчёт
			var old_banner = hud.get_node_or_null("GoalBannerOverlay")
			if old_banner:
				old_banner.free()
			_goal_banner_overlay = null
			mod_replay._replay_stop()
			# Телепорт будет вызван через post_goal_teleport_due сигнал

		3: # COUNTDOWN — показать/обновить оверлей отсчёта
			_update_countdown_overlay(hud, remaining)

		0: # NONE — удалить все оверлеи, разблокировать управление
			var was_goal_seq := _goal_sequence_active
			_clear_all_goal_overlays(hud)
			_post_goal_locked = false
			_goal_sequence_active = false
			if was_goal_seq:
				_sfx("play_countdown_go")
			if player_state:
				player_state.room_stay_timer = 0.0
			if _fade_rect and is_instance_valid(_fade_rect):
				_fade_rect.visible = false
				_fade_rect.color.a = 0.0

## Создаёт оверлей баннера гола
func _create_goal_banner_overlay(hud: Node, payload: Dictionary) -> void:
	if simple_flight_hud:
		return
	var old = hud.get_node_or_null("GoalBannerOverlay")
	if old:
		old.free()

	var scoring_team: String = payload.get("scoring_team", "")
	var conceding_team: String = payload.get("conceding_team", "")
	var scorer_name: String = payload.get("scorer_name", "")
	var b_score: int = payload.get("blue", -1)
	var o_score: int = payload.get("orange", -1)

	var team_color := Color("#33B5FF") if scoring_team == "blue" else Color("#FF8C1A")
	if scoring_team.is_empty():
		team_color = UI.ACCENT_PRIMARY

	var overlay = Control.new()
	overlay.name = "GoalBannerOverlay"
	overlay.theme = HUD_UI_THEME
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_banner_overlay = overlay

	var bg = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(UI.BG_MAIN.r, UI.BG_MAIN.g, UI.BG_MAIN.b, 0.55)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	var p_st := _make_hud_chamfer_style(team_color, 3.0, UI.CUT_PANEL, true, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.92))
	p_st.content_margin_left = 48.0
	p_st.content_margin_right = 48.0
	p_st.content_margin_top = 28.0
	p_st.content_margin_bottom = 28.0
	panel.add_theme_stylebox_override("panel", p_st)
	center.add_child(panel)

	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var top_bar := ColorRect.new()
	top_bar.custom_minimum_size = Vector2(0, 4)
	top_bar.color = team_color
	vbox.add_child(top_bar)

	var lbl_goal = Label.new()
	lbl_goal.text = I18nScript.t("GOAL!")
	lbl_goal.theme_type_variation = &"LabelTitle"
	lbl_goal.add_theme_font_size_override("font_size", 68)
	lbl_goal.add_theme_color_override("font_color", team_color)
	lbl_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(lbl_goal)

	if not conceding_team.is_empty():
		var conceding_text = I18nScript.t("IN ORANGE GOAL") if conceding_team == "orange" else I18nScript.t("IN BLUE GOAL")
		var lbl_team = Label.new()
		lbl_team.text = conceding_text
		lbl_team.theme_type_variation = &"LabelSection"
		lbl_team.add_theme_font_size_override("font_size", 24)
		lbl_team.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		lbl_team.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(lbl_team)

	if not scorer_name.is_empty():
		var lbl_scorer = Label.new()
		lbl_scorer.text = I18nScript.t("SCORER: ") + scorer_name.to_upper()
		lbl_scorer.theme_type_variation = &"LabelValue"
		lbl_scorer.add_theme_font_size_override("font_size", 20)
		lbl_scorer.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		lbl_scorer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(lbl_scorer)

	if b_score >= 0 and o_score >= 0:
		var sep := ColorRect.new()
		sep.custom_minimum_size = Vector2(0, 1)
		sep.color = UI.BORDER_DEFAULT
		vbox.add_child(sep)

		var lbl_score = Label.new()
		lbl_score.text = "%d  :  %d" % [b_score, o_score]
		lbl_score.theme_type_variation = &"LabelHudNumber"
		lbl_score.add_theme_font_size_override("font_size", 52)
		lbl_score.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		lbl_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(lbl_score)

	hud.add_child(overlay)
	_set_gameplay_hud_hidden(true)
	overlay.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(overlay, "modulate:a", 1.0, UI.ANIM_OPEN).set_ease(Tween.EASE_OUT)

## Обновляет или создаёт оверлей отсчёта в стиле Acid Volt (показывает ceil(remaining))
func _update_countdown_overlay(hud: Node, remaining: float) -> void:
	if simple_flight_hud:
		return
	if not (death_screen and death_screen.visible):
		_set_gameplay_hud_hidden(false)
	var num = int(ceil(remaining))
	var tick_changed := false
	if num != _last_tick_num and num > 0 and num <= 5:
		_last_tick_num = num
		tick_changed = true
		var sfx_cd := get_node_or_null("/root/SfxService")
		if sfx_cd and sfx_cd.has_method("play_countdown_tick"):
			var pitch_cd: float = 1.0 + (3 - num) * 0.06 if num <= 3 else 1.0
			sfx_cd.play_countdown_tick(pitch_cd)
	var overlay = hud.get_node_or_null("CountdownOverlay")
	if not overlay:
		overlay = Control.new()
		overlay.name = "CountdownOverlay"
		overlay.theme = HUD_UI_THEME
		overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var panel := PanelContainer.new()
		panel.name = "CountdownPanel"
		panel.anchor_left = 0.5
		panel.anchor_right = 0.5
		panel.anchor_top = 0.24
		panel.anchor_bottom = 0.24
		panel.offset_left = -84.0
		panel.offset_right = 84.0
		panel.offset_top = -54.0
		panel.offset_bottom = 54.0
		panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		panel.pivot_offset = Vector2(84.0, 54.0)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var p_st := _make_hud_chamfer_style(UI.ACCENT_PRIMARY, 2.0, UI.CUT_PANEL, true, Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.86))
		p_st.content_margin_left = 18.0
		p_st.content_margin_right = 18.0
		p_st.content_margin_top = 8.0
		p_st.content_margin_bottom = 8.0
		panel.add_theme_stylebox_override("panel", p_st)
		overlay.add_child(panel)

		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 0)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(vb)

		var cap := Label.new()
		cap.text = I18nScript.t("/// START IN \\\\\\")
		cap.theme_type_variation = &"LabelHudCaption"
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.add_theme_font_size_override("font_size", 10)
		cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(cap)

		var num_row := HBoxContainer.new()
		num_row.alignment = BoxContainer.ALIGNMENT_CENTER
		num_row.add_theme_constant_override("separation", 14)
		num_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(num_row)

		var tick_l := ColorRect.new()
		tick_l.custom_minimum_size = Vector2(3, 38)
		tick_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tick_l.color = UI.ACCENT_PRIMARY
		tick_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		num_row.add_child(tick_l)

		var lbl = Label.new()
		lbl.name = "CountdownLabel"
		lbl.theme_type_variation = &"LabelHudNumber"
		lbl.add_theme_font_size_override("font_size", 64)
		lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		num_row.add_child(lbl)

		var tick_r := ColorRect.new()
		tick_r.custom_minimum_size = Vector2(3, 38)
		tick_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tick_r.color = UI.ACCENT_PRIMARY
		tick_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		num_row.add_child(tick_r)

		hud.add_child(overlay)

	var panel_cd := overlay.get_node_or_null("CountdownPanel") as Control
	var lbl_cd := overlay.find_child("CountdownLabel", true, false) as Label
	if lbl_cd:
		var display_num = clamp(num, 1, 99)
		lbl_cd.text = str(display_num)
		lbl_cd.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if display_num <= 2 else UI.TEXT_PRIMARY)
	if tick_changed and panel_cd:
		panel_cd.scale = Vector2(1.12, 1.12)
		var tw := panel_cd.create_tween()
		tw.tween_property(panel_cd, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## Удаляет все оверлеи послеголевой последовательности
func _clear_all_goal_overlays(hud: Node) -> void:
	mod_replay._replay_stop()
	for n_name in ["GoalBannerOverlay", "CountdownOverlay"]:
		var old = hud.get_node_or_null(n_name)
		if old and is_instance_valid(old):
			old.free()
	_goal_banner_overlay = null
	if not (death_screen and death_screen.visible):
		_set_gameplay_hud_hidden(false)
	_goal_banner_overlay = null

## TZ v0.9 §5.2 / ТЗ v12 E2: Отсчёт 5-4-3-2-1 — ныне управляется через _on_goal_sequence_changed(COUNTDOWN)
## Оставлен как thin-обёртка для совместимости с тестами
func _start_post_goal_countdown() -> void:
	# В v12 этот метод не используется напрямую: отсчёт идёт через _on_goal_sequence_changed
	pass

## TZ v0.9 §6.7: Краткая вспышка при перехвате мяча у этого игрока
func notify_ball_stolen() -> void:
	if damage_flash and is_inside_tree():
		var opp_color = Color(1.0, 0.52, 0.08) if current_team == "blue" else Color(0.15, 0.75, 1.00)
		damage_flash.modulate = Color(opp_color.r, opp_color.g, opp_color.b, 0.6)
		damage_flash.visible = true
		var tw = create_tween()
		if tw:
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(damage_flash, "modulate:a", 0.0, 1.0)
			tw.tween_callback(func():
				if is_instance_valid(damage_flash):
					damage_flash.visible = false
					damage_flash.modulate = Color(1, 1, 1, 1)
			)
		else:
			damage_flash.visible = false
	_show_toast(I18nScript.t("BALL KNOCKED OUT!") if GameRules.knockout_ball_enabled else I18nScript.t("BALL INTERCEPTED!"), 1.2)

func _on_ball_stolen(old_carrier: Node, new_carrier: Node) -> void:
	if not kill_feed or not kill_feed.has_method("add_steal_event"):
		return
	var stealer_name = I18nScript.t("Player")
	var stealer_team = "blue"
	var victim_name = I18nScript.t("Player")
	var victim_team = "orange"

	if is_instance_valid(new_carrier):
		stealer_team = str(new_carrier.get("current_team")) if "current_team" in new_carrier else (str(new_carrier.get("team")) if "team" in new_carrier else "blue")
		stealer_name = I18nScript.t("You") if new_carrier == self else (str(new_carrier.get("player_name")) if "player_name" in new_carrier else (I18nScript.t("Player") if not "peer_id" in new_carrier else (I18nScript.t("Bot_%d") % int(new_carrier.peer_id))))

	if is_instance_valid(old_carrier):
		victim_team = str(old_carrier.get("current_team")) if "current_team" in old_carrier else (str(old_carrier.get("team")) if "team" in old_carrier else "orange")
		victim_name = I18nScript.t("You") if old_carrier == self else (str(old_carrier.get("player_name")) if "player_name" in old_carrier else (I18nScript.t("Player") if not "peer_id" in old_carrier else (I18nScript.t("Bot_%d") % int(old_carrier.peer_id))))

	kill_feed.add_steal_event(stealer_name, stealer_team, victim_name, victim_team)

## FPV-Футбол: Смена фазы матча — показ тоста с информацией о фазе
func _on_net_match_phase_changed(phase: int, timer_val: float) -> void:
	_phase_kind = phase
	_phase_deadline_ms = Time.get_ticks_msec() + int(timer_val * 1000.0)
	_last_cd_num = -1
	var GameRulesScript = preload("res://autoload/game_rules.gd")
	var hud = get_node_or_null("HUD")
	if phase == GameRulesScript.MatchPhase.PLAYING:
		if not (end_game_scoreboard and end_game_scoreboard.visible):
			_post_goal_locked = false
		_goal_sequence_active = false
		_is_teleporting_post_goal = false
		if _fade_rect and is_instance_valid(_fade_rect):
			_fade_rect.visible = false
			_fade_rect.color.a = 0.0
		# ТЗ v12 E2: удалить все оверлеи при переходе в PLAYING
		if hud:
			_clear_all_goal_overlays(hud)
	var msg := ""
	match phase:
		GameRulesScript.MatchPhase.READY_CHECK:
			msg = I18nScript.t("WARMUP — %.0f s. Check your controls!") % timer_val
			_post_goal_locked = false
		GameRulesScript.MatchPhase.PRE_MATCH_COUNTDOWN:
			msg = I18nScript.t("PRE-MATCH COUNTDOWN — %.0f s") % timer_val
			_post_goal_locked = true
			_post_goal_lock_timeout = timer_val + 1.0
			# ТЗ v12 E2: Использовать единый HUD-механизм вместо твин-отсчёта
			if hud:
				_update_countdown_overlay(hud, timer_val)
		GameRulesScript.MatchPhase.PLAYING:
			if GameRulesScript.is_duel():
				msg = ""
				_show_duel_role_banner(current_team, I18nScript.t("MATCH STARTED"))
			else:
				msg = I18nScript.t("MATCH STARTED! Good luck!")
			_sfx("play_match_start")
		GameRulesScript.MatchPhase.GOAL_PAUSED:
			msg = I18nScript.t("POST-GOAL PAUSE — %.0f s") % minf(timer_val, GameRulesScript.POST_GOAL_PAUSE_SEC)
		GameRulesScript.MatchPhase.OVERTIME:
			msg = I18nScript.t("OVERTIME! Golden goal!")
			_sfx("play_match_overtime")
		GameRulesScript.MatchPhase.ENDED:
			msg = I18nScript.t("MATCH ENDED!")
			_post_goal_locked = true
	if not msg.is_empty():
		_show_toast(msg, 3.5)

## Послеголовой телепорт: плавное затемнение 0.2 с, ресет дрона, проявление 0.2 с (ТЗ v0.7 P6 / ТЗ v0.11 §1.3)
func post_goal_teleport() -> void:
	if _is_teleporting_post_goal:
		return
	_is_teleporting_post_goal = true
	_post_goal_lock_timeout = 8.0

	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.is_network_active:
		if GameRules.current_phase == GameRules.MatchPhase.ENDED:
			_is_teleporting_post_goal = false
			return

	_setup_fade_overlay()
	if not _fade_rect or not is_inside_tree():
		_execute_teleport_landing()
		_is_teleporting_post_goal = false
		_start_post_goal_countdown()
		return

	_fade_rect.visible = true
	var tw = create_tween()
	if not tw:
		_execute_teleport_landing()
		_fade_rect.visible = false
		_fade_rect.color.a = 0.0
		_is_teleporting_post_goal = false
		_start_post_goal_countdown()
		return

	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.2)
	tw.tween_callback(func():
		_execute_teleport_landing()
	)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.2)
	tw.tween_callback(func():
		if is_instance_valid(_fade_rect):
			_fade_rect.visible = false
			_fade_rect.color.a = 0.0
		_is_teleporting_post_goal = false
		_start_post_goal_countdown()
	)

func _execute_teleport_landing() -> void:
	reset_drone(true)
	is_armed = true
	arm_ready = true
	velocity = Vector3.ZERO
	_sfx("play_teleport_whoosh")
	if player_state:
		player_state.exit_goal_room()
	_log_flight_info("post_goal_teleport_landed", {
		"team": current_team,
		"pos": str(global_position.snappedf(0.01)),
	})

func _setup_fade_overlay() -> void:
	if _fade_rect:
		return
	var canvas = CanvasLayer.new()
	canvas.name = "FadeCanvas"
	canvas.layer = 150
	canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(canvas)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	canvas.add_child(_fade_rect)


## Вспомогательный метод: показ тоста на экране (если узел существует)
func _sfx(method: String) -> void:
	var s = get_node_or_null("/root/SfxService")
	if s and s.has_method(method):
		s.call(method)

func _show_toast(text: String, duration: float = 2.5) -> void:
	if toast_notification:
		var prev_tw: Tween = toast_notification.get_meta("_toast_tween") as Tween if toast_notification.has_meta("_toast_tween") else null
		if prev_tw and is_instance_valid(prev_tw):
			prev_tw.kill()
		toast_notification.text = text
		toast_notification.modulate.a = 0.0
		toast_notification.visible = true
		var tw := create_tween()
		toast_notification.set_meta("_toast_tween", tw)
		tw.tween_property(toast_notification, "modulate:a", 1.0, 0.12).set_ease(Tween.EASE_OUT)
		tw.tween_interval(duration)
		tw.tween_property(toast_notification, "modulate:a", 0.0, 0.20).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): if toast_notification: toast_notification.visible = false)

func _on_lobby_requested() -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.is_network_active:
		if nm.is_host:
			nm.return_to_lobby()
		else:
			quit_to_main_menu()
	else:
		quit_to_main_menu()

func _on_network_lobby_returned() -> void:
	if mod_freeze_spec:
		mod_freeze_spec.reset_all()
	if local_ice_sphere and is_instance_valid(local_ice_sphere) and local_ice_sphere.has_method("reset_visuals"):
		local_ice_sphere.reset_visuals()
	if freeze_hud and is_instance_valid(freeze_hud) and freeze_hud.has_method("unbind_manager"):
		freeze_hud.unbind_manager()
	if freeze_net_bridge and is_instance_valid(freeze_net_bridge):
		if freeze_net_bridge.has_method("cleanup"):
			freeze_net_bridge.cleanup()
		freeze_net_bridge.queue_free()
		freeze_net_bridge = null
	freeze_tag_manager = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_tree() and ResourceLoader.exists("res://scenes/ui/Lobby.tscn"):
		get_tree().change_scene_to_file("res://scenes/ui/Lobby.tscn")
	else:
		quit_to_main_menu()

# Заглушки старых функций оставлены для совместимости — перенесено в main_menu.gd
func _on_net_game_btn_pressed() -> void:
	pass

func _on_host_created() -> void:
	pass

func _on_joined_server() -> void:
	pass

func _on_leave_lobby_pressed() -> void:
	pass

func _on_network_game_started(assignments: Dictionary) -> void:
	# Сцена арены уже загружена (мы в ней). Настраиваем сетевое состояние.
	var nm = get_node_or_null("/root/NetworkManager")
	if nm:
		net_peer_id = nm.my_peer_id
		var my_info = nm.get_local_player_info()
		if my_info:
			select_team(my_info.team, true, true)
		else:
			select_team("blue", true, true)

		# Spawn RemoteDroneProxies for other players
		_sync_remote_drone_proxies(nm.players)

		# Register local drone in DroneStateSync
		if has_node("/root/DroneStateSync"):
			get_node("/root/DroneStateSync").set_local_drone(self)

	is_game_started = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	show_toast_message(I18nScript.t("ONLINE MATCH STARTED!"), Color(0.3, 0.95, 0.5))

func _sync_remote_drone_proxies(players_dict: Dictionary) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	var my_id = nm.my_peer_id if nm else 1
	var sync_node = get_node_or_null("/root/DroneStateSync")

	# Remove proxies for players no longer in game
	var to_remove: Array = []
	for pid in remote_drones:
		if not players_dict.has(pid):
			to_remove.append(pid)
	for pid in to_remove:
		var p = remote_drones[pid]
		if is_instance_valid(p):
			p.queue_free()
		remote_drones.erase(pid)
		if sync_node:
			sync_node.unregister_drone(pid)

	# Add proxies for new remote players
	for pid in players_dict:
		if pid == my_id:
			continue
		if GameRules.is_duel() and players_dict[pid].is_bot:
			continue
		if not remote_drones.has(pid):
			var info = players_dict[pid]
			var proxy = RemoteDroneProxyScript.new()
			proxy.name = "RemoteDrone_%d" % pid
			var parent_node = get_parent() if get_parent() else self
			parent_node.add_child(proxy)
			proxy.set_player_info(pid, info.player_name, info.team, info.class_id, info.is_bot, info.avatar_hash)
			proxy.set_is_teammate(info.team == current_team)

			# Position initially at their spawn transform
			var sp_trans = _find_spawn_transform(info.team, info.spawn_index)
			if proxy.has_method("set_initial_transform"):
				proxy.set_initial_transform(sp_trans)
			else:
				proxy.global_transform = sp_trans
				proxy.target_pos = sp_trans.origin
				proxy.target_rot = sp_trans.basis.get_rotation_quaternion()

			remote_drones[pid] = proxy
			if info.is_bot and (nm == null or nm.is_host):
				var bot_brain: Node = BotFactory.attach(proxy, 1, info.spawn_index)
				if bot_brain != null and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager) and bot_brain.has_method("set_freeze_manager"):
					bot_brain.set_freeze_manager(freeze_tag_manager)
			if GameRules.is_freeze_tag() and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager) and freeze_tag_manager.has_method("is_hunter"):
				var r_key_p: String = "blue" if freeze_tag_manager.is_hunter(int(pid)) else "orange"
				var r_col_p: Color = RemoteDroneProxyScript.TEAM_COLORS.get(r_key_p, Color(0.15, 0.75, 1.0))
				if proxy.has_method("set_visual_color_override"):
					proxy.set_visual_color_override(r_col_p)
			if sync_node:
				sync_node.register_drone(pid, proxy)
		else:
			var existing_proxy = remote_drones[pid]
			var info_e = players_dict[pid]
			if is_instance_valid(existing_proxy):
				if info_e.is_bot and (nm == null or nm.is_host) and not existing_proxy.has_node("BotBrain"):
					var bot_brain_e: Node = BotFactory.attach(existing_proxy, 1, info_e.spawn_index)
					if bot_brain_e != null and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager) and bot_brain_e.has_method("set_freeze_manager"):
						bot_brain_e.set_freeze_manager(freeze_tag_manager)
				if existing_proxy.get("team") != info_e.team:
					if existing_proxy.has_method("apply_team_swap"):
						existing_proxy.apply_team_swap(info_e.team, info_e.team == current_team)

func _on_network_player_left(pid: int) -> void:
	if remote_drones.has(pid):
		var p = remote_drones[pid]
		if is_instance_valid(p):
			p.queue_free()
		remote_drones.erase(pid)
	if _teammate_labels.has(pid):
		if is_instance_valid(_teammate_labels[pid]):
			_teammate_labels[pid].queue_free()
		_teammate_labels.erase(pid)
	if has_node("/root/DroneStateSync"):
		get_node("/root/DroneStateSync").unregister_drone(pid)

func _on_network_server_disconnected() -> void:
	_cleanup_network_session()
	if GameRules.current_phase == GameRules.MatchPhase.ENDED or (end_game_scoreboard and end_game_scoreboard.visible) or (match_end_ui and match_end_ui.visible):
		if end_game_scoreboard and end_game_scoreboard.has_method("update_host_status"):
			end_game_scoreboard.update_host_status(true)
		show_toast_message(I18nScript.t("Host disconnected. Match stats remain on screen."), Color(1.0, 0.85, 0.2))
		return
	quit_to_main_menu()
	show_toast_message(I18nScript.t("Host disconnected from the game"), Color(1.0, 0.4, 0.4))

func _spawn_solo_bots() -> void:
	var ss = get_settings()
	if GameRules.is_freeze_tag():
		var f_team_size: int = clampi(int(ss.freeze_team_size), 1, 4) if (ss != null and "freeze_team_size" in ss) else 4
		var f_diff: int = clampi(int(ss.freeze_bot_difficulty), 0, 2) if (ss != null and "freeze_bot_difficulty" in ss) else 1
		var f_other: String = "orange" if current_team == "blue" else "blue"
		var f_counts: Dictionary = {current_team: maxi(0, f_team_size - 1), f_other: f_team_size}
		var f_parent = get_parent() if get_parent() else self
		var f_bot_pid: int = 9001
		for ft in [current_team, f_other]:
			for fi in range(int(f_counts[ft])):
				var f_idx: int = fi + (1 if ft == current_team else 0)
				var f_proxy = RemoteDroneProxyScript.new()
				f_proxy.name = "RemoteDrone_%d" % f_bot_pid
				f_parent.add_child(f_proxy)
				var b_label: String = I18nScript.t("Ally %d") % (fi + 1) if ft == current_team else I18nScript.t("Opponent %d") % (fi + 1)
				f_proxy.set_player_info(f_bot_pid, b_label, ft, "hybrid", true)
				f_proxy.set_is_teammate(ft == current_team)
				f_proxy.set_initial_transform(_find_spawn_transform(ft, f_idx))
				remote_drones[f_bot_pid] = f_proxy
				BotFactory.attach(f_proxy, f_diff, f_idx)
				f_bot_pid += 1
		if freeze_solo_controller == null or not is_instance_valid(freeze_solo_controller):
			freeze_solo_controller = FreezeSoloControllerScript.new()
			freeze_solo_controller.name = "FreezeSoloController"
			f_parent.add_child(freeze_solo_controller)
		var f_start_role: String = str(ss.freeze_start_role) if (ss != null and "freeze_start_role" in ss) else "runner"
		var f_hunter_team: String = current_team if f_start_role == "hunter" else f_other
		var f_rounds: int = int(ss.freeze_rounds) if (ss != null and "freeze_rounds" in ss) else GameRules.FREEZE_ROUNDS_DEFAULT
		var f_round_sec: float = float(ss.freeze_round_time_sec) if (ss != null and "freeze_round_time_sec" in ss) else GameRules.FREEZE_ROUND_TIME_DEFAULT
		var f_unfreeze_sec: float = float(ss.freeze_unfreeze_sec) if (ss != null and "freeze_unfreeze_sec" in ss) else GameRules.FREEZE_UNFREEZE_SEC_DEFAULT
		var f_respawn_en: bool = bool(ss.freeze_respawn_enabled) if (ss != null and "freeze_respawn_enabled" in ss) else GameRules.FREEZE_RESPAWN_ENABLED_DEFAULT
		var f_respawn_sec: float = float(ss.freeze_respawn_sec) if (ss != null and "freeze_respawn_sec" in ss) else GameRules.FREEZE_RESPAWN_SEC_DEFAULT
		freeze_solo_controller.setup(self, f_hunter_team, f_rounds, f_round_sec, f_unfreeze_sec, f_respawn_en, f_respawn_sec)
		return
	if GameRules.is_duel():
		if ss == null or not ss.duel_bot_enabled:
			return
		var bot_team: String = "orange" if current_team == "blue" else "blue"
		var duel_parent = get_parent() if get_parent() else self
		var duel_pid: int = 9001
		var duel_proxy = RemoteDroneProxyScript.new()
		duel_proxy.name = "RemoteDrone_%d" % duel_pid
		duel_parent.add_child(duel_proxy)
		duel_proxy.set_player_info(duel_pid, I18nScript.t("Bot"), bot_team, "hybrid", true)
		duel_proxy.set_is_teammate(false)
		duel_proxy.set_initial_transform(_find_spawn_transform(bot_team, 0))
		remote_drones[duel_pid] = duel_proxy
		BotFactory.attach(duel_proxy, int(ss.duel_bot_difficulty), 0)
		return
	if ss == null or not ss.solo_bots_enabled:
		return
	var size: int = int(GameRules.get_mode_cfg(GameRules.current_mode).get("team_size", 1))
	var other: String = "orange" if current_team == "blue" else "blue"
	var counts: Dictionary = {current_team: mini(int(ss.solo_bots_own), size - 1), other: mini(int(ss.solo_bots_enemy), size)}
	var parent_node = get_parent() if get_parent() else self
	var bot_pid: int = 9001
	for t in [current_team, other]:
		for i in range(int(counts[t])):
			var idx: int = i + (1 if t == current_team else 0)
			var proxy = RemoteDroneProxyScript.new()
			proxy.name = "RemoteDrone_%d" % bot_pid
			parent_node.add_child(proxy)
			proxy.set_player_info(bot_pid, I18nScript.t("Bot %d") % (bot_pid - 9000), t, "hybrid", true)
			proxy.set_is_teammate(t == current_team)
			proxy.set_initial_transform(_find_spawn_transform(t, idx))
			remote_drones[bot_pid] = proxy
			BotFactory.attach(proxy, int(ss.solo_bot_difficulty), idx)
			bot_pid += 1

func _ensure_all_proxies_spawned(nm: Node) -> void:
	if not nm or not nm.players:
		return
	for pid in nm.players:
		if pid == nm.my_peer_id:
			continue
		if not remote_drones.has(pid) or not is_instance_valid(remote_drones[pid]):
			_sync_remote_drone_proxies(nm.players)
			break

func _cleanup_network_session() -> void:
	_last_synced_carrier_pid = -999
	_last_synced_is_free = false
	if mod_freeze_spec:
		mod_freeze_spec.reset_all()
	if local_ice_sphere and is_instance_valid(local_ice_sphere) and local_ice_sphere.has_method("reset_visuals"):
		local_ice_sphere.reset_visuals()
	if freeze_hud and is_instance_valid(freeze_hud) and freeze_hud.has_method("unbind_manager"):
		freeze_hud.unbind_manager()
	if freeze_net_bridge and is_instance_valid(freeze_net_bridge):
		if freeze_net_bridge.has_method("cleanup"):
			freeze_net_bridge.cleanup()
		freeze_net_bridge.queue_free()
		freeze_net_bridge = null
	freeze_tag_manager = null
	for pid in remote_drones:
		var p = remote_drones[pid]
		if is_instance_valid(p):
			p.queue_free()
	remote_drones.clear()
	for pid in _teammate_labels:
		var lbl = _teammate_labels[pid]
		if is_instance_valid(lbl):
			lbl.queue_free()
	_teammate_labels.clear()
	if has_node("/root/DroneStateSync"):
		get_node("/root/DroneStateSync").clear_all_drones()
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()

func _on_network_game_ended(stats: Dictionary) -> void:
	var nm_g = get_node_or_null("/root/NetworkManager")
	if nm_g and not nm_g.is_host:
		var pl: Dictionary = stats.get("players", {})
		for k in pl:
			nm_g.players[int(k)] = PlayerInfoScript.from_dict(pl[k])
		if bool(stats.get("is_freeze_tag", false)) and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
			if stats.has("round_wins_blue") and stats.has("round_wins_orange"):
				freeze_tag_manager.set("round_wins", {
					"blue": int(stats.get("round_wins_blue", 0)),
					"orange": int(stats.get("round_wins_orange", 0))
				})
			if stats.has("hunter_time_blue") and stats.has("hunter_time_orange"):
				freeze_tag_manager.set("hunter_total_time", {
					"blue": float(stats.get("hunter_time_blue", 0.0)),
					"orange": float(stats.get("hunter_time_orange", 0.0))
				})
	var winner = stats.get("winner", "draw")
	var b_s = stats.get("blue", 0)
	var o_s = stats.get("orange", 0)
	var end_reason: String = str(stats.get("end_reason", ""))
	var is_tech_win: bool = bool(stats.get("tech_win", false))
	_on_match_ended(winner, b_s, o_s, end_reason, is_tech_win)

func _show_in_game_scoreboard(show: bool) -> void:
	if not in_game_scoreboard:
		return
	if (simple_flight_hud and not allow_chat_in_simple_hud) or not show:
		in_game_scoreboard.visible = false
		return

	var p_dict: Dictionary = {}
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.is_network_active:
		p_dict = nm.players
	else:
		p_dict = _get_singleplayer_stats_dict()

	var ts = get_team_score_manager()
	var b_s = ts.blue_score if ts else 0
	var o_s = ts.orange_score if ts else 0
	in_game_scoreboard.update_data(p_dict, b_s, o_s)
	in_game_scoreboard.visible = true

func _get_singleplayer_stats_dict() -> Dictionary:
	var info = PlayerInfoScript.new()
	info.peer_id = 1
	info.player_name = get_node("/root/SettingsService").player_name if has_node("/root/SettingsService") else I18nScript.t("Pilot")
	info.team = current_team
	info.is_ready = true
	var ps_s = player_state
	info.stat_goals = ps_s.goals if ps_s else 0
	info.stat_passes = ps_s.passes if ps_s else 0
	info.stat_steals = ps_s.steals if ps_s else 0
	info.stat_time_with_ball = ps_s.time_with_ball if ps_s else 0.0
	info.stat_deaths = stat_deaths
	info.stat_kills = stat_kills
	info.stat_assists = stat_assists
	var ts_sp = get_team_score_manager()
	if ts_sp and GameRules.is_duel():
		info.stat_duel_runner_sec = ts_sp.duel_local_runner_sec
		info.stat_duel_chaser_sec = ts_sp.duel_local_chaser_sec
		var out_dict: Dictionary = {1: info}
		for b_pid in remote_drones:
			var bp = remote_drones[b_pid]
			if is_instance_valid(bp):
				var b_info = PlayerInfoScript.new()
				b_info.peer_id = int(b_pid)
				b_info.player_name = str(bp.get("player_name")) if bp.get("player_name") else I18nScript.t("Bot")
				b_info.team = str(bp.get("team")) if bp.get("team") else ("orange" if current_team == "blue" else "blue")
				b_info.is_ready = true
				b_info.is_bot = true
				b_info.stat_duel_runner_sec = ts_sp.duel_local_chaser_sec
				b_info.stat_duel_chaser_sec = ts_sp.duel_local_runner_sec
				out_dict[int(b_pid)] = b_info
		return out_dict
	if GameRules.is_freeze_tag():
		var f_out: Dictionary = {}
		if freeze_tag_manager != null and is_instance_valid(freeze_tag_manager) and freeze_tag_manager.has_method("get_player_data"):
			var ld: Dictionary = freeze_tag_manager.get_player_data(net_peer_id)
			if not ld.is_empty():
				info.stat_kills = int(ld.get("freezes", 0))
				info.stat_assists = int(ld.get("unfreezes", 0))
				info.stat_deaths = int(ld.get("deaths", 0))
		f_out[net_peer_id] = info
		for b_pid in remote_drones:
			var bp = remote_drones[b_pid]
			if is_instance_valid(bp):
				var b_info = PlayerInfoScript.new()
				b_info.peer_id = int(b_pid)
				b_info.player_name = str(bp.get("player_name")) if bp.get("player_name") else (I18nScript.t("Bot %d") % int(b_pid))
				b_info.team = str(bp.get("team")) if bp.get("team") else ("orange" if current_team == "blue" else "blue")
				b_info.is_ready = true
				b_info.is_bot = true
				if freeze_tag_manager != null and is_instance_valid(freeze_tag_manager) and freeze_tag_manager.has_method("get_player_data"):
					var bd: Dictionary = freeze_tag_manager.get_player_data(int(b_pid))
					if not bd.is_empty():
						b_info.stat_kills = int(bd.get("freezes", 0))
						b_info.stat_assists = int(bd.get("unfreezes", 0))
						b_info.stat_deaths = int(bd.get("deaths", 0))
				f_out[int(b_pid)] = b_info
		return f_out
	return {1: info}


func _is_freeze_start_locked() -> bool:
	if not GameRules.is_freeze_tag() or freeze_tag_manager == null or not is_instance_valid(freeze_tag_manager):
		return false
	var ph: int = int(freeze_tag_manager.get("phase"))
	if ph != 2:
		return true
	if freeze_tag_manager.has_method("is_hunter") and freeze_tag_manager.is_hunter(net_peer_id) and freeze_tag_manager.is_hunter_locked():
		return true
	if freeze_tag_manager.has_method("is_runner") and freeze_tag_manager.is_runner(net_peer_id) and freeze_tag_manager.is_runner_locked():
		return true
	return false


func _setup_freeze_tag_hud() -> void:
	if not GameRules.is_freeze_tag():
		return
	var hud = get_node_or_null("HUD")
	if hud == null:
		return
	if team_score_ui and is_instance_valid(team_score_ui) and team_score_ui.get_parent():
		team_score_ui.get_parent().visible = false
	if energy_cargo_ui and is_instance_valid(energy_cargo_ui):
		energy_cargo_ui.visible = false
	if _duel_hud_root and is_instance_valid(_duel_hud_root):
		_duel_hud_root.visible = false
	var wp_node := hud.get_node_or_null("BaseWaypointMarkers")
	if wp_node:
		wp_node.visible = false
		wp_node.set_process(false)
	if freeze_hud == null or not is_instance_valid(freeze_hud):
		freeze_hud = FreezeTagHudScript.new()
		hud.add_child(freeze_hud)
		if freeze_hud.minimap != null and freeze_hud.minimap.has_method("rebuild_map_cache"):
			freeze_hud.minimap.rebuild_map_cache(get_parent())
	if freeze_tag_manager != null and is_instance_valid(freeze_tag_manager) and freeze_hud.has_method("bind_manager"):
		freeze_hud.bind_manager(freeze_tag_manager, net_peer_id, current_team)


func set_freeze_tag_manager(mgr: Node) -> void:
	freeze_tag_manager = mgr
	if freeze_hud == null or not is_instance_valid(freeze_hud):
		_setup_freeze_tag_hud()
	elif freeze_hud.has_method("bind_manager"):
		freeze_hud.bind_manager(mgr, net_peer_id, current_team)


func apply_freeze_role_color(is_hunter: bool) -> void:
	var role_team: String = "blue" if is_hunter else "orange"
	var col: Color = TEAM_COLORS.get(role_team, Color(0.15, 0.75, 1.0))
	if trail:
		if trail.has_method("set_team_color"):
			trail.set_team_color(col)
		if trail.has_method("clear_trail"):
			trail.clear_trail()
	if drone_visual_model and is_instance_valid(drone_visual_model) and drone_visual_model.has_method("set_team_color"):
		drone_visual_model.set_team_color(col)


func apply_local_freeze_state(frozen: bool, frozen_pos: Vector3 = Vector3.ZERO, progress: float = 0.0, invuln: float = 0.0) -> void:
	if frozen:
		var target_pos: Vector3 = frozen_pos if frozen_pos != Vector3.ZERO else global_position
		global_position = target_pos
		if mod_freeze_spec:
			mod_freeze_spec.enter_frozen(target_pos, global_transform.basis)
		if local_ice_sphere and local_ice_sphere.has_method("set_unfreeze_progress"):
			local_ice_sphere.set_unfreeze_progress(progress, true)
	else:
		if mod_freeze_spec:
			mod_freeze_spec.reset_all()
		if local_ice_sphere and local_ice_sphere.has_method("set_invuln_active"):
			local_ice_sphere.set_invuln_active(invuln > 0.0, invuln)
	if freeze_hud and freeze_hud.has_method("update_from_drone"):
		freeze_hud.update_from_drone(self, 0.0)
