class_name DemoViewer extends Node3D
const I18nScript = preload("res://scripts/core/i18n.gd")

# ==============================================================================
# DemoViewer: Полнофункциональный плеер реплеев (демок) в стиле CS2
# 1-е лицо, 3-е лицо, свободный полёт, интерполяция, перемотка, кручение винтов
# ==============================================================================

static var pending_demo_path: String = ""

const DemoFormatScript = preload("res://scripts/demo/demo_format.gd")
const DemoHudScript = preload("res://scripts/ui/demo_hud.gd")
const DroneModelBuilderScript = preload("res://scripts/drone/drone_model_builder.gd")
const NetScoreboardScript = preload("res://scripts/ui/net_scoreboard.gd")
const FacilityPanelTranspShader = preload("res://shaders/facility_panel_transparent.gdshader")
const GameRules = preload("res://autoload/game_rules.gd")
const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const ArenaThemes = preload("res://scripts/maps/arena_themes.gd")
const LoadingOverlayScript = preload("res://scripts/ui/loading_overlay.gd")
const LensPostFXScript = preload("res://scripts/fx/lens_post_fx.gd")
const FreezeIceSphereScript = preload("res://scripts/world/freeze_ice_sphere.gd")

enum CamMode {
	FIRST_PERSON, # 1-е лицо наблюдаемого игрока (с прицелом и его стиками)
	THIRD_PERSON, # 3-е лицо (обзорная камера за дроном)
	FREE_FLY      # Свободный полёт по всей карте в любое время
}

var _cam_mode: CamMode = CamMode.FIRST_PERSON
var _meta: Dictionary = {}
var _ticks: Array = []
var _duration: float = 0.0

var _playback_time: float = 0.0
var _playback_speed: float = 1.0
var _is_paused: bool = false

var _cam: Camera3D = null
var _lens_fx: CanvasLayer = null
var _hud: Control = null
var _scoreboard: NetScoreboard = null
var _map_node: Node3D = null

# Дроны и мяч
var _ball_ghost: MeshInstance3D = null
var _interp_target_sticks: Vector4 = Vector4.ZERO
var _drone_nodes: Dictionary = {} # pid -> Node3D
var _drone_trails: Dictionary = {} # pid -> { "mesh": ImmediateMesh, "mi": MeshInstance3D, "col": Color, "col_light": Color }
var _drones_b_cache: Dictionary = {} # Переиспользуемый буфер для исключения аллокаций
var _roster: Array = []
var _roster_pids: Array[int] = []
var _target_pid: int = -1

# Свободная камера
const FREE_CAM_SPEED_MIN: float = DemoHudScript.FREE_CAM_SPEED_MIN
const FREE_CAM_SPEED_MAX: float = DemoHudScript.FREE_CAM_SPEED_MAX
const FREE_CAM_SPEED_DEFAULT: float = DemoHudScript.FREE_CAM_SPEED_DEFAULT
const FREE_CAM_SPEED_WHEEL_STEP: float = 5.0

var _free_cam_pos: Vector3 = Vector3(0.0, 10.0, 20.0)
var _free_cam_yaw: float = 0.0
var _free_cam_pitch: float = -0.2
var _free_cam_speed: float = FREE_CAM_SPEED_DEFAULT
var _is_mouse_captured: bool = false

# 3-е лицо сглаживание
var _chase_pos: Vector3 = Vector3.ZERO
var _chase_dir: Vector3 = Vector3.ZERO
var _chase_snap: bool = false
var _last_target_pos: Vector3 = Vector3.ZERO
var _free_cam_vel: Vector3 = Vector3.ZERO

# Кэширование для оптимизации FPS
var _doors_cache: Array = []
var _cur_tick_dict: Dictionary = {}
var _last_applied_tick_idx: int = 0
var _doors_initialized: bool = false
var _pattern_gates: Array[Dictionary] = []
var _pattern_tick_states: Array[Dictionary] = []
var _roster_by_pid: Dictionary = {}

# Прозрачность объектов карты
var _map_transparent: bool = false
var _orig_materials: Dictionary = {}
var _orig_cast_shadow: Dictionary = {}
var _default_transp_mat: StandardMaterial3D = null
var _transp_materials_cache: Dictionary = {}

# Режим Дуэли и полные траектории полёта за матч
const TRAJ_PALETTE: Array[Color] = [
	Color(0.15, 0.92, 1.0, 1.0),  # Ярко-голубой
	Color(1.0, 0.50, 0.12, 1.0),  # Ярко-оранжевый
	Color(0.25, 1.0, 0.35, 1.0),  # Неоново-зелёный
	Color(0.95, 0.25, 0.90, 1.0), # Пурпурный
	Color(1.0, 0.92, 0.18, 1.0),  # Солнечно-жёлтый
	Color(0.60, 0.40, 1.0, 1.0),  # Фиолетовый
	Color(1.0, 0.25, 0.35, 1.0),  # Алый
	Color(0.20, 0.95, 0.75, 1.0)  # Бирюзовый
]
var _is_duel: bool = false
var _is_freeze: bool = false
var _freeze_round_idx: int = 1
var _freeze_max_rounds: int = 6
var _freeze_hunter_team: String = "blue"
var _freeze_frozen_pids: Dictionary = {}
var _show_duel_zone: bool = true
var _duel_zone_mesh: MeshInstance3D = null
var _duel_zone_mat: ShaderMaterial = null
var _duel_p_teams: Dictionary = {}
var _duel_p_scores: Dictionary = {}
var _show_trajectories: bool = false
var _traj_colors: Dictionary = {} # pid -> Color
var _traj_meshes: Dictionary = {} # pid -> { "mi": MeshInstance3D, "mat": ShaderMaterial }
var _traj_shader: Shader = null

# Подтверждение выхода
var _confirm_exit_panel: Control = null
var _was_paused_before_confirm: bool = false

func _ready() -> void:
	set_process(false)
	set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().use_occlusion_culling = false
	# Отключаем физическую интерполяцию для плеера демок (устраняет спам WARNING и TOO_MANY_WARNINGS)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = 90.0
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_cam)

	_lens_fx = LensPostFXScript.new()
	_lens_fx.name = "LensPostFX"
	add_child(_lens_fx)
	_update_lens_fx_state()

	var hud_layer = CanvasLayer.new()
	hud_layer.name = "DemoHudLayer"
	hud_layer.layer = 100
	add_child(hud_layer)

	_hud = DemoHudScript.new(self)
	_hud.seek_requested.connect(_on_seek)
	_hud.play_pause_toggled.connect(func(_p): _toggle_pause())
	_hud.speed_changed.connect(func(sp: float) -> void: _playback_speed = clampf(sp, DemoHudScript.PLAYBACK_SPEED_MIN, DemoHudScript.PLAYBACK_SPEED_MAX))
	_hud.player_selected.connect(_select_player)
	_hud.camera_mode_toggled.connect(_cycle_camera_mode)
	_hud.exit_requested.connect(_open_exit_confirm)
	_hud.free_cam_speed_changed.connect(_on_hud_free_cam_speed_changed)
	_hud.fov_changed.connect(func(v): _cam.fov = v)
	_hud.transparent_objects_toggled.connect(_set_map_objects_transparent)
	_hud.trajectories_toggled.connect(_set_trajectories_visible)
	_hud.duel_zone_toggled.connect(_set_duel_zone_visible)
	var ss_trans = get_node_or_null("/root/SettingsService")
	if ss_trans:
		if ss_trans.has_signal("replay_transparency_changed"):
			ss_trans.replay_transparency_changed.connect(Callable(self, "_on_replay_transparency_changed"))
		if ss_trans.has_signal("zone_settings_changed"):
			ss_trans.zone_settings_changed.connect(Callable(self, "_apply_duel_zone_settings"))
	hud_layer.add_child(_hud)

	_scoreboard = NetScoreboardScript.new(false)
	_scoreboard.name = "DemoScoreboard"
	_scoreboard.visible = false
	hud_layer.add_child(_scoreboard)

	_confirm_exit_panel = _build_exit_confirm_dialog(hud_layer)

	if pending_demo_path == "":
		_load_failed(I18nScript.t("Replay path not specified"))
		return

	await LoadingOverlayScript.show_and_present(I18nScript.t("LOADING REPLAY"), I18nScript.t("Reading replay file..."), 10.0)
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return

	var dpath: String = pending_demo_path
	var res_v: Variant = await LoadingOverlayScript.run_threaded(
		func() -> Dictionary: return DemoFormatScript.read_full_demo(dpath),
		I18nScript.t("Reading and unpacking replay"),
		12.0,
		55.0
	)
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	var res: Dictionary = res_v if res_v is Dictionary else {}
	if not bool(res.get("ok", false)):
		_load_failed(str(res.get("err", I18nScript.t("File read error"))))
		return

	_meta = res.get("meta", {})
	_ticks = res.get("ticks", [])
	_duration = maxf(0.1, float(_meta.get("duration_sec", 1.0)))
	_roster = _meta.get("roster", [])
	_augment_roster_from_ticks()

	_is_freeze = bool(_meta.get("is_freeze_tag", false)) or int(_meta.get("play_mode", -1)) == int(GameRules.PlayMode.FREEZE_TAG) or str(_meta.get("mode_name", "")).to_lower().contains("freeze") or str(_meta.get("mode_name", "")).to_lower().contains("замороз")
	_is_duel = (not _is_freeze) and (bool(_meta.get("is_duel", false)) or str(_meta.get("mode_name", "")).to_lower().contains("duel") or str(_meta.get("mode_name", "")).to_lower().contains("дуэл") or int(_meta.get("blue_score", 0)) > 250 or int(_meta.get("orange_score", 0)) > 250)
	if _is_freeze:
		_freeze_max_rounds = maxi(1, int(_meta.get("max_rounds", GameRules.FREEZE_ROUNDS_DEFAULT)))
		_freeze_hunter_team = str(_meta.get("hunter_team", "blue"))
	elif _is_duel:
		_ensure_duel_role_swap_events()
	else:
		_ensure_football_goal_events()

	for i in range(_roster.size()):
		var r = _roster[i]
		var pid_val: int = int(r.get("pid", 0))
		_roster_pids.append(pid_val)
		_traj_colors[pid_val] = TRAJ_PALETTE[i % TRAJ_PALETTE.size()]
	if _roster_pids.size() > 0:
		_target_pid = _roster_pids[0]

	if _meta.has("fov"):
		_cam.fov = clampf(float(_meta.get("fov", 90.0)), 50.0, 130.0)

	LoadingOverlayScript.update_progress(56.0, I18nScript.t("Unpacking map data..."))
	var scene_ok: bool = await _build_scene()
	if not scene_ok or not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	LoadingOverlayScript.update_progress(95.0, I18nScript.t("Setting up replay interface..."))
	_hud.setup_demo(_meta, _is_duel, _traj_colors, _is_freeze)
	_hud.set_free_cam_speed(_free_cam_speed)
	_apply_tick_interpolated(_playback_time)
	LoadingOverlayScript.update_progress(100.0, I18nScript.t("Done!"))
	LoadingOverlayScript.hide_loading()
	set_process(true)
	set_process_unhandled_input(true)
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.info(&"AUDIO_UI", "demo_play_start", {"path": pending_demo_path, "ticks": _ticks.size(), "duration": snappedf(_duration, 0.1), "duel": _is_duel})

