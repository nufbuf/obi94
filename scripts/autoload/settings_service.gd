extends Node

const RateProfile = preload("res://scripts/resources/rate_profile.gd")
const RateAxisConfig = preload("res://scripts/resources/rate_axis_config.gd")
const _GameRules = preload("res://autoload/game_rules.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")
const SAVE_PATH := "user://settings.cfg"
const PRESETS_PATH := "res://data/rate_presets.json"
const SETTINGS_SCHEMA_VERSION: int = 3
const DEFAULT_LANGUAGE: String = "en"
const SUPPORTED_LANGUAGES: PackedStringArray = ["en", "ru"]

var save_path: String = SAVE_PATH
var loaded_schema_version: int = SETTINGS_SCHEMA_VERSION
var _future_schema_path: String = ""

var rate_profile: RateProfile = RateProfile.new()
var link_roll_pitch: bool = true
var rates_simple_mode: bool = true
var simple_rotation_speed: float = 0.35
var simple_center_softness: float = 0.50
var simple_throttle_feel: float = 0.50

const GYRO_RESPONSE_STANDARD: int = 0
const GYRO_RESPONSE_FAST: int = 1
const GYRO_RESPONSE_DIRECT: int = 2
const GYRO_RESPONSE_NAMES: Array[String] = [
	"Standard (12 ms)",
	"Fast (3 ms)",
	"Direct (0 ms)",
]
const GYRO_RESPONSE_TAUS: Array[float] = [0.012, 0.003, 0.0]
var gyro_response_mode: int = GYRO_RESPONSE_STANDARD # 0 = 12 мс, 1 = 3 мс, 2 = 0 мс (прямой)

const DEVICE_TAB_FPV: int = 0
const DEVICE_TAB_GAMEPAD: int = 1
const DEVICE_TAB_KBM: int = 2

# Стандартные калибровочные настройки (Mode 2: Левый стик = Газ/Yaw, Правый стик = Pitch/Roll)
var axis_throttle: int = 1
var inv_throttle: bool = true
var throttle_half_range: bool = OS.get_name() == "Linux"
var axis_yaw: int = 0
var inv_yaw: bool = false
var axis_pitch: int = 3
var inv_pitch: bool = true
var axis_roll: int = 2
var inv_roll: bool = true
var stick_mode: int = 2
var active_device_tab: int = DEVICE_TAB_FPV
var calibrated: bool = false
var calibrated_guid: String = ""
var gamepad_direct_mode: bool = true

var range_thr_min: float = -1.0
var range_thr_center: float = 0.0
var range_thr_max: float = 1.0
var range_yaw_min: float = -1.0
var range_yaw_center: float = 0.0
var range_yaw_max: float = 1.0
var range_pit_min: float = -1.0
var range_pit_center: float = 0.0
var range_pit_max: float = 1.0
var range_rol_min: float = -1.0
var range_rol_center: float = 0.0
var range_rol_max: float = 1.0
const FOV_MIN: float = 60.0
const FOV_MAX: float = 120.0
const FOV_DEFAULT: float = 90.0
const CAMERA_ANGLE_MIN: float = 0.0
const CAMERA_ANGLE_MAX: float = 80.0

const LENS_OFF: int = 0
const LENS_FISHEYE: int = 1
const LENS_FISHEYE_FX: int = 2
const LENS_MODE_NAMES: Array[String] = [
	"Off",
	"Clean fisheye",
	"Fisheye + vignette & chromatic aberration",
]
const LENS_STRENGTH_DEFAULT: float = 0.35

var fov_angle: float = FOV_DEFAULT
var lens_mode: int = LENS_OFF
var lens_strength: float = LENS_STRENGTH_DEFAULT
var camera_angle: float = 25.0
var deadzone: float = 0.05

# Игровые опции этапа 4 (стартовая подставка O7, показ коллизии/хитбокса O6, зона O8)
const SPAWN_PITCH_MIN: float = 0.0
const SPAWN_PITCH_MAX: float = 60.0
const SPAWN_PITCH_DEFAULT: float = 0.0
const ZONE_COLOR_DEFAULT: Color = Color(0.12, 0.48, 0.92, 1.0)
const ZONE_ALPHA_MIN: float = 0.15
const ZONE_ALPHA_MAX: float = 1.0
const ZONE_ALPHA_DEFAULT: float = 0.28
const ZONE_VIS_DISTANCE_MIN: float = 5.0
const ZONE_VIS_DISTANCE_MAX: float = 200.0
const DRONE_HITBOX_COLOR_DEFAULT: Color = Color(1.0, 0.88, 0.22, 1.0)

const MINIMAP_SHAPE_CIRCLE: int = 0
const MINIMAP_SHAPE_SQUARE: int = 1
const MINIMAP_ROT_PLAYER_UP: int = 0
const MINIMAP_ROT_STATIC: int = 1
const MINIMAP_RANGE_MIN: float = 35.0
const MINIMAP_RANGE_MAX: float = 180.0
const MINIMAP_RANGE_DEFAULT: float = 85.0
const MINIMAP_SIZE_MIN: float = 120.0
const MINIMAP_SIZE_MAX: float = 300.0
const MINIMAP_SIZE_DEFAULT: float = 180.0
const MINIMAP_ALPHA_MIN: float = 0.20
const MINIMAP_ALPHA_MAX: float = 1.0
const MINIMAP_ALPHA_DEFAULT: float = 0.85

var spawn_pitch_deg: float = SPAWN_PITCH_DEFAULT
var show_drone_collision: bool = false
var show_drone_hitbox: bool = false
var drone_hitbox_color: Color = DRONE_HITBOX_COLOR_DEFAULT
var zone_color: Color = ZONE_COLOR_DEFAULT
var zone_alpha: float = ZONE_ALPHA_DEFAULT
var zone_vis_distance: float = 0.0
var zone_always_visible: bool = false

var minimap_shape: int = MINIMAP_SHAPE_CIRCLE
var minimap_world_range: float = MINIMAP_RANGE_DEFAULT
var minimap_size_px: float = MINIMAP_SIZE_DEFAULT
var minimap_corner: int = 1
var minimap_offset_x: float = 0.0
var minimap_offset_y: float = 0.0
var minimap_alpha: float = MINIMAP_ALPHA_DEFAULT
var minimap_rotation_mode: int = MINIMAP_ROT_PLAYER_UP

# Настройки газа (Throttle)
var throttle_start: int = 0
var throttle_end: int = 100
var throttle_mid: int = 27
var throttle_expo: int = 20
var throttle_idle: float = 0.04

# Настройки управления Клавиатура + Мышь (Acro KBM)
const KBM_PRESET_SQUARE_ASDF: int = 0
const KBM_PRESET_VIRTUAL_STICK: int = 1
const KBM_PRESET_FPS_IMPULSE: int = 2

var kbm_enabled_mode: int = 0    # 0 = Авто (пульт или клава+мышь), 1 = Только клава+мышь, 2 = Только пульт
var kbm_mouse_method: int = 0    # 0 = Виртуальный стик (джойстик мыши), 1 = Прямой импульс (FPS)
var kbm_axis_scheme: int = 0     # 0 = Мышь Roll+Pitch / AD Yaw, 1 = Мышь Yaw+Pitch / AD Roll, 2 = Мышь Roll+Yaw
var kbm_mouse_sens: float = 1.0  # Общая чувствительность мыши 0.1 .. 3.0
var kbm_mouse_sens_x: float = 1.0 # Чувствительность мыши X 0.1 .. 3.0
var kbm_mouse_sens_y: float = 1.0 # Чувствительность мыши Y 0.1 .. 3.0
var kbm_sens_roll: float = 1.0   # Чувствительность оси крена (Roll) 0.1 .. 3.0
var kbm_sens_pitch: float = 1.0  # Чувствительность оси тангажа (Pitch) 0.1 .. 3.0
var kbm_sens_yaw: float = 1.0    # Чувствительность оси рыскания (Yaw) 0.1 .. 3.0
var kbm_sens_throttle: float = 1.0 # Чувствительность оси газа (Throttle) 0.1 .. 3.0
var kbm_auto_center: float = 2.5 # Скорость автовозврата стика к центру 0.0 .. 10.0
var kbm_throttle_mode: int = 0   # 0 = Плавный рычаг газа (сохранение уровня), 1 = Пружинный (возврат к висению)
var kbm_invert_pitch: bool = false # Инверсия тангажа (Pitch)
var kbm_invert_roll: bool = false  # Инверсия крена (Roll)
var kbm_invert_yaw: bool = false   # Инверсия рыскания (Yaw)
var kbm_invert_throttle: bool = false # Инверсия газа (Throttle)
var kbm_preset: int = KBM_PRESET_SQUARE_ASDF
var kbm_square_size_cm: float = 10.0
var kbm_mouse_dpi: int = 800
var kbm_square_calibrated_px: float = 0.0
var kbm_mouse_deadzone: float = 0.02
var kbm_show_square_hud: bool = true
var kbm_yaw_strong: float = 1.0
var kbm_yaw_weak: float = 0.35
var kbm_yaw_ramp_speed: float = 20.0
var kbm_wheel_steps_full: int = 10
var kbm_throttle_smooth_ms: float = 35.0
var kbm_flight_bindings: Dictionary = {}

# Флаг одиночного режима (для паузы таймера)
var is_solo_mode: bool = false
var device_guid: String = ""
var player_name: String = "Pilot"
var language: String = DEFAULT_LANGUAGE
var hide_on_world_map: bool = false
var world_map_outline_brightness: float = 1.5
var world_map_land_brightness: float = 1.35
var world_map_show_borders: bool = true

signal world_map_privacy_changed(hidden: bool)
signal world_map_appearance_changed()
signal language_changed(locale: String)

# Настройки экрана / видео
var window_mode: int = 1 # 0 = Windowed, 1 = Exclusive Fullscreen, 2 = Borderless Fullscreen
var resolution_index: int = 2 # 1920x1080
var _last_fullscreen_window_mode: int = 1
var _last_applied_window_mode: int = -1
var _last_applied_resolution_index: int = -1
var vsync_mode: int = 0 # 0 = Выкл, 1 = Быстрый (Mailbox), 2 = Вкл
var vsync_enabled: bool = false # Легаси-флаг (синхронизируется с vsync_mode != VSYNC_OFF)
var fps_limit: int = 0 # 0 = без ограничения (unlimited)
var _fps_limit_default_migrated: bool = true
var low_latency_mode: bool = false # true = PHYSICS_INTERPOLATION_MODE_OFF на локальном дроне и камере
var graphics_quality_preset: int = 2 # 0: Низкие, 1: Баланс, 2: Высокие, 3: Пользовательские, 4: Киберспорт (Макс FPS), 5: Картошка, 6: Ультра
var render_scale: float = 1.0        # Масштаб рендера (FSR): 0.50 .. 1.00
var anti_aliasing: int = 1           # 0: Выкл, 1: FXAA (быстрое), 2: MSAA 2x
var shadows_enabled: bool = true     # Тени от света
var glow_enabled: bool = true        # Свечение (WorldEnvironment glow)
var fast_sky_enabled: bool = false   # Упрощённое небо без облаков/гор и Sky Radiance
const DUEL_WIDGET_IDS: Array[String] = ["duel_self", "duel_opp", "duel_timer", "duel_bounty", "duel_slowdown"]
const HUD_WIDGET_IDS: Array[String] = ["hp", "sticks", "speed", "football_score", "duel_self", "duel_opp", "duel_timer", "duel_bounty", "duel_slowdown", "chat", "killfeed"]
const HUD_EXTRA_WIDGET_IDS: Array[String] = ["minimap"]
const HUD_VIRTUAL_SIZE := Vector2(1920.0, 1080.0)
const HUD_WIDGET_SCALE_MIN: float = 0.5
const HUD_WIDGET_SCALE_MAX: float = 2.0
const HUD_WIDGET_ALPHA_MIN: float = 0.1
const HUD_WIDGET_ALPHA_MAX: float = 1.0
const HUD_WIDGET_SAFE_MARGIN: float = 8.0
const HUD_WIDGET_BASE_RECTS: Dictionary = {
	"hp": Rect2(1646.0, 940.0, 250.0, 112.0),
	"sticks": Rect2(886.0, 986.0, 148.0, 80.0),
	"speed": Rect2(16.0, 954.0, 220.0, 110.0),
	"football_score": Rect2(16.0, 410.0, 100.0, 260.0),
	"duel_self": Rect2(706.0, 986.0, 164.0, 62.0),
	"duel_opp": Rect2(1050.0, 986.0, 164.0, 62.0),
	"duel_timer": Rect2(908.0, 948.0, 104.0, 30.0),
	"duel_bounty": Rect2(1058.0, 948.0, 102.0, 32.0),
	"duel_slowdown": Rect2(1832.0, 425.0, 72.0, 230.0),
	"chat": Rect2(16.0, 690.0, 404.0, 254.0),
	"killfeed": Rect2(1440.0, 16.0, 464.0, 404.0),
	"minimap": Rect2(1726.0, 14.0, 180.0, 180.0),
}
const HUD_WIDGET_PIVOTS: Dictionary = {
	"hp": Vector2(250.0, 112.0),
	"sticks": Vector2(74.0, 80.0),
	"speed": Vector2(0.0, 110.0),
	"football_score": Vector2(0.0, 130.0),
	"duel_self": Vector2(82.0, 31.0),
	"duel_opp": Vector2(82.0, 31.0),
	"duel_timer": Vector2(52.0, 15.0),
	"duel_bounty": Vector2(51.0, 16.0),
	"duel_slowdown": Vector2(72.0, 115.0),
	"chat": Vector2(0.0, 254.0),
	"killfeed": Vector2(464.0, 0.0),
	"minimap": Vector2(180.0, 0.0),
}

var _syncing_hud_legacy: bool = false
var hud_layout: Dictionary = {}