func _augment_roster_from_ticks() -> void:
	# Боты и люди равноправны: любой дрон из записи можно выбрать для просмотра,
	# даже если его нет в ростере (метаданные).
	var known: Dictionary = {}
	for r in _roster:
		known[int(r.get("pid", 0))] = r
	var seen: Dictionary = {}
	for tk in _ticks:
		for d in (tk.get("d", []) as Array):
			var pid: int = int(d.get("pid", 0))
			if seen.has(pid):
				continue
			seen[pid] = true
			if known.has(pid):
				if bool(d.get("bot", false)):
					known[pid]["is_bot"] = true
			else:
				var is_bot: bool = bool(d.get("bot", false)) or pid >= 9001
				var entry := {
					"pid": pid,
					"name": (I18nScript.t("Bot %d") % (pid - 9000)) if is_bot and pid > 9000 else (I18nScript.t("Bot %d") % pid if is_bot else I18nScript.t("Player %d") % pid),
					"team": str(d.get("team", "blue")),
					"class_id": "hybrid",
					"is_bot": is_bot
				}
				_roster.append(entry)
				known[pid] = entry

func _extract_demo_custom_map(meta_dict: Dictionary) -> Dictionary:
	var is_custom: bool = bool(meta_dict.get("is_custom_map", false))
	var custom_data: Dictionary = {}

	# Чтение сжатых данных карты
	if meta_dict.has("custom_map_zstd"):
		var z_bytes: PackedByteArray = meta_dict.get("custom_map_zstd", PackedByteArray())
		var raw_sz: int = int(meta_dict.get("custom_map_raw_size", 0))
		if not z_bytes.is_empty() and raw_sz > 0:
			var decomp := z_bytes.decompress(raw_sz, FileAccess.COMPRESSION_ZSTD)
			if decomp.size() == raw_sz:
				var parsed = bytes_to_var(decomp)
				if parsed is Dictionary:
					custom_data = parsed
					is_custom = true

	# Обратная совместимость с несжатыми данными в демках
	if custom_data.is_empty() and meta_dict.has("custom_map_data") and meta_dict["custom_map_data"] is Dictionary and not (meta_dict["custom_map_data"] as Dictionary).is_empty():
		custom_data = meta_dict["custom_map_data"]
		is_custom = true

	# Фоллбэк: загрузка по map_path
	if custom_data.is_empty():
		var p_path: String = str(meta_dict.get("map_path", ""))
		if p_path != "" and p_path != GameRules.MAP_PATH and FileAccess.file_exists(p_path):
			custom_data = CustomMapIO.opt_read_compiled(p_path)
			if custom_data.is_empty():
				custom_data = CustomMapIO.read_map(p_path)
			if not custom_data.is_empty():
				is_custom = true

	# Фоллбэк: если демка записана с нестандартным именем карты — ищем по имени
	if custom_data.is_empty():
		var m_name: String = str(meta_dict.get("map_name", ""))
		if m_name != "" and m_name != "Standard Arena" and m_name != "Стандартная арена" and m_name != "TestArena":
			for map_entry in CustomMapIO.list_maps():
				if str(map_entry.get("name", "")) == m_name:
					var found_p: String = str(map_entry.get("path", ""))
					if FileAccess.file_exists(found_p):
						custom_data = CustomMapIO.opt_read_compiled(found_p)
						if custom_data.is_empty():
							custom_data = CustomMapIO.read_map(found_p)
						if not custom_data.is_empty():
							is_custom = true
							break

	return {"is_custom": is_custom, "data": custom_data}

func _build_scene() -> bool:
	# 1. Построение карты
	var meta_snapshot: Dictionary = _meta
	var map_res_v: Variant = await LoadingOverlayScript.run_threaded(
		func() -> Dictionary: return _extract_demo_custom_map(meta_snapshot),
		I18nScript.t("Unpacking replay map"),
		56.0,
		64.0
	)
	if not is_inside_tree():
		return false
	var map_res: Dictionary = map_res_v if map_res_v is Dictionary else {}
	var is_custom: bool = bool(map_res.get("is_custom", false))
	var custom_data: Dictionary = map_res.get("data", {}) if map_res.get("data") is Dictionary else {}

	await LoadingOverlayScript.update_and_present(65.0, I18nScript.t("Building replay map and drones..."))
	if not is_inside_tree():
		return false

	if is_custom and not custom_data.is_empty():
		CustomMapIO.opt2_parts_setup(custom_data)

	var arena_scn: PackedScene = (await LoadingOverlayScript.load_resource_threaded(GameRules.MAP_PATH, I18nScript.t("Loading arena scene"), 64.0, 66.0)) as PackedScene
	if arena_scn == null or not is_inside_tree():
		return false
	_map_node = arena_scn.instantiate()
	_map_node.set("demo_mode", true)
	_map_node.set("duel_mode", _is_duel)
	_map_node.set("freeze_mode", _is_freeze)
	if is_custom and not custom_data.is_empty():
		_map_node.set("custom_mode", true)
		_map_node.set("defer_custom_build", true)
		_map_node.set("no_std_light", bool(custom_data.get("no_std_light", false)))
		_map_node.set("custom_objects", custom_data.get("objects", []))
		_map_node.set("custom_decals", custom_data.get("decals", []) if custom_data.get("decals") is Array else [])
		if _map_node.has_method("apply_custom_world_config"):
			_map_node.apply_custom_world_config(custom_data)
	add_child(_map_node)
	if is_custom and not custom_data.is_empty():
		var map_ok: bool = await CustomMapIO.build_all_async(_map_node, custom_data.get("objects", []), get_tree(), false, false, func(ratio: float, step_txt: String) -> void:
			LoadingOverlayScript.update_progress(65.0 + ratio * 17.0, step_txt)
		)
		if not map_ok or not is_inside_tree():
			return false
		var demo_decals: Array = _map_node.get("custom_decals") if _map_node.get("custom_decals") is Array else []
		if not demo_decals.is_empty():
			await CustomMapIO.build_decals_async(_map_node, demo_decals, get_tree(), false)
			if not is_inside_tree():
				return false
	_disable_map_collisions(_map_node)
	if _is_duel or _is_freeze:
		var obs_node = _map_node.get_node_or_null("Geometry/Obstacles")
		if obs_node:
			for ch in obs_node.get_children():
				if ch.name.begins_with("Pedestal") or ch.name.begins_with("BallSpawnMarker"):
					ch.visible = false
		var goals_node = _map_node.get_node_or_null("Goals")
		if goals_node:
			goals_node.visible = false

	if is_custom and not custom_data.is_empty() and custom_data.has("arena_themes") and custom_data["arena_themes"] is Dictionary:
		ArenaThemes.apply_map_themes(_map_node, custom_data["arena_themes"])
	if _map_node.is_inside_tree():
		var t_ref := _map_node.get_tree()
		_doors_cache = t_ref.get_nodes_in_group("airlock_doors")
		_doors_cache.append_array(t_ref.get_nodes_in_group("signal_gates"))
		_doors_cache.append_array(t_ref.get_nodes_in_group("pattern_gates"))
	else:
		_doors_cache = []

	# 2. Мяч
	var bm := SphereMesh.new()
	bm.radius = GameRules.BALL_RADIUS
	bm.height = GameRules.BALL_RADIUS * 2.0
	var bmat := ShaderMaterial.new()
	bmat.shader = load("res://shaders/soccer_ball_ghost.gdshader")
	bm.material = bmat

	_ball_ghost = MeshInstance3D.new()
	_ball_ghost.mesh = bm
	_ball_ghost.layers = 4
	_ball_ghost.visible = (not _is_duel) and (not _is_freeze)
	add_child(_ball_ghost)

	if _is_duel:
		_build_duel_zone_sphere()

	# 3. Модели дронов по ростеру
	var is_headless_dr: bool = DisplayServer.get_name() == "headless"
	var t_dr: int = Time.get_ticks_usec()
	for r in _roster:
		var pid: int = int(r.get("pid", 0))
		var cls: String = str(r.get("class_id", "hybrid"))
		var team: String = str(r.get("team", "blue"))
		var p_name: String = str(r.get("name", I18nScript.t("Player")))

		var g := Node3D.new()
		add_child(g)

		var model: Node3D = DroneModelBuilderScript.build(cls)
		var msc: float = DroneModelBuilderScript.get_class_scale(cls) * 1.5
		model.scale = Vector3(msc, msc, msc)
		g.add_child(model)

		var col: Color = Color(0.25, 0.65, 1.0) if team == "blue" else Color(1.0, 0.55, 0.15)
		if model.has_method("set_team_color"):
			model.set_team_color(col)
		DroneModelBuilderScript.apply_team_outline(model, team)
		g.set_meta("team", team)

		# Никнейм над дроном — top_level = true для строгой вертикали в мире
		var nick := Label3D.new()
		nick.name = "PlayerNickLabel"
		nick.text = p_name
		nick.font = preload("res://ui/fonts/Oswald-Bold.ttf")
		nick.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		nick.no_depth_test = true
		nick.render_priority = 10
		nick.pixel_size = 0.006
		nick.font_size = 46
		nick.modulate = col
		nick.outline_modulate = Color(0, 0, 0, 0.95)
		nick.outline_size = 8
		nick.top_level = true
		nick.visible = false
		g.add_child(nick)
		g.set_meta("nick", nick)

		# Значок несущего мяч над дроном — top_level = true для строгой вертикали в мире
		var b_ico := UIIcons.make_sprite_3d("ball_carrier", 0.014, Color.WHITE, true, 15, false)
		b_ico.name = "BallCarrierIcon"
		b_ico.top_level = true
		b_ico.visible = false
		g.add_child(b_ico)
		g.set_meta("ball_icon", b_ico)

		# Значок черепа над погибшим дроном — top_level = true для строгой вертикали в мире
		var skull := UIIcons.make_sprite_3d("skull", 0.015, Color(1.0, 0.35, 0.35), false, 12, false)
		skull.name = "SkullLabel"
		skull.top_level = true
		skull.visible = false
		g.add_child(skull)
		g.set_meta("skull", skull)

		if _is_freeze:
			var ice_sphere := FreezeIceSphereScript.new()
			ice_sphere.name = "DemoIceSphere"
			g.add_child(ice_sphere)
			if ice_sphere.has_method("set_rescue_rings_visible"):
				ice_sphere.set_rescue_rings_visible(false)
			g.set_meta("ice_sphere", ice_sphere)
			g.set_meta("was_frozen", false)

		# Шлейф полёта дрона (ImmediateMesh) — сохраняется на паузе и перемотке
		var trail_mesh := ImmediateMesh.new()
		var trail_mi := MeshInstance3D.new()
		trail_mi.name = "DemoDroneTrail_%d" % pid
		trail_mi.top_level = true
		trail_mi.mesh = trail_mesh
		trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tmat := StandardMaterial3D.new()
		tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tmat.vertex_color_use_as_albedo = true
		tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		trail_mi.material_override = tmat
		add_child(trail_mi)
		_drone_trails[pid] = {
			"mesh": trail_mesh,
			"mi": trail_mi,
			"col": col,
			"col_light": col.lightened(0.35)
		}

		_drone_nodes[pid] = g
		if not is_headless_dr and Time.get_ticks_usec() - t_dr >= 8000:
			await get_tree().process_frame
			if not is_inside_tree():
				return false
			t_dr = Time.get_ticks_usec()
	await LoadingOverlayScript.update_and_present(85.0, I18nScript.t("Building trajectories and objects..."))
	if not is_inside_tree():
		return false
	var traj_ok: bool = await _build_full_trajectories()
	if not traj_ok or not is_inside_tree():
		return false
	_init_pattern_evaluator()
	return true

func _process(delta: float) -> void:
	if not _is_paused:
		_playback_time += delta * _playback_speed
		if _playback_time >= _duration:
			_playback_time = _duration
			_is_paused = true

	_apply_tick_interpolated(_playback_time)
	_update_camera(delta)
	if _cam:
		_update_drone_trails(_cam.global_position)
	_update_full_trajectories_time(_playback_time)
	_update_hud_info()

func _unhandled_input(event: InputEvent) -> void:
	if _exiting or not is_inside_tree():
		return

	# Таблица результатов Tab (как в игре: при зажатии показывается, при отпускании скрывается)
	if event is InputEventKey and event.keycode == KEY_TAB:
		_show_scoreboard(event.pressed)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3 or event.keycode == KEY_H:
			if _hud and _hud.has_method("toggle_system_info"):
				_hud.toggle_system_info()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_P:
			_toggle_pause()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_V:
			_cycle_camera_mode()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode >= KEY_1 and event.keycode <= KEY_9:
			var idx = event.keycode - KEY_1
			if idx < _roster_pids.size():
				_select_player(_roster_pids[idx])
				get_viewport().set_input_as_handled()
				return
		elif event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_toggle_exit_confirm()
			return

	# Управление свободной камерой мышь + ПКМ
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_is_mouse_captured = mb.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _is_mouse_captured else Input.MOUSE_MODE_VISIBLE
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if _can_adjust_free_cam_speed_with_wheel(mb):
				var delta_spd: float = FREE_CAM_SPEED_WHEEL_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -FREE_CAM_SPEED_WHEEL_STEP
				_set_free_cam_speed(_free_cam_speed + delta_spd, true)
				var vp: Viewport = get_viewport()
				if vp:
					vp.set_input_as_handled()

	if event is InputEventMouseMotion and _is_mouse_captured and _cam_mode == CamMode.FREE_FLY:
		var mm := event as InputEventMouseMotion
		var rel: Vector2 = mm.screen_relative if mm.screen_relative != Vector2.ZERO else mm.relative
		_free_cam_yaw -= rel.x * 0.003
		_free_cam_pitch = clampf(_free_cam_pitch - rel.y * 0.003, -1.45, 1.45)

func _on_hud_free_cam_speed_changed(speed: float) -> void:
	_free_cam_speed = clampf(speed, FREE_CAM_SPEED_MIN, FREE_CAM_SPEED_MAX)

func _set_free_cam_speed(speed: float, sync_hud: bool = true) -> void:
	_free_cam_speed = clampf(speed, FREE_CAM_SPEED_MIN, FREE_CAM_SPEED_MAX)
	if sync_hud and _hud and _hud.has_method("set_free_cam_speed"):
		_hud.set_free_cam_speed(_free_cam_speed)

func _can_adjust_free_cam_speed_with_wheel(event: InputEventMouseButton) -> bool:
	if _confirm_exit_panel and _confirm_exit_panel.visible:
		return false
	if _is_mouse_captured:
		return true
	var vp: Viewport = get_viewport()
	if vp:
		var hovered: Control = vp.gui_get_hovered_control()
		if hovered != null:
			return false
	if _hud and _hud.has_method("is_point_over_settings_slider"):
		if _hud.is_point_over_settings_slider(event.position):
			return false
	return true

func _update_camera(delta: float) -> void:
	match _cam_mode:
		CamMode.FIRST_PERSON:
			var target_node = _drone_nodes.get(_target_pid)
			if target_node and is_instance_valid(target_node):
				var tilt_deg: float = float(_meta.get("camera_tilt", 25.0))
				var tilt_basis := Basis(Vector3.RIGHT, deg_to_rad(tilt_deg))
				_cam.global_position = target_node.global_position + target_node.global_transform.basis * Vector3(0.0, 0.05, -0.10)
				_cam.global_transform.basis = (target_node.global_transform.basis * tilt_basis).orthonormalized()
				# Скрываем корпус самого наблюдаемого дрона для чистого обзора
				_set_drone_model_visible(target_node, false)
			for pid in _drone_nodes:
				if pid != _target_pid:
					_set_drone_model_visible(_drone_nodes[pid], true)

		CamMode.THIRD_PERSON:
			for pid in _drone_nodes:
				_set_drone_model_visible(_drone_nodes[pid], true)
			var target_node = _drone_nodes.get(_target_pid)
			if target_node and is_instance_valid(target_node):
				var tp: Vector3 = target_node.global_position
				var basis_t: Basis = target_node.global_transform.basis
				var fwd: Vector3 = -basis_t.z
				var flat := Vector3(fwd.x, 0.0, fwd.z)
				# Обновляем курс камеры только когда дрон не перевёрнут и не в вертикальном пике
				if basis_t.y.y > 0.0 and flat.length_squared() > 0.16:
					var target_dir: Vector3 = flat.normalized()
					if _chase_dir == Vector3.ZERO or _chase_snap:
						_chase_dir = target_dir
					else:
						var cur_yaw: float = atan2(_chase_dir.x, _chase_dir.z)
						var tgt_yaw: float = atan2(target_dir.x, target_dir.z)
						var blend: float = clampf(1.0 - exp(-delta * 6.0), 0.0, 1.0)
						var next_yaw: float = lerp_angle(cur_yaw, tgt_yaw, blend)
						_chase_dir = Vector3(sin(next_yaw), 0.0, cos(next_yaw))
				elif _chase_dir == Vector3.ZERO:
					_chase_dir = Vector3.FORWARD
				_chase_snap = false
				_last_target_pos = tp
				# Жёсткая привязка смещения к дрону без лага по позиции — устраняет тряску
				_cam.global_position = tp - _chase_dir * 3.8 + Vector3.UP * 1.4
				var look_target: Vector3 = tp + Vector3.UP * 0.35
				if _cam.global_position.distance_squared_to(look_target) > 0.001:
					_cam.look_at(look_target, Vector3.UP)

		CamMode.FREE_FLY:
			for pid in _drone_nodes:
				_set_drone_model_visible(_drone_nodes[pid], true)
			var move_dir := Vector3.ZERO
			if _is_mouse_captured:
				if Input.is_key_pressed(KEY_W): move_dir -= _cam.global_transform.basis.z
				if Input.is_key_pressed(KEY_S): move_dir += _cam.global_transform.basis.z
				if Input.is_key_pressed(KEY_A): move_dir -= _cam.global_transform.basis.x
				if Input.is_key_pressed(KEY_D): move_dir += _cam.global_transform.basis.x
				if Input.is_key_pressed(KEY_SPACE): move_dir += Vector3.UP
				if Input.is_key_pressed(KEY_SHIFT): move_dir -= Vector3.UP
			var boost = 2.5 if Input.is_key_pressed(KEY_CTRL) else 1.0
			var target_vel: Vector3 = move_dir.normalized() * _free_cam_speed * boost
			# Мягкое торможение как в редакторе карт
			_free_cam_vel = _free_cam_vel.lerp(target_vel, clampf(delta * 14.0, 0.0, 1.0))
			_free_cam_pos += _free_cam_vel * delta

			_cam.global_position = _free_cam_pos
			_cam.rotation = Vector3(_free_cam_pitch, _free_cam_yaw, 0.0)

func _apply_tick_interpolated(t: float) -> void:
	if _ticks.size() == 0:
		return
	if _ticks.size() == 1:
		_cur_tick_dict = _ticks[0]
		_apply_tick_data(_ticks[0], _ticks[0], 0.0)
		return

	# Локальный шаг по тикам без полного бинарного поиска (ускорение до O(1))
	var i: int = -1
	var last_i: int = _last_applied_tick_idx
	if last_i >= 0 and last_i < _ticks.size() - 1:
		var t_cur: float = float(_ticks[last_i]["t"])
		var t_next: float = float(_ticks[last_i + 1]["t"])
		if t_cur <= t and t < t_next:
			i = last_i
		elif last_i + 2 < _ticks.size() and t_next <= t and t < float(_ticks[last_i + 2]["t"]):
			i = last_i + 1

	if i < 0:
		# Двоичный поиск при перемотке или скачке
		var low: int = 0
		var high: int = _ticks.size() - 1
		while low <= high:
			var mid: int = (low + high) / 2
			if float(_ticks[mid]["t"]) <= t:
				i = mid
				low = mid + 1
			else:
				high = mid - 1

	var idx_a: int = clampi(i, 0, _ticks.size() - 1)
	var idx_b: int = clampi(i + 1, 0, _ticks.size() - 1)
	var a: Dictionary = _ticks[idx_a]
	var b: Dictionary = _ticks[idx_b]
	_cur_tick_dict = a
	_last_applied_tick_idx = idx_a

	var span: float = maxf(0.0001, float(b["t"]) - float(a["t"]))
	var k: float = clampf((t - float(a["t"])) / span, 0.0, 1.0)

	_apply_tick_data(a, b, k)