var chat_enabled: bool = true
var chat_scale: float = 1.0:
	set(value):
		var sc: float = clampf(float(value), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
		chat_scale = sc
		if not _syncing_hud_legacy:
			_set_hud_layout_field("chat", "scale", sc)
var lobby_chat_sound_enabled: bool = true
var match_chat_sound_enabled: bool = true
var killfeed_scale: float = 1.0:
	set(value):
		var sc: float = clampf(float(value), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
		killfeed_scale = sc
		if not _syncing_hud_legacy:
			_set_hud_layout_field("killfeed", "scale", sc)
var hud_hp_scale: float = 1.0:
	set(value):
		var sc: float = clampf(float(value), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
		hud_hp_scale = sc
		if not _syncing_hud_legacy:
			_set_hud_layout_field("hp", "scale", sc)
var hud_frame_enabled: bool = true
var stick_trail_enabled: bool = true
var stick_trail_length_sec: float = 0.6
var marker_adaptive_alpha: bool = true
var marker_static_alpha: float = 1.0
var hud_alpha_master: float = 1.0
var hud_alpha_hp: float = 1.0:
	set(value):
		var al: float = clampf(float(value), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
		hud_alpha_hp = al
		if not _syncing_hud_legacy:
			_set_hud_layout_field("hp", "alpha", al)
var hud_alpha_sticks: float = 1.0:
	set(value):
		var al: float = clampf(float(value), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
		hud_alpha_sticks = al
		if not _syncing_hud_legacy:
			_set_hud_layout_field("sticks", "alpha", al)
var hud_alpha_speed: float = 1.0:
	set(value):
		var al: float = clampf(float(value), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
		hud_alpha_speed = al
		if not _syncing_hud_legacy:
			_set_hud_layout_field("speed", "alpha", al)
var hud_alpha_football_score: float = 1.0:
	set(value):
		var al: float = clampf(float(value), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
		hud_alpha_football_score = al
		if not _syncing_hud_legacy:
			_set_hud_layout_field("football_score", "alpha", al)
var hud_alpha_duel_score: float = 1.0:
	set(value):
		var al: float = clampf(float(value), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
		hud_alpha_duel_score = al
		if not _syncing_hud_legacy:
			for dwid in DUEL_WIDGET_IDS:
				_set_hud_layout_field(dwid, "alpha", al)
var replay_obstacle_transparency: float = 70.0 # 0% = выкл (непрозрачные), 100% = невидимые
var solo_infinite_mode: bool = false
var solo_duration_min: int = 5
var solo_infinite_swap_interval: float = 300.0
var solo_exploding_ball: bool = false
var solo_knockout_ball: bool = true
var solo_goal_scoring_mode: int = 0
var solo_anti_bus_mode: int = 0
var solo_touch_radius: float = 1.50
var show_gate_markers: bool = true
var show_ball_dir_arrow: bool = true
var mark_size: float = 12.0
var mark_radius: float = 54.0
var xh_len: float = 10.0
var xh_gap: float = 0.0
var xh_thick: float = 2.0
var xh_dot: float = 0.0
var xh_outline: float = 0.0
var xh_alpha: float = 0.75
var xh_t: bool = false
var xh_color: Color = Color(1.0, 1.0, 1.0)
var duel_ring_enabled: bool = true
var duel_ring_diameter: float = 28.0
var duel_ring_thick: float = 2.0
var duel_ring_outline_enabled: bool = false
var duel_ring_outline_thick: float = 1.0
var show_system_info: bool = false  # Системные данные по клавише H (не сохраняется в cfg, ТЗ v0.7 P7)

# Опции одиночного режима / тренировки (ТЗ v12 §2: принудительно сброшены, убраны из меню)
var solo_infinite_hp: bool = false
var solo_infinite_charge: bool = false
var solo_spawn_yellow: bool = false
var solo_spawn_blue: bool = false
var solo_spawn_green: bool = false
var selected_mode: int = 0 # GameRules.GameMode.MODE_1V1
var solo_bots_enabled: bool = false
var solo_bots_own: int = 0
var solo_bots_enemy: int = 0
var solo_bot_difficulty: int = 1

# Настройки режима «Догонялки 1 на 1» (Дуэль)
var duel_infinite_time: bool = false
var duel_duration_min: int = 5
var duel_start_role: String = "orange" # "orange" = убегающий, "blue" = догоняющий
var duel_bot_enabled: bool = false
var duel_bot_difficulty: int = 1
var duel_zone_radius: float = 0.0 # 0.0 = авто от границ карты, иначе ручной радиус (м)
var duel_explode_on_touch: bool = true # Взрыв добычи при касании охотником
var duel_touch_radius: float = 1.50 # Радиус касания игрок-игрок в дуэли (м)
var duel_slowdown_max_pct: int = _GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT # Макс. замедление добычи в дуэли (%, 0..60)
var duel_slowdown_ramp_sec: int = _GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT # Время накопления замедления до максимума (с, 5..120)
var duel_respawn_delay_sec: int = _GameRules.DUEL_RESPAWN_DELAY_DEFAULT # Время возрождения в дуэли (с, 1..10)

# Настройки режима «Заморозка» (одиночная игра)
var freeze_team_size: int = 4 # Размер команды (1..4)
var freeze_bot_difficulty: int = 1 # Сложность ботов (0..2)
var freeze_rounds: int = _GameRules.FREEZE_ROUNDS_DEFAULT # Число раундов
var freeze_round_time_sec: int = int(_GameRules.FREEZE_ROUND_TIME_DEFAULT) # Длительность раунда (с)
var freeze_unfreeze_sec: float = _GameRules.FREEZE_UNFREEZE_SEC_DEFAULT # Время разморозки (с)
var freeze_touch_radius: float = _GameRules.PLAYER_TOUCH_RADIUS_DEFAULT # Радиус касания (м)
var freeze_start_role: String = "runner" # Стартовая роль в 1-м раунде ("runner" | "hunter")
var freeze_respawn_enabled: bool = _GameRules.FREEZE_RESPAWN_ENABLED_DEFAULT # Возрождение выбывших
var freeze_respawn_sec: int = int(_GameRules.FREEZE_RESPAWN_SEC_DEFAULT) # Таймер возрождения (с)
var freeze_show_rescue_rings: bool = true # Показ колец вокруг ледяных сфер в Заморозке

# Настройки демок (реплеев)
var demos_enabled: bool = true
var demo_rec_football_solo: bool = true
var demo_rec_football_net: bool = true
var demo_rec_duel_solo: bool = true
var demo_rec_duel_net: bool = true
var demo_rec_freeze_solo: bool = true
var demo_rec_freeze_net: bool = true
var demo_rec_workshop_flight: bool = false
var demo_rec_editor_test: bool = false
var demos_dir: String = "user://demos"

# Лимиты Мастерской и Повторов (с автосбросом при зависании)
const DEFAULT_LIMIT_MAPS_COUNT: int = 500
const DEFAULT_LIMIT_MAP_MB: int = 15
const DEFAULT_LIMIT_MAP_OBJECTS: int = 25000
const DEFAULT_LIMIT_DEMOS_COUNT: int = 500
const DEFAULT_LIMIT_DEMO_MB: int = 50
const LIMITS_PROBE_LOCK: String = "user://limits_probe.lock"

var limit_maps_count: int = DEFAULT_LIMIT_MAPS_COUNT
var limit_map_mb: int = DEFAULT_LIMIT_MAP_MB
var limit_map_objects: int = DEFAULT_LIMIT_MAP_OBJECTS
var limit_demos_count: int = DEFAULT_LIMIT_DEMOS_COUNT
var limit_demo_mb: int = DEFAULT_LIMIT_DEMO_MB
var limits_auto_reset_notice: bool = false

# Настройки звука (ТЗ 5.5: Master, SFX, Music, Motors, UI, Drone Buses)
const DEFAULT_AUDIO_BUS_VOLUMES := {
	"master": 0.5,
	"sfx": 0.5,
	"music": 0.08,
	"motors": 0.08,
	"ui": 0.5,
	"drone_local": 0.03,
	"drone_ally": 0.02,
	"drone_enemy": 0.06,
}

var volume_master: float = float(DEFAULT_AUDIO_BUS_VOLUMES["master"])
var volume_sfx: float = float(DEFAULT_AUDIO_BUS_VOLUMES["sfx"])
var volume_music: float = float(DEFAULT_AUDIO_BUS_VOLUMES["music"])
var volume_motors: float = float(DEFAULT_AUDIO_BUS_VOLUMES["motors"])
var volume_ui: float = float(DEFAULT_AUDIO_BUS_VOLUMES["ui"])
var volume_drone_local: float = float(DEFAULT_AUDIO_BUS_VOLUMES["drone_local"])
var volume_drone_ally: float = float(DEFAULT_AUDIO_BUS_VOLUMES["drone_ally"])
var volume_drone_enemy: float = float(DEFAULT_AUDIO_BUS_VOLUMES["drone_enemy"])
var propeller_sound_index: int = 0
var sfx_volumes: Dictionary = {}

# --- Настройки звука полёта дронов ---
var sound_limiter_enabled: bool = true

const USER_DRONE_SOUNDS_DIR := "user://drone_sounds/"

const DEFAULT_FLIGHT_SOUND_PROFILE: Dictionary = {
	"template_name": "Мягкий гул",
	"sound_pack": "res://audio/drone/", # Набор аудиозаписей (res:// или user://)
	"min_pitch": 0.95,          # Тон на холостых
	"max_pitch": 1.80,          # Тон на полном газу (рост с газом)
	"pitch_multiplier": 1.0,    # Высота звука (общий pitch)
	"softness": 0.5,            # Мягкость звука (0 = мягкий, 1 = резкий/звонкий)
	"bus_lowpass_hz": 3200.0,   # Срез верхов (аппаратный фильтр мягкости)
	"motor_volume": 1.0,        # Громкость моторов
	"wind_volume": 0.85,        # Громкость набегающего ветра
	"wind_speed_scale": 1.0,    # Чувствительность ветра к скорости
	"rpm_jitter": 0.006,        # Живость (плавание оборотов)
	"smoothing": 5.5,           # Плавность газа (инерция виртуальных оборотов)
	"pitch_variation": 0.05,    # Разнообразие дронов
	"max_distance": 120.0,      # Предельная дальность слышимости
	"distance_muffle": 0.5,     # Приглушение с расстоянием
	"doppler_mode": 1,          # Эффект пролёта (Доплер)
	"enable_motor": true,
	"enable_wind": true,
	# Поля обратной совместимости со старыми кодами шаблонов
	"base_freq": 110.0,
	"motor_brightness": 2.6,
	"motor_rasp": 0.0,
	"motor_detune": 0.025,
	"whoosh_volume": 0.85,
	"air_volume": 0.5,
	"subbass_volume": 0.5,
	"enable_whoosh": true,
	"enable_air": true,
	"enable_subbass": true
}

const FACTORY_FLIGHT_SOUND_PRESETS: Dictionary = {
	"Мягкий гул": {
		"template_name": "Мягкий гул",
		"sound_pack": "res://audio/drone/",
		"icon": "coffee",
		"desc": "Warm, easy on the ears for long matches",
		"min_pitch": 0.95,
		"max_pitch": 1.80,
		"pitch_multiplier": 1.0,
		"softness": 0.45,
		"bus_lowpass_hz": 3200.0,
		"base_freq": 105.0,
		"motor_brightness": 2.3,
		"motor_rasp": 0.12,
		"motor_detune": 0.022,
		"motor_volume": 1.0,
		"wind_volume": 0.80,
		"whoosh_volume": 0.80,
		"air_volume": 0.70,
		"subbass_volume": 0.65,
		"wind_speed_scale": 1.0,
		"rpm_jitter": 0.006,
		"smoothing": 5.5,
		"pitch_variation": 0.05,
		"max_distance": 120.0,
		"distance_muffle": 0.5,
		"doppler_mode": 1,
		"enable_motor": true,
		"enable_wind": true
	},
	"Классический FPV": {
		"template_name": "Классический FPV",
		"sound_pack": "res://audio/drone/",
		"icon": "racecar",
		"desc": "Growling, like a real racing drone",
		"min_pitch": 1.05,
		"max_pitch": 2.20,
		"pitch_multiplier": 1.05,
		"softness": 0.75,
		"bus_lowpass_hz": 4800.0,
		"base_freq": 122.0,
		"motor_brightness": 3.1,
		"motor_rasp": 0.45,
		"motor_detune": 0.030,
		"motor_volume": 1.0,
		"wind_volume": 0.95,
		"whoosh_volume": 0.95,
		"air_volume": 0.60,
		"subbass_volume": 0.75,
		"wind_speed_scale": 1.1,
		"rpm_jitter": 0.010,
		"smoothing": 7.5,
		"pitch_variation": 0.08,
		"max_distance": 140.0,
		"distance_muffle": 0.6,
		"doppler_mode": 2,
		"enable_motor": true,
		"enable_wind": true
	},
	"Тяжёлый дрон": {
		"template_name": "Тяжёлый дрон",
		"sound_pack": "res://audio/drone/",
		"icon": "clapper",
		"desc": "Low and bassy",
		"min_pitch": 0.85,
		"max_pitch": 1.50,
		"pitch_multiplier": 0.92,
		"softness": 0.30,
		"bus_lowpass_hz": 2500.0,
		"base_freq": 86.0,
		"motor_brightness": 2.0,
		"motor_rasp": 0.35,
		"motor_detune": 0.038,
		"motor_volume": 1.05,
		"wind_volume": 1.0,
		"whoosh_volume": 1.00,
		"air_volume": 0.65,
		"subbass_volume": 0.95,
		"wind_speed_scale": 0.9,
		"rpm_jitter": 0.005,
		"smoothing": 4.0,
		"pitch_variation": 0.04,
		"max_distance": 130.0,
		"distance_muffle": 0.45,
		"doppler_mode": 1,
		"enable_motor": true,
		"enable_wind": true
	},
	"Лёгкий дрон": {
		"template_name": "Лёгкий дрон",
		"sound_pack": "res://audio/drone/",
		"icon": "feather",
		"desc": "Light and high-pitched without harsh whine",
		"min_pitch": 1.15,
		"max_pitch": 2.40,
		"pitch_multiplier": 1.08,
		"softness": 0.80,
		"bus_lowpass_hz": 5500.0,
		"base_freq": 148.0,
		"motor_brightness": 3.4,
		"motor_rasp": 0.15,
		"motor_detune": 0.018,
		"motor_volume": 0.85,
		"wind_volume": 0.70,
		"whoosh_volume": 0.70,
		"air_volume": 0.55,
		"subbass_volume": 0.30,
		"wind_speed_scale": 1.2,
		"rpm_jitter": 0.008,
		"smoothing": 8.5,
		"pitch_variation": 0.06,
		"max_distance": 110.0,
		"distance_muffle": 0.5,
		"doppler_mode": 2,
		"enable_motor": true,
		"enable_wind": true
	},
	"Разведчик": {
		"template_name": "Разведчик",
		"sound_pack": "res://audio/drone/",
		"icon": "target",
		"desc": "Crisp sound for 4v4: drones are easy to distinguish",
		"min_pitch": 1.0,
		"max_pitch": 1.95,
		"pitch_multiplier": 1.04,
		"softness": 0.60,
		"bus_lowpass_hz": 4000.0,
		"base_freq": 116.0,
		"motor_brightness": 2.8,
		"motor_rasp": 0.25,
		"motor_detune": 0.024,
		"motor_volume": 0.90,
		"wind_volume": 0.65,
		"whoosh_volume": 0.65,
		"air_volume": 0.45,
		"subbass_volume": 0.35,
		"wind_speed_scale": 1.0,
		"rpm_jitter": 0.008,
		"smoothing": 6.5,
		"pitch_variation": 0.12,
		"max_distance": 130.0,
		"distance_muffle": 0.55,
		"doppler_mode": 1,
		"enable_motor": true,
		"enable_wind": true
	},
	"Тихий": {
		"template_name": "Тихий",
		"sound_pack": "res://audio/drone/",
		"icon": "mute",
		"desc": "Minimal sound, just enough to hear nearby drones",
		"min_pitch": 0.90,
		"max_pitch": 1.60,
		"pitch_multiplier": 0.95,
		"softness": 0.25,
		"bus_lowpass_hz": 2200.0,
		"base_freq": 96.0,
		"motor_brightness": 1.8,
		"motor_rasp": 0.05,
		"motor_detune": 0.015,
		"motor_volume": 0.40,
		"wind_volume": 0.35,
		"whoosh_volume": 0.35,
		"air_volume": 0.50,
		"subbass_volume": 0.40,
		"wind_speed_scale": 0.8,
		"rpm_jitter": 0.004,
		"smoothing": 5.0,
		"pitch_variation": 0.04,
		"max_distance": 90.0,
		"distance_muffle": 0.5,
		"doppler_mode": 0,
		"enable_motor": true,
		"enable_wind": true
	}
}

var flight_sound_profile: Dictionary = DEFAULT_FLIGHT_SOUND_PROFILE.duplicate(true)
var flight_sound_templates: Dictionary = {}

const BASE_VIEWPORT_SIZE: Vector2i = Vector2i(1920, 1080)

const STANDARD_RESOLUTIONS: Array[Vector2i] = [
	Vector2i(3840, 2160),
	Vector2i(2560, 1440),
	Vector2i(1920, 1080),
	Vector2i(1600, 900),
	Vector2i(1366, 768),
	Vector2i(1280, 720),
	Vector2i(1024, 768)
]

const RESOLUTION_NAMES: Array[String] = [
	"3840 x 2160 (4K UHD)",
	"2560 x 1440 (2K QHD)",
	"1920 x 1080 (Full HD)",
	"1600 x 900 (HD+)",
	"1366 x 768",
	"1280 x 720 (HD)",
	"1024 x 768 (4:3)"
]

const WINDOW_MODE_WINDOWED: int = 0
const WINDOW_MODE_FULLSCREEN: int = 1
const WINDOW_MODE_BORDERLESS: int = 2
const DEFAULT_WINDOW_DECORATION_SIZE: Vector2i = Vector2i(16, 40)

const WINDOW_MODE_NAMES: Array[String] = [
	"Windowed",
	"Fullscreen",
	"Borderless"
]

const VSYNC_OFF: int = 0
const VSYNC_MAILBOX: int = 1
const VSYNC_ON: int = 2
const VSYNC_MODE_NAMES: Array[String] = [
	"Off (lowest latency — recommended)",
	"Fast / Mailbox (if supported by GPU)",
	"On (standard, +16..33 ms at 60 Hz)",
]

const FPS_LIMIT_OPTIONS: Array[int] = [0, 60, 120, 180, 240, 360]
const FPS_LIMIT_LABELS: Array[String] = [
	"Unlimited (max FPS)",
	"60 FPS",
	"120 FPS",
	"180 FPS",
	"240 FPS",
	"360 FPS",
]

const GFX_PRESET_LOW: int = 0       # Низкие (Слабый ПК / Встройка)
const GFX_PRESET_BALANCED: int = 1  # Баланс
const GFX_PRESET_HIGH: int = 2      # Высокие
const GFX_PRESET_CUSTOM: int = 3    # Пользовательские
const GFX_PRESET_ESPORTS: int = 4   # Киберспорт (Макс FPS)
const GFX_PRESET_POTATO: int = 5    # Картошка (Сверхлёгкий / Макс. FPS)
const GFX_PRESET_ULTRA: int = 6     # Ультра (Макс. качество)

const ACTION_THROW := "action_throw"
const ACTION_PASS := "action_pass"
const ACTION_ASK_PASS := "action_ask_pass"
const MAX_THROW_BINDINGS := 3
const MAX_PASS_BINDINGS := 3
const FORBIDDEN_KEYS: Array[int] = [KEY_ESCAPE, KEY_TAB, KEY_BACKSPACE, KEY_UP, KEY_DOWN, KEY_F3]

var throw_bindings: Array[Dictionary] = [
	{"type": "key", "code": KEY_R},
	{"type": "mouse", "button": MOUSE_BUTTON_LEFT},
	{"type": "joy_button", "button": JOY_BUTTON_RIGHT_SHOULDER}
]
var pass_bindings: Array[Dictionary] = [
	{"type": "key", "code": KEY_E},
	{"type": "mouse", "button": MOUSE_BUTTON_RIGHT},
	{"type": "joy_button", "button": JOY_BUTTON_LEFT_SHOULDER}
]

var ask_pass_binding: Dictionary = {"type": "key", "code": KEY_G}
var ask_pass_hold_sec: float = 0.4

# Индивидуальные размеры меток прицела
var mark_size_free_ball: float = 12.0    # мяч ничей
var mark_size_enemy_ball: float = 12.0   # мяч у врага
var mark_size_team_ball: float = 12.0    # мяч у тимейта
var mark_size_ask_pass: float = 12.0     # тимейт просит пас

# Пользовательские картинки для меток (пути в user://custom_markers/)
const CUSTOM_MARKER_DIR := "user://custom_markers"
const CUSTOM_MARKER_MAX_BYTES: int = 512 * 1024
const CUSTOM_MARKER_MIN_PX: int = 16
const CUSTOM_MARKER_MAX_PX: int = 512
const CUSTOM_MARKER_EXTS: PackedStringArray = ["png", "jpg", "jpeg", "webp"]

var custom_marker_free_ball: String = ""
var custom_marker_team_ball: String = ""
var custom_marker_enemy_ball: String = ""
var custom_crosshair_path: String = ""
var custom_crosshair_size: float = 24.0
var _custom_marker_textures: Dictionary = {}

const AVATAR_ALLY_NICK_AND_AVATAR: int = 0
const AVATAR_ALLY_ONLY_AVATAR: int = 1
const AVATAR_ALLY_ONLY_NICK: int = 2
const AVATAR_ALLY_HIDE: int = 3

var avatar_ally_display_mode: int = AVATAR_ALLY_NICK_AND_AVATAR
var avatar_show_enemy: bool = true
var avatar_overhead_scale: float = 1.0
var ball_carrier_icon_scale: float = 1.0

var presets: Dictionary = {}

signal profile_changed(profile: RateProfile)
signal calibration_changed()
signal display_settings_changed()
signal fov_changed(value: float)
signal camera_angle_changed(value: float)
signal lens_settings_changed()
signal gameplay_options_changed()
signal zone_settings_changed()
signal bindings_changed()
signal chat_settings_changed()
signal killfeed_settings_changed()
signal hud_hp_settings_changed()
signal hud_visual_settings_changed()
signal replay_transparency_changed()
signal crosshair_changed()
signal kbm_settings_changed()
signal propeller_sound_changed(index: int)
signal flight_sound_profile_changed(profile: Dictionary)
signal log_settings_changed()
signal avatar_settings_changed()
signal demo_record_settings_changed()

## Настройки системы логирования (0 = Выкл, 1 = Обычный, 2 = Подробный)
var log_mode: int = 1
var log_categories: Dictionary = {
	"SYS": true,
	"NET": true,
	"MATCH": true,
	"FLIGHT": true,
	"INPUT": true,
	"MAP": true,
	"AUDIO_UI": true,
}

func _init() -> void:
	kbm_flight_bindings = get_default_kbm_flight_bindings()
	pass_bindings = get_default_pass_bindings()
	_ensure_hud_layout_defaults()
	_sync_deadzone_to_rate_profile()


func get_all_hud_widget_ids() -> Array[String]:
	var out: Array[String] = []
	for wid in HUD_WIDGET_IDS:
		out.append(wid)
	for ewid in HUD_EXTRA_WIDGET_IDS:
		out.append(ewid)
	return out


func is_valid_hud_widget_id(wid: String) -> bool:
	return (wid in HUD_WIDGET_IDS) or (wid in HUD_EXTRA_WIDGET_IDS)


func _get_hud_widget_default_alpha(wid: String) -> float:
	if wid == "minimap":
		return MINIMAP_ALPHA_DEFAULT
	return 1.0


func _compute_minimap_virtual_offset_from_legacy(corner: int, ox: float, oy: float, sc: float) -> Vector2:
	var base_r: Rect2 = HUD_WIDGET_BASE_RECTS["minimap"]
	var m: float = 14.0
	var vis_sz: float = MINIMAP_SIZE_DEFAULT * sc
	var target_tl := Vector2(HUD_VIRTUAL_SIZE.x - m - vis_sz + ox, m + oy)
	match corner:
		0:
			target_tl = Vector2(m + ox, m + oy)
		2:
			target_tl = Vector2(m + ox, HUD_VIRTUAL_SIZE.y - m - vis_sz + oy)
		3:
			target_tl = Vector2(HUD_VIRTUAL_SIZE.x - m - vis_sz + ox, HUD_VIRTUAL_SIZE.y - m - vis_sz + oy)
	var scaled_base_tl := Vector2(base_r.position.x + MINIMAP_SIZE_DEFAULT * (1.0 - sc), base_r.position.y)
	return target_tl - scaled_base_tl


func _ensure_hud_layout_defaults() -> void:
	for wid in get_all_hud_widget_ids():
		var def_al: float = _get_hud_widget_default_alpha(wid)
		if not hud_layout.has(wid) or not (hud_layout[wid] is Dictionary):
			hud_layout[wid] = {
				"scale": 1.0,
				"alpha": def_al,
				"offset": Vector2.ZERO,
			}
		else:
			var cur: Dictionary = hud_layout[wid]
			var sc: float = clampf(float(cur.get("scale", 1.0)), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
			var al: float = clampf(float(cur.get("alpha", def_al)), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
			var off_raw: Variant = cur.get("offset", Vector2.ZERO)
			var off: Vector2 = off_raw if off_raw is Vector2 else Vector2.ZERO
			hud_layout[wid] = {
				"scale": sc,
				"alpha": al,
				"offset": clamp_hud_widget_offset(wid, off, sc, HUD_VIRTUAL_SIZE),
			}


func _set_hud_layout_field(widget_id: String, key: String, val: Variant) -> void:
	if not is_valid_hud_widget_id(widget_id):
		return
	_ensure_hud_layout_defaults()
	var cur: Dictionary = hud_layout[widget_id]
	var sc: float = float(cur.get("scale", 1.0))
	var al: float = float(cur.get("alpha", _get_hud_widget_default_alpha(widget_id)))
	var off: Vector2 = cur.get("offset", Vector2.ZERO)
	if key == "scale":
		sc = clampf(float(val), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
		off = clamp_hud_widget_offset(widget_id, off, sc, HUD_VIRTUAL_SIZE)
	elif key == "alpha":
		al = clampf(float(val), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
	elif key == "offset" and val is Vector2:
		off = clamp_hud_widget_offset(widget_id, val, sc, HUD_VIRTUAL_SIZE)
	hud_layout[widget_id] = {"scale": sc, "alpha": al, "offset": off}


func _sync_legacy_from_hud_layout() -> void:
	_ensure_hud_layout_defaults()
	_syncing_hud_legacy = true
	hud_hp_scale = float(hud_layout["hp"]["scale"])
	killfeed_scale = float(hud_layout["killfeed"]["scale"])
	chat_scale = float(hud_layout["chat"]["scale"])
	hud_alpha_hp = float(hud_layout["hp"]["alpha"])
	hud_alpha_sticks = float(hud_layout["sticks"]["alpha"])
	hud_alpha_speed = float(hud_layout["speed"]["alpha"])
	hud_alpha_football_score = float(hud_layout["football_score"]["alpha"])
	hud_alpha_duel_score = float(hud_layout["duel_self"]["alpha"])
	if hud_layout.has("minimap") and hud_layout["minimap"] is Dictionary:
		var mm_cfg: Dictionary = hud_layout["minimap"]
		minimap_alpha = clampf(float(mm_cfg.get("alpha", MINIMAP_ALPHA_DEFAULT)), MINIMAP_ALPHA_MIN, MINIMAP_ALPHA_MAX)
		minimap_size_px = clampf(MINIMAP_SIZE_DEFAULT * float(mm_cfg.get("scale", 1.0)), MINIMAP_SIZE_MIN, MINIMAP_SIZE_MAX)
	_syncing_hud_legacy = false


func _emit_hud_widget_signals(widget_id: String = "") -> void:
	hud_visual_settings_changed.emit()
	if widget_id == "" or widget_id == "hp":
		hud_hp_settings_changed.emit()
	if widget_id == "" or widget_id == "chat":
		chat_settings_changed.emit()
	if widget_id == "" or widget_id == "killfeed":
		killfeed_settings_changed.emit()


func clamp_control_offset_to_viewport(base_pos: Vector2, base_size: Vector2, pivot: Vector2, scale_val: float, offset_px: Vector2, viewport_size: Vector2) -> Vector2:
	var sc: float = clampf(float(scale_val), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
	var vp_w: float = maxf(viewport_size.x, HUD_WIDGET_SAFE_MARGIN * 2.0 + 1.0)
	var vp_h: float = maxf(viewport_size.y, HUD_WIDGET_SAFE_MARGIN * 2.0 + 1.0)
	var scaled_origin: Vector2 = base_pos + pivot - pivot * sc
	var scaled_size: Vector2 = base_size * sc

	var min_x: float = HUD_WIDGET_SAFE_MARGIN - scaled_origin.x
	var max_x: float = (vp_w - HUD_WIDGET_SAFE_MARGIN) - (scaled_origin.x + scaled_size.x)
	var min_y: float = HUD_WIDGET_SAFE_MARGIN - scaled_origin.y
	var max_y: float = (vp_h - HUD_WIDGET_SAFE_MARGIN) - (scaled_origin.y + scaled_size.y)

	var cx: float = (min_x + max_x) * 0.5 if min_x > max_x else clampf(offset_px.x, min_x, max_x)
	var cy: float = (min_y + max_y) * 0.5 if min_y > max_y else clampf(offset_px.y, min_y, max_y)
	return Vector2(cx, cy)


func clamp_hud_widget_offset(widget_id: String, offset_virtual: Vector2, scale_val: float = 1.0, screen_size: Vector2 = HUD_VIRTUAL_SIZE) -> Vector2:
	if not HUD_WIDGET_BASE_RECTS.has(widget_id):
		return Vector2.ZERO
	var base_rect: Rect2 = HUD_WIDGET_BASE_RECTS[widget_id]
	var pivot: Vector2 = HUD_WIDGET_PIVOTS.get(widget_id, base_rect.size * 0.5)
	return clamp_control_offset_to_viewport(base_rect.position, base_rect.size, pivot, scale_val, offset_virtual, screen_size)


func virtual_offset_to_viewport(offset_virtual: Vector2, viewport_size: Vector2) -> Vector2:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return offset_virtual
	return Vector2(
		offset_virtual.x * (viewport_size.x / HUD_VIRTUAL_SIZE.x),
		offset_virtual.y * (viewport_size.y / HUD_VIRTUAL_SIZE.y)
	)


func get_hud_widget_cfg(widget_id: String) -> Dictionary:
	_ensure_hud_layout_defaults()
	if widget_id == "duel_score":
		return get_hud_widget_cfg("duel_self")
	if not is_valid_hud_widget_id(widget_id):
		return {"scale": 1.0, "alpha": 1.0, "offset": Vector2.ZERO}
	var src: Dictionary = hud_layout[widget_id]
	return {
		"scale": float(src.get("scale", 1.0)),
		"alpha": float(src.get("alpha", _get_hud_widget_default_alpha(widget_id))),
		"offset": src.get("offset", Vector2.ZERO),
	}


func set_hud_widget_cfg(widget_id: String, cfg_in: Dictionary, emit_and_save: bool = true) -> Dictionary:
	_ensure_hud_layout_defaults()
	if widget_id == "duel_score":
		for dwid in DUEL_WIDGET_IDS:
			set_hud_widget_cfg(dwid, cfg_in, false)
		if emit_and_save:
			save_settings()
			_emit_hud_widget_signals("duel_score")
		return get_hud_widget_cfg("duel_self")
	if not is_valid_hud_widget_id(widget_id):
		return {"scale": 1.0, "alpha": 1.0, "offset": Vector2.ZERO}
	var cur: Dictionary = hud_layout[widget_id]
	var sc: float = clampf(float(cfg_in.get("scale", cur.get("scale", 1.0))), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
	var al: float = clampf(float(cfg_in.get("alpha", cur.get("alpha", _get_hud_widget_default_alpha(widget_id)))), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
	var raw_off: Variant = cfg_in.get("offset", cur.get("offset", Vector2.ZERO))
	var off: Vector2 = raw_off if raw_off is Vector2 else Vector2.ZERO
	off = clamp_hud_widget_offset(widget_id, off, sc, HUD_VIRTUAL_SIZE)
	hud_layout[widget_id] = {
		"scale": sc,
		"alpha": al,
		"offset": off,
	}
	_sync_legacy_from_hud_layout()
	if emit_and_save:
		save_settings()
		_emit_hud_widget_signals(widget_id)
	return get_hud_widget_cfg(widget_id)


func reset_hud_widget(widget_id: String, emit_and_save: bool = true) -> void:
	if widget_id == "duel_score":
		for dwid in DUEL_WIDGET_IDS:
			reset_hud_widget(dwid, false)
		if emit_and_save:
			save_settings()
			_emit_hud_widget_signals("duel_score")
		return
	if not is_valid_hud_widget_id(widget_id):
		return
	if widget_id == "minimap":
		minimap_corner = 1
		minimap_offset_x = 0.0
		minimap_offset_y = 0.0
	set_hud_widget_cfg(widget_id, {"scale": 1.0, "alpha": _get_hud_widget_default_alpha(widget_id), "offset": Vector2.ZERO}, emit_and_save)


func reset_all_hud_widgets(emit_and_save: bool = true) -> void:
	_ensure_hud_layout_defaults()
	hud_alpha_master = 1.0
	minimap_corner = 1
	minimap_offset_x = 0.0
	minimap_offset_y = 0.0
	for wid in get_all_hud_widget_ids():
		hud_layout[wid] = {
			"scale": 1.0,
			"alpha": _get_hud_widget_default_alpha(wid),
			"offset": Vector2.ZERO,
		}
	_sync_legacy_from_hud_layout()
	if emit_and_save:
		save_settings()
		_emit_hud_widget_signals("")


func _sync_deadzone_to_rate_profile() -> void:
	deadzone = clampf(float(deadzone), 0.0, 0.25)
	if rate_profile != null:
		rate_profile.stick_deadband = deadzone


func set_language(raw_locale: String, save: bool = true) -> void:
	var norm: String = I18nScript.normalize_locale(raw_locale)
	var changed: bool = (language != norm)
	language = norm
	I18nScript.apply_locale(language)
	if save:
		save_settings()
	if changed:
		language_changed.emit(language)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	I18nScript.load_translations()
	load_presets()
	load_settings()
	I18nScript.apply_locale(language)
	if FileAccess.file_exists(LIMITS_PROBE_LOCK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LIMITS_PROBE_LOCK))
		reset_limits_to_default()
		limits_auto_reset_notice = true
	apply_display_settings()
	apply_input_map()
	if get_tree() and get_tree().root:
		get_tree().root.tree_exiting.connect(save)

func has_custom_limits() -> bool:
	return limit_maps_count != DEFAULT_LIMIT_MAPS_COUNT \
		or limit_map_mb != DEFAULT_LIMIT_MAP_MB \
		or limit_map_objects != DEFAULT_LIMIT_MAP_OBJECTS \
		or limit_demos_count != DEFAULT_LIMIT_DEMOS_COUNT \
		or limit_demo_mb != DEFAULT_LIMIT_DEMO_MB

func reset_limits_to_default() -> void:
	limit_maps_count = DEFAULT_LIMIT_MAPS_COUNT
	limit_map_mb = DEFAULT_LIMIT_MAP_MB
	limit_map_objects = DEFAULT_LIMIT_MAP_OBJECTS
	limit_demos_count = DEFAULT_LIMIT_DEMOS_COUNT
	limit_demo_mb = DEFAULT_LIMIT_DEMO_MB
	save_settings()

## Полный сброс всех настроек и удаление файла конфигурации (user://settings.cfg)
func reset_all_settings() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	end_limits_probe()

	var fresh: Node = get_script().new()
	for prop in fresh.get_property_list():
		var usage: int = int(prop.get("usage", 0))
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		var prop_name: String = str(prop.get("name", ""))
		if prop_name.is_empty() or prop_name == "save_path" or prop_name == "presets":
			continue
		var val: Variant = fresh.get(prop_name)
		if prop_name == "rate_profile":
			rate_profile = RateProfile.new()
		elif val is Dictionary or val is Array:
			set(prop_name, val.duplicate(true))
		else:
			set(prop_name, val)
	fresh.free()
	_sync_deadzone_to_rate_profile()

	load_presets()
	load_settings()
	apply_display_settings()
	apply_input_map()

	calibration_changed.emit()
	profile_changed.emit()
	display_settings_changed.emit()
	fov_changed.emit(fov_angle)
	camera_angle_changed.emit(camera_angle)
	lens_settings_changed.emit()
	gameplay_options_changed.emit()
	zone_settings_changed.emit()
	bindings_changed.emit()
	chat_settings_changed.emit()
	killfeed_settings_changed.emit()
	hud_hp_settings_changed.emit()
	hud_visual_settings_changed.emit()
	replay_transparency_changed.emit()
	crosshair_changed.emit()
	kbm_settings_changed.emit()
	propeller_sound_changed.emit(propeller_sound_index)
	flight_sound_profile_changed.emit(flight_sound_profile)
	log_settings_changed.emit()
	world_map_privacy_changed.emit(hide_on_world_map)
	world_map_appearance_changed.emit()
	language_changed.emit(language)

func begin_limits_probe() -> void:
	if has_custom_limits():
		var f := FileAccess.open(LIMITS_PROBE_LOCK, FileAccess.WRITE)
		if f:
			f.store_string("active")
			f.close()

func end_limits_probe() -> void:
	if FileAccess.file_exists(LIMITS_PROBE_LOCK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LIMITS_PROBE_LOCK))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_on_wm_close_request()

func _on_wm_close_request() -> void:
	save_settings()
	if has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		if nm.has_method("disconnect_from_game"):
			nm.disconnect_from_game()
	if get_tree():
		get_tree().quit()

func save() -> void:
	save_settings()

func load_presets() -> void:
	var gl := get_node_or_null("/root/GameLog")
	if FileAccess.file_exists(PRESETS_PATH):
		var file = FileAccess.open(PRESETS_PATH, FileAccess.READ)
		if file:
			var json_str = file.get_as_text()
			var parsed = JSON.parse_string(json_str)
			if parsed is Dictionary:
				presets = parsed
				if gl and gl.is_active(&"INPUT", 1):
					gl.info(&"INPUT", "rate_presets_loaded", {"count": presets.size()})
				return
	if gl:
		gl.warn(&"INPUT", "rate_presets_fallback", {"path": PRESETS_PATH})
	# Fallback presets (Authentic Betaflight)
	presets = {
		"Betaflight (Default)": {
			"roll": { "rc_rate": 1.00, "super_rate": 0.70, "expo": 0.00 },
			"pitch": { "rc_rate": 1.00, "super_rate": 0.70, "expo": 0.00 },
			"yaw": { "rc_rate": 1.00, "super_rate": 0.70, "expo": 0.00 }
		},
		"Liftoff Freestyle": {
			"roll": { "rc_rate": 1.00, "super_rate": 0.70, "expo": 0.15 },
			"pitch": { "rc_rate": 1.00, "super_rate": 0.70, "expo": 0.15 },
			"yaw": { "rc_rate": 1.00, "super_rate": 0.65, "expo": 0.15 }
		},
		"Race (Fast)": {
			"roll": { "rc_rate": 1.20, "super_rate": 0.75, "expo": 0.20 },
			"pitch": { "rc_rate": 1.20, "super_rate": 0.75, "expo": 0.20 },
			"yaw": { "rc_rate": 1.20, "super_rate": 0.70, "expo": 0.20 }
		},
		"Smooth / Cinematic": {
			"roll": { "rc_rate": 0.80, "super_rate": 0.55, "expo": 0.20 },
			"pitch": { "rc_rate": 0.80, "super_rate": 0.55, "expo": 0.20 },
			"yaw": { "rc_rate": 0.80, "super_rate": 0.50, "expo": 0.20 }
		}
	}

static func should_block_headless_test_settings_write(target_path: String, display_name: String, cmdline_args: PackedStringArray, isolated_env: String) -> bool:
	if target_path != SAVE_PATH:
		return false
	if display_name != "headless":
		return false
	if isolated_env == "1":
		return false
	for arg in cmdline_args:
		var norm: String = str(arg).replace("\\", "/").to_lower()
		if norm.contains("tests/") or norm.ends_with("obi_check.gd"):
			return true
	return false


func save_settings(custom_path: String = "") -> void:
	var path = custom_path if custom_path != "" else save_path
	if should_block_headless_test_settings_write(path, DisplayServer.get_name(), OS.get_cmdline_args(), OS.get_environment("OBI_ISOLATED_USERDATA")):
		push_warning("[SettingsService] Блокировка записи в '%s' из неизолированного headless-теста (используй tools/obi.py или custom_path)." % path)
		return
	if _future_schema_path != "" and path == _future_schema_path:
		var msg := "[SettingsService] Пропуск перезаписи '%s': файл имеет более новую версию схемы (%d > %d)." % [path, loaded_schema_version, SETTINGS_SCHEMA_VERSION]
		push_warning(msg)
		var gl := get_node_or_null("/root/GameLog")
		if gl and gl.has_method("warn"):
			gl.warn(&"SYS", "settings_save_skipped_newer_schema", {"path": path, "file_version": loaded_schema_version, "supported_version": SETTINGS_SCHEMA_VERSION})
		return

	_sync_deadzone_to_rate_profile()

	var cfg := ConfigFile.new()
	cfg.set_value("meta", "schema_version", SETTINGS_SCHEMA_VERSION)
	cfg.set_value("ui", "language", language)
	cfg.set_value("game", "player_name", player_name)
	cfg.set_value("display", "camera_fov", fov_angle)
	cfg.set_value("display", "camera_tilt", camera_angle)
	cfg.set_value("display", "fullscreen", window_mode == 1)
	cfg.set_value("display", "lens_mode", lens_mode)
	cfg.set_value("display", "lens_strength", lens_strength)

	cfg.set_value("calibration", "axis_throttle", axis_throttle)
	cfg.set_value("calibration", "inv_throttle", inv_throttle)
	cfg.set_value("calibration", "throttle_half_range", throttle_half_range)
	cfg.set_value("calibration", "axis_yaw", axis_yaw)
	cfg.set_value("calibration", "inv_yaw", inv_yaw)
	cfg.set_value("calibration", "axis_pitch", axis_pitch)
	cfg.set_value("calibration", "inv_pitch", inv_pitch)
	cfg.set_value("calibration", "axis_roll", axis_roll)
	cfg.set_value("calibration", "inv_roll", inv_roll)
	cfg.set_value("calibration", "fov_angle", fov_angle)
	cfg.set_value("calibration", "camera_angle", camera_angle)
	cfg.set_value("calibration", "deadzone", deadzone)
	cfg.set_value("calibration", "device_guid", device_guid)
	cfg.set_value("calibration", "stick_mode", stick_mode)
	cfg.set_value("calibration", "active_device_tab", active_device_tab)
	cfg.set_value("calibration", "calibrated", calibrated)
	cfg.set_value("calibration", "calibrated_guid", calibrated_guid)
	cfg.set_value("calibration", "gamepad_direct_mode", gamepad_direct_mode)

	cfg.set_value("calibration_range", "thr_min", range_thr_min)
	cfg.set_value("calibration_range", "thr_center", range_thr_center)
	cfg.set_value("calibration_range", "thr_max", range_thr_max)
	cfg.set_value("calibration_range", "yaw_min", range_yaw_min)
	cfg.set_value("calibration_range", "yaw_center", range_yaw_center)
	cfg.set_value("calibration_range", "yaw_max", range_yaw_max)
	cfg.set_value("calibration_range", "pit_min", range_pit_min)
	cfg.set_value("calibration_range", "pit_center", range_pit_center)
	cfg.set_value("calibration_range", "pit_max", range_pit_max)
	cfg.set_value("calibration_range", "rol_min", range_rol_min)
	cfg.set_value("calibration_range", "rol_center", range_rol_center)
	cfg.set_value("calibration_range", "rol_max", range_rol_max)

	cfg.set_value("throttle", "start", throttle_start)
	cfg.set_value("throttle", "end", throttle_end)
	cfg.set_value("throttle", "mid", throttle_mid)
	cfg.set_value("throttle", "expo", throttle_expo)
	cfg.set_value("throttle", "idle", throttle_idle)

	cfg.set_value("kbm", "enabled_mode", kbm_enabled_mode)
	cfg.set_value("kbm", "mouse_method", kbm_mouse_method)
	cfg.set_value("kbm", "axis_scheme", kbm_axis_scheme)
	cfg.set_value("kbm", "mouse_sens", kbm_mouse_sens)
	cfg.set_value("kbm", "mouse_sens_x", kbm_mouse_sens_x)
	cfg.set_value("kbm", "mouse_sens_y", kbm_mouse_sens_y)
	cfg.set_value("kbm", "sens_roll", kbm_sens_roll)
	cfg.set_value("kbm", "sens_pitch", kbm_sens_pitch)
	cfg.set_value("kbm", "sens_yaw", kbm_sens_yaw)
	cfg.set_value("kbm", "sens_throttle", kbm_sens_throttle)
	cfg.set_value("kbm", "auto_center", kbm_auto_center)
	cfg.set_value("kbm", "throttle_mode", kbm_throttle_mode)
	cfg.set_value("kbm", "invert_pitch", kbm_invert_pitch)
	cfg.set_value("kbm", "invert_roll", kbm_invert_roll)
	cfg.set_value("kbm", "invert_yaw", kbm_invert_yaw)
	cfg.set_value("kbm", "invert_throttle", kbm_invert_throttle)
	cfg.set_value("kbm", "preset", kbm_preset)
	cfg.set_value("kbm", "square_size_cm", kbm_square_size_cm)
	cfg.set_value("kbm", "mouse_dpi", kbm_mouse_dpi)
	cfg.set_value("kbm", "square_calibrated_px", kbm_square_calibrated_px)
	cfg.set_value("kbm", "mouse_deadzone", kbm_mouse_deadzone)
	cfg.set_value("kbm", "show_square_hud", kbm_show_square_hud)
	cfg.set_value("kbm", "yaw_strong", kbm_yaw_strong)
	cfg.set_value("kbm", "yaw_weak", kbm_yaw_weak)
	cfg.set_value("kbm", "yaw_ramp_speed", kbm_yaw_ramp_speed)
	cfg.set_value("kbm", "wheel_steps_full", kbm_wheel_steps_full)
	cfg.set_value("kbm", "throttle_smooth_ms", kbm_throttle_smooth_ms)
	cfg.set_value("kbm", "flight_bindings", kbm_flight_bindings)

	cfg.set_value("rates", "profile", rate_profile.to_dict())
	cfg.set_value("rates", "link_roll_pitch", link_roll_pitch)
	cfg.set_value("rates", "gyro_response_mode", gyro_response_mode)
	cfg.set_value("rates", "simple_mode", rates_simple_mode)
	cfg.set_value("rates", "simple_rotation_speed", simple_rotation_speed)
	cfg.set_value("rates", "simple_center_softness", simple_center_softness)
	cfg.set_value("rates", "simple_throttle_feel", simple_throttle_feel)

	vsync_enabled = (vsync_mode != VSYNC_OFF)
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "resolution_index", resolution_index)
	cfg.set_value("video", "vsync_mode", vsync_mode)
	cfg.set_value("video", "vsync_enabled", vsync_enabled)
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("video", "fps_limit_migrated", _fps_limit_default_migrated)
	cfg.set_value("video", "low_latency_mode", low_latency_mode)
	cfg.set_value("video", "graphics_quality_preset", graphics_quality_preset)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "anti_aliasing", anti_aliasing)
	cfg.set_value("video", "shadows_enabled", shadows_enabled)
	cfg.set_value("video", "glow_enabled", glow_enabled)
	cfg.set_value("video", "fast_sky_enabled", fast_sky_enabled)

	cfg.set_value("solo", "selected_mode", selected_mode)
	cfg.set_value("solo", "infinite_mode", solo_infinite_mode)
	cfg.set_value("solo", "duration_min", solo_duration_min)
	cfg.set_value("solo", "infinite_swap_interval", solo_infinite_swap_interval)
	cfg.set_value("solo", "exploding_ball", solo_exploding_ball)
	cfg.set_value("solo", "steal_ball", not solo_knockout_ball)
	cfg.set_value("solo", "goal_scoring_mode", solo_goal_scoring_mode)
	cfg.set_value("solo", "anti_bus_mode", solo_anti_bus_mode)
	cfg.set_value("solo", "touch_radius", solo_touch_radius)
	cfg.set_value("duel", "touch_radius", duel_touch_radius)
	cfg.set_value("duel", "slowdown_max_pct", duel_slowdown_max_pct)
	cfg.set_value("duel", "slowdown_ramp_sec", duel_slowdown_ramp_sec)
	cfg.set_value("duel", "respawn_delay_sec", duel_respawn_delay_sec)
	cfg.set_value("freeze", "team_size", freeze_team_size)
	cfg.set_value("freeze", "bot_difficulty", freeze_bot_difficulty)
	cfg.set_value("freeze", "rounds", freeze_rounds)
	cfg.set_value("freeze", "round_time_sec", freeze_round_time_sec)
	cfg.set_value("freeze", "unfreeze_sec", freeze_unfreeze_sec)
	cfg.set_value("freeze", "touch_radius", freeze_touch_radius)
	cfg.set_value("freeze", "start_role", freeze_start_role)
	cfg.set_value("freeze", "respawn_enabled", freeze_respawn_enabled)
	cfg.set_value("freeze", "respawn_sec", freeze_respawn_sec)
	cfg.set_value("freeze", "show_rescue_rings", freeze_show_rescue_rings)
	cfg.set_value("chat", "enabled", chat_enabled)
	cfg.set_value("chat", "scale", chat_scale)
	cfg.set_value("chat", "lobby_sound_enabled", lobby_chat_sound_enabled)
	cfg.set_value("chat", "match_sound_enabled", match_chat_sound_enabled)
	cfg.set_value("ui", "killfeed_scale", killfeed_scale)
	cfg.set_value("ui", "hud_hp_scale", hud_hp_scale)
	cfg.set_value("ui", "replay_obstacle_transparency", replay_obstacle_transparency)
	cfg.set_value("hud", "show_gate_markers", show_gate_markers)
	cfg.set_value("hud", "show_ball_dir_arrow", show_ball_dir_arrow)
	cfg.set_value("hud", "hud_frame_enabled", hud_frame_enabled)
	cfg.set_value("hud", "stick_trail_enabled", stick_trail_enabled)
	cfg.set_value("hud", "stick_trail_length_sec", stick_trail_length_sec)
	cfg.set_value("hud", "marker_adaptive_alpha", marker_adaptive_alpha)
	cfg.set_value("hud", "marker_static_alpha", marker_static_alpha)
	cfg.set_value("hud", "alpha_master", hud_alpha_master)
	cfg.set_value("hud", "alpha_hp", hud_alpha_hp)
	cfg.set_value("hud", "alpha_sticks", hud_alpha_sticks)
	cfg.set_value("hud", "alpha_speed", hud_alpha_speed)
	cfg.set_value("hud", "alpha_football_score", hud_alpha_football_score)
	cfg.set_value("hud", "alpha_duel_score", hud_alpha_duel_score)
	_ensure_hud_layout_defaults()
	for wid in get_all_hud_widget_ids():
		var wcfg: Dictionary = hud_layout[wid]
		cfg.set_value("hud_layout", "%s_scale" % wid, float(wcfg.get("scale", 1.0)))
		cfg.set_value("hud_layout", "%s_alpha" % wid, float(wcfg.get("alpha", _get_hud_widget_default_alpha(wid))))
		cfg.set_value("hud_layout", "%s_offset" % wid, wcfg.get("offset", Vector2.ZERO))
	cfg.set_value("crosshair", "mark_size", mark_size)
	cfg.set_value("crosshair", "mark_radius", mark_radius)
	cfg.set_value("crosshair", "mark_size_free_ball", mark_size_free_ball)
	cfg.set_value("crosshair", "mark_size_enemy_ball", mark_size_enemy_ball)
	cfg.set_value("crosshair", "mark_size_team_ball", mark_size_team_ball)
	cfg.set_value("crosshair", "mark_size_ask_pass", mark_size_ask_pass)
	cfg.set_value("crosshair", "len", xh_len)
	cfg.set_value("crosshair", "gap", xh_gap)
	cfg.set_value("crosshair", "thick", xh_thick)
	cfg.set_value("crosshair", "dot", xh_dot)
	cfg.set_value("crosshair", "outline", xh_outline)
	cfg.set_value("crosshair", "alpha", xh_alpha)
	cfg.set_value("crosshair", "t_style", xh_t)
	cfg.set_value("crosshair", "color", xh_color)
	cfg.set_value("crosshair", "duel_ring_enabled", duel_ring_enabled)
	cfg.set_value("crosshair", "duel_ring_diameter", duel_ring_diameter)
	cfg.set_value("crosshair", "duel_ring_thick", duel_ring_thick)
	cfg.set_value("crosshair", "duel_ring_outline_enabled", duel_ring_outline_enabled)
	cfg.set_value("crosshair", "duel_ring_outline_thick", duel_ring_outline_thick)
	cfg.set_value("crosshair", "custom_marker_free_ball", custom_marker_free_ball)
	cfg.set_value("crosshair", "custom_marker_team_ball", custom_marker_team_ball)
	cfg.set_value("crosshair", "custom_marker_enemy_ball", custom_marker_enemy_ball)
	cfg.set_value("crosshair", "custom_crosshair_path", custom_crosshair_path)
	cfg.set_value("crosshair", "custom_crosshair_size", custom_crosshair_size)

	cfg.set_value("audio", "audio_calibrated_v3", true)
	cfg.set_value("audio", "audio_calibrated_v4", true)
	cfg.set_value("audio", "volume_master", volume_master)
	cfg.set_value("audio", "volume_sfx", volume_sfx)
	cfg.set_value("audio", "volume_music", volume_music)
	cfg.set_value("audio", "volume_motors", volume_motors)
	cfg.set_value("audio", "volume_ui", volume_ui)
	cfg.set_value("audio", "volume_drone_local", volume_drone_local)
	cfg.set_value("audio", "volume_drone_ally", volume_drone_ally)
	cfg.set_value("audio", "volume_drone_enemy", volume_drone_enemy)
	cfg.set_value("audio", "propeller_sound_index", propeller_sound_index)
	cfg.set_value("audio", "sfx_volumes", sfx_volumes)
	cfg.set_value("audio", "flight_sound_profile", flight_sound_profile)
	cfg.set_value("audio", "flight_sound_templates", flight_sound_templates)
	cfg.set_value("audio", "sound_limiter_enabled", sound_limiter_enabled)

	cfg.set_value("controls", "throw_bindings", throw_bindings)
	cfg.set_value("controls", "ask_pass_binding", ask_pass_binding)
	cfg.set_value("controls", "ask_pass_hold_sec", ask_pass_hold_sec)
	cfg.set_value("bindings", "pass_bindings", pass_bindings)

	cfg.set_value("demos", "enabled", demos_enabled)
	cfg.set_value("demos", "rec_football_solo", demo_rec_football_solo)
	cfg.set_value("demos", "rec_football_net", demo_rec_football_net)
	cfg.set_value("demos", "rec_duel_solo", demo_rec_duel_solo)
	cfg.set_value("demos", "rec_duel_net", demo_rec_duel_net)
	cfg.set_value("demos", "rec_freeze_solo", demo_rec_freeze_solo)
	cfg.set_value("demos", "rec_freeze_net", demo_rec_freeze_net)
	cfg.set_value("demos", "rec_workshop_flight", demo_rec_workshop_flight)
	cfg.set_value("demos", "rec_editor_test", demo_rec_editor_test)
	cfg.set_value("demos", "dir", demos_dir)
	cfg.set_value("network", "hide_on_world_map", hide_on_world_map)
	cfg.set_value("world_map", "outline_brightness", world_map_outline_brightness)
	cfg.set_value("world_map", "land_brightness", world_map_land_brightness)
	cfg.set_value("world_map", "show_borders", world_map_show_borders)

	cfg.set_value("limits", "maps_count", limit_maps_count)
	cfg.set_value("limits", "map_mb", limit_map_mb)
	cfg.set_value("limits", "map_objects", limit_map_objects)
	cfg.set_value("limits", "demos_count", limit_demos_count)
	cfg.set_value("limits", "demo_mb", limit_demo_mb)

	cfg.set_value("logging", "mode", log_mode)
	cfg.set_value("logging", "categories", log_categories)

	cfg.set_value("avatar", "ally_display_mode", avatar_ally_display_mode)
	cfg.set_value("avatar", "show_enemy", avatar_show_enemy)
	cfg.set_value("avatar", "overhead_scale", avatar_overhead_scale)
	cfg.set_value("avatar", "ball_carrier_icon_scale", ball_carrier_icon_scale)

	cfg.set_value("gameplay", "spawn_pitch_deg", spawn_pitch_deg)
	cfg.set_value("gameplay", "show_drone_collision", show_drone_collision)
	cfg.set_value("gameplay", "show_drone_hitbox", show_drone_hitbox)
	cfg.set_value("gameplay", "drone_hitbox_color", drone_hitbox_color)

	cfg.set_value("minimap", "shape", minimap_shape)
	cfg.set_value("minimap", "world_range", minimap_world_range)
	cfg.set_value("minimap", "size_px", minimap_size_px)
	cfg.set_value("minimap", "corner", minimap_corner)
	cfg.set_value("minimap", "offset_x", minimap_offset_x)
	cfg.set_value("minimap", "offset_y", minimap_offset_y)
	cfg.set_value("minimap", "alpha", minimap_alpha)
	cfg.set_value("minimap", "rotation_mode", minimap_rotation_mode)

	cfg.set_value("zone", "color", zone_color)
	cfg.set_value("zone", "alpha", zone_alpha)
	cfg.set_value("zone", "vis_distance", zone_vis_distance)
	cfg.set_value("zone", "always_visible", zone_always_visible)

	var base_dir = path.get_base_dir()
	if base_dir != "" and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(base_dir)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base_dir))

	var err = cfg.save(path)
	if err != OK:
		push_error("Failed to save settings: %d" % err)
	elif path == save_path:
		loaded_schema_version = SETTINGS_SCHEMA_VERSION


# ==============================================================================
# Политика версий настроек и миграция (user://settings.cfg)
# ==============================================================================
# Правило миграции настроек:
# 1. Существующие ключи settings.cfg не переименовываются и не удаляются без шага миграции.
# 2. При изменении структуры/ключей увеличиваем SETTINGS_SCHEMA_VERSION на 1 и добавляем
#    последовательный шаг _migrate_vN_to_vN1(cfg) в _migrate_settings_cfg().
# 3. При миграции старые ключи остаются читаемыми, чтобы игроки не теряли настройки.
# 4. Если файл на диске новее поддерживаемой версии (from_version > SETTINGS_SCHEMA_VERSION),
#    известные ключи загружаются безопасно с предупреждением в лог, а файл на диске не перезаписывается.

func _read_schema_version(cfg: ConfigFile) -> int:
	if not cfg.has_section_key("meta", "schema_version"):
		return 0
	var raw: Variant = cfg.get_value("meta", "schema_version", 0)
	var ver: int = -1
	var valid: bool = false
	if raw is int:
		ver = raw
		valid = true
	elif raw is float:
		ver = int(raw)
		valid = true
	elif raw is String:
		var s: String = raw.strip_edges()
		if s.is_valid_int():
			ver = s.to_int()
			valid = true
	if not valid or ver < 0:
		push_warning("[SettingsService] Некорректный meta/schema_version (%s), используем версию 0." % [str(raw)])
		return 0
	return ver


func _migrate_settings_cfg(cfg: ConfigFile, from_version: int) -> bool:
	if from_version > SETTINGS_SCHEMA_VERSION:
		push_warning("[SettingsService] Версия settings.cfg (%d) новее поддерживаемой (%d); загружаем известные ключи без перезаписи файла." % [from_version, SETTINGS_SCHEMA_VERSION])
		var gl_warn := get_node_or_null("/root/GameLog")
		if gl_warn and gl_warn.has_method("warn"):
			gl_warn.warn(&"SYS", "settings_schema_newer", {"file_version": from_version, "supported_version": SETTINGS_SCHEMA_VERSION})
		return false
	if from_version == SETTINGS_SCHEMA_VERSION:
		return false

	var ver: int = maxi(0, from_version)
	var migrated: bool = false
	if ver < 1:
		_migrate_v0_to_v1(cfg)
		ver = 1
		migrated = true
	if ver < 2:
		_migrate_v1_to_v2(cfg)
		ver = 2
		migrated = true
	if ver < 3:
		_migrate_v2_to_v3(cfg)
		ver = 3
		migrated = true

	if migrated:
		cfg.set_value("meta", "schema_version", SETTINGS_SCHEMA_VERSION)
		var gl_info := get_node_or_null("/root/GameLog")
		if gl_info and gl_info.has_method("info"):
			gl_info.info(&"SYS", "settings_schema_migrated", {"from_version": from_version, "to_version": SETTINGS_SCHEMA_VERSION})
	return migrated


func _migrate_v0_to_v1(cfg: ConfigFile) -> void:
	# Совместимость v0 -> v1: старые ключи не удаляются и остаются читаемыми.
	if cfg.has_section_key("calibration", "fov_angle") and not cfg.has_section_key("display", "camera_fov"):
		cfg.set_value("display", "camera_fov", cfg.get_value("calibration", "fov_angle"))
	if cfg.has_section_key("calibration", "camera_angle") and not cfg.has_section_key("display", "camera_tilt"):
		cfg.set_value("display", "camera_tilt", cfg.get_value("calibration", "camera_angle"))
	if cfg.has_section_key("video", "vsync_enabled") and not cfg.has_section_key("video", "vsync_mode"):
		var old_vsync: bool = bool(cfg.get_value("video", "vsync_enabled", false))
		cfg.set_value("video", "vsync_mode", VSYNC_ON if old_vsync else VSYNC_OFF)


func _migrate_v1_to_v2(cfg: ConfigFile) -> void:
	# Совместимость v1 -> v2: старые ключи сохраняются, новый диапазон FOV и ключи v2 заполняются безопасно.
	if cfg.has_section_key("display", "camera_fov"):
		var raw_fov: float = float(cfg.get_value("display", "camera_fov", FOV_DEFAULT))
		var clamped_fov: float = clampf(raw_fov, FOV_MIN, FOV_MAX)
		if not is_equal_approx(raw_fov, clamped_fov):
			cfg.set_value("display", "camera_fov", clamped_fov)
	if not cfg.has_section_key("display", "lens_mode"):
		cfg.set_value("display", "lens_mode", LENS_OFF)
	if not cfg.has_section_key("display", "lens_strength"):
		cfg.set_value("display", "lens_strength", LENS_STRENGTH_DEFAULT)
	if not cfg.has_section_key("demos", "rec_football_solo"):
		cfg.set_value("demos", "rec_football_solo", true)
	if not cfg.has_section_key("demos", "rec_football_net"):
		cfg.set_value("demos", "rec_football_net", true)
	if not cfg.has_section_key("demos", "rec_duel_solo"):
		cfg.set_value("demos", "rec_duel_solo", true)
	if not cfg.has_section_key("demos", "rec_duel_net"):
		cfg.set_value("demos", "rec_duel_net", true)
	if not cfg.has_section_key("demos", "rec_workshop_flight"):
		cfg.set_value("demos", "rec_workshop_flight", false)
	if not cfg.has_section_key("demos", "rec_editor_test"):
		cfg.set_value("demos", "rec_editor_test", false)
	if not cfg.has_section_key("rates", "simple_mode"):
		cfg.set_value("rates", "simple_mode", false)
	var legacy_scales := {
		"hp": clampf(float(cfg.get_value("ui", "hud_hp_scale", 1.0)), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX),
		"killfeed": clampf(float(cfg.get_value("ui", "killfeed_scale", 1.0)), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX),
		"chat": clampf(float(cfg.get_value("chat", "scale", 1.0)), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX),
	}
	var legacy_duel_alpha: float = clampf(float(cfg.get_value("hud", "alpha_duel_score", 1.0)), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
	var legacy_alphas := {
		"hp": clampf(float(cfg.get_value("hud", "alpha_hp", 1.0)), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX),
		"sticks": clampf(float(cfg.get_value("hud", "alpha_sticks", 1.0)), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX),
		"speed": clampf(float(cfg.get_value("hud", "alpha_speed", 1.0)), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX),
		"football_score": clampf(float(cfg.get_value("hud", "alpha_football_score", 1.0)), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX),
	}
	for dwid in DUEL_WIDGET_IDS:
		legacy_alphas[dwid] = legacy_duel_alpha
	for wid in HUD_WIDGET_IDS:
		if not cfg.has_section_key("hud_layout", "%s_scale" % wid):
			cfg.set_value("hud_layout", "%s_scale" % wid, float(legacy_scales.get(wid, 1.0)))
		if not cfg.has_section_key("hud_layout", "%s_alpha" % wid):
			cfg.set_value("hud_layout", "%s_alpha" % wid, float(legacy_alphas.get(wid, 1.0)))
		if not cfg.has_section_key("hud_layout", "%s_offset" % wid):
			cfg.set_value("hud_layout", "%s_offset" % wid, Vector2.ZERO)


func _migrate_v2_to_v3(cfg: ConfigFile) -> void:
	# Совместимость v2 -> v3: старые ключи сохраняются, добавляются раскладка стиков, Range, KBM-квадрат и настраиваемый пас.
	var old_guid: String = str(cfg.get_value("calibration", "device_guid", "")).strip_edges()
	if not cfg.has_section_key("calibration", "stick_mode"):
		cfg.set_value("calibration", "stick_mode", 2)
	if not cfg.has_section_key("calibration", "active_device_tab"):
		cfg.set_value("calibration", "active_device_tab", DEVICE_TAB_FPV)
	if not cfg.has_section_key("calibration", "calibrated"):
		cfg.set_value("calibration", "calibrated", not old_guid.is_empty())
	if not cfg.has_section_key("calibration", "calibrated_guid"):
		cfg.set_value("calibration", "calibrated_guid", old_guid)
	if not cfg.has_section_key("calibration", "gamepad_direct_mode"):
		cfg.set_value("calibration", "gamepad_direct_mode", true)

	for ch: String in ["thr", "yaw", "pit", "rol"]:
		if not cfg.has_section_key("calibration_range", "%s_min" % ch):
			cfg.set_value("calibration_range", "%s_min" % ch, -1.0)
		if not cfg.has_section_key("calibration_range", "%s_center" % ch):
			cfg.set_value("calibration_range", "%s_center" % ch, 0.0)
		if not cfg.has_section_key("calibration_range", "%s_max" % ch):
			cfg.set_value("calibration_range", "%s_max" % ch, 1.0)

	if not cfg.has_section_key("kbm", "preset"):
		cfg.set_value("kbm", "preset", KBM_PRESET_SQUARE_ASDF)
	if not cfg.has_section_key("kbm", "square_size_cm"):
		cfg.set_value("kbm", "square_size_cm", 10.0)
	if not cfg.has_section_key("kbm", "mouse_dpi"):
		cfg.set_value("kbm", "mouse_dpi", 800)
	if not cfg.has_section_key("kbm", "square_calibrated_px"):
		cfg.set_value("kbm", "square_calibrated_px", 0.0)
	if not cfg.has_section_key("kbm", "mouse_deadzone"):
		cfg.set_value("kbm", "mouse_deadzone", 0.02)
	if not cfg.has_section_key("kbm", "show_square_hud"):
		cfg.set_value("kbm", "show_square_hud", true)
	if not cfg.has_section_key("kbm", "yaw_strong"):
		cfg.set_value("kbm", "yaw_strong", 1.0)
	if not cfg.has_section_key("kbm", "yaw_weak"):
		cfg.set_value("kbm", "yaw_weak", 0.35)
	if not cfg.has_section_key("kbm", "yaw_ramp_speed"):
		cfg.set_value("kbm", "yaw_ramp_speed", 20.0)
	if not cfg.has_section_key("kbm", "wheel_steps_full"):
		cfg.set_value("kbm", "wheel_steps_full", 10)
	if not cfg.has_section_key("kbm", "throttle_smooth_ms"):
		cfg.set_value("kbm", "throttle_smooth_ms", 35.0)
	if not cfg.has_section_key("kbm", "flight_bindings"):
		cfg.set_value("kbm", "flight_bindings", get_default_kbm_flight_bindings())

	if not cfg.has_section_key("bindings", "pass_bindings"):
		cfg.set_value("bindings", "pass_bindings", get_default_pass_bindings())


func load_settings(custom_path: String = "") -> void:
	_ensure_hud_layout_defaults()
	var path = custom_path if custom_path != "" else save_path
	loaded_schema_version = SETTINGS_SCHEMA_VERSION
	if _future_schema_path == path:
		_future_schema_path = ""
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		# Файла нет — остаемся на дефолтах
		language = DEFAULT_LANGUAGE
		I18nScript.apply_locale(language)
		throw_bindings = get_default_throw_bindings()
		pass_bindings = get_default_pass_bindings()
		kbm_flight_bindings = get_default_kbm_flight_bindings()
		apply_input_map()
		if link_roll_pitch:
			rate_profile.pitch = rate_profile.roll
		_sync_deadzone_to_rate_profile()
		profile_changed.emit(rate_profile)
		apply_audio_settings()
		apply_log_settings()
		if has_node("/root/NetworkManager"):
			get_node("/root/NetworkManager").my_player_name = player_name
		return

	var from_version: int = _read_schema_version(cfg)
	loaded_schema_version = from_version
	var is_future_version: bool = from_version > SETTINGS_SCHEMA_VERSION
	if is_future_version:
		_future_schema_path = path
	_migrate_settings_cfg(cfg, from_version)

	player_name = str(cfg.get_value("game", "player_name", player_name))
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").my_player_name = player_name

	axis_throttle = cfg.get_value("calibration", "axis_throttle", axis_throttle)
	inv_throttle = cfg.get_value("calibration", "inv_throttle", inv_throttle)
	throttle_half_range = bool(cfg.get_value("calibration", "throttle_half_range", throttle_half_range))
	axis_yaw = cfg.get_value("calibration", "axis_yaw", axis_yaw)
	inv_yaw = cfg.get_value("calibration", "inv_yaw", inv_yaw)
	axis_pitch = cfg.get_value("calibration", "axis_pitch", axis_pitch)
	inv_pitch = cfg.get_value("calibration", "inv_pitch", inv_pitch)
	axis_roll = cfg.get_value("calibration", "axis_roll", axis_roll)
	inv_roll = cfg.get_value("calibration", "inv_roll", inv_roll)
	fov_angle = clampf(float(cfg.get_value("display", "camera_fov", cfg.get_value("calibration", "fov_angle", fov_angle))), FOV_MIN, FOV_MAX)
	lens_mode = clampi(int(cfg.get_value("display", "lens_mode", LENS_OFF)), LENS_OFF, LENS_FISHEYE_FX)
	lens_strength = clampf(float(cfg.get_value("display", "lens_strength", LENS_STRENGTH_DEFAULT)), 0.0, 1.0)
	camera_angle = float(cfg.get_value("display", "camera_tilt", cfg.get_value("calibration", "camera_angle", camera_angle)))
	deadzone = clampf(float(cfg.get_value("calibration", "deadzone", deadzone)), 0.0, 0.25)
	device_guid = str(cfg.get_value("calibration", "device_guid", device_guid))
	stick_mode = clampi(int(cfg.get_value("calibration", "stick_mode", stick_mode)), 1, 4)
	active_device_tab = clampi(int(cfg.get_value("calibration", "active_device_tab", active_device_tab)), DEVICE_TAB_FPV, DEVICE_TAB_KBM)
	calibrated = bool(cfg.get_value("calibration", "calibrated", calibrated))
	calibrated_guid = str(cfg.get_value("calibration", "calibrated_guid", calibrated_guid))
	gamepad_direct_mode = bool(cfg.get_value("calibration", "gamepad_direct_mode", gamepad_direct_mode))

	range_thr_min = clampf(float(cfg.get_value("calibration_range", "thr_min", -1.0)), -1.0, 1.0)
	range_thr_center = clampf(float(cfg.get_value("calibration_range", "thr_center", 0.0)), -1.0, 1.0)
	range_thr_max = clampf(float(cfg.get_value("calibration_range", "thr_max", 1.0)), -1.0, 1.0)
	range_yaw_min = clampf(float(cfg.get_value("calibration_range", "yaw_min", -1.0)), -1.0, 1.0)
	range_yaw_center = clampf(float(cfg.get_value("calibration_range", "yaw_center", 0.0)), -1.0, 1.0)
	range_yaw_max = clampf(float(cfg.get_value("calibration_range", "yaw_max", 1.0)), -1.0, 1.0)
	range_pit_min = clampf(float(cfg.get_value("calibration_range", "pit_min", -1.0)), -1.0, 1.0)
	range_pit_center = clampf(float(cfg.get_value("calibration_range", "pit_center", 0.0)), -1.0, 1.0)
	range_pit_max = clampf(float(cfg.get_value("calibration_range", "pit_max", 1.0)), -1.0, 1.0)
	range_rol_min = clampf(float(cfg.get_value("calibration_range", "rol_min", -1.0)), -1.0, 1.0)
	range_rol_center = clampf(float(cfg.get_value("calibration_range", "rol_center", 0.0)), -1.0, 1.0)
	range_rol_max = clampf(float(cfg.get_value("calibration_range", "rol_max", 1.0)), -1.0, 1.0)

	throttle_start = int(cfg.get_value("throttle", "start", throttle_start))
	throttle_end = int(cfg.get_value("throttle", "end", throttle_end))
	throttle_mid = int(cfg.get_value("throttle", "mid", throttle_mid))
	throttle_expo = int(cfg.get_value("throttle", "expo", throttle_expo))
	throttle_idle = float(cfg.get_value("throttle", "idle", throttle_idle))

	kbm_enabled_mode = int(cfg.get_value("kbm", "enabled_mode", kbm_enabled_mode))
	kbm_mouse_method = int(cfg.get_value("kbm", "mouse_method", kbm_mouse_method))
	kbm_axis_scheme = int(cfg.get_value("kbm", "axis_scheme", kbm_axis_scheme))
	kbm_mouse_sens = clampf(float(cfg.get_value("kbm", "mouse_sens", kbm_mouse_sens)), 0.1, 5.0)
	kbm_mouse_sens_x = clampf(float(cfg.get_value("kbm", "mouse_sens_x", kbm_mouse_sens_x)), 0.1, 5.0)
	kbm_mouse_sens_y = clampf(float(cfg.get_value("kbm", "mouse_sens_y", kbm_mouse_sens_y)), 0.1, 5.0)
	kbm_sens_roll = clampf(float(cfg.get_value("kbm", "sens_roll", kbm_sens_roll)), 0.1, 5.0)
	kbm_sens_pitch = clampf(float(cfg.get_value("kbm", "sens_pitch", kbm_sens_pitch)), 0.1, 5.0)
	kbm_sens_yaw = clampf(float(cfg.get_value("kbm", "sens_yaw", kbm_sens_yaw)), 0.1, 5.0)
	kbm_sens_throttle = clampf(float(cfg.get_value("kbm", "sens_throttle", kbm_sens_throttle)), 0.1, 5.0)
	kbm_auto_center = clampf(float(cfg.get_value("kbm", "auto_center", kbm_auto_center)), 0.0, 20.0)
	kbm_throttle_mode = int(cfg.get_value("kbm", "throttle_mode", kbm_throttle_mode))
	kbm_invert_pitch = bool(cfg.get_value("kbm", "invert_pitch", kbm_invert_pitch))
	kbm_invert_roll = bool(cfg.get_value("kbm", "invert_roll", kbm_invert_roll))
	kbm_invert_yaw = bool(cfg.get_value("kbm", "invert_yaw", kbm_invert_yaw))
	kbm_invert_throttle = bool(cfg.get_value("kbm", "invert_throttle", kbm_invert_throttle))
	kbm_preset = clampi(int(cfg.get_value("kbm", "preset", kbm_preset)), KBM_PRESET_SQUARE_ASDF, KBM_PRESET_FPS_IMPULSE)
	kbm_square_size_cm = clampf(float(cfg.get_value("kbm", "square_size_cm", kbm_square_size_cm)), 2.0, 40.0)
	kbm_mouse_dpi = clampi(int(cfg.get_value("kbm", "mouse_dpi", kbm_mouse_dpi)), 100, 25600)
	var raw_cal_px: float = float(cfg.get_value("kbm", "square_calibrated_px", kbm_square_calibrated_px))
	kbm_square_calibrated_px = 0.0 if raw_cal_px <= 0.0 else clampf(raw_cal_px, 40.0, 10000.0)
	kbm_mouse_deadzone = clampf(float(cfg.get_value("kbm", "mouse_deadzone", kbm_mouse_deadzone)), 0.0, 0.25)
	kbm_show_square_hud = bool(cfg.get_value("kbm", "show_square_hud", kbm_show_square_hud))
	kbm_yaw_strong = clampf(float(cfg.get_value("kbm", "yaw_strong", kbm_yaw_strong)), 0.1, 1.0)
	kbm_yaw_weak = clampf(float(cfg.get_value("kbm", "yaw_weak", kbm_yaw_weak)), 0.05, 1.0)
	kbm_yaw_ramp_speed = clampf(float(cfg.get_value("kbm", "yaw_ramp_speed", kbm_yaw_ramp_speed)), 1.0, 100.0)
	kbm_wheel_steps_full = clampi(int(cfg.get_value("kbm", "wheel_steps_full", kbm_wheel_steps_full)), 2, 100)
	kbm_throttle_smooth_ms = clampf(float(cfg.get_value("kbm", "throttle_smooth_ms", kbm_throttle_smooth_ms)), 0.0, 500.0)
	var merged_kbm_bindings: Dictionary = get_default_kbm_flight_bindings()
	var saved_kbm_bindings: Variant = cfg.get_value("kbm", "flight_bindings", {})
	if saved_kbm_bindings is Dictionary:
		for bk in merged_kbm_bindings.keys():
			if saved_kbm_bindings.has(bk):
				var kcode: int = int(saved_kbm_bindings[bk])
				if kcode > 0:
					merged_kbm_bindings[bk] = kcode
	kbm_flight_bindings = merged_kbm_bindings

	link_roll_pitch = cfg.get_value("rates", "link_roll_pitch", true)
	gyro_response_mode = clampi(int(cfg.get_value("rates", "gyro_response_mode", gyro_response_mode)), GYRO_RESPONSE_STANDARD, GYRO_RESPONSE_DIRECT)
	var default_simple: bool = not cfg.has_section_key("rates", "profile")
	rates_simple_mode = bool(cfg.get_value("rates", "simple_mode", default_simple))
	simple_rotation_speed = clampf(float(cfg.get_value("rates", "simple_rotation_speed", 0.35)), 0.0, 1.0)
	simple_center_softness = clampf(float(cfg.get_value("rates", "simple_center_softness", 0.50)), 0.0, 1.0)
	simple_throttle_feel = clampf(float(cfg.get_value("rates", "simple_throttle_feel", 0.50)), 0.0, 1.0)
	var profile_dict: Variant = cfg.get_value("rates", "profile", {})
	if profile_dict is Dictionary and not profile_dict.is_empty():
		rate_profile = RateProfile.from_dict(profile_dict)
	_sync_deadzone_to_rate_profile()

	window_mode = clampi(int(cfg.get_value("video", "window_mode", window_mode)), WINDOW_MODE_WINDOWED, WINDOW_MODE_BORDERLESS)
	if window_mode != WINDOW_MODE_WINDOWED:
		_last_fullscreen_window_mode = window_mode
	resolution_index = clampi(int(cfg.get_value("video", "resolution_index", resolution_index)), 0, STANDARD_RESOLUTIONS.size() - 1)
	if cfg.has_section_key("video", "vsync_mode"):
		vsync_mode = clampi(int(cfg.get_value("video", "vsync_mode", VSYNC_OFF)), VSYNC_OFF, VSYNC_ON)
	elif cfg.has_section_key("video", "vsync_enabled"):
		var old_vsync: bool = bool(cfg.get_value("video", "vsync_enabled", false))
		vsync_mode = VSYNC_ON if old_vsync else VSYNC_OFF
	else:
		vsync_mode = VSYNC_OFF
	vsync_enabled = (vsync_mode != VSYNC_OFF)
	fps_limit = maxi(0, int(cfg.get_value("video", "fps_limit", fps_limit)))
	_fps_limit_default_migrated = true
	low_latency_mode = bool(cfg.get_value("video", "low_latency_mode", low_latency_mode))
	graphics_quality_preset = clampi(int(cfg.get_value("video", "graphics_quality_preset", graphics_quality_preset)), GFX_PRESET_LOW, GFX_PRESET_ULTRA)
	render_scale = clampf(float(cfg.get_value("video", "render_scale", render_scale)), 0.5, 1.0)
	anti_aliasing = clampi(int(cfg.get_value("video", "anti_aliasing", anti_aliasing)), 0, 2)
	shadows_enabled = bool(cfg.get_value("video", "shadows_enabled", shadows_enabled))
	glow_enabled = bool(cfg.get_value("video", "glow_enabled", shadows_enabled))
	var default_fast_sky: bool = (graphics_quality_preset == GFX_PRESET_POTATO or graphics_quality_preset == GFX_PRESET_ESPORTS or graphics_quality_preset == GFX_PRESET_LOW)
	fast_sky_enabled = bool(cfg.get_value("video", "fast_sky_enabled", default_fast_sky))

	selected_mode = cfg.get_value("solo", "selected_mode", selected_mode)
	solo_infinite_mode = bool(cfg.get_value("solo", "infinite_mode", solo_infinite_mode))
	solo_duration_min = clampi(int(cfg.get_value("solo", "duration_min", 5)), 1, 60)
	solo_infinite_swap_interval = float(cfg.get_value("solo", "infinite_swap_interval", 300.0))
	solo_exploding_ball = bool(cfg.get_value("solo", "exploding_ball", false))
	solo_knockout_ball = not bool(cfg.get_value("solo", "steal_ball", false))
	solo_goal_scoring_mode = _GameRules.clamp_goal_scoring_mode(int(cfg.get_value("solo", "goal_scoring_mode", 0)))
	solo_anti_bus_mode = _GameRules.clamp_anti_bus_mode(int(cfg.get_value("solo", "anti_bus_mode", 0)))
	solo_touch_radius = snappedf(clampf(float(cfg.get_value("solo", "touch_radius", 1.50)), 0.40, 3.00), 0.10)
	duel_touch_radius = snappedf(clampf(float(cfg.get_value("duel", "touch_radius", 1.50)), 0.40, 3.00), 0.10)
	duel_slowdown_max_pct = _GameRules.clamp_duel_slowdown_max_pct(int(cfg.get_value("duel", "slowdown_max_pct", _GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT)))
	duel_slowdown_ramp_sec = _GameRules.clamp_duel_slowdown_ramp_sec(int(cfg.get_value("duel", "slowdown_ramp_sec", _GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT)))
	duel_respawn_delay_sec = _GameRules.clamp_duel_respawn_delay(int(cfg.get_value("duel", "respawn_delay_sec", _GameRules.DUEL_RESPAWN_DELAY_DEFAULT)))
	freeze_team_size = clampi(int(cfg.get_value("freeze", "team_size", 4)), 1, 4)
	freeze_bot_difficulty = clampi(int(cfg.get_value("freeze", "bot_difficulty", 1)), 0, 2)
	freeze_rounds = clampi(int(cfg.get_value("freeze", "rounds", _GameRules.FREEZE_ROUNDS_DEFAULT)), _GameRules.FREEZE_ROUNDS_MIN, _GameRules.FREEZE_ROUNDS_MAX)
	freeze_round_time_sec = clampi(int(cfg.get_value("freeze", "round_time_sec", int(_GameRules.FREEZE_ROUND_TIME_DEFAULT))), int(_GameRules.FREEZE_ROUND_TIME_MIN), int(_GameRules.FREEZE_ROUND_TIME_MAX))
	freeze_unfreeze_sec = snappedf(clampf(float(cfg.get_value("freeze", "unfreeze_sec", _GameRules.FREEZE_UNFREEZE_SEC_DEFAULT)), _GameRules.FREEZE_UNFREEZE_SEC_MIN, _GameRules.FREEZE_UNFREEZE_SEC_MAX), 0.5)
	freeze_touch_radius = _GameRules.clamp_player_touch_radius(float(cfg.get_value("freeze", "touch_radius", _GameRules.PLAYER_TOUCH_RADIUS_DEFAULT)))
	var raw_f_role: String = str(cfg.get_value("freeze", "start_role", "runner")).to_lower()
	freeze_start_role = "hunter" if raw_f_role == "hunter" else "runner"
	freeze_respawn_enabled = bool(cfg.get_value("freeze", "respawn_enabled", _GameRules.FREEZE_RESPAWN_ENABLED_DEFAULT))
	freeze_respawn_sec = clampi(int(cfg.get_value("freeze", "respawn_sec", int(_GameRules.FREEZE_RESPAWN_SEC_DEFAULT))), int(_GameRules.FREEZE_RESPAWN_SEC_MIN), int(_GameRules.FREEZE_RESPAWN_SEC_MAX))
	freeze_show_rescue_rings = bool(cfg.get_value("freeze", "show_rescue_rings", true))
	chat_enabled = bool(cfg.get_value("chat", "enabled", true))
	chat_scale = clampf(float(cfg.get_value("chat", "scale", 1.0)), 0.6, 1.8)
	lobby_chat_sound_enabled = bool(cfg.get_value("chat", "lobby_sound_enabled", true))
	match_chat_sound_enabled = bool(cfg.get_value("chat", "match_sound_enabled", true))
	killfeed_scale = clampf(float(cfg.get_value("ui", "killfeed_scale", 1.0)), 0.6, 1.6)
	hud_hp_scale = clampf(float(cfg.get_value("ui", "hud_hp_scale", 1.0)), 0.5, 2.0)
	replay_obstacle_transparency = clampf(float(cfg.get_value("ui", "replay_obstacle_transparency", 70.0)), 0.0, 100.0)
	show_gate_markers = bool(cfg.get_value("hud", "show_gate_markers", true))
	show_ball_dir_arrow = bool(cfg.get_value("hud", "show_ball_dir_arrow", true))
	hud_frame_enabled = bool(cfg.get_value("hud", "hud_frame_enabled", true))
	stick_trail_enabled = bool(cfg.get_value("hud", "stick_trail_enabled", true))
	stick_trail_length_sec = clampf(float(cfg.get_value("hud", "stick_trail_length_sec", 0.6)), 0.15, 2.0)
	marker_adaptive_alpha = bool(cfg.get_value("hud", "marker_adaptive_alpha", true))
	marker_static_alpha = clampf(float(cfg.get_value("hud", "marker_static_alpha", 1.0)), 0.1, 1.0)
	hud_alpha_master = clampf(float(cfg.get_value("hud", "alpha_master", 1.0)), 0.1, 1.0)
	hud_alpha_hp = clampf(float(cfg.get_value("hud", "alpha_hp", 1.0)), 0.1, 1.0)
	hud_alpha_sticks = clampf(float(cfg.get_value("hud", "alpha_sticks", 1.0)), 0.1, 1.0)
	hud_alpha_speed = clampf(float(cfg.get_value("hud", "alpha_speed", 1.0)), 0.1, 1.0)
	hud_alpha_football_score = clampf(float(cfg.get_value("hud", "alpha_football_score", 1.0)), 0.1, 1.0)
	hud_alpha_duel_score = clampf(float(cfg.get_value("hud", "alpha_duel_score", 1.0)), 0.1, 1.0)
	_ensure_hud_layout_defaults()
	var group_duel_sc: float = clampf(float(cfg.get_value("hud_layout", "duel_score_scale", 1.0)), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
	var group_duel_al: float = clampf(float(cfg.get_value("hud_layout", "duel_score_alpha", hud_alpha_duel_score)), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
	var group_duel_off_raw: Variant = cfg.get_value("hud_layout", "duel_score_offset", Vector2.ZERO)
	var group_duel_off: Vector2 = group_duel_off_raw if group_duel_off_raw is Vector2 else Vector2.ZERO
	var fallback_scales := {
		"hp": hud_hp_scale,
		"sticks": 1.0,
		"speed": 1.0,
		"football_score": 1.0,
		"chat": chat_scale,
		"killfeed": killfeed_scale,
	}
	var fallback_alphas := {
		"hp": hud_alpha_hp,
		"sticks": hud_alpha_sticks,
		"speed": hud_alpha_speed,
		"football_score": hud_alpha_football_score,
		"chat": 1.0,
		"killfeed": 1.0,
	}
	var fallback_offsets := {}
	for dwid in DUEL_WIDGET_IDS:
		fallback_scales[dwid] = group_duel_sc
		fallback_alphas[dwid] = group_duel_al
		fallback_offsets[dwid] = group_duel_off
	for wid in HUD_WIDGET_IDS:
		var def_sc: float = float(fallback_scales.get(wid, 1.0))
		var def_al: float = float(fallback_alphas.get(wid, 1.0))
		var def_off: Vector2 = fallback_offsets.get(wid, Vector2.ZERO)
		var sc: float = clampf(float(cfg.get_value("hud_layout", "%s_scale" % wid, def_sc)), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
		var al: float = clampf(float(cfg.get_value("hud_layout", "%s_alpha" % wid, def_al)), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
		var raw_off: Variant = cfg.get_value("hud_layout", "%s_offset" % wid, def_off)
		var off: Vector2 = raw_off if raw_off is Vector2 else def_off
		hud_layout[wid] = {
			"scale": sc,
			"alpha": al,
			"offset": clamp_hud_widget_offset(wid, off, sc, HUD_VIRTUAL_SIZE),
		}
	_sync_legacy_from_hud_layout()
	mark_size = clampf(float(cfg.get_value("crosshair", "mark_size", 12.0)), 6.0, 20.0)
	mark_radius = clampf(float(cfg.get_value("crosshair", "mark_radius", 54.0)), 30.0, 90.0)
	mark_size_free_ball  = clampf(float(cfg.get_value("crosshair", "mark_size_free_ball",  12.0)), 4.0, 32.0)
	mark_size_enemy_ball = clampf(float(cfg.get_value("crosshair", "mark_size_enemy_ball", 12.0)), 4.0, 32.0)
	mark_size_team_ball  = clampf(float(cfg.get_value("crosshair", "mark_size_team_ball",  12.0)), 4.0, 32.0)
	mark_size_ask_pass   = clampf(float(cfg.get_value("crosshair", "mark_size_ask_pass",   12.0)), 4.0, 32.0)
	xh_len = clampf(float(cfg.get_value("crosshair", "len", 10.0)), 0.0, 30.0)
	xh_gap = clampf(float(cfg.get_value("crosshair", "gap", 0.0)), 0.0, 20.0)
	xh_thick = clampf(float(cfg.get_value("crosshair", "thick", 2.0)), 1.0, 6.0)
	xh_dot = clampf(float(cfg.get_value("crosshair", "dot", 0.0)), 0.0, 8.0)
	xh_outline = clampf(float(cfg.get_value("crosshair", "outline", 0.0)), 0.0, 3.0)
	xh_alpha = clampf(float(cfg.get_value("crosshair", "alpha", 0.75)), 0.1, 1.0)
	xh_t = bool(cfg.get_value("crosshair", "t_style", false))
	xh_color = cfg.get_value("crosshair", "color", Color(1.0, 1.0, 1.0))
	duel_ring_enabled = bool(cfg.get_value("crosshair", "duel_ring_enabled", true))
	duel_ring_diameter = clampf(float(cfg.get_value("crosshair", "duel_ring_diameter", 28.0)), 12.0, 80.0)
	duel_ring_thick = clampf(float(cfg.get_value("crosshair", "duel_ring_thick", 2.0)), 1.0, 8.0)
	duel_ring_outline_enabled = bool(cfg.get_value("crosshair", "duel_ring_outline_enabled", false))
	duel_ring_outline_thick = clampf(float(cfg.get_value("crosshair", "duel_ring_outline_thick", 1.0)), 0.5, 4.0)
	custom_marker_free_ball = str(cfg.get_value("crosshair", "custom_marker_free_ball", ""))
	custom_marker_team_ball = str(cfg.get_value("crosshair", "custom_marker_team_ball", ""))
	custom_marker_enemy_ball = str(cfg.get_value("crosshair", "custom_marker_enemy_ball", ""))
	custom_crosshair_path = str(cfg.get_value("crosshair", "custom_crosshair_path", ""))
	custom_crosshair_size = clampf(float(cfg.get_value("crosshair", "custom_crosshair_size", 24.0)), 8.0, 96.0)
	_reload_custom_marker_textures()
	# ТЗ v12 §2.2: принудительно сбрасывать все опции тренировки
	solo_infinite_hp = false
	solo_infinite_charge = false
	solo_spawn_yellow = false
	solo_spawn_blue = false
	solo_spawn_green = false

	var is_calib_v4 = bool(cfg.get_value("audio", "audio_calibrated_v4", false))
	var is_calib_v3 = bool(cfg.get_value("audio", "audio_calibrated_v3", false))
	if not is_calib_v4 and not is_calib_v3:
		_apply_default_audio_volumes()
		if not is_future_version:
			save_settings(path)
	else:
		volume_master = clampf(float(cfg.get_value("audio", "volume_master", DEFAULT_AUDIO_BUS_VOLUMES["master"])), 0.0, 1.0)
		volume_sfx = clampf(float(cfg.get_value("audio", "volume_sfx", DEFAULT_AUDIO_BUS_VOLUMES["sfx"])), 0.0, 1.0)
		volume_music = clampf(float(cfg.get_value("audio", "volume_music", DEFAULT_AUDIO_BUS_VOLUMES["music"])), 0.0, 1.0)
		volume_motors = clampf(float(cfg.get_value("audio", "volume_motors", DEFAULT_AUDIO_BUS_VOLUMES["motors"])), 0.0, 1.0)
		volume_ui = clampf(float(cfg.get_value("audio", "volume_ui", DEFAULT_AUDIO_BUS_VOLUMES["ui"])), 0.0, 1.0)
		volume_drone_local = clampf(float(cfg.get_value("audio", "volume_drone_local", DEFAULT_AUDIO_BUS_VOLUMES["drone_local"])), 0.0, 1.0)
		volume_drone_ally = clampf(float(cfg.get_value("audio", "volume_drone_ally", DEFAULT_AUDIO_BUS_VOLUMES["drone_ally"])), 0.0, 1.0)
		volume_drone_enemy = clampf(float(cfg.get_value("audio", "volume_drone_enemy", DEFAULT_AUDIO_BUS_VOLUMES["drone_enemy"])), 0.0, 1.0)
		propeller_sound_index = int(cfg.get_value("audio", "propeller_sound_index", propeller_sound_index))
		sfx_volumes = cfg.get_value("audio", "sfx_volumes", {})
		if not is_calib_v4 and _is_legacy_v3_untouched_audio():
			_apply_default_audio_volumes()

	flight_sound_profile = DEFAULT_FLIGHT_SOUND_PROFILE.duplicate(true)
	if cfg.has_section_key("audio", "flight_sound_profile"):
		var f_prof = cfg.get_value("audio", "flight_sound_profile", {})
		if f_prof is Dictionary:
			for k in f_prof:
				flight_sound_profile[k] = f_prof[k]

	flight_sound_templates = {}
	if cfg.has_section_key("audio", "flight_sound_templates"):
		var f_tmpl = cfg.get_value("audio", "flight_sound_templates", {})
		if f_tmpl is Dictionary:
			flight_sound_templates = f_tmpl

	sound_limiter_enabled = bool(cfg.get_value("audio", "sound_limiter_enabled", true))

	throw_bindings = _load_binding_slots(cfg, "controls", "throw_bindings", get_default_throw_bindings(), MAX_THROW_BINDINGS)
	pass_bindings = _load_binding_slots(cfg, "bindings", "pass_bindings", get_default_pass_bindings(), MAX_PASS_BINDINGS)

	if cfg.has_section_key("controls", "ask_pass_binding"):
		var ask_val = cfg.get_value("controls", "ask_pass_binding")
		if ask_val is Dictionary:
			ask_pass_binding = ask_val
	if cfg.has_section_key("controls", "ask_pass_hold_sec"):
		ask_pass_hold_sec = clampf(float(cfg.get_value("controls", "ask_pass_hold_sec")), 0.15, 2.0)

	demos_enabled = bool(cfg.get_value("demos", "enabled", true))
	demo_rec_football_solo = bool(cfg.get_value("demos", "rec_football_solo", true))
	demo_rec_football_net = bool(cfg.get_value("demos", "rec_football_net", true))
	demo_rec_duel_solo = bool(cfg.get_value("demos", "rec_duel_solo", true))
	demo_rec_duel_net = bool(cfg.get_value("demos", "rec_duel_net", true))
	demo_rec_freeze_solo = bool(cfg.get_value("demos", "rec_freeze_solo", true))
	demo_rec_freeze_net = bool(cfg.get_value("demos", "rec_freeze_net", true))
	demo_rec_workshop_flight = bool(cfg.get_value("demos", "rec_workshop_flight", false))
	demo_rec_editor_test = bool(cfg.get_value("demos", "rec_editor_test", false))
	demos_dir = str(cfg.get_value("demos", "dir", "user://demos"))
	hide_on_world_map = bool(cfg.get_value("network", "hide_on_world_map", false))
	world_map_outline_brightness = clampf(float(cfg.get_value("world_map", "outline_brightness", 1.5)), 0.0, 2.5)
	world_map_land_brightness = clampf(float(cfg.get_value("world_map", "land_brightness", 1.35)), 0.0, 2.5)
	world_map_show_borders = bool(cfg.get_value("world_map", "show_borders", true))

	limit_maps_count = clampi(int(cfg.get_value("limits", "maps_count", DEFAULT_LIMIT_MAPS_COUNT)), 50, 10000)
	limit_map_mb = clampi(int(cfg.get_value("limits", "map_mb", DEFAULT_LIMIT_MAP_MB)), 1, 500)
	limit_map_objects = clampi(int(cfg.get_value("limits", "map_objects", DEFAULT_LIMIT_MAP_OBJECTS)), 500, 500000)
	limit_demos_count = clampi(int(cfg.get_value("limits", "demos_count", DEFAULT_LIMIT_DEMOS_COUNT)), 50, 10000)
	limit_demo_mb = clampi(int(cfg.get_value("limits", "demo_mb", DEFAULT_LIMIT_DEMO_MB)), 1, 1000)

	log_mode = clampi(int(cfg.get_value("logging", "mode", 1)), 0, 2)
	var saved_log_cats: Variant = cfg.get_value("logging", "categories", {})
	if saved_log_cats is Dictionary:
		for k in saved_log_cats.keys():
			log_categories[str(k)] = bool(saved_log_cats[k])

	avatar_ally_display_mode = clampi(int(cfg.get_value("avatar", "ally_display_mode", AVATAR_ALLY_NICK_AND_AVATAR)), AVATAR_ALLY_NICK_AND_AVATAR, AVATAR_ALLY_HIDE)
	avatar_show_enemy = bool(cfg.get_value("avatar", "show_enemy", true))
	avatar_overhead_scale = clampf(float(cfg.get_value("avatar", "overhead_scale", 1.0)), 0.6, 1.6)
	ball_carrier_icon_scale = clampf(float(cfg.get_value("avatar", "ball_carrier_icon_scale", 1.0)), 0.4, 1.8)

	spawn_pitch_deg = clampf(float(cfg.get_value("gameplay", "spawn_pitch_deg", SPAWN_PITCH_DEFAULT)), SPAWN_PITCH_MIN, SPAWN_PITCH_MAX)
	show_drone_collision = bool(cfg.get_value("gameplay", "show_drone_collision", false))
	show_drone_hitbox = bool(cfg.get_value("gameplay", "show_drone_hitbox", false))
	var raw_hb_col: Variant = cfg.get_value("gameplay", "drone_hitbox_color", DRONE_HITBOX_COLOR_DEFAULT)
	if raw_hb_col is Color:
		var hc_raw: Color = raw_hb_col
		drone_hitbox_color = Color(hc_raw.r, hc_raw.g, hc_raw.b, 1.0)
	elif raw_hb_col is String:
		var hc_parsed: Color = Color.from_string(str(raw_hb_col), DRONE_HITBOX_COLOR_DEFAULT)
		drone_hitbox_color = Color(hc_parsed.r, hc_parsed.g, hc_parsed.b, 1.0)
	else:
		drone_hitbox_color = DRONE_HITBOX_COLOR_DEFAULT

	minimap_shape = clampi(int(cfg.get_value("minimap", "shape", MINIMAP_SHAPE_CIRCLE)), MINIMAP_SHAPE_CIRCLE, MINIMAP_SHAPE_SQUARE)
	minimap_world_range = clampf(float(cfg.get_value("minimap", "world_range", MINIMAP_RANGE_DEFAULT)), MINIMAP_RANGE_MIN, MINIMAP_RANGE_MAX)
	minimap_size_px = clampf(float(cfg.get_value("minimap", "size_px", MINIMAP_SIZE_DEFAULT)), MINIMAP_SIZE_MIN, MINIMAP_SIZE_MAX)
	minimap_corner = clampi(int(cfg.get_value("minimap", "corner", 1)), 0, 3)
	minimap_offset_x = clampf(float(cfg.get_value("minimap", "offset_x", 0.0)), -300.0, 300.0)
	minimap_offset_y = clampf(float(cfg.get_value("minimap", "offset_y", 0.0)), -300.0, 300.0)
	minimap_alpha = clampf(float(cfg.get_value("minimap", "alpha", MINIMAP_ALPHA_DEFAULT)), MINIMAP_ALPHA_MIN, MINIMAP_ALPHA_MAX)
	minimap_rotation_mode = clampi(int(cfg.get_value("minimap", "rotation_mode", MINIMAP_ROT_PLAYER_UP)), MINIMAP_ROT_PLAYER_UP, MINIMAP_ROT_STATIC)
	if cfg.has_section_key("hud_layout", "minimap_offset") or cfg.has_section_key("hud_layout", "minimap_scale"):
		var mm_sc: float = clampf(float(cfg.get_value("hud_layout", "minimap_scale", minimap_size_px / MINIMAP_SIZE_DEFAULT)), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
		var mm_al: float = clampf(float(cfg.get_value("hud_layout", "minimap_alpha", minimap_alpha)), HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX)
		var mm_off_raw: Variant = cfg.get_value("hud_layout", "minimap_offset", Vector2.ZERO)
		var mm_off: Vector2 = mm_off_raw if mm_off_raw is Vector2 else Vector2.ZERO
		hud_layout["minimap"] = {
			"scale": mm_sc,
			"alpha": mm_al,
			"offset": clamp_hud_widget_offset("minimap", mm_off, mm_sc, HUD_VIRTUAL_SIZE),
		}
		if not cfg.has_section_key("minimap", "size_px"):
			minimap_size_px = clampf(MINIMAP_SIZE_DEFAULT * mm_sc, MINIMAP_SIZE_MIN, MINIMAP_SIZE_MAX)
		if not cfg.has_section_key("minimap", "alpha"):
			minimap_alpha = clampf(mm_al, MINIMAP_ALPHA_MIN, MINIMAP_ALPHA_MAX)
	else:
		var mm_sc_leg: float = clampf(minimap_size_px / MINIMAP_SIZE_DEFAULT, HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
		var mm_off_leg: Vector2 = _compute_minimap_virtual_offset_from_legacy(minimap_corner, minimap_offset_x, minimap_offset_y, mm_sc_leg)
		hud_layout["minimap"] = {
			"scale": mm_sc_leg,
			"alpha": clampf(minimap_alpha, HUD_WIDGET_ALPHA_MIN, HUD_WIDGET_ALPHA_MAX),
			"offset": clamp_hud_widget_offset("minimap", mm_off_leg, mm_sc_leg, HUD_VIRTUAL_SIZE),
		}

	var raw_zone_col: Variant = cfg.get_value("zone", "color", ZONE_COLOR_DEFAULT)
	if raw_zone_col is Color:
		var c_raw: Color = raw_zone_col
		zone_color = Color(c_raw.r, c_raw.g, c_raw.b, 1.0)
	elif raw_zone_col is String:
		var c_parsed: Color = Color.from_string(str(raw_zone_col), ZONE_COLOR_DEFAULT)
		zone_color = Color(c_parsed.r, c_parsed.g, c_parsed.b, 1.0)
	else:
		zone_color = ZONE_COLOR_DEFAULT
	zone_alpha = clampf(float(cfg.get_value("zone", "alpha", ZONE_ALPHA_DEFAULT)), ZONE_ALPHA_MIN, ZONE_ALPHA_MAX)
	var raw_zone_dist: float = float(cfg.get_value("zone", "vis_distance", 0.0))
	zone_vis_distance = 0.0 if raw_zone_dist <= 0.01 else clampf(raw_zone_dist, ZONE_VIS_DISTANCE_MIN, ZONE_VIS_DISTANCE_MAX)
	zone_always_visible = bool(cfg.get_value("zone", "always_visible", false))

	language = I18nScript.normalize_locale(str(cfg.get_value("ui", "language", DEFAULT_LANGUAGE)))
	I18nScript.apply_locale(language)

	apply_input_map()

	if link_roll_pitch:
		rate_profile.pitch = rate_profile.roll

	profile_changed.emit(rate_profile)
	calibration_changed.emit()
	apply_audio_settings()
	apply_log_settings()
	world_map_appearance_changed.emit()
	avatar_settings_changed.emit()
	lens_settings_changed.emit()
	gameplay_options_changed.emit()
	zone_settings_changed.emit()


func apply_log_settings() -> void:
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl == null:
		return
	gl.set("enabled", log_mode != 0)
	if log_mode == 2:
		gl.set("min_level", 0)  # Level.DEBUG
	else:
		gl.set("min_level", 1)  # Level.INFO
	for cat_key in log_categories.keys():
		if gl.has_method("set_category_enabled"):
			gl.call("set_category_enabled", StringName(str(cat_key)), bool(log_categories[cat_key]))


func set_log_mode(mode: int) -> void:
	var clamped: int = clampi(mode, 0, 2)
	if log_mode == clamped:
		return
	log_mode = clamped
	apply_log_settings()
	save_settings()
	log_settings_changed.emit()


func set_log_category(cat: String, is_on: bool) -> void:
	if bool(log_categories.get(cat, true)) == is_on:
		return
	log_categories[cat] = is_on
	apply_log_settings()
	save_settings()
	log_settings_changed.emit()

func set_hide_on_world_map(hidden: bool) -> void:
	if hide_on_world_map == hidden:
		return
	hide_on_world_map = hidden
	save_settings()
	world_map_privacy_changed.emit(hide_on_world_map)

func set_world_map_outline_brightness(value: float, save_now: bool = true) -> void:
	var clamped := clampf(value, 0.0, 2.5)
	if is_equal_approx(world_map_outline_brightness, clamped):
		if save_now:
			save_settings()
		return
	world_map_outline_brightness = clamped
	if save_now:
		save_settings()
	world_map_appearance_changed.emit()

func set_world_map_land_brightness(value: float, save_now: bool = true) -> void:
	var clamped := clampf(value, 0.0, 2.5)
	if is_equal_approx(world_map_land_brightness, clamped):
		if save_now:
			save_settings()
		return
	world_map_land_brightness = clamped
	if save_now:
		save_settings()
	world_map_appearance_changed.emit()

func set_world_map_brightness_both(outline_value: float, land_value: float, save_now: bool = true) -> void:
	var clamped_out := clampf(outline_value, 0.0, 2.5)
	var clamped_land := clampf(land_value, 0.0, 2.5)
	var changed := (not is_equal_approx(world_map_outline_brightness, clamped_out)) or (not is_equal_approx(world_map_land_brightness, clamped_land))
	world_map_outline_brightness = clamped_out
	world_map_land_brightness = clamped_land
	if save_now:
		save_settings()
	if changed:
		world_map_appearance_changed.emit()

func set_world_map_show_borders(enabled: bool) -> void:
	if world_map_show_borders == enabled:
		return
	world_map_show_borders = enabled
	save_settings()
	world_map_appearance_changed.emit()

func get_default_throw_bindings() -> Array[Dictionary]:
	return [
		{"type": "key", "code": KEY_R},
		{"type": "mouse", "button": MOUSE_BUTTON_LEFT},
		{"type": "joy_button", "button": JOY_BUTTON_RIGHT_SHOULDER}
	]

func get_default_pass_bindings() -> Array[Dictionary]:
	return [
		{"type": "key", "code": KEY_E},
		{"type": "mouse", "button": MOUSE_BUTTON_RIGHT},
		{"type": "joy_button", "button": JOY_BUTTON_LEFT_SHOULDER},
	]

func _load_binding_slots(cfg: ConfigFile, section: String, key: String, defaults: Array[Dictionary], max_slots: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if cfg.has_section_key(section, key):
		var raw_val: Variant = cfg.get_value(section, key)
		if raw_val is Array:
			for item in raw_val:
				if item is Dictionary:
					out.append(item)
			while out.size() < max_slots:
				out.append({})
			if out.size() > max_slots:
				out = out.slice(0, max_slots)
			return out
	return defaults

static func are_bindings_equal(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	var t_a = a.get("type", "")
	var t_b = b.get("type", "")
	if t_a != t_b:
		return false
	match t_a:
		"key":
			return int(a.get("code", 0)) == int(b.get("code", 0))
		"mouse":
			return int(a.get("button", 0)) == int(b.get("button", 0))
		"joy_button":
			return int(a.get("button", 0)) == int(b.get("button", 0))
		"joy_axis":
			return int(a.get("axis", -1)) == int(b.get("axis", -1)) and int(a.get("dir", 0)) == int(b.get("dir", 0))
	return false

func is_forbidden_key(code: int) -> bool:
	return code in FORBIDDEN_KEYS


func set_throw_binding(slot: int, entry: Dictionary) -> bool:
	if slot < 0 or slot >= MAX_THROW_BINDINGS:
		return false
	if entry.get("type", "") == "key":
		if is_forbidden_key(int(entry.get("code", 0))):
			return false
	for i in range(MAX_THROW_BINDINGS):
		if i != slot and i < throw_bindings.size():
			if are_bindings_equal(throw_bindings[i], entry):
				throw_bindings[i] = {}
	while throw_bindings.size() <= slot:
		throw_bindings.append({})
	throw_bindings[slot] = entry
	apply_input_map()
	save_settings()
	bindings_changed.emit()
	return true

func clear_throw_binding(slot: int) -> void:
	if slot >= 0 and slot < throw_bindings.size():
		throw_bindings[slot] = {}
		apply_input_map()
		save_settings()
		bindings_changed.emit()

func set_ask_pass_binding(entry: Dictionary) -> bool:
	if entry.get("type", "") == "key" and is_forbidden_key(int(entry.get("code", 0))):
		return false
	for i in range(throw_bindings.size()):
		if are_bindings_equal(throw_bindings[i], entry):
			throw_bindings[i] = {}
	ask_pass_binding = entry
	apply_input_map()
	save_settings()
	bindings_changed.emit()
	return true

func clear_ask_pass_binding() -> void:
	ask_pass_binding = {}
	apply_input_map()
	save_settings()
	bindings_changed.emit()

func reset_throw_bindings() -> void:
	throw_bindings = get_default_throw_bindings()
	apply_input_map()
	save_settings()
	bindings_changed.emit()

func set_pass_binding(slot: int, entry: Dictionary) -> bool:
	if slot < 0 or slot >= MAX_PASS_BINDINGS:
		return false
	if entry.get("type", "") == "key":
		if is_forbidden_key(int(entry.get("code", 0))):
			return false
	for i in range(MAX_PASS_BINDINGS):
		if i != slot and i < pass_bindings.size():
			if are_bindings_equal(pass_bindings[i], entry):
				pass_bindings[i] = {}
	while pass_bindings.size() <= slot:
		pass_bindings.append({})
	pass_bindings[slot] = entry
	apply_input_map()
	save_settings()
	bindings_changed.emit()
	return true

func clear_pass_binding(slot: int) -> void:
	if slot >= 0 and slot < pass_bindings.size():
		pass_bindings[slot] = {}
		apply_input_map()
		save_settings()
		bindings_changed.emit()

func reset_pass_bindings() -> void:
	pass_bindings = get_default_pass_bindings()
	apply_input_map()
	save_settings()
	bindings_changed.emit()

func _binding_entry_to_input_event(entry: Dictionary) -> InputEvent:
	if entry.is_empty():
		return null
	match entry.get("type", ""):
		"key":
			var k := InputEventKey.new()
			var pcode: int = int(entry.get("code", 0))
			k.physical_keycode = pcode as Key
			k.keycode = pcode as Key
			k.device = -1
			return k
		"mouse":
			var m := InputEventMouseButton.new()
			m.button_index = int(entry.get("button", 1)) as MouseButton
			m.device = -1
			return m
		"joy_button":
			var jb := InputEventJoypadButton.new()
			jb.button_index = int(entry.get("button", 0)) as JoyButton
			jb.device = -1
			return jb
		"joy_axis":
			var ja := InputEventJoypadMotion.new()
			ja.axis = int(entry.get("axis", 0)) as JoyAxis
			ja.axis_value = 1.0 if int(entry.get("dir", 1)) > 0 else -1.0
			ja.device = -1
			return ja
	return null

func apply_input_map() -> void:
	if not InputMap.has_action(ACTION_THROW):
		InputMap.add_action(ACTION_THROW)
	else:
		InputMap.action_erase_events(ACTION_THROW)
	InputMap.action_set_deadzone(ACTION_THROW, 0.5)

	for entry in throw_bindings:
		var ev: InputEvent = _binding_entry_to_input_event(entry)
		if ev:
			InputMap.action_add_event(ACTION_THROW, ev)

	# Кнопка паса: настраивается через pass_bindings (дефолт E / ПКМ / левый бампер геймпада)
	if not InputMap.has_action(ACTION_PASS):
		InputMap.add_action(ACTION_PASS)
	else:
		InputMap.action_erase_events(ACTION_PASS)
	InputMap.action_set_deadzone(ACTION_PASS, 0.5)
	for entry in pass_bindings:
		var ev: InputEvent = _binding_entry_to_input_event(entry)
		if ev:
			InputMap.action_add_event(ACTION_PASS, ev)

	if not InputMap.has_action(ACTION_ASK_PASS):
		InputMap.add_action(ACTION_ASK_PASS)
	else:
		InputMap.action_erase_events(ACTION_ASK_PASS)
	InputMap.action_set_deadzone(ACTION_ASK_PASS, 0.5)
	var ask_ev: InputEvent = _binding_entry_to_input_event(ask_pass_binding)
	if ask_ev:
		InputMap.action_add_event(ACTION_ASK_PASS, ask_ev)

func describe_binding(entry: Dictionary) -> String:
	if entry.is_empty() or not entry.has("type"):
		return I18nScript.t("Unassigned")
	match entry.get("type", ""):
		"key":
			var code = int(entry.get("code", 0))
			var str_key = OS.get_keycode_string(code)
			return str_key if not str_key.is_empty() else I18nScript.t("Key %d") % code
		"mouse":
			var btn = int(entry.get("button", 0))
			match btn:
				MOUSE_BUTTON_LEFT:
					return I18nScript.t("Mouse: LMB")
				MOUSE_BUTTON_RIGHT:
					return I18nScript.t("Mouse: RMB")
				MOUSE_BUTTON_MIDDLE:
					return I18nScript.t("Mouse: MMB")
				_:
					return I18nScript.t("Mouse: Button %d") % btn
		"joy_button":
			var btn = int(entry.get("button", 0))
			return I18nScript.t("Radio Button %d") % btn
		"joy_axis":
			var axis = int(entry.get("axis", 0))
			var dir = int(entry.get("dir", 1))
			return I18nScript.t("Axis %d (+)") % axis if dir > 0 else I18nScript.t("Axis %d (-)") % axis
	return I18nScript.t("Unassigned")

func get_throw_binding_hint() -> String:
	for entry in throw_bindings:
		if not entry.is_empty():
			return describe_binding(entry)
	return "R"

func get_vsync_mode_short_label() -> String:
	match vsync_mode:
		VSYNC_MAILBOX:
			return "MAILBOX"
		VSYNC_ON:
			return "ON"
		_:
			return "OFF"

func get_fps_limit_option_index(limit_val: int = -1) -> int:
	var val: int = fps_limit if limit_val < 0 else limit_val
	if val <= 0:
		return 0
	var exact_idx: int = FPS_LIMIT_OPTIONS.find(val)
	if exact_idx >= 0:
		return exact_idx
	var best_idx: int = 1
	var best_diff: int = abs(FPS_LIMIT_OPTIONS[1] - val)
	for i in range(2, FPS_LIMIT_OPTIONS.size()):
		var diff: int = abs(FPS_LIMIT_OPTIONS[i] - val)
		if diff < best_diff:
			best_diff = diff
			best_idx = i
	return best_idx

func _apply_vsync_to_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var ds_vsync: DisplayServer.VSyncMode = DisplayServer.VSYNC_DISABLED
	match vsync_mode:
		VSYNC_MAILBOX:
			ds_vsync = DisplayServer.VSYNC_MAILBOX
		VSYNC_ON:
			ds_vsync = DisplayServer.VSYNC_ENABLED
		_:
			ds_vsync = DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(ds_vsync)

func set_vsync_mode(mode: int) -> void:
	vsync_mode = clampi(mode, VSYNC_OFF, VSYNC_ON)
	vsync_enabled = (vsync_mode != VSYNC_OFF)
	_apply_vsync_to_display()
	save_settings()
	display_settings_changed.emit()

func set_fps_limit(limit_val: int) -> void:
	fps_limit = maxi(0, limit_val)
	Engine.max_fps = fps_limit
	save_settings()
	display_settings_changed.emit()

func set_low_latency_mode(enabled: bool) -> void:
	low_latency_mode = enabled
	save_settings()
	display_settings_changed.emit()

func get_gyro_filter_tau() -> float:
	var idx: int = clampi(gyro_response_mode, 0, GYRO_RESPONSE_TAUS.size() - 1)
	return GYRO_RESPONSE_TAUS[idx]

func set_gyro_response_mode(mode: int) -> void:
	gyro_response_mode = clampi(mode, GYRO_RESPONSE_STANDARD, GYRO_RESPONSE_DIRECT)
	save_settings()
	calibration_changed.emit()

func get_current_screen_index() -> int:
	if DisplayServer.get_name() == "headless":
		return 0
	return DisplayServer.window_get_current_screen()

func get_current_screen_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return BASE_VIEWPORT_SIZE
	var sz: Vector2i = DisplayServer.screen_get_size(get_current_screen_index())
	if sz.x <= 0 or sz.y <= 0:
		return BASE_VIEWPORT_SIZE
	return sz

func get_current_screen_usable_rect() -> Rect2i:
	if DisplayServer.get_name() == "headless":
		return Rect2i(Vector2i.ZERO, BASE_VIEWPORT_SIZE)
	var scr: int = get_current_screen_index()
	var rect: Rect2i = DisplayServer.screen_get_usable_rect(scr)
	if rect.size.x <= 0 or rect.size.y <= 0:
		return Rect2i(DisplayServer.screen_get_position(scr), get_current_screen_size())
	return rect

func is_resolution_available_for_screen(res_idx: int, screen_size: Vector2i = Vector2i.ZERO) -> bool:
	if res_idx < 0 or res_idx >= STANDARD_RESOLUTIONS.size():
		return false
	if screen_size.x <= 0 or screen_size.y <= 0:
		screen_size = get_current_screen_size()
	var res: Vector2i = STANDARD_RESOLUTIONS[res_idx]
	return res.x <= screen_size.x and res.y <= screen_size.y

func get_available_resolution_indices(screen_size: Vector2i = Vector2i.ZERO) -> Array[int]:
	if screen_size.x <= 0 or screen_size.y <= 0:
		screen_size = get_current_screen_size()
	var result: Array[int] = []
	for i in range(STANDARD_RESOLUTIONS.size()):
		if is_resolution_available_for_screen(i, screen_size):
			result.append(i)
	if result.is_empty():
		result.append(STANDARD_RESOLUTIONS.size() - 1)
	return result

func resolve_windowed_resolution_index(preferred_idx: int = -1, screen_size: Vector2i = Vector2i.ZERO) -> int:
	if preferred_idx < 0:
		preferred_idx = resolution_index
	preferred_idx = clampi(preferred_idx, 0, STANDARD_RESOLUTIONS.size() - 1)
	if screen_size.x <= 0 or screen_size.y <= 0:
		screen_size = get_current_screen_size()
	if is_resolution_available_for_screen(preferred_idx, screen_size):
		return preferred_idx
	var avail: Array[int] = get_available_resolution_indices(screen_size)
	return avail[0]

static func compute_safe_window_rect(target_size: Vector2i, usable_rect: Rect2i, deco_size: Vector2i = DEFAULT_WINDOW_DECORATION_SIZE, deco_top_left: Vector2i = Vector2i(-1, -1)) -> Rect2i:
	var pad_size: Vector2i = Vector2i(maxi(0, deco_size.x), maxi(0, deco_size.y))
	var left_pad: int = deco_top_left.x if deco_top_left.x >= 0 else int(pad_size.x / 2)
	var top_pad: int = deco_top_left.y if deco_top_left.y >= 0 else maxi(0, pad_size.y - left_pad)
	var max_client_w: int = maxi(320, usable_rect.size.x - pad_size.x)
	var max_client_h: int = maxi(240, usable_rect.size.y - pad_size.y)
	var clamped_w: int = mini(maxi(320, target_size.x), max_client_w)
	var clamped_h: int = mini(maxi(240, target_size.y), max_client_h)
	var outer_w: int = clamped_w + pad_size.x
	var outer_h: int = clamped_h + pad_size.y
	var outer_x: int = usable_rect.position.x + maxi(0, int((usable_rect.size.x - outer_w) / 2))
	var outer_y: int = usable_rect.position.y + maxi(0, int((usable_rect.size.y - outer_h) / 2))
	return Rect2i(Vector2i(outer_x + left_pad, outer_y + top_pad), Vector2i(clamped_w, clamped_h))

func _apply_windowed_geometry(force_recenter: bool) -> void:
	if DisplayServer.get_name() == "headless" or window_mode != WINDOW_MODE_WINDOWED:
		return
	var screen_sz: Vector2i = get_current_screen_size()
	var eff_idx: int = resolve_windowed_resolution_index(resolution_index, screen_sz)
	var target_res: Vector2i = STANDARD_RESOLUTIONS[eff_idx]
	var usable_rect: Rect2i = get_current_screen_usable_rect()

	var full_sz: Vector2i = DisplayServer.window_get_size_with_decorations()
	var client_sz: Vector2i = DisplayServer.window_get_size()
	var deco_size: Vector2i = full_sz - client_sz
	var deco_top_left: Vector2i = Vector2i(-1, -1)
	if deco_size.x <= 0 or deco_size.y <= 0:
		deco_size = DEFAULT_WINDOW_DECORATION_SIZE
	else:
		var pos_delta: Vector2i = DisplayServer.window_get_position() - DisplayServer.window_get_position_with_decorations()
		if pos_delta.x >= 0 and pos_delta.y > 0 and pos_delta.x <= deco_size.x and pos_delta.y <= deco_size.y:
			deco_top_left = pos_delta

	var safe_rect: Rect2i = compute_safe_window_rect(target_res, usable_rect, deco_size, deco_top_left)
	if DisplayServer.window_get_size() != safe_rect.size:
		DisplayServer.window_set_size(safe_rect.size)

	var outer_pos: Vector2i = DisplayServer.window_get_position_with_decorations()
	var outer_end: Vector2i = outer_pos + DisplayServer.window_get_size_with_decorations()
	var out_of_bounds: bool = (
		outer_pos.y < usable_rect.position.y
		or outer_pos.x < usable_rect.position.x
		or outer_end.x > usable_rect.position.x + usable_rect.size.x
		or outer_end.y > usable_rect.position.y + usable_rect.size.y
	)
	if force_recenter or out_of_bounds:
		DisplayServer.window_set_position(safe_rect.position)

func set_window_mode(mode: int, save_now: bool = true) -> void:
	window_mode = clampi(mode, WINDOW_MODE_WINDOWED, WINDOW_MODE_BORDERLESS)
	if window_mode != WINDOW_MODE_WINDOWED:
		_last_fullscreen_window_mode = window_mode
	apply_display_settings()
	if save_now:
		save_settings()

func set_resolution_index(idx: int, save_now: bool = true) -> void:
	resolution_index = resolve_windowed_resolution_index(idx)
	apply_display_settings()
	if save_now:
		save_settings()

func toggle_fullscreen_windowed(save_now: bool = true) -> int:
	if window_mode == WINDOW_MODE_WINDOWED:
		var target: int = _last_fullscreen_window_mode if (_last_fullscreen_window_mode == WINDOW_MODE_FULLSCREEN or _last_fullscreen_window_mode == WINDOW_MODE_BORDERLESS) else WINDOW_MODE_FULLSCREEN
		set_window_mode(target, save_now)
	else:
		_last_fullscreen_window_mode = window_mode
		set_window_mode(WINDOW_MODE_WINDOWED, save_now)
	return window_mode

static func is_alt_enter_event(ke: InputEventKey) -> bool:
	if ke == null or not ke.pressed or ke.echo:
		return false
	var is_enter: bool = (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER or ke.physical_keycode == KEY_ENTER or ke.physical_keycode == KEY_KP_ENTER)
	return is_enter and ke.alt_pressed and not ke.ctrl_pressed and not ke.meta_pressed and not ke.shift_pressed

static func is_text_input_control(ctrl: Control) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
		return false
	return ctrl is LineEdit or ctrl is TextEdit

func _is_text_input_focused() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	return is_text_input_control(vp.gui_get_focus_owner())

func _input(event: InputEvent) -> void:
	if event is InputEventKey and is_alt_enter_event(event as InputEventKey) and not _is_text_input_focused():
		toggle_fullscreen_windowed(true)
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()

func apply_display_settings() -> void:
	vsync_mode = clampi(vsync_mode, VSYNC_OFF, VSYNC_ON)
	vsync_enabled = (vsync_mode != VSYNC_OFF)
	window_mode = clampi(window_mode, WINDOW_MODE_WINDOWED, WINDOW_MODE_BORDERLESS)
	resolution_index = clampi(resolution_index, 0, STANDARD_RESOLUTIONS.size() - 1)
	if window_mode != WINDOW_MODE_WINDOWED:
		_last_fullscreen_window_mode = window_mode
	else:
		resolution_index = resolve_windowed_resolution_index(resolution_index, get_current_screen_size())

	var mode_changed: bool = (_last_applied_window_mode != window_mode)
	var res_changed: bool = (_last_applied_resolution_index != resolution_index)

	if DisplayServer.get_name() != "headless":
		var target_win_mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED
		if window_mode == WINDOW_MODE_FULLSCREEN: # Fullscreen
			target_win_mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		elif window_mode == WINDOW_MODE_BORDERLESS: # Borderless
			target_win_mode = DisplayServer.WINDOW_MODE_FULLSCREEN

		if DisplayServer.window_get_mode() != target_win_mode:
			DisplayServer.window_set_mode(target_win_mode)

		if window_mode == WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			_apply_windowed_geometry(mode_changed or res_changed)
			if mode_changed:
				call_deferred("_apply_windowed_geometry", true)

		_apply_vsync_to_display()

	_last_applied_window_mode = window_mode
	_last_applied_resolution_index = resolution_index

	Engine.max_fps = fps_limit

	_apply_viewport_render_settings()
	display_settings_changed.emit()

func _apply_viewport_render_settings() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if not (tree and tree.root):
		return
	var root_vp: Window = tree.root
	# 0. Базовое масштабирование UI (canvas_items + expand, база 1920x1080)
	if root_vp.content_scale_size != BASE_VIEWPORT_SIZE:
		root_vp.content_scale_size = BASE_VIEWPORT_SIZE
	if root_vp.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		root_vp.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if root_vp.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_EXPAND:
		root_vp.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if not is_equal_approx(root_vp.content_scale_factor, 1.0):
		root_vp.content_scale_factor = 1.0

	# 1. Масштабирование рендера 3D (FSR апскейлинг)
	root_vp.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)
	if render_scale < 0.99:
		root_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	else:
		root_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR

	# 2. Сглаживание (Anti-Aliasing)
	match anti_aliasing:
		0: # Выключено
			root_vp.msaa_3d = Viewport.MSAA_DISABLED
			root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		1: # FXAA (быстрое, идеально для встройки/слабых ПК)
			root_vp.msaa_3d = Viewport.MSAA_DISABLED
			root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		2: # MSAA 2x (высокое качество)
			root_vp.msaa_3d = Viewport.MSAA_2X
			root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

	# 3. Динамические рычаги Viewport / RenderingServer по пресету графики
	var tier: int = get_graphics_tier()
	var lod_thresh: float = 1.0
	var pos_shadow_size: int = 2048
	var dir_shadow_size: int = 4096
	var dir_shadow_16bit: bool = true
	var aniso_level: Viewport.AnisotropicFiltering = Viewport.ANISOTROPY_4X
	var debanding: bool = true

	match graphics_quality_preset:
		GFX_PRESET_POTATO:
			lod_thresh = 4.0
			aniso_level = Viewport.ANISOTROPY_DISABLED
			debanding = false
		GFX_PRESET_ESPORTS:
			lod_thresh = 3.0
			aniso_level = Viewport.ANISOTROPY_DISABLED
			debanding = false
		GFX_PRESET_LOW:
			lod_thresh = 2.5
			aniso_level = Viewport.ANISOTROPY_DISABLED
			debanding = false
		GFX_PRESET_BALANCED:
			lod_thresh = 1.5
			pos_shadow_size = 1024
			dir_shadow_size = 2048
			aniso_level = Viewport.ANISOTROPY_2X
			debanding = false
		GFX_PRESET_HIGH:
			lod_thresh = 1.0
			pos_shadow_size = 2048
			dir_shadow_size = 4096
			aniso_level = Viewport.ANISOTROPY_4X
			debanding = true
		GFX_PRESET_ULTRA:
			lod_thresh = 0.5
			pos_shadow_size = 4096
			dir_shadow_size = 4096
			dir_shadow_16bit = false
			aniso_level = Viewport.ANISOTROPY_8X
			debanding = true
		_: # GFX_PRESET_CUSTOM
			if tier <= 0:
				lod_thresh = 2.5
				pos_shadow_size = 1024
				dir_shadow_size = 2048
				aniso_level = Viewport.ANISOTROPY_DISABLED
				debanding = false
			elif tier == 1:
				lod_thresh = 1.5
				pos_shadow_size = 1024
				dir_shadow_size = 2048
				aniso_level = Viewport.ANISOTROPY_2X
				debanding = false
			else:
				lod_thresh = 1.0
				pos_shadow_size = 2048
				dir_shadow_size = 4096
				aniso_level = Viewport.ANISOTROPY_4X
				debanding = true

	if not shadows_enabled:
		pos_shadow_size = 0
		dir_shadow_size = 0
		dir_shadow_16bit = true

	root_vp.mesh_lod_threshold = lod_thresh
	root_vp.positional_shadow_atlas_size = pos_shadow_size
	root_vp.anisotropic_filtering_level = aniso_level
	root_vp.use_debanding = debanding
	RenderingServer.directional_shadow_atlas_set_size(dir_shadow_size, dir_shadow_16bit)

func set_graphics_preset(preset: int) -> void:
	graphics_quality_preset = clampi(preset, GFX_PRESET_LOW, GFX_PRESET_ULTRA)
	match graphics_quality_preset:
		GFX_PRESET_POTATO: # Картошка (Сверхлёгкий / Макс. FPS)
			render_scale = 0.55
			anti_aliasing = 0 # Выкл
			shadows_enabled = false
			glow_enabled = false
			fast_sky_enabled = true
		GFX_PRESET_ESPORTS: # Киберспорт (Макс FPS)
			render_scale = 0.70
			anti_aliasing = 0 # Выкл
			shadows_enabled = false
			glow_enabled = false
			fast_sky_enabled = true
			low_latency_mode = true
		GFX_PRESET_LOW: # Низкие (Слабый ПК / Встройка)
			render_scale = 0.75
			anti_aliasing = 1 # FXAA
			shadows_enabled = false
			glow_enabled = false
			fast_sky_enabled = true
		GFX_PRESET_BALANCED: # Баланс
			render_scale = 0.85
			anti_aliasing = 1 # FXAA
			shadows_enabled = true
			glow_enabled = true
			fast_sky_enabled = false
		GFX_PRESET_HIGH: # Высокие
			render_scale = 1.0
			anti_aliasing = 2 # MSAA 2x
			shadows_enabled = true
			glow_enabled = true
			fast_sky_enabled = false
		GFX_PRESET_ULTRA: # Ультра (Макс. качество)
			render_scale = 1.0
			anti_aliasing = 2 # MSAA 2x
			shadows_enabled = true
			glow_enabled = true
			fast_sky_enabled = false
	apply_display_settings()
	save_settings()

func set_render_scale(val: float, mark_custom: bool = true) -> void:
	render_scale = snappedf(clampf(val, 0.5, 1.0), 0.01)
	if mark_custom:
		graphics_quality_preset = GFX_PRESET_CUSTOM
	_apply_viewport_render_settings()
	_save_deferred()
	display_settings_changed.emit()

func set_anti_aliasing(mode: int, mark_custom: bool = true) -> void:
	anti_aliasing = clampi(mode, 0, 2)
	if mark_custom:
		graphics_quality_preset = GFX_PRESET_CUSTOM
	apply_display_settings()
	save_settings()

func set_shadows_enabled(enabled: bool, mark_custom: bool = true) -> void:
	shadows_enabled = enabled
	if mark_custom:
		graphics_quality_preset = GFX_PRESET_CUSTOM
	apply_display_settings()
	save_settings()

func set_glow_enabled(enabled: bool, mark_custom: bool = true) -> void:
	glow_enabled = enabled
	if mark_custom:
		graphics_quality_preset = GFX_PRESET_CUSTOM
	apply_display_settings()
	save_settings()

func set_fast_sky_enabled(enabled: bool, mark_custom: bool = true) -> void:
	fast_sky_enabled = enabled
	if mark_custom:
		graphics_quality_preset = GFX_PRESET_CUSTOM
	apply_display_settings()
	save_settings()

func is_potato_preset() -> bool:
	return graphics_quality_preset == GFX_PRESET_POTATO

func is_ultra_preset() -> bool:
	return graphics_quality_preset == GFX_PRESET_ULTRA

func is_esports_preset() -> bool:
	return graphics_quality_preset == GFX_PRESET_ESPORTS

func is_low_gpu_mode() -> bool:
	return (
		graphics_quality_preset == GFX_PRESET_POTATO
		or graphics_quality_preset == GFX_PRESET_ESPORTS
		or graphics_quality_preset == GFX_PRESET_LOW
		or (graphics_quality_preset == GFX_PRESET_CUSTOM and not shadows_enabled and not glow_enabled)
	)

func get_graphics_tier() -> int:
	if is_low_gpu_mode():
		return 0
	if graphics_quality_preset == GFX_PRESET_BALANCED or (graphics_quality_preset == GFX_PRESET_CUSTOM and (not shadows_enabled or render_scale < 0.90)):
		return 1
	return 2

func is_anti_pattern_allowed() -> bool:
	return get_graphics_tier() >= 2

func get_open_world_camera_far() -> float:
	match graphics_quality_preset:
		GFX_PRESET_POTATO:
			return 1200.0
		GFX_PRESET_ESPORTS:
			return 1800.0
		GFX_PRESET_LOW:
			return 2400.0
		GFX_PRESET_BALANCED:
			return 3500.0
		GFX_PRESET_CUSTOM:
			if is_low_gpu_mode() or fast_sky_enabled:
				return 2400.0
			if get_graphics_tier() == 1:
				return 3500.0
			return 4800.0
		_:
			return 4800.0

func get_arena_camera_far() -> float:
	if is_potato_preset():
		return 300.0
	return 450.0 if is_low_gpu_mode() else 1200.0


func get_vis_range_mult() -> float:
	match graphics_quality_preset:
		GFX_PRESET_POTATO:
			return 0.5
		GFX_PRESET_ESPORTS, GFX_PRESET_LOW:
			return 0.7
		GFX_PRESET_BALANCED:
			return 0.85
		GFX_PRESET_CUSTOM:
			if is_low_gpu_mode():
				return 0.7
			if get_graphics_tier() == 1:
				return 0.85
			return 1.0
		_:
			return 1.0

func set_fov(v: float) -> void:
	fov_angle = clampf(v, FOV_MIN, FOV_MAX)
	_save_deferred()
	fov_changed.emit(fov_angle)


func set_camera_angle(deg: float) -> void:
	camera_angle = clampf(deg, CAMERA_ANGLE_MIN, CAMERA_ANGLE_MAX)
	_save_deferred()
	camera_angle_changed.emit(camera_angle)


func set_lens_mode(mode: int) -> void:
	lens_mode = clampi(mode, LENS_OFF, LENS_FISHEYE_FX)
	_save_deferred()
	lens_settings_changed.emit()


func set_lens_strength(strength: float) -> void:
	lens_strength = clampf(strength, 0.0, 1.0)
	_save_deferred()
	lens_settings_changed.emit()


func set_spawn_pitch_deg(deg: float) -> void:
	spawn_pitch_deg = clampf(deg, SPAWN_PITCH_MIN, SPAWN_PITCH_MAX)
	_save_deferred()
	gameplay_options_changed.emit()


func set_show_drone_collision(enabled: bool) -> void:
	show_drone_collision = enabled
	_save_deferred()
	gameplay_options_changed.emit()


func set_show_drone_hitbox(enabled: bool) -> void:
	show_drone_hitbox = enabled
	_save_deferred()
	gameplay_options_changed.emit()


func set_drone_hitbox_color(col: Color) -> void:
	drone_hitbox_color = Color(col.r, col.g, col.b, 1.0)
	_save_deferred()
	gameplay_options_changed.emit()


func set_freeze_show_rescue_rings(enabled: bool) -> void:
	freeze_show_rescue_rings = enabled
	_save_deferred()
	gameplay_options_changed.emit()


func set_minimap_shape(shape: int) -> void:
	minimap_shape = clampi(shape, MINIMAP_SHAPE_CIRCLE, MINIMAP_SHAPE_SQUARE)
	_save_deferred()
	hud_visual_settings_changed.emit()


func set_minimap_world_range(r: float) -> void:
	minimap_world_range = clampf(r, MINIMAP_RANGE_MIN, MINIMAP_RANGE_MAX)
	_save_deferred()
	hud_visual_settings_changed.emit()


func set_minimap_size_px(px: float) -> void:
	minimap_size_px = clampf(px, MINIMAP_SIZE_MIN, MINIMAP_SIZE_MAX)
	_set_hud_layout_field("minimap", "scale", minimap_size_px / MINIMAP_SIZE_DEFAULT)
	_save_deferred()
	hud_visual_settings_changed.emit()


func set_minimap_corner(c: int) -> void:
	minimap_corner = clampi(c, 0, 3)
	var mm_sc: float = clampf(float(get_hud_widget_cfg("minimap").get("scale", 1.0)), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
	_set_hud_layout_field("minimap", "offset", _compute_minimap_virtual_offset_from_legacy(minimap_corner, minimap_offset_x, minimap_offset_y, mm_sc))
	_save_deferred()
	hud_visual_settings_changed.emit()


func set_minimap_offset(ox: float, oy: float) -> void:
	minimap_offset_x = clampf(ox, -300.0, 300.0)
	minimap_offset_y = clampf(oy, -300.0, 300.0)
	var mm_sc: float = clampf(float(get_hud_widget_cfg("minimap").get("scale", 1.0)), HUD_WIDGET_SCALE_MIN, HUD_WIDGET_SCALE_MAX)
	_set_hud_layout_field("minimap", "offset", _compute_minimap_virtual_offset_from_legacy(minimap_corner, minimap_offset_x, minimap_offset_y, mm_sc))
	_save_deferred()
	hud_visual_settings_changed.emit()


func set_minimap_alpha(a: float) -> void:
	minimap_alpha = clampf(a, MINIMAP_ALPHA_MIN, MINIMAP_ALPHA_MAX)
	_set_hud_layout_field("minimap", "alpha", minimap_alpha)
	_save_deferred()
	hud_visual_settings_changed.emit()


func set_minimap_rotation_mode(mode: int) -> void:
	minimap_rotation_mode = clampi(mode, MINIMAP_ROT_PLAYER_UP, MINIMAP_ROT_STATIC)
	_save_deferred()
	hud_visual_settings_changed.emit()


func set_zone_color(col: Color) -> void:
	zone_color = Color(col.r, col.g, col.b, 1.0)
	_save_deferred()
	zone_settings_changed.emit()


func set_zone_alpha(alpha: float) -> void:
	zone_alpha = clampf(alpha, ZONE_ALPHA_MIN, ZONE_ALPHA_MAX)
	_save_deferred()
	zone_settings_changed.emit()


func set_zone_vis_distance(dist: float) -> void:
	zone_vis_distance = 0.0 if dist <= 0.01 else clampf(dist, ZONE_VIS_DISTANCE_MIN, ZONE_VIS_DISTANCE_MAX)
	_save_deferred()
	zone_settings_changed.emit()


func set_zone_always_visible(enabled: bool) -> void:
	zone_always_visible = enabled
	_save_deferred()
	zone_settings_changed.emit()


const DEMO_REC_FLAG_PROPS: Array[String] = [
	"demo_rec_football_solo",
	"demo_rec_football_net",
	"demo_rec_duel_solo",
	"demo_rec_duel_net",
	"demo_rec_freeze_solo",
	"demo_rec_freeze_net",
	"demo_rec_workshop_flight",
	"demo_rec_editor_test",
]


func should_record_demo(is_duel: bool, is_network: bool, is_workshop_flight: bool = false, is_editor_test: bool = false, is_freeze_tag: bool = false) -> bool:
	if not demos_enabled:
		return false
	if is_editor_test:
		return demo_rec_editor_test
	if is_workshop_flight:
		return demo_rec_workshop_flight
	if is_freeze_tag:
		return demo_rec_freeze_net if is_network else demo_rec_freeze_solo
	if is_duel:
		return demo_rec_duel_net if is_network else demo_rec_duel_solo
	return demo_rec_football_net if is_network else demo_rec_football_solo


## Обновляет настройку автозаписи повторов и уведомляет экраны настроек/повторов.
func set_demo_record_flag(prop_name: String, enabled: bool) -> void:
	if prop_name == "demos_enabled":
		demos_enabled = enabled
	elif prop_name in DEMO_REC_FLAG_PROPS:
		set(prop_name, enabled)
	else:
		return
	save_settings()
	demo_record_settings_changed.emit()


## Возвращает число включённых флагов автозаписи (0..8).
func get_demo_record_active_count() -> int:
	var cnt: int = 0
	for prop_name: String in DEMO_REC_FLAG_PROPS:
		if bool(get(prop_name)):
			cnt += 1
	return cnt

## Геттер-обёртка опций одиночной игры (ТЗ Задача 7.1)
## Возвращает true только в одиночном режиме без сети, иначе всегда false.
func solo_opt(option_name: String) -> bool:
	if not is_solo_mode:
		return false
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		var nm: Node = tree.root.get_node_or_null("/root/NetworkManager")
		if nm and nm.get("is_network_active"):
			return false
	match option_name:
		"infinite_hp": return solo_infinite_hp
	return false

const DEFAULT_SFX_VOLUMES := {
	"ball_bounce": 0.3,
	"ball_dropped": 0.3,
	"ball_knockout_pop": 0.3,
	"ball_lost": 0.3,
	"ball_steal": 0.3,
	"countdown_go": 0.3,
	"countdown_tick": 0.3,
	"damage_hit": 0.3,
	"door_denied": 0.3,
	"door_despawn": 0.3,
	"door_pass": 0.3,
	"door_spawn": 0.3,
	"drone_arm": 0.3,
	"drone_explosion": 0.3,
	"drone_flyby": 0.3,
	"drone_motor_loop": 0.5,
	"drone_respawn": 0.3,
	"duel_touch_kill": 0.3,
	"goal_scored": 0.3,
	"lobby_chat_ping": 0.3,
	"match_chat_ping": 0.3,
	"match_defeat": 0.3,
	"match_overtime": 0.3,
	"match_victory": 0.3,
	"match_whistle": 0.3,
	"pass_receive": 0.3,
	"pass_send": 0.3,
	"teleport_whoosh": 0.3,
	"ui_back": 0.3,
	"ui_click": 0.3,
	"ui_confirm": 0.3,
	"ui_error": 0.3,
	"ui_hover": 0.3,
}

func _apply_default_audio_volumes() -> void:
	volume_master = float(DEFAULT_AUDIO_BUS_VOLUMES["master"])
	volume_sfx = float(DEFAULT_AUDIO_BUS_VOLUMES["sfx"])
	volume_music = float(DEFAULT_AUDIO_BUS_VOLUMES["music"])
	volume_motors = float(DEFAULT_AUDIO_BUS_VOLUMES["motors"])
	volume_ui = float(DEFAULT_AUDIO_BUS_VOLUMES["ui"])
	volume_drone_local = float(DEFAULT_AUDIO_BUS_VOLUMES["drone_local"])
	volume_drone_ally = float(DEFAULT_AUDIO_BUS_VOLUMES["drone_ally"])
	volume_drone_enemy = float(DEFAULT_AUDIO_BUS_VOLUMES["drone_enemy"])
	sfx_volumes = DEFAULT_SFX_VOLUMES.duplicate()

func _is_legacy_v3_untouched_audio() -> bool:
	for v in [volume_master, volume_sfx, volume_music, volume_motors, volume_ui, volume_drone_local, volume_drone_ally, volume_drone_enemy]:
		if not is_equal_approx(float(v), 0.5):
			return false
	for k in sfx_volumes:
		if not is_equal_approx(float(sfx_volumes[k]), 0.5):
			return false
	return true

func get_default_volume(key: String) -> float:
	if key == "motor":
		key = "motors"
	if DEFAULT_AUDIO_BUS_VOLUMES.has(key):
		return float(DEFAULT_AUDIO_BUS_VOLUMES[key])
	return float(DEFAULT_SFX_VOLUMES.get(key, 0.3))

func get_volume(key: String) -> float:
	if key == "master":
		return volume_master
	if key == "sfx":
		return volume_sfx
	if key == "ui":
		return volume_ui
	if key == "music":
		return volume_music
	if key == "motors" or key == "motor":
		return volume_motors
	if key == "drone_local":
		return volume_drone_local
	if key == "drone_ally":
		return volume_drone_ally
	if key == "drone_enemy":
		return volume_drone_enemy
	var def_vol: float = float(DEFAULT_SFX_VOLUMES.get(key, 0.3))
	return float(sfx_volumes.get(key, def_vol))

func set_volume(key: String, v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if key == "master":
		volume_master = v
		apply_audio_settings()
	elif key == "sfx":
		volume_sfx = v
		apply_audio_settings()
	elif key == "ui":
		volume_ui = v
		apply_audio_settings()
	elif key == "music":
		volume_music = v
		apply_audio_settings()
	elif key == "motors" or key == "motor":
		volume_motors = v
		apply_audio_settings()
	elif key == "drone_local":
		volume_drone_local = v
		apply_audio_settings()
	elif key == "drone_ally":
		volume_drone_ally = v
		apply_audio_settings()
	elif key == "drone_enemy":
		volume_drone_enemy = v
		apply_audio_settings()
	else:
		sfx_volumes[key] = v
	_save_deferred()

func set_propeller_sound_index(idx: int) -> void:
	propeller_sound_index = clampi(idx, 0, 9)
	propeller_sound_changed.emit(propeller_sound_index)
	_save_deferred()

static func get_current_formatted_time() -> String:
	var dt = Time.get_datetime_dict_from_system()
	return "%02d.%02d.%04d %02d:%02d" % [dt.day, dt.month, dt.year, dt.hour, dt.minute]

func ensure_user_drone_sounds_dir() -> String:
	var global_path = ProjectSettings.globalize_path(USER_DRONE_SOUNDS_DIR)
	if not DirAccess.dir_exists_absolute(global_path):
		DirAccess.make_dir_recursive_absolute(global_path)
	return global_path

func get_flight_sound_profile() -> Dictionary:
	return flight_sound_profile.duplicate(true)

func set_flight_sound_profile(p: Dictionary) -> void:
	for k in p:
		flight_sound_profile[k] = p[k]
	_save_deferred()
	flight_sound_profile_changed.emit(flight_sound_profile)

func get_flight_sound_templates() -> Dictionary:
	return flight_sound_templates.duplicate(true)

func save_flight_sound_template(t_name: String, params: Dictionary) -> void:
	var clean = t_name.strip_edges()
	if clean.is_empty():
		return
	var now_str = get_current_formatted_time()
	var created = now_str
	if flight_sound_templates.has(clean) and flight_sound_templates[clean] is Dictionary:
		created = flight_sound_templates[clean].get("created_at", now_str)
	var entry = {
		"name": clean,
		"created_at": created,
		"modified_at": now_str,
		"params": params.duplicate(true)
	}
	flight_sound_templates[clean] = entry
	flight_sound_profile = params.duplicate(true)
	flight_sound_profile["template_name"] = clean
	save_settings()
	flight_sound_profile_changed.emit(flight_sound_profile)

func delete_flight_sound_template(t_name: String) -> void:
	if flight_sound_templates.has(t_name):
		flight_sound_templates.erase(t_name)
		save_settings()

static func export_preset_code(params: Dictionary) -> String:
	var clean = params.duplicate(true)
	var json_str = JSON.stringify(clean)
	var b64 = Marshalls.utf8_to_base64(json_str)
	return "OBIFPV:" + b64

static func import_preset_code(code_str: String) -> Dictionary:
	var s = code_str.strip_edges()
	if s.begins_with("OBIFPV:"):
		s = s.substr(7).strip_edges()
	var json_str = Marshalls.base64_to_utf8(s)
	if json_str.is_empty():
		json_str = code_str
	var p = JSON.parse_string(json_str)
	if p is Dictionary and (p.has("min_pitch") or p.has("motor_volume") or p.has("template_name")):
		return p
	return {}

func set_sound_limiter_enabled(enabled: bool) -> void:
	sound_limiter_enabled = enabled
	apply_audio_settings()
	_save_deferred()

var _save_pending: bool = false

func _save_deferred() -> void:
	if not is_inside_tree():
		save_settings()
		return
	if _save_pending:
		return
	_save_pending = true
	await get_tree().create_timer(0.5, true, false, true).timeout
	_save_pending = false
	save_settings()

func _ensure_drone_buses() -> void:
	_ensure_bus("UI", "Master")
	_ensure_bus("SFX", "Master")
	_ensure_bus("Motors", "Master")
	_ensure_bus("Music", "Master")
	_ensure_bus("DroneLocal", "Motors")
	_ensure_bus("DroneAlly", "Motors")
	_ensure_bus("DroneEnemy", "Motors")
	_ensure_bus("DronePreview", "Master")
	if AudioServer.get_bus_index("DroneOccluded") >= 0:
		_ensure_bus("DroneOccluded", "Motors")

func _ensure_bus(bus_name: String, send_bus: String = "Master") -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
	var target := send_bus if AudioServer.get_bus_index(send_bus) >= 0 else "Master"
	var target_idx := AudioServer.get_bus_index(target)
	if target_idx >= 0 and target_idx > idx:
		AudioServer.move_bus(target_idx, idx)
		idx = AudioServer.get_bus_index(bus_name)
	if AudioServer.get_bus_send(idx) != target:
		AudioServer.set_bus_send(idx, target)

func apply_audio_settings() -> void:
	_ensure_drone_buses()
	_set_bus_vol("Master", volume_master)
	_set_bus_vol("SFX", volume_sfx)
	_set_bus_vol("Music", volume_music)
	_set_bus_vol("Motors", volume_motors)
	_set_bus_vol("UI", volume_ui)
	apply_drone_bus_volumes()

	for b_name in ["DroneLocal", "DroneAlly", "DroneEnemy", "DronePreview"]:
		var b_idx = AudioServer.get_bus_index(b_name)
		if b_idx >= 0:
			for e in AudioServer.get_bus_effect_count(b_idx):
				var fx = AudioServer.get_bus_effect(b_idx, e)
				if fx is AudioEffectLimiter:
					AudioServer.set_bus_effect_enabled(b_idx, e, sound_limiter_enabled)

func apply_drone_bus_volumes() -> void:
	_set_bus_vol("DroneLocal", volume_drone_local)
	_set_bus_vol("DroneAlly", volume_drone_ally)
	_set_bus_vol("DroneEnemy", volume_drone_enemy)
	if AudioServer.get_bus_index("DroneOccluded") >= 0:
		_set_bus_vol("DroneOccluded", volume_drone_enemy)

func _set_bus_vol(bus_name: String, vol_linear: float) -> void:
	var idx = AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		var clamped = clampf(vol_linear, 0.0, 1.0)
		if clamped <= 0.001:
			AudioServer.set_bus_mute(idx, true)
			AudioServer.set_bus_volume_db(idx, -80.0)
		else:
			AudioServer.set_bus_mute(idx, false)
			var sfx = get_node_or_null("/root/SfxService")
			var db: float
			if sfx and sfx.has_method("volume_slider_to_db"):
				db = sfx.volume_slider_to_db(clamped)
			else:
				db = linear_to_db(clamped / 0.50) if clamped <= 0.50 else ((clamped - 0.50) / 0.50 * 10.0)
			if bus_name in ["DroneLocal", "DroneAlly", "DroneEnemy", "DroneOccluded"]:
				if sfx and sfx.has_method("get_pause_duck_db"):
					db += float(sfx.get_pause_duck_db())
			AudioServer.set_bus_volume_db(idx, db)


func get_calibration_range_dict() -> Dictionary:
	return {
		"thr_min": range_thr_min,
		"thr_center": range_thr_center,
		"thr_max": range_thr_max,
		"yaw_min": range_yaw_min,
		"yaw_center": range_yaw_center,
		"yaw_max": range_yaw_max,
		"pit_min": range_pit_min,
		"pit_center": range_pit_center,
		"pit_max": range_pit_max,
		"rol_min": range_rol_min,
		"rol_center": range_rol_center,
		"rol_max": range_rol_max,
	}

func set_calibration_range_dict(d: Dictionary, save_now: bool = true) -> void:
	range_thr_min = clampf(float(d.get("thr_min", range_thr_min)), -1.0, 1.0)
	range_thr_center = clampf(float(d.get("thr_center", range_thr_center)), -1.0, 1.0)
	range_thr_max = clampf(float(d.get("thr_max", range_thr_max)), -1.0, 1.0)
	range_yaw_min = clampf(float(d.get("yaw_min", range_yaw_min)), -1.0, 1.0)
	range_yaw_center = clampf(float(d.get("yaw_center", range_yaw_center)), -1.0, 1.0)
	range_yaw_max = clampf(float(d.get("yaw_max", range_yaw_max)), -1.0, 1.0)
	range_pit_min = clampf(float(d.get("pit_min", range_pit_min)), -1.0, 1.0)
	range_pit_center = clampf(float(d.get("pit_center", range_pit_center)), -1.0, 1.0)
	range_pit_max = clampf(float(d.get("pit_max", range_pit_max)), -1.0, 1.0)
	range_rol_min = clampf(float(d.get("rol_min", range_rol_min)), -1.0, 1.0)
	range_rol_center = clampf(float(d.get("rol_center", range_rol_center)), -1.0, 1.0)
	range_rol_max = clampf(float(d.get("rol_max", range_rol_max)), -1.0, 1.0)
	if save_now:
		save_settings()
	calibration_changed.emit()

func reset_calibration_range(save_now: bool = true) -> void:
	range_thr_min = -1.0
	range_thr_center = 0.0
	range_thr_max = 1.0
	range_yaw_min = -1.0
	range_yaw_center = 0.0
	range_yaw_max = 1.0
	range_pit_min = -1.0
	range_pit_center = 0.0
	range_pit_max = 1.0
	range_rol_min = -1.0
	range_rol_center = 0.0
	range_rol_max = 1.0
	if save_now:
		save_settings()
		calibration_changed.emit()

func get_default_kbm_flight_bindings() -> Dictionary:
	return {
		"recenter": KEY_SPACE,
		"yaw_strong_l": KEY_S,
		"yaw_strong_r": KEY_D,
		"yaw_weak_l": KEY_A,
		"yaw_weak_r": KEY_F,
		"thr_up": KEY_W,
		"thr_down": KEY_SHIFT,
		"thr_cut": KEY_X,
	}

func reset_kbm_to_defaults(save_now: bool = true) -> void:
	kbm_enabled_mode = 0
	kbm_mouse_method = 0
	kbm_axis_scheme = 0
	kbm_mouse_sens = 1.0
	kbm_mouse_sens_x = 1.0
	kbm_mouse_sens_y = 1.0
	kbm_sens_roll = 1.0
	kbm_sens_pitch = 1.0
	kbm_sens_yaw = 1.0
	kbm_sens_throttle = 1.0
	kbm_auto_center = 2.5
	kbm_throttle_mode = 0
	kbm_invert_pitch = false
	kbm_invert_roll = false
	kbm_invert_yaw = false
	kbm_invert_throttle = false
	kbm_preset = KBM_PRESET_SQUARE_ASDF
	kbm_square_size_cm = 10.0
	kbm_mouse_dpi = 800
	kbm_square_calibrated_px = 0.0
	kbm_mouse_deadzone = 0.02
	kbm_show_square_hud = true
	kbm_yaw_strong = 1.0
	kbm_yaw_weak = 0.35
	kbm_yaw_ramp_speed = 20.0
	kbm_wheel_steps_full = 10
	kbm_throttle_smooth_ms = 35.0
	kbm_flight_bindings = get_default_kbm_flight_bindings()
	if save_now:
		save_settings()
	kbm_settings_changed.emit()

func apply_kbm_preset(preset_id: int, save_now: bool = true) -> void:
	kbm_preset = clampi(preset_id, KBM_PRESET_SQUARE_ASDF, KBM_PRESET_FPS_IMPULSE)
	kbm_mouse_method = 1 if kbm_preset == KBM_PRESET_FPS_IMPULSE else 0
	if save_now:
		save_settings()
	kbm_settings_changed.emit()

func reset_to_default_calibration() -> void:
	axis_throttle = 1
	inv_throttle = true
	throttle_half_range = OS.get_name() == "Linux"
	axis_yaw = 0
	inv_yaw = false
	axis_pitch = 3
	inv_pitch = true
	axis_roll = 2
	inv_roll = true
	stick_mode = 2
	calibrated = false
	calibrated_guid = ""
	reset_calibration_range(false)
	save_settings()
	calibration_changed.emit()

func apply_calibration(thr_axis: int, thr_inv: bool, yaw_axis: int, yaw_inv: bool, pit_axis: int, pit_inv: bool, rol_axis: int, rol_inv: bool, guid: String = "", thr_half: bool = false) -> void:
	axis_throttle = thr_axis
	inv_throttle = thr_inv
	throttle_half_range = thr_half
	axis_yaw = yaw_axis
	inv_yaw = yaw_inv
	axis_pitch = pit_axis
	inv_pitch = pit_inv
	axis_roll = rol_axis
	inv_roll = rol_inv
	calibrated = true
	if guid != "":
		device_guid = guid
		calibrated_guid = guid
	save_settings()
	calibration_changed.emit()

func set_link_roll_pitch(linked: bool) -> void:
	link_roll_pitch = linked
	if link_roll_pitch:
		rate_profile.pitch = rate_profile.roll
	else:
		rate_profile.pitch = rate_profile.roll.duplicate_config()
	profile_changed.emit(rate_profile)

func apply_preset(preset_name: String) -> void:
	if not presets.has(preset_name):
		return
	var p_data = presets[preset_name]
	var prev_rate_type: int = rate_profile.rate_type if rate_profile else RateProfile.RateType.BETAFLIGHT
	rate_profile.profile_name = preset_name
	rate_profile.rate_type = int(p_data.get("rate_type", prev_rate_type))
	rate_profile.roll = RateAxisConfig.from_dict(p_data.get("roll", {}))
	rate_profile.yaw = RateAxisConfig.from_dict(p_data.get("yaw", {}))

	if link_roll_pitch:
		rate_profile.pitch = rate_profile.roll
	else:
		rate_profile.pitch = RateAxisConfig.from_dict(p_data.get("pitch", {}))

	_sync_deadzone_to_rate_profile()
	profile_changed.emit(rate_profile)

## Маппинг 3 простых ползунков для новичков (0..1) в параметры Actual Rates и кривой газа
static func compute_simple_rates_mapping(rotation_speed: float, center_softness: float, throttle_feel: float) -> Dictionary:
	var s_speed: float = clampf(rotation_speed, 0.0, 1.0)
	var s_soft: float = clampf(center_softness, 0.0, 1.0)
	var s_thr: float = clampf(throttle_feel, 0.0, 1.0)

	var max_rate: float = roundf(lerpf(250.0, 950.0, s_speed))
	var yaw_max: float = maxf(200.0, roundf(max_rate * 0.85))
	var base_center: float = lerpf(80.0, 260.0, s_speed)
	var center_rate: float = roundf(clampf(base_center * lerpf(1.15, 0.55, s_soft), 40.0, max_rate))
	var yaw_center: float = roundf(clampf(center_rate * 0.90, 40.0, yaw_max))
	var expo: float = snappedf(lerpf(0.0, 0.65, s_soft), 0.01)
	var thr_mid: int = int(roundi(lerpf(35.0, 55.0, s_thr)))
	var thr_expo: int = int(roundi(lerpf(60.0, 0.0, s_thr)))

	return {
		"actual_center_rate": center_rate,
		"actual_max_rate": max_rate,
		"actual_expo": expo,
		"yaw_actual_center_rate": yaw_center,
		"yaw_actual_max_rate": yaw_max,
		"yaw_actual_expo": expo,
		"throttle_mid": thr_mid,
		"throttle_expo": thr_expo
	}

func apply_simple_rates(rotation_speed: float, center_softness: float, throttle_feel: float, do_save: bool = true) -> void:
	simple_rotation_speed = clampf(rotation_speed, 0.0, 1.0)
	simple_center_softness = clampf(center_softness, 0.0, 1.0)
	simple_throttle_feel = clampf(throttle_feel, 0.0, 1.0)
	var mapped: Dictionary = compute_simple_rates_mapping(simple_rotation_speed, simple_center_softness, simple_throttle_feel)

	if rate_profile == null:
		rate_profile = RateProfile.new()
	rate_profile.rate_type = RateProfile.RateType.ACTUAL
	if rate_profile.roll:
		rate_profile.roll.actual_center_rate = float(mapped["actual_center_rate"])
		rate_profile.roll.actual_max_rate = float(mapped["actual_max_rate"])
		rate_profile.roll.actual_expo = float(mapped["actual_expo"])
	if rate_profile.pitch:
		rate_profile.pitch.actual_center_rate = float(mapped["actual_center_rate"])
		rate_profile.pitch.actual_max_rate = float(mapped["actual_max_rate"])
		rate_profile.pitch.actual_expo = float(mapped["actual_expo"])
	if rate_profile.yaw:
		rate_profile.yaw.actual_center_rate = float(mapped["yaw_actual_center_rate"])
		rate_profile.yaw.actual_max_rate = float(mapped["yaw_actual_max_rate"])
		rate_profile.yaw.actual_expo = float(mapped["yaw_actual_expo"])

	throttle_mid = int(mapped["throttle_mid"])
	throttle_expo = int(mapped["throttle_expo"])

	if do_save:
		save_settings()
		profile_changed.emit(rate_profile)
		calibration_changed.emit()

func set_rates_simple_mode(enabled: bool, do_save: bool = true) -> void:
	rates_simple_mode = enabled
	if enabled:
		apply_simple_rates(simple_rotation_speed, simple_center_softness, simple_throttle_feel, do_save)
	elif do_save:
		save_settings()
		profile_changed.emit(rate_profile)

func set_rate_type(p_rate_type: int, do_save: bool = true) -> void:
	if rate_profile == null:
		rate_profile = RateProfile.new()
	rate_profile.rate_type = clampi(p_rate_type, RateProfile.RateType.BETAFLIGHT, RateProfile.RateType.ACTUAL)
	if do_save:
		save_settings()
		profile_changed.emit(rate_profile)

func reset_to_default_rates() -> void:
	if presets.has("Betaflight (Default)"):
		apply_preset("Betaflight (Default)")
	elif presets.has("Default"):
		apply_preset("Default")
	elif presets.size() > 0:
		apply_preset(presets.keys()[0])
	_sync_deadzone_to_rate_profile()

# ==============================================================================
# Выбор стороны/класса для одиночной игры (ТЗ 5.2)
# Хранится во временном состоянии — сбрасывается после считывания map.gd.
# ==============================================================================

var _pending_solo_team: String = "blue"
var _pending_solo_mode: int = 0
var _solo_selection_made: bool = false

## Установить ожидающий выбор (вызывает SoloSetupScreen через main_menu.gd)
func set_pending_solo(team: String, mode_idx: int = 0, _class_def = null) -> void:
	_pending_solo_team = team
	_pending_solo_mode = mode_idx
	selected_mode = mode_idx
	_solo_selection_made = true

## Проверить ожидающий выбор без сброса
func peek_pending_solo() -> Dictionary:
	return {
		"team": _pending_solo_team,
		"mode": _pending_solo_mode,
		"class_def": null,
		"selected": _solo_selection_made
	}

## Получить и сбросить выбор
func consume_pending_solo() -> Dictionary:
	var result = {
		"team": _pending_solo_team,
		"mode": _pending_solo_mode,
		"class_def": null,
		"selected": _solo_selection_made
	}
	_pending_solo_team = "blue"
	_pending_solo_mode = 0
	_solo_selection_made = false
	return result

# ==============================================================================
# Управление пользовательскими профилями рейтов (ТЗ Раздел 2)
# ==============================================================================

## Сохранить текущий rate_profile под именем в user://settings.cfg
func save_rate_profile(p_name: String) -> void:
	var clean_name = p_name.strip_edges()
	if clean_name.is_empty():
		return
	var cfg = ConfigFile.new()
	cfg.load(save_path)
	var prof_dict = rate_profile.to_dict()
	prof_dict["profile_name"] = clean_name
	cfg.set_value("rate_profiles", clean_name, prof_dict)
	cfg.save(save_path)

## Загрузить список сохраненных имен профилей
func load_rate_profiles() -> Array[String]:
	var result: Array[String] = []
	var cfg = ConfigFile.new()
	if cfg.load(save_path) == OK:
		if cfg.has_section("rate_profiles"):
			for key in cfg.get_section_keys("rate_profiles"):
				result.append(str(key))
	return result

## Применить профиль по имени (из сохраненных)
func apply_saved_rate_profile(p_name: String) -> bool:
	var cfg = ConfigFile.new()
	if cfg.load(save_path) == OK:
		if cfg.has_section_key("rate_profiles", p_name):
			var d = cfg.get_value("rate_profiles", p_name, {})
			if d is Dictionary:
				rate_profile = RateProfile.from_dict(d)
				_sync_deadzone_to_rate_profile()
				save_settings()
				profile_changed.emit(rate_profile)
				return true
	return false

## Удалить сохраненный профиль
func delete_rate_profile(p_name: String) -> void:
	var cfg = ConfigFile.new()
	if cfg.load(save_path) == OK:
		if cfg.has_section_key("rate_profiles", p_name):
			cfg.erase_section_key("rate_profiles", p_name)
			cfg.save(save_path)

func get_resolved_demos_dir() -> String:
	var d := demos_dir.strip_edges()
	if d.is_empty():
		d = "user://demos"
	var abs_dir := ProjectSettings.globalize_path(d)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)
	return d

func get_marker_alpha(dist: float, near_d: float = 8.0, far_d: float = 75.0, min_a: float = 0.25) -> float:
	if not marker_adaptive_alpha:
		return clampf(marker_static_alpha, 0.1, 1.0)
	var t: float = clampf((dist - near_d) / maxf(1.0, far_d - near_d), 0.0, 1.0)
	return lerpf(1.0, min_a, pow(t, 0.85))

func get_custom_marker_path(kind: int) -> String:
	if kind == 1:
		return custom_marker_team_ball
	if kind == 2:
		return custom_marker_enemy_ball
	if kind == 3:
		return custom_crosshair_path
	return custom_marker_free_ball

func _set_custom_marker_path(kind: int, path: String) -> void:
	if kind == 1:
		custom_marker_team_ball = path
	elif kind == 2:
		custom_marker_enemy_ball = path
	elif kind == 3:
		custom_crosshair_path = path
	else:
		custom_marker_free_ball = path

func get_custom_marker_texture(kind: int) -> Texture2D:
	return _custom_marker_textures.get(kind, null) as Texture2D

func get_custom_crosshair_texture() -> Texture2D:
	return _custom_marker_textures.get(3, null) as Texture2D

func _reload_custom_marker_textures() -> void:
	_custom_marker_textures.clear()
	for k: int in [0, 1, 2, 3]:
		var p: String = get_custom_marker_path(k)
		if p.is_empty() or not FileAccess.file_exists(p):
			if not p.is_empty():
				_set_custom_marker_path(k, "")
			continue
		var img := Image.load_from_file(p)
		if img == null or img.is_empty():
			_set_custom_marker_path(k, "")
			continue
		_custom_marker_textures[k] = ImageTexture.create_from_image(img)

func set_custom_marker_from_file(kind: int, src_path: String) -> String:
	if not FileAccess.file_exists(src_path):
		return I18nScript.t("File not found.")
	var ext: String = src_path.get_extension().to_lower()
	if not (ext in CUSTOM_MARKER_EXTS):
		return I18nScript.t("Invalid format (.%s). Only PNG, JPG, JPEG, WEBP are allowed.") % ext
	var fa := FileAccess.open(src_path, FileAccess.READ)
	if fa == null:
		return I18nScript.t("Failed to open file.")
	var sz: int = fa.get_length()
	fa.close()
	if sz <= 0:
		return I18nScript.t("File is empty.")
	if sz > CUSTOM_MARKER_MAX_BYTES:
		return I18nScript.t("File is too large (%d KB). Maximum is 512 KB.") % ceili(float(sz) / 1024.0)
	var img := Image.load_from_file(src_path)
	if img == null or img.is_empty():
		return I18nScript.t("Failed to read image. Make sure the file is not corrupted.")
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w < CUSTOM_MARKER_MIN_PX or h < CUSTOM_MARKER_MIN_PX:
		return I18nScript.t("Image is too small (%dx%d). Minimum is 16x16 px.") % [w, h]
	if w > CUSTOM_MARKER_MAX_PX or h > CUSTOM_MARKER_MAX_PX:
		return I18nScript.t("Image is too large (%dx%d). Maximum is 512x512 px.") % [w, h]

	var abs_dir: String = ProjectSettings.globalize_path(CUSTOM_MARKER_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)
	var dst_name: String = "crosshair.png" if kind == 3 else ("marker_%d.png" % kind)
	var dst_path: String = "%s/%s" % [CUSTOM_MARKER_DIR, dst_name]
	if img.save_png(dst_path) != OK:
		return I18nScript.t("Failed to save image to profile.")

	_set_custom_marker_path(kind, dst_path)
	_custom_marker_textures[kind] = ImageTexture.create_from_image(img)
	save_settings()
	crosshair_changed.emit()
	return ""

func clear_custom_marker(kind: int, emit_signal: bool = true) -> void:
	var old_path: String = get_custom_marker_path(kind)
	if not old_path.is_empty() and FileAccess.file_exists(old_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(old_path))
	_set_custom_marker_path(kind, "")
	_custom_marker_textures.erase(kind)
	if emit_signal:
		save_settings()
		crosshair_changed.emit()


func set_avatar_ally_display_mode(mode: int) -> void:
	var clamped: int = clampi(mode, AVATAR_ALLY_NICK_AND_AVATAR, AVATAR_ALLY_HIDE)
	if avatar_ally_display_mode == clamped:
		return
	avatar_ally_display_mode = clamped
	save_settings()
	avatar_settings_changed.emit()


func set_avatar_show_enemy(enabled: bool) -> void:
	if avatar_show_enemy == enabled:
		return
	avatar_show_enemy = enabled
	save_settings()
	avatar_settings_changed.emit()


func set_avatar_overhead_scale(scale_val: float) -> void:
	var clamped: float = clampf(scale_val, 0.6, 1.6)
	if is_equal_approx(avatar_overhead_scale, clamped):
		return
	avatar_overhead_scale = clamped
	save_settings()
	avatar_settings_changed.emit()


func set_ball_carrier_icon_scale(scale_val: float) -> void:
	var clamped: float = clampf(scale_val, 0.4, 1.8)
	if is_equal_approx(ball_carrier_icon_scale, clamped):
		return
	ball_carrier_icon_scale = clamped
	save_settings()
	avatar_settings_changed.emit()


func notify_local_avatar_changed() -> void:
	avatar_settings_changed.emit()
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	if nm != null and nm.has_method("notify_local_avatar_changed"):
		nm.notify_local_avatar_changed()