func _apply_tick_data(a: Dictionary, b: Dictionary, k: float) -> void:
	# 1. Мяч и определение несущего
	var carrier_id: int = int(a.get("carrier", -1))
	if carrier_id <= 0:
		for d_check in (a.get("d", []) as Array):
			if bool(d_check.get("hb", false)):
				carrier_id = int(d_check.get("pid", -1))
				break

	var b_pos_a: Vector3 = a.get("ball", Vector3.ZERO)
	var b_pos_b: Vector3 = b.get("ball", Vector3.ZERO)
	var b_pos = b_pos_a.lerp(b_pos_b, k)
	if _ball_ghost:
		_ball_ghost.visible = (not _is_duel) and (not _is_freeze) and (carrier_id <= 0)
		_ball_ghost.global_position = b_pos

	if _is_freeze:
		var packed_b: int = int(a.get("bounty", 0))
		if packed_b > 0:
			var r_i: int = packed_b & 0xFF
			var m_r: int = (packed_b >> 8) & 0xFF
			if r_i > 0:
				_freeze_round_idx = r_i
			if m_r > 0:
				_freeze_max_rounds = m_r
			_freeze_hunter_team = "orange" if ((packed_b >> 16) & 1) != 0 else "blue"
		_freeze_frozen_pids.clear()

	if _is_duel and _duel_zone_mesh:
		var zr_a: float = float(a.get("zone_r", 0.0))
		var zr_b: float = float(b.get("zone_r", 0.0))
		if zr_a <= 0.01 and float(_meta.get("duel_zone_r0", 0.0)) > 0.1:
			var r0: float = float(_meta.get("duel_zone_r0", 0.0))
			var r_min_meta: float = float(_meta.get("duel_zone_r_min", 0.0))
			var min_r: float = minf(r0, r_min_meta if r_min_meta > 0.0 else GameRules.DUEL_ZONE_MIN_RADIUS)
			var total_dur: float = maxf(1.0, float(_meta.get("match_duration", GameRules.DUEL_DEFAULT_DURATION_SEC)))
			var prog_a: float = clampf(float(a.get("clock", 0.0)) / total_dur, 0.0, 1.0)
			var prog_b: float = clampf(float(b.get("clock", 0.0)) / total_dur, 0.0, 1.0)
			zr_a = maxf(min_r, r0 * (1.0 - prog_a))
			zr_b = maxf(min_r, r0 * (1.0 - prog_b))
		var zr: float = maxf(0.05, lerpf(zr_a, zr_b, k))
		_duel_zone_mesh.visible = _show_duel_zone and (zr > 0.1)
		_duel_zone_mesh.scale = Vector3(zr, zr, zr)

	# 2. Дроны (переиспользуем _drones_b_cache для устранения аллокаций)
	_drones_b_cache.clear()
	for d_entry in (b.get("d", []) as Array):
		_drones_b_cache[int(d_entry["pid"])] = d_entry

	var cam_pos: Vector3 = _cam.global_position if _cam else Vector3.ZERO
	var tick_b_score: int = int(a.get("blue", 0))
	var tick_o_score: int = int(a.get("orange", 0))

	for d_a in (a.get("d", []) as Array):
		var pid: int = int(d_a["pid"])
		var g_node = _drone_nodes.get(pid)
		if g_node == null:
			continue

		var pos_a: Vector3 = d_a["pos"]
		var rot_a: Quaternion = d_a["rot"]
		var is_dead: bool = bool(d_a.get("dead", false))
		var is_frozen: bool = _is_freeze and bool(d_a.get("frozen", false))
		if is_frozen:
			_freeze_frozen_pids[pid] = true
		var cur_team: String = str(d_a.get("team", "blue"))
		if _is_duel:
			_duel_p_teams[pid] = cur_team
			_duel_p_scores[pid] = tick_o_score if cur_team == "orange" else tick_b_score

		var pos: Vector3 = pos_a
		var rot: Quaternion = rot_a
		if _drones_b_cache.has(pid):
			var d_b = _drones_b_cache[pid]
			pos = pos_a.lerp(d_b["pos"], k)
			rot = rot_a.slerp(d_b["rot"], k)

		if pid == _target_pid:
			var st_a: Vector4 = d_a.get("st", Vector4.ZERO)
			var st_b: Vector4 = st_a
			if _drones_b_cache.has(pid):
				st_b = _drones_b_cache[pid].get("st", st_a)
			_interp_target_sticks = st_a.lerp(st_b, k)

		var model = g_node.get_child(0)
		var visual_team: String = ("blue" if cur_team == _freeze_hunter_team else "orange") if _is_freeze else cur_team
		var prev_team: String = str(g_node.get_meta("visual_team", g_node.get_meta("team", "blue")))
		g_node.set_meta("team", cur_team)
		if visual_team != prev_team:
			g_node.set_meta("visual_team", visual_team)
			var new_col: Color = Color(0.25, 0.65, 1.0) if visual_team == "blue" else Color(1.0, 0.55, 0.15)
			if model and model.has_method("set_team_color"):
				model.set_team_color(new_col)
			if not is_dead:
				DroneModelBuilderScript.apply_team_outline(model, visual_team)
			var nick_ref: Label3D = g_node.get_meta("nick", null)
			if nick_ref:
				nick_ref.modulate = new_col
			if _drone_trails.has(pid):
				_drone_trails[pid]["col"] = new_col
				_drone_trails[pid]["col_light"] = new_col.lightened(0.35)

		var was_dead: bool = bool(g_node.get_meta("was_dead", false))
		if is_dead != was_dead:
			g_node.set_meta("was_dead", is_dead)
			if model and model.has_method("set_dead_visual"):
				model.set_dead_visual(is_dead)
			if is_dead:
				DroneModelBuilderScript.remove_outline(model)
			else:
				var team_str: String = str(g_node.get_meta("visual_team", g_node.get_meta("team", "blue")))
				DroneModelBuilderScript.apply_team_outline(model, team_str)

		g_node.visible = true
		g_node.global_position = pos
		g_node.global_transform.basis = Basis(rot)

		var ice_sphere: Node = g_node.get_meta("ice_sphere", null)
		if ice_sphere != null and is_instance_valid(ice_sphere):
			var was_frozen: bool = bool(g_node.get_meta("was_frozen", false))
			if is_frozen != was_frozen:
				g_node.set_meta("was_frozen", is_frozen)
				if ice_sphere.has_method("set_frozen"):
					ice_sphere.set_frozen(is_frozen)
			ice_sphere.visible = is_frozen and not (_cam_mode == CamMode.FIRST_PERSON and pid == _target_pid)

		# Определение несущего мяч (или убегающего 🏃 в режиме Дуэли)
		var is_carrier: bool = false if _is_freeze else ((cur_team == "orange") if _is_duel else ((carrier_id > 0 and pid == carrier_id) or bool(d_a.get("hb", false))))

		# Никнейм над дроном: всегда строго вертикально в мире (Vector3.UP) вне зависимости от положения дрона
		var nick: Label3D = g_node.get_meta("nick", null)
		if nick:
			if not is_dead:
				nick.visible = not (_cam_mode == CamMode.FIRST_PERSON and pid == _target_pid)
				nick.global_position = pos + Vector3(0.0, 0.75, 0.0)
			else:
				nick.visible = false

		# Значок черепа над погибшим дроном (💀): не видно через стены
		var skull: Sprite3D = g_node.get_meta("skull", null)
		if skull:
			if is_dead:
				skull.visible = not (_cam_mode == CamMode.FIRST_PERSON and pid == _target_pid)
				skull.global_position = pos + Vector3(0.0, 0.75, 0.0)
			else:
				skull.visible = false

		# Значок мяча или убегающего над дроном
		var b_ico: Sprite3D = g_node.get_meta("ball_icon", null)
		if b_ico:
			if is_carrier and not is_dead:
				var want_icon: String = "runner" if _is_duel else "ball_carrier"
				if b_ico.get_meta("_icon_name", "") != want_icon:
					b_ico.texture = UIIcons.get_icon(want_icon)
					b_ico.set_meta("_icon_name", want_icon)
				b_ico.visible = not (_cam_mode == CamMode.FIRST_PERSON and pid == _target_pid)
				var dist_b: float = pos.distance_to(cam_pos)
				var icon_scale: float = clampf(0.85 + dist_b * 0.045, 0.9, 4.0)
				b_ico.scale = Vector3(icon_scale, icon_scale, icon_scale)
				b_ico.global_position = pos + Vector3(0.0, 1.25 + icon_scale * 0.15, 0.0)
			else:
				b_ico.visible = false

		if model and model.visible and not is_dead and not is_frozen and model.has_method("spin_propellers"):
			# В режиме 1-го лица наблюдаемый дрон скрыт — не крутим его винты
			if not (_cam_mode == CamMode.FIRST_PERSON and pid == _target_pid):
				if not _is_paused and pos.distance_squared_to(cam_pos) < 1600.0:
					model.spin_propellers(0.016 * _playback_speed, 1.0)

	# 3. Шлюзы и ролевые двери (кэшированный поиск)
	var obs_role: String = str(_duel_p_teams.get(_target_pid, "blue"))
	if a.has("doors"):
		for dr_info in (a["doors"] as Array):
			var idx: int = int(dr_info.get("idx", -1))
			if idx >= 0 and idx < _doors_cache.size():
				var dr = _doors_cache[idx]
				if is_instance_valid(dr) and dr.has_method("apply_replay_state"):
					dr.apply_replay_state({
						"state": int(dr_info.get("st", 0)),
						"progress": float(dr_info.get("p", 0.0)),
						"obs_role": obs_role
					})
	_update_pattern_doors_visuals(_last_applied_tick_idx)

func _update_drone_trails(cam_pos: Vector3) -> void:
	if _ticks.size() == 0:
		return

	var cur_idx: int = _last_applied_tick_idx
	var cur_t: float = _playback_time

	for pid in _drone_nodes:
		var tr_data = _drone_trails.get(pid)
		if tr_data == null:
			continue
		var g_node = _drone_nodes[pid]
		var tr_mi: MeshInstance3D = tr_data["mi"]
		var tr_mesh: ImmediateMesh = tr_data["mesh"]

		if not g_node.visible:
			tr_mi.visible = false
			continue

		var drone_pos: Vector3 = g_node.global_position
		# Culling: если дрон далеко от камеры (>65м), не перестраиваем меш шлейфа
		var dist_sq: float = drone_pos.distance_squared_to(cam_pos)
		if dist_sq > 4225.0:
			tr_mi.visible = false
			continue

		tr_mi.visible = true

		# Сбор исторических позиций назад по тикам (до 0.75 сек назад, максимум 18 точек)
		var pts: Array[Vector3] = []
		pts.append(drone_pos)

		var prev_p: Vector3 = drone_pos
		var k_idx: int = cur_idx
		while k_idx >= 0 and pts.size() < 18:
			var tk = _ticks[k_idx]
			var tk_t: float = float(tk.get("t", 0.0))
			if cur_t - tk_t > 0.75:
				break
			var found_p: bool = false
			for d_entry in (tk.get("d", []) as Array):
				if int(d_entry.get("pid", 0)) == pid:
					if bool(d_entry.get("dead", false)):
						k_idx = -1
						break
					var p_entry: Vector3 = d_entry.get("pos", Vector3.ZERO)
					if p_entry.distance_to(prev_p) > 6.0:
						k_idx = -1
						break
					if p_entry.distance_to(prev_p) >= 0.15:
						pts.append(p_entry)
						prev_p = p_entry
					found_p = true
					break
			k_idx -= 1

		if pts.size() < 2:
			if tr_mesh.get_surface_count() > 0:
				tr_mesh.clear_surfaces()
			continue

		# Разворачиваем: pts[0] — хвост, pts[n-1] — голова
		pts.reverse()
		var n: int = pts.size()

		tr_mesh.clear_surfaces()
		tr_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var col_team: Color = tr_data["col"]
		var col_light: Color = tr_data["col_light"]

		for idx in range(n):
			var p: Vector3 = pts[idx]
			var t_factor: float = 1.0 - float(idx) / float(n - 1)

			var p_prev: Vector3 = pts[maxi(idx - 1, 0)]
			var p_next: Vector3 = pts[mini(idx + 1, n - 1)]
			var dir: Vector3 = p_next - p_prev
			if dir.length_squared() < 0.00001:
				dir = Vector3.FORWARD

			var side: Vector3 = dir.cross(cam_pos - p)
			if side.length_squared() < 0.000001:
				side = Vector3.UP

			var half_w: float = 0.075 * (1.0 - 0.45 * t_factor)
			side = side.normalized() * half_w

			var col: Color = col_light.lerp(col_team, t_factor)
			col.a = (1.0 - t_factor) * 0.82

			tr_mesh.surface_set_color(col)
			tr_mesh.surface_add_vertex(p + side)
			tr_mesh.surface_set_color(col)
			tr_mesh.surface_add_vertex(p - side)

		tr_mesh.surface_end()

func _update_hud_info() -> void:
	if _ticks.size() == 0 or _hud == null:
		return
	var cur_tick = _get_current_tick_dict()
	var b_score: int = int(cur_tick.get("blue", 0))
	var o_score: int = int(cur_tick.get("orange", 0))
	var clock: float = float(cur_tick.get("clock", 0.0))
	var carrier_id: int = int(cur_tick.get("carrier", -1))
	if carrier_id <= 0:
		for d_entry in (cur_tick.get("d", []) as Array):
			if bool(d_entry.get("hb", false)):
				carrier_id = int(d_entry.get("pid", -1))
				break

	var target_name := I18nScript.t("None selected")
	var target_sticks := Vector4.ZERO
	var target_is_dead: bool = false
	for r in _roster:
		if int(r.get("pid", 0)) == _target_pid:
			target_name = str(r.get("name", I18nScript.t("Player")))
			break

	for d_entry in (cur_tick.get("d", []) as Array):
		if int(d_entry.get("pid", 0)) == _target_pid:
			target_sticks = _interp_target_sticks
			target_is_dead = bool(d_entry.get("dead", false))
			break

	var respawn_left: float = 0.0
	if target_is_dead:
		respawn_left = _calc_target_respawn_fast(_target_pid, _playback_time)

	var cam_str := I18nScript.t("1st person")
	match _cam_mode:
		CamMode.FIRST_PERSON: cam_str = I18nScript.t("1st person")
		CamMode.THIRD_PERSON: cam_str = I18nScript.t("3rd person")
		CamMode.FREE_FLY: cam_str = I18nScript.t("Free cam")

	_hud.update_playback_state(
		_playback_time, _is_paused, _playback_speed,
		target_name, cam_str, target_sticks,
		b_score, o_score, clock, carrier_id,
		_target_pid, target_is_dead, respawn_left
	)
	if _is_duel and _hud.has_method("update_duel_state"):
		_hud.update_duel_state(_duel_p_teams, _duel_p_scores, int(cur_tick.get("bounty", 0)), _target_pid)
	elif _is_freeze and _hud.has_method("update_freeze_state"):
		_hud.update_freeze_state(_freeze_round_idx, _freeze_max_rounds, _freeze_hunter_team, _freeze_frozen_pids, _target_pid)

	if _scoreboard and _scoreboard.visible:
		_show_scoreboard(true)

func _calc_target_respawn_fast(pid: int, cur_t: float) -> float:
	var death_t: float = -1.0
	for ev in _meta.get("events", []):
		var ev_t: float = float(ev.get("t", 0.0))
		if ev_t <= cur_t:
			var ev_type: String = str(ev.get("type", ""))
			var actor: int = int(ev.get("actor", -1))
			var target: int = int(ev.get("target", -1))
			if (ev_type == "death" or ev_type == "crash") and (target == pid or (actor == pid and target == -1)):
				death_t = ev_t
	if death_t >= 0.0:
		var resp_dur: float = GameRules.DUEL_RESPAWN_DELAY_SEC if _is_duel else 10.0
		return maxf(0.0, resp_dur - (cur_t - death_t))
	return 0.0

func _show_scoreboard(show: bool) -> void:
	if not _scoreboard:
		return
	if not show:
		_scoreboard.visible = false
		return

	var cur_tick = _get_current_tick_dict()
	var b_s: int = int(cur_tick.get("blue", 0))
	var o_s: int = int(cur_tick.get("orange", 0))

	var runner_secs: Dictionary = {}
	var chaser_secs: Dictionary = {}
	if _is_duel and _ticks.size() > 1:
		var max_i: int = clampi(_last_applied_tick_idx, 0, _ticks.size() - 1)
		for idx in range(1, max_i + 1):
			var dt_tk: float = clampf(float(_ticks[idx].get("t", 0.0)) - float(_ticks[idx - 1].get("t", 0.0)), 0.0, 0.2)
			for d_it in (_ticks[idx].get("d", []) as Array):
				var d_pid: int = int(d_it.get("pid", 0))
				if str(d_it.get("team", "blue")) == "orange":
					runner_secs[d_pid] = float(runner_secs.get(d_pid, 0.0)) + dt_tk
				else:
					chaser_secs[d_pid] = float(chaser_secs.get(d_pid, 0.0)) + dt_tk

	var players_list: Array = []
	for r in _roster:
		var pid: int = int(r.get("pid", 0))
		var p_name: String = str(r.get("name", I18nScript.t("Player")))
		var team: String = str(_duel_p_teams.get(pid, r.get("team", "blue"))) if _is_duel else str(r.get("team", "blue"))
		var goals: int = 0
		var deaths: int = 0
		var kills: int = 0
		var freezes: int = 0
		var unfreezes: int = 0
		var has_freeze_events: bool = false
		for ev in _meta.get("events", []):
			if float(ev.get("t", 0.0)) <= _playback_time:
				var ev_type: String = str(ev.get("type", ""))
				var actor: int = int(ev.get("actor", -1))
				var target: int = int(ev.get("target", -1))
				if ev_type == "goal" and (actor == pid or target == pid):
					goals += 1
				elif (ev_type == "death" or ev_type == "crash") and (target == pid or (actor == pid and target == -1)):
					deaths += 1
				elif ev_type == "kill" and actor == pid:
					kills += 1
				elif ev_type == "freeze":
					has_freeze_events = true
					if actor == pid:
						freezes += 1
				elif ev_type == "unfreeze":
					has_freeze_events = true
					if actor == pid:
						unfreezes += 1

		if _is_freeze and not has_freeze_events:
			freezes = int(r.get("freezes", 0))
			unfreezes = int(r.get("unfreezes", 0))
			deaths = maxi(deaths, int(r.get("deaths", 0)))

		players_list.append({
			"peer_id": pid,
			"player_name": p_name,
			"team": team,
			"is_bot": bool(r.get("is_bot", false)),
			"duel_score": int(_duel_p_scores.get(pid, o_s if team == "orange" else b_s)),
			"duel_runner_sec": float(runner_secs.get(pid, 0.0)),
			"duel_chaser_sec": float(chaser_secs.get(pid, 0.0)),
			"goals": goals,
			"assists": unfreezes if _is_freeze else kills,
			"freezes": freezes,
			"unfreezes": unfreezes,
			"passes": 0,
			"steals": 0,
			"time_with_ball": 0.0,
			"deaths": deaths
		})

	_scoreboard.update_from_snapshot({
		"is_free_flight": false,
		"is_duel": _is_duel,
		"is_freeze_tag": _is_freeze,
		"round_wins_blue": b_s,
		"round_wins_orange": o_s,
		"round_index": _freeze_round_idx,
		"max_rounds": _freeze_max_rounds,
		"hunter_team": _freeze_hunter_team,
		"hunter_time_blue": float(_meta.get("hunter_time_blue", 0.0)),
		"hunter_time_orange": float(_meta.get("hunter_time_orange", 0.0)),
		"blue_score": b_s,
		"orange_score": o_s,
		"winner": str(_meta.get("winner", "")) if _is_freeze else "",
		"in_overtime": false,
		"players": players_list
	})
	_scoreboard.visible = true

func _get_current_tick_dict() -> Dictionary:
	if not _cur_tick_dict.is_empty():
		return _cur_tick_dict
	if _ticks.size() > 0:
		return _ticks[0]
	return {}

func _toggle_pause() -> void:
	_is_paused = not _is_paused

func _on_seek(time_sec: float) -> void:
	_playback_time = clampf(time_sec, 0.0, _duration)
	_chase_snap = true
	_apply_tick_interpolated(_playback_time)
	if _cam:
		_update_drone_trails(_cam.global_position)
	_update_full_trajectories_time(_playback_time)
	_update_hud_info()

func _select_player(pid: int) -> void:
	_target_pid = pid
	_chase_snap = true
	if _cam_mode == CamMode.FREE_FLY:
		_cam_mode = CamMode.FIRST_PERSON
	_apply_tick_interpolated(_playback_time)
	_update_pattern_doors_visuals(_last_applied_tick_idx)
	_update_hud_info()

func _select_next_player(dir: int) -> void:
	if _roster_pids.size() == 0:
		return
	var cur_idx = _roster_pids.find(_target_pid)
	var next_idx = (cur_idx + dir + _roster_pids.size()) % _roster_pids.size()
	_select_player(_roster_pids[next_idx])

func _cycle_camera_mode() -> void:
	match _cam_mode:
		CamMode.FIRST_PERSON:
			_cam_mode = CamMode.THIRD_PERSON
		CamMode.THIRD_PERSON:
			_cam_mode = CamMode.FREE_FLY
			_free_cam_pos = _cam.global_position
			_free_cam_yaw = _cam.rotation.y
			_free_cam_pitch = _cam.rotation.x
		CamMode.FREE_FLY:
			_cam_mode = CamMode.FIRST_PERSON
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_is_mouse_captured = false
	_update_lens_fx_state()
	_update_pattern_doors_visuals(_last_applied_tick_idx)


func _update_lens_fx_state() -> void:
	if _lens_fx and is_instance_valid(_lens_fx) and _lens_fx.has_method("set_active_override"):
		_lens_fx.set_active_override(_cam_mode == CamMode.FIRST_PERSON)

func _set_drone_model_visible(drone_root: Node3D, vis: bool) -> void:
	if not is_instance_valid(drone_root):
		return
	var model = drone_root.get_child(0)
	if model:
		model.visible = vis
	var nick = drone_root.get_meta("nick", null)
	if nick:
		nick.visible = vis
	var b_ico = drone_root.get_meta("ball_icon", null)
	if b_ico and not vis:
		b_ico.visible = false
	var skull = drone_root.get_meta("skull", null)
	if skull and not vis:
		skull.visible = false

func _on_replay_transparency_changed() -> void:
	if _map_transparent and _map_node and is_instance_valid(_map_node):
		_transp_materials_cache.clear()
		_default_transp_mat = null
		_apply_transparency_recursive(_map_node, true)

func _get_transparency_alpha() -> float:
	var ss = get_node_or_null("/root/SettingsService")
	if ss and "replay_obstacle_transparency" in ss:
		var pct: float = float(ss.replay_obstacle_transparency)
		if pct > 0.0:
			return clampf(1.0 - (pct / 100.0), 0.05, 0.95)
	return 0.22

func _set_map_objects_transparent(enabled: bool) -> void:
	_map_transparent = enabled
	if _map_node == null or not is_instance_valid(_map_node):
		return
	_apply_transparency_recursive(_map_node, enabled)

func _get_transparent_material_for(orig_mat: Material) -> Material:
	if orig_mat != null and _transp_materials_cache.has(orig_mat):
		return _transp_materials_cache[orig_mat]

	var alpha_val: float = _get_transparency_alpha()
	var res_mat: Material = null
	if orig_mat is ShaderMaterial:
		var sm: ShaderMaterial = orig_mat
		if sm.shader != null and sm.shader.resource_path.ends_with("facility_panel.gdshader"):
			var t_sm := ShaderMaterial.new()
			t_sm.shader = FacilityPanelTranspShader
			t_sm.set_shader_parameter("box_half_size", sm.get_shader_parameter("box_half_size"))
			t_sm.set_shader_parameter("base_color", sm.get_shader_parameter("base_color"))
			t_sm.set_shader_parameter("seam_color", sm.get_shader_parameter("seam_color"))
			t_sm.set_shader_parameter("panel_size", sm.get_shader_parameter("panel_size"))
			t_sm.set_shader_parameter("seam_width", sm.get_shader_parameter("seam_width"))
			t_sm.set_shader_parameter("tile_variation", sm.get_shader_parameter("tile_variation"))
			t_sm.set_shader_parameter("edge_width", sm.get_shader_parameter("edge_width"))
			t_sm.set_shader_parameter("edge_strength", sm.get_shader_parameter("edge_strength"))
			t_sm.set_shader_parameter("alpha", alpha_val)
			res_mat = t_sm
		else:
			if sm.get_shader_parameter("alpha") != null:
				var dup_sm: ShaderMaterial = sm.duplicate()
				dup_sm.set_shader_parameter("alpha", alpha_val)
				res_mat = dup_sm
			else:
				var std_fb := StandardMaterial3D.new()
				std_fb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				var bc = sm.get_shader_parameter("base_color")
				if bc is Color:
					std_fb.albedo_color = Color(bc.r, bc.g, bc.b, alpha_val)
				elif bc is Vector3:
					std_fb.albedo_color = Color(bc.x, bc.y, bc.z, alpha_val)
				else:
					std_fb.albedo_color = Color(0.8, 0.82, 0.85, alpha_val)
				std_fb.cull_mode = BaseMaterial3D.CULL_BACK
				std_fb.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
				res_mat = std_fb
	elif orig_mat is StandardMaterial3D:
		var std: StandardMaterial3D = orig_mat.duplicate()
		std.next_pass = null
		std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		std.albedo_color.a = alpha_val
		std.cull_mode = BaseMaterial3D.CULL_BACK
		std.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		res_mat = std
	else:
		if _default_transp_mat == null:
			_default_transp_mat = StandardMaterial3D.new()
			_default_transp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_default_transp_mat.albedo_color = Color(0.8, 0.82, 0.85, alpha_val)
			_default_transp_mat.cull_mode = BaseMaterial3D.CULL_BACK
			_default_transp_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		res_mat = _default_transp_mat

	if orig_mat != null:
		_transp_materials_cache[orig_mat] = res_mat
	return res_mat

func _apply_transparency_recursive(node: Node, enabled: bool) -> void:
	var n_name: String = node.name.to_lower()
	# Пропускаем только внешнюю коробку арены (пол, потолок, 4 периметральные стены) и зону ворот для мяча
	if n_name == "floor" or n_name == "ceiling":
		return
	if n_name == "wallposx" or n_name == "wallnegx" or n_name == "wallposz" or n_name == "wallnegz":
		return
	if n_name == "goals" or n_name.begins_with("goal_"):
		return
	# Пьедесталы мяча и спавны: сохраняем непрозрачными, чтобы исключить Z-fighting вложенных цилиндров
	if n_name.begins_with("pedestal") or n_name.begins_with("ballspawnmarker"):
		return
	# Шлюзы и сигнальные ворота имеют свои анимированные шейдеры
	if node.is_in_group("airlock_doors") or n_name.begins_with("airlockdoor"):
		return
	if n_name.begins_with("signalgate") or n_name.begins_with("signaldoor") or n_name.begins_with("signalframe"):
		return
	if node.is_in_group("light_sphere") or n_name == "duelzonesphere":
		return

	if node is GeometryInstance3D and not (node is Label3D):
		var gi: GeometryInstance3D = node
		if not _orig_materials.has(gi):
			_orig_materials[gi] = gi.material_override
		if not _orig_cast_shadow.has(gi):
			_orig_cast_shadow[gi] = gi.cast_shadow
		if enabled:
			var orig = _orig_materials[gi]
			if orig == null and gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
				var mi = gi as MeshInstance3D
				if mi.mesh.get_surface_count() > 0:
					orig = mi.mesh.surface_get_material(0)
				if orig == null and mi.mesh is PrimitiveMesh:
					orig = (mi.mesh as PrimitiveMesh).material
			gi.material_override = _get_transparent_material_for(orig)
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			gi.material_override = _orig_materials.get(gi, null)
			gi.cast_shadow = _orig_cast_shadow.get(gi, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)

	# Отключаем окклюдеры при прозрачности, чтобы они не скрывали дронов за прозрачными стенами
	if node is OccluderInstance3D:
		var occ: OccluderInstance3D = node
		occ.visible = not enabled

	for child in node.get_children():
		_apply_transparency_recursive(child, enabled)

func _disable_map_collisions(node: Node) -> void:
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	elif node is CollisionPolygon3D:
		(node as CollisionPolygon3D).disabled = true
	for child in node.get_children():
		_disable_map_collisions(child)

func _build_exit_confirm_dialog(parent: CanvasLayer) -> Control:
	var dlg := preload("res://ui/components/confirm_dialog.tscn").instantiate() as AcidConfirmDialog
	dlg.theme = preload("res://ui/theme/ui_theme.tres")
	dlg.confirmed.connect(_exit_to_demos_menu)
	dlg.cancelled.connect(_on_exit_confirm_cancelled)
	parent.add_child(dlg)
	return dlg

func _on_exit_confirm_cancelled() -> void:
	_is_paused = _was_paused_before_confirm
	if _is_mouse_captured and _cam_mode == CamMode.FREE_FLY:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _toggle_exit_confirm() -> void:
	if _confirm_exit_panel == null:
		_exit_to_demos_menu()
		return
	if _confirm_exit_panel.visible:
		_close_exit_confirm()
	else:
		_open_exit_confirm()

func _open_exit_confirm() -> void:
	if _confirm_exit_panel == null:
		_exit_to_demos_menu()
		return
	_is_mouse_captured = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_was_paused_before_confirm = _is_paused
	_is_paused = true
	(_confirm_exit_panel as AcidConfirmDialog).open(I18nScript.t("EXIT REPLAY"), I18nScript.t("Are you sure you want to exit\nto the match replays menu?"), I18nScript.t("EXIT"))

func _close_exit_confirm() -> void:
	if _confirm_exit_panel == null:
		return
	(_confirm_exit_panel as AcidConfirmDialog).close_animated()
	_on_exit_confirm_cancelled()

var _exiting: bool = false

func _exit_to_demos_menu() -> void:
	if _exiting:
		return
	_exiting = true
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.info(&"AUDIO_UI", "demo_play_exit", {"path": pending_demo_path})
	MainMenu.show_demos_on_load = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _exit_tree() -> void:
	var ss_ex = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	if ss_ex:
		var cb_rt := Callable(self, "_on_replay_transparency_changed")
		if ss_ex.has_signal("replay_transparency_changed") and ss_ex.replay_transparency_changed.is_connected(cb_rt):
			ss_ex.replay_transparency_changed.disconnect(cb_rt)
		var cb_zn := Callable(self, "_apply_duel_zone_settings")
		if ss_ex.has_signal("zone_settings_changed") and ss_ex.zone_settings_changed.is_connected(cb_zn):
			ss_ex.zone_settings_changed.disconnect(cb_zn)
	LoadingOverlayScript.hide_loading()

func _load_failed(msg: String) -> void:
	LoadingOverlayScript.hide_loading()
	set_process_unhandled_input(true)
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.error(&"SYS", "demo_load_failed", {"path": pending_demo_path, "err": msg})
	var canvas = CanvasLayer.new()
	var lbl = Label.new()
	lbl.text = I18nScript.t("Failed to load replay: %s\n\nPress ESC to exit") % msg
	lbl.set_anchors_preset(Control.PRESET_CENTER)
	canvas.add_child(lbl)
	add_child(canvas)

# ===== СИНХРОНИЗАЦИЯ И ОТОБРАЖЕНИЕ ПАТТЕРНОВЫХ ДВЕРЕЙ В ДЕМКЕ =====

func _init_pattern_evaluator() -> void:
	_pattern_gates.clear()
	_roster_by_pid.clear()
	for r in _roster:
		_roster_by_pid[int(r.get("pid", 0))] = r
	
	if not _map_node or not _map_node.is_inside_tree():
		return
	
	var tree := _map_node.get_tree()
	var gate_nodes: Array = tree.get_nodes_in_group("pattern_gates")
	var all_frame_nodes: Array = tree.get_nodes_in_group("pattern_frames")
	
	var frames_by_pid: Dictionary = {}
	for fn in all_frame_nodes:
		if not is_instance_valid(fn):
			continue
		var pid_val: int = int(fn.pattern_id if "pattern_id" in fn else fn.get("pattern_id"))
		if not frames_by_pid.has(pid_val):
			frames_by_pid[pid_val] = []
		frames_by_pid[pid_val].append(fn)
	
	for gn in gate_nodes:
		if not is_instance_valid(gn):
			continue
		var p_id: int = int(gn.pattern_id if "pattern_id" in gn else gn.get("pattern_id"))
		var t_dur: float = float(gn.timeout_duration if "timeout_duration" in gn else 12.0)
		var o_dur: float = float(gn.open_duration if "open_duration" in gn else 7.0)
		
		var raw_f: Array = frames_by_pid.get(p_id, [])
		raw_f.sort_custom(func(a, b): return int(a.step_index if "step_index" in a else 1) < int(b.step_index if "step_index" in b else 1))
		
		var processed_frames: Array[Dictionary] = []
		for fn in raw_f:
			var s_idx: int = int(fn.step_index if "step_index" in fn else 1)
			var sc_vec: Vector3 = fn.scale if "scale" in fn else Vector3.ONE
			var d_size: Vector3 = Vector3(4.0 * sc_vec.x, 4.0 * sc_vec.y, 0.24 * sc_vec.z)
			var is_circ: bool = bool(fn.get("_frame_type") == "pattern_frame_circle") if ("_frame_type" in fn) else false
			var r_sq: float = (d_size.x * 0.5) * (d_size.x * 0.5)
			var half_sz: Vector2 = Vector2(d_size.x * 0.5, d_size.y * 0.5)
			var depth: float = d_size.z + 0.6
			
			var bd := Label3D.new()
			bd.name = "PatternDemoBadge"
			bd.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			bd.double_sided = true
			bd.no_depth_test = false
			bd.render_priority = 7
			bd.outline_render_priority = 6
			bd.font_size = 72
			bd.pixel_size = 0.008
			bd.outline_size = 20
			bd.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			bd.position = Vector3(0.0, d_size.y * 0.5 + 0.65, 0.0)
			bd.visible = false
			fn.add_child(bd)
			
			var unscaled_basis: Basis = Basis(fn.global_transform.basis.orthonormalized())
			processed_frames.append({
				"step": s_idx,
				"node": fn,
				"pos": fn.global_position,
				"inv_basis": unscaled_basis.inverse(),
				"half_size": half_sz,
				"is_circle": is_circ,
				"radius_sq": r_sq,
				"depth": depth,
				"badge": bd
			})
		
		_pattern_gates.append({
			"p_id": p_id,
			"gate": gn,
			"timeout": t_dur,
			"open_duration": o_dur,
			"frames": processed_frames
		})
	
	_precompute_pattern_timelines()

func _precompute_pattern_timelines() -> void:
	_pattern_tick_states.clear()
	if _pattern_gates.is_empty() or _ticks.is_empty():
		return
	
	_pattern_tick_states.resize(_ticks.size())
	
	var running: Dictionary = {}
	for g_data in _pattern_gates:
		var gid: int = int(g_data["p_id"])
		running[gid] = {
			"is_open": false,
			"open_end_t": 0.0,
			"opener_pid": -1,
			"drones": {}
		}
	
	for i in range(_ticks.size()):
		var tk = _ticks[i]
		var t: float = float(tk.get("t", 0.0))
		var drones_arr: Array = tk.get("d", [])
		var tick_snapshot: Dictionary = {}
		
		for g_data in _pattern_gates:
			var gid: int = int(g_data["p_id"])
			var g_state: Dictionary = running[gid]
			var frames: Array = g_data["frames"]
			var total_steps: int = frames.size()
			var timeout: float = float(g_data["timeout"])
			var open_dur: float = float(g_data["open_duration"])
			
			if g_state["is_open"]:
				if t >= float(g_state["open_end_t"]):
					g_state["is_open"] = false
					g_state["opener_pid"] = -1
					(g_state["drones"] as Dictionary).clear()
			
			var drones_map: Dictionary = g_state["drones"]
			for d_entry in drones_arr:
				var pid: int = int(d_entry.get("pid", -1))
				var is_dead: bool = bool(d_entry.get("dead", false))
				var d_pos: Vector3 = d_entry.get("pos", Vector3.ZERO)
				
				if is_dead:
					drones_map.erase(pid)
					continue
				
				if not drones_map.has(pid):
					drones_map[pid] = {
						"step": 1,
						"timer_end_t": 0.0,
						"hit": false
					}
				
				var d_info: Dictionary = drones_map[pid]
				d_info["hit"] = false
				
				if g_state["is_open"]:
					d_info["step"] = 1
					d_info["timer_end_t"] = 0.0
					continue
				
				var cur_step: int = int(d_info["step"])
				if cur_step > 1 and t > float(d_info["timer_end_t"]):
					cur_step = 1
					d_info["step"] = 1
					d_info["timer_end_t"] = 0.0
				
				if cur_step >= 1 and cur_step <= total_steps:
					var fr: Dictionary = frames[cur_step - 1]
					var d_rel: Vector3 = (fr["inv_basis"] as Basis) * (d_pos - (fr["pos"] as Vector3))
					if absf(d_rel.z) <= float(fr["depth"]) * 0.5:
						var hit := false
						if bool(fr["is_circle"]):
							hit = (d_rel.x * d_rel.x + d_rel.y * d_rel.y) <= float(fr["radius_sq"])
						else:
							var hsz: Vector2 = fr["half_size"]
							hit = absf(d_rel.x) <= hsz.x and absf(d_rel.y) <= hsz.y
						
						if hit:
							d_info["hit"] = true
							if cur_step >= total_steps:
								g_state["is_open"] = true
								g_state["open_end_t"] = t + open_dur
								g_state["opener_pid"] = pid
								d_info["step"] = 1
								d_info["timer_end_t"] = 0.0
							else:
								d_info["step"] = cur_step + 1
								d_info["timer_end_t"] = t + timeout
			
			var snap_drones: Dictionary = {}
			for p in drones_map:
				var din: Dictionary = drones_map[p]
				snap_drones[p] = {
					"step": int(din["step"]),
					"hit": bool(din["hit"])
				}
			
			var rem_open: float = maxf(0.0, float(g_state["open_end_t"]) - t) if g_state["is_open"] else 0.0
			tick_snapshot[gid] = {
				"open": bool(g_state["is_open"]),
				"open_timer": rem_open,
				"opener": int(g_state["opener_pid"]),
				"drones": snap_drones
			}
		
		_pattern_tick_states[i] = tick_snapshot

func _update_pattern_doors_visuals(tick_idx: int) -> void:
	if _pattern_tick_states.is_empty() or tick_idx < 0 or tick_idx >= _pattern_tick_states.size():
		return
	
	var snap_all: Dictionary = _pattern_tick_states[tick_idx]
	var is_fp: bool = (_cam_mode == CamMode.FIRST_PERSON or _cam_mode == CamMode.THIRD_PERSON)
	var spectated_pid: int = _target_pid if is_fp else -1
	
	for g_data in _pattern_gates:
		var gid: int = int(g_data["p_id"])
		if not snap_all.has(gid):
			continue
		var snap: Dictionary = snap_all[gid]
		var is_open: bool = bool(snap["open"])
		var open_timer: float = float(snap["open_timer"])
		var gate_node: Node = g_data["gate"]
		var frames: Array = g_data["frames"]
		
		# 1. Дверь (PatternGate)
		if is_instance_valid(gate_node) and gate_node.has_method("apply_replay_state"):
			gate_node.apply_replay_state({
				"is_open": is_open,
				"open_timer": open_timer
			})
		
		# 2. Если дверь открыта — рамки скрыты для всех
		if is_open:
			for fr in frames:
				var fn: Node3D = fr["node"]
				if is_instance_valid(fn):
					fn.visible = false
				var bd: Label3D = fr.get("badge")
				if is_instance_valid(bd):
					bd.visible = false
			continue
		
		# 3. Дверь заперта: отрисовка рамок
		var drones_snap: Dictionary = snap["drones"]
		
		if is_fp and spectated_pid >= 0:
			var p_info: Dictionary = drones_snap.get(spectated_pid, {"step": 1, "hit": false})
			var my_step: int = int(p_info.get("step", 1))
			var just_hit: bool = bool(p_info.get("hit", false))
			
			for fr in frames:
				var fn: Node3D = fr["node"]
				var bd: Label3D = fr.get("badge")
				if is_instance_valid(bd):
					bd.visible = false
				if not is_instance_valid(fn):
					continue
				var s_idx: int = int(fr["step"])
				var is_my_frame: bool = (s_idx == my_step)
				fn.visible = is_my_frame
				if is_my_frame:
					if fn.has_method("set_active_visibility"):
						fn.set_active_visibility(true)
					if just_hit and fn.has_method("pulse_trigger"):
						fn.pulse_trigger()
		else:
			var players_on_step: Dictionary = {}
			for pid in drones_snap:
				var din: Dictionary = drones_snap[pid]
				var st: int = int(din["step"])
				if not players_on_step.has(st):
					players_on_step[st] = []
				var r_info: Dictionary = _roster_by_pid.get(pid, {})
				players_on_step[st].append({
					"pid": pid,
					"name": str(r_info.get("name", I18nScript.t("Drone %d") % pid)),
					"team": str(r_info.get("team", "blue")),
					"hit": bool(din["hit"])
				})
			
			for fr in frames:
				var fn: Node3D = fr["node"]
				var bd: Label3D = fr.get("badge")
				if not is_instance_valid(fn):
					continue
				var s_idx: int = int(fr["step"])
				var plist: Array = players_on_step.get(s_idx, [])
				var should_show: bool = not plist.is_empty() or s_idx == 1
				fn.visible = should_show
				
				if not should_show:
					if is_instance_valid(bd):
						bd.visible = false
					continue
				
				if fn.has_method("set_active_visibility"):
					fn.set_active_visibility(true)
				
				var has_blue := false
				var has_orange := false
				var any_hit := false
				var names_text := ""
				for pl in plist:
					if pl["team"] == "blue": has_blue = true
					if pl["team"] == "orange": has_orange = true
					if pl["hit"]: any_hit = true
					var icon := I18nScript.t("[BLU]") if pl["team"] == "blue" else I18nScript.t("[ORG]")
					if names_text != "": names_text += "  "
					names_text += "%s %s" % [icon, pl["name"]]
				
				if any_hit and fn.has_method("pulse_trigger"):
					fn.pulse_trigger()
				
				var frame_col := Color(0.15, 0.75, 1.0)
				if has_blue and not has_orange:
					frame_col = Color(0.25, 0.75, 1.0)
				elif has_orange and not has_blue:
					frame_col = Color(1.0, 0.60, 0.15)
				elif has_blue and has_orange:
					frame_col = Color(0.60, 0.85, 1.0)
				
				if fn.has_method("set_frame_color"):
					fn.set_frame_color(frame_col)
				
				if is_instance_valid(bd):
					if names_text != "":
						bd.text = names_text
						bd.visible = true
					else:
						bd.visible = false

# ===== ДУЭЛЬНАЯ ЗОНА, АВТО-МАРКЕРЫ СМЕНЫ РОЛЕЙ И ПОЛНЫЕ ТРАЕКТОРИИ ПОЛЁТА =====

func _ensure_duel_role_swap_events() -> void:
	var evs: Array = _meta.get("events", [])
	for ev in evs:
		if str(ev.get("type", "")) == "role_swap":
			return
	var prev_teams: Dictionary = {}
	var last_swap_t: float = -10.0
	for tk in _ticks:
		var t_val: float = float(tk.get("t", 0.0))
		var swapped: bool = false
		for d_it in (tk.get("d", []) as Array):
			var pid: int = int(d_it.get("pid", 0))
			var cur_t_str: String = str(d_it.get("team", "blue"))
			if prev_teams.has(pid) and prev_teams[pid] != cur_t_str:
				swapped = true
			prev_teams[pid] = cur_t_str
		if swapped and (t_val - last_swap_t) > 0.45:
			last_swap_t = t_val
			evs.append({
				"t": t_val,
				"type": "role_swap",
				"actor": -1,
				"target": -1,
				"pos": Vector3.ZERO,
				"desc": I18nScript.t("Role swap")
			})
	evs.sort_custom(func(a, b): return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
	_meta["events"] = evs

func _ensure_football_goal_events() -> void:
	if _is_duel or _ticks.is_empty():
		return
	var evs: Array = _meta.get("events", [])
	var goal_times: Array[float] = []
	for ev in evs:
		if ev is Dictionary and str(ev.get("type", "")) == "goal":
			goal_times.append(float(ev.get("t", 0.0)))

	var prev_b: int = int(_ticks[0].get("blue", 0))
	var prev_o: int = int(_ticks[0].get("orange", 0))
	var last_carrier: int = int(_ticks[0].get("carrier", -1))
	var added: bool = false

	for i in range(1, _ticks.size()):
		var tk: Dictionary = _ticks[i]
		var t_val: float = float(tk.get("t", 0.0))
		var b_s: int = int(tk.get("blue", 0))
		var o_s: int = int(tk.get("orange", 0))
		var cur_carrier: int = int(tk.get("carrier", -1))

		var scored_team: String = ""
		if b_s > prev_b:
			scored_team = "blue"
		elif o_s > prev_o:
			scored_team = "orange"

		if not scored_team.is_empty():
			var has_nearby_goal: bool = false
			for gt in goal_times:
				if absf(gt - t_val) <= 5.0:
					has_nearby_goal = true
					break
			if not has_nearby_goal:
				var team_lbl: String = I18nScript.t("Blue") if scored_team == "blue" else I18nScript.t("Orange")
				var scorer_pid: int = last_carrier if last_carrier > 0 else -1
				var pos_val: Vector3 = tk.get("ball", Vector3.ZERO) if tk.get("ball") is Vector3 else Vector3.ZERO
				evs.append({
					"t": t_val,
					"type": "goal",
					"actor": scorer_pid,
					"target": -1,
					"pos": pos_val,
					"desc": I18nScript.t("Goal scored by %s team!") % team_lbl
				})
				goal_times.append(t_val)
				added = true

		prev_b = b_s
		prev_o = o_s
		if cur_carrier > 0:
			last_carrier = cur_carrier

	if added:
		evs.sort_custom(func(a, b): return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
		_meta["events"] = evs

func _build_duel_zone_sphere() -> void:
	var has_zone: bool = bool(_meta.get("duel_zone_active", false)) or float(_meta.get("duel_zone_r0", 0.0)) > 0.1
	if not has_zone and _ticks.size() > 0:
		has_zone = float(_ticks[0].get("zone_r", 0.0)) > 0.1
	if not has_zone:
		return
	_duel_zone_mesh = MeshInstance3D.new()
	_duel_zone_mesh.name = "DuelZoneSphere"
	var z_sph := SphereMesh.new()
	z_sph.radius = 1.0
	z_sph.height = 2.0
	z_sph.radial_segments = 48
	z_sph.rings = 24
	var z_mat := ShaderMaterial.new()
	z_mat.shader = load("res://shaders/duel_zone.gdshader")
	_duel_zone_mat = z_mat
	z_sph.material = z_mat
	_duel_zone_mesh.mesh = z_sph
	_duel_zone_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_duel_zone_mesh.visible = _show_duel_zone
	add_child(_duel_zone_mesh)
	_apply_duel_zone_settings()
	var z_center = _meta.get("duel_zone_center", Vector3.ZERO)
	if z_center is Vector3:
		_duel_zone_mesh.global_position = z_center


func _apply_duel_zone_settings() -> void:
	if _duel_zone_mat == null or not is_instance_valid(_duel_zone_mat):
		return
	var ss_z: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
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

func _set_duel_zone_visible(enabled: bool) -> void:
	_show_duel_zone = enabled
	if _duel_zone_mesh:
		_duel_zone_mesh.visible = _is_duel and enabled and (_duel_zone_mesh.scale.x > 0.1)

func _build_full_trajectories() -> bool:
	_traj_meshes.clear()
	if _ticks.is_empty():
		return true
	if _traj_shader == null:
		_traj_shader = Shader.new()
		_traj_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 traj_color : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float cur_time = 0.0;
void fragment() {
	ALBEDO = traj_color.rgb;
	ALPHA = (UV.x <= cur_time) ? 0.92 : 0.18;
}
"""
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var slice_t: int = Time.get_ticks_usec()
	var total_pids: int = _roster_pids.size()
	for pid_idx in range(total_pids):
		var pid: int = _roster_pids[pid_idx]
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var has_prev: bool = false
		var prev_pos := Vector3.ZERO
		var prev_t: float = 0.0

		for tk_i in range(_ticks.size()):
			var tk: Dictionary = _ticks[tk_i]
			var tk_t: float = float(tk.get("t", 0.0))
			for d_entry in (tk.get("d", []) as Array):
				if int(d_entry.get("pid", 0)) == pid:
					if bool(d_entry.get("dead", false)):
						has_prev = false
						break
					var p: Vector3 = d_entry.get("pos", Vector3.ZERO)
					if not has_prev:
						prev_pos = p
						prev_t = tk_t
						has_prev = true
					else:
						var dist: float = p.distance_to(prev_pos)
						if dist > 6.0:
							prev_pos = p
							prev_t = tk_t
						elif dist >= 0.18:
							verts.append(prev_pos)
							uvs.append(Vector2(prev_t, 0.0))
							verts.append(p)
							uvs.append(Vector2(tk_t, 0.0))
							prev_pos = p
							prev_t = tk_t
					break
			if not is_headless and (tk_i & 63) == 63 and Time.get_ticks_usec() - slice_t >= 8000:
				LoadingOverlayScript.update_progress(85.0 + 9.0 * float(pid_idx) / float(maxi(total_pids, 1)), I18nScript.t("Building trajectories (%d / %d)...") % [pid_idx + 1, total_pids])
				await get_tree().process_frame
				if not is_inside_tree():
					return false
				slice_t = Time.get_ticks_usec()

		if verts.size() < 2:
			continue

		var arr_mesh := ArrayMesh.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)

		var sm := ShaderMaterial.new()
		sm.shader = _traj_shader
		var t_col: Color = _traj_colors.get(pid, Color(0.2, 0.9, 1.0, 1.0))
		sm.set_shader_parameter("traj_color", t_col)
		sm.set_shader_parameter("cur_time", _playback_time)

		var mi := MeshInstance3D.new()
		mi.name = "DemoFullTrajectory_%d" % pid
		mi.top_level = true
		mi.mesh = arr_mesh
		mi.material_override = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = _show_trajectories
		add_child(mi)

		_traj_meshes[pid] = {
			"mi": mi,
			"mat": sm
		}
		if not is_headless and Time.get_ticks_usec() - slice_t >= 8000:
			LoadingOverlayScript.update_progress(85.0 + 9.0 * float(pid_idx + 1) / float(maxi(total_pids, 1)), I18nScript.t("Building trajectories (%d / %d)...") % [pid_idx + 1, total_pids])
			await get_tree().process_frame
			if not is_inside_tree():
				return false
			slice_t = Time.get_ticks_usec()
	return true

func _set_trajectories_visible(enabled: bool) -> void:
	_show_trajectories = enabled
	for pid in _traj_meshes:
		var mi: MeshInstance3D = _traj_meshes[pid].get("mi", null)
		if is_instance_valid(mi):
			mi.visible = enabled
	if enabled:
		_update_full_trajectories_time(_playback_time)

func _update_full_trajectories_time(t: float) -> void:
	if not _show_trajectories:
		return
	for pid in _traj_meshes:
		var sm: ShaderMaterial = _traj_meshes[pid].get("mat", null)
		if sm:
			sm.set_shader_parameter("cur_time", t)
