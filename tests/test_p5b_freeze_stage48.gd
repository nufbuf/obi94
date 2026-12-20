extends SceneTree

const GameRulesScript := preload("res://autoload/game_rules.gd")
const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const MinimapHudScript := preload("res://scripts/ui/minimap_hud.gd")
const FreezeTagHudScript := preload("res://scripts/ui/freeze_tag_hud.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const FreezeSoloControllerScript := preload("res://scripts/world/freeze_solo_controller.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const DroneFreezeSpectatorScript := preload("res://scripts/drone/drone_freeze_spectator.gd")
const HudSettingsPanelScript := preload("res://ui/components/hud_settings_panel.gd")

var _failed: bool = false
var _cleanup_nodes: Array[Node] = []


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("FAIL: " + msg)
		_failed = true
		quit(1)
		return false
	return true


class FakeMatchDrone extends Node3D:
	var net_peer_id: int = 1
	var current_team: String = "blue"
	var is_frozen: bool = false
	var is_dead: bool = false
	var is_paused: bool = false
	var velocity: Vector3 = Vector3.ZERO
	var player_state: Variant = null
	var flight_model: Variant = null
	var camera: Camera3D = null
	var camera_tilt_angle: float = 25.0
	var drone_visual_model: Node3D = null
	var local_ice_sphere: Node3D = null
	var pause_menu: Control = null
	var end_game_scoreboard: Control = null
	var mod_chat: Variant = null
	var freeze_tag_manager: Node = null
	var remote_drones: Dictionary = {}
	var applied_role_is_hunter: int = -1
	var spawn_transform: Transform3D = Transform3D.IDENTITY

	func _ready() -> void:
		if camera == null:
			camera = Camera3D.new()
			add_child(camera)

	func _apply_mouse_capture() -> void:
		pass

	func _find_spawn_transform(_team: String, _idx: int = 0) -> Transform3D:
		return Transform3D.IDENTITY

	func reset_drone(_restore_hp: bool = true) -> void:
		is_dead = false
		is_frozen = false

	func apply_freeze_role_color(is_hunter: bool) -> void:
		applied_role_is_hunter = 1 if is_hunter else 0


func _test_role_colors_across_rounds() -> void:
	var orig_mode: int = GameRulesScript.play_mode
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG

	var arena := Node3D.new()
	_cleanup_nodes.append(arena)
	root.add_child(arena)

	var drone := FakeMatchDrone.new()
	drone.current_team = "blue"
	drone.net_peer_id = 1
	arena.add_child(drone)

	var ally_bot := RemoteDroneProxyScript.new()
	ally_bot.set_player_info(9001, "AllyBot", "blue", "hybrid", true, "")
	ally_bot.set_is_teammate(true)
	arena.add_child(ally_bot)
	drone.remote_drones[9001] = ally_bot

	var enemy_bot := RemoteDroneProxyScript.new()
	enemy_bot.set_player_info(9002, "EnemyBot", "orange", "hybrid", true, "")
	enemy_bot.set_is_teammate(false)
	arena.add_child(enemy_bot)
	drone.remote_drones[9002] = enemy_bot

	var ctrl: Node = FreezeSoloControllerScript.new()
	arena.add_child(ctrl)
	# Раунд 1: blue = Охотники, orange = Убегающие
	ctrl.setup(drone, "blue", 4, 90.0, 5.0)
	var col_blue: Color = RemoteDroneProxyScript.TEAM_COLORS["blue"]
	var col_orange: Color = RemoteDroneProxyScript.TEAM_COLORS["orange"]

	if not _assert(drone.applied_role_is_hunter == 1, "Round 1: local blue must be hunter"):
		GameRulesScript.play_mode = orig_mode
		return
	if not _assert(ally_bot._get_visual_color() == col_blue, "Round 1: blue ally must use hunter blue color"):
		GameRulesScript.play_mode = orig_mode
		return
	if not _assert(enemy_bot._get_visual_color() == col_orange, "Round 1: orange enemy must use runner orange color"):
		GameRulesScript.play_mode = orig_mode
		return

	# Переход во 2-й раунд: смена ролей -> blue становится Убегающими (оранжевые!)
	ctrl.mgr._begin_next_round("orange")
	if not _assert(drone.applied_role_is_hunter == 0, "Round 2: local blue must become runner"):
		GameRulesScript.play_mode = orig_mode
		return
	if not _assert(ally_bot._get_visual_color() == col_orange, "Round 2: blue ally runner must turn orange"):
		GameRulesScript.play_mode = orig_mode
		return
	if not _assert(enemy_bot._get_visual_color() == col_blue, "Round 2: orange enemy hunter must turn blue"):
		GameRulesScript.play_mode = orig_mode
		return

	# Проверяем, что reset_drone() и _refresh_avatar_texture() не откатывают цвет к статическому team
	ally_bot.reset_drone(true)
	ally_bot._refresh_avatar_texture()
	if not _assert(ally_bot._get_visual_color() == col_orange and ally_bot.beacon_light.light_color == col_orange, "reset_drone and _refresh_avatar_texture must preserve round role color override"):
		GameRulesScript.play_mode = orig_mode
		return

	GameRulesScript.play_mode = orig_mode


func _test_minimap_math_cache_and_hud_layout() -> void:
	# 1. Бессрывный heading_xz при чистом крене и крутом пикировании/кабрировании
	var b_roll := Basis(Vector3.UP, 0.0) * Basis(Vector3.FORWARD, deg_to_rad(80.0))
	var h_roll: Vector2 = MinimapHudScript.extract_stable_heading_xz(b_roll)
	if not _assert(absf(h_roll.x) < 0.05 and h_roll.y < -0.95, "Pure roll must not shift forward XZ heading"):
		return

	var b_dive := Basis(Vector3.RIGHT, deg_to_rad(-89.5))
	var h_dive: Vector2 = MinimapHudScript.extract_stable_heading_xz(b_dive)
	if not _assert(h_dive.is_normalized() and absf(h_dive.x) < 0.1 and h_dive.y < -0.9, "Vertical dive must keep stable forward heading without flipping"):
		return

	# 2. Учёт поворота препятствий, тонких стен и крыши (is_slab)
	var arena := Node3D.new()
	_cleanup_nodes.append(arena)
	root.add_child(arena)

	var thin_wall := CSGBox3D.new()
	thin_wall.size = Vector3(12.0, 6.0, 0.4)
	thin_wall.position = Vector3(5.0, 3.0, 0.0)
	thin_wall.rotation = Vector3(0.0, deg_to_rad(45.0), 0.0)
	arena.add_child(thin_wall)

	var roof := CSGBox3D.new()
	roof.size = Vector3(40.0, 0.8, 40.0)
	roof.position = Vector3(0.0, 10.0, 0.0)
	arena.add_child(roof)

	var mm: Control = MinimapHudScript.new()
	mm._use_service_layout = false
	_cleanup_nodes.append(mm)
	root.add_child(mm)
	mm.rebuild_map_cache(arena)

	if not _assert(mm._static_obstacles.size() == 2, "Thin rotated wall and roof slab must both be cached"):
		return
	var wall_obs: Dictionary = {}
	var roof_obs: Dictionary = {}
	for obs in mm._static_obstacles:
		if float(obs["min_y"]) > 8.0:
			roof_obs = obs
		else:
			wall_obs = obs
	if not _assert(not wall_obs.is_empty() and not roof_obs.is_empty(), "Both wall and roof must be found in _static_obstacles"):
		return
	if not _assert((wall_obs["poly"] as PackedVector2Array).size() == 4, "Rotated wall must cache 4-point OBB polygon"):
		return
	if not _assert(bool(roof_obs["is_slab"]) and not bool(wall_obs["is_slab"]), "Roof slab must be flagged is_slab=true and thin wall is_slab=false"):
		return
	if not _assert(MinimapHudScript.classify_obstacle_slice(float(roof_obs["min_y"]), float(roof_obs["max_y"]), 8.5, 1.4, true) == 0, "Roof slab above drone must always be hidden (0)"):
		return

	# 3. HudSettingsPanel + SettingsService: HUD_WIDGET_IDS == 11 и перетаскивание миникарты
	if not _assert(SettingsServiceScript.HUD_WIDGET_IDS.size() == 11, "HUD_WIDGET_IDS contract (size == 11) must stay intact"):
		return
	var ss: Node = root.get_node_or_null("SettingsService")
	if not _assert(ss != null, "SettingsService autoload required"):
		return
	var saved_mm_cfg: Dictionary = ss.get_hud_widget_cfg("minimap")

	var panel: Control = HudSettingsPanelScript.new()
	_cleanup_nodes.append(panel)
	root.add_child(panel)
	await process_frame
	panel._select_widget_by_id("minimap")
	if not _assert(panel._selected_widget_id() == "minimap", "HudSettingsPanel must allow selecting minimap widget"):
		ss.set_hud_widget_cfg("minimap", saved_mm_cfg, false)
		return
	var mm_rect: Rect2 = panel._get_preview_widget_rect("minimap")
	var hit_id: String = panel._hit_test_widget(mm_rect.get_center())
	if not _assert(hit_id == "minimap", "Hit test on minimap preview must return 'minimap'"):
		ss.set_hud_widget_cfg("minimap", saved_mm_cfg, false)
		return
	ss.set_hud_widget_cfg("minimap", {"offset": Vector2(-320.0, 240.0), "scale": 1.25}, false)
	var updated_cfg: Dictionary = ss.get_hud_widget_cfg("minimap")
	if not _assert(absf(float(updated_cfg["scale"]) - 1.25) < 0.01 and absf((updated_cfg["offset"] as Vector2).x - (-320.0)) < 0.5, "Minimap hud_layout must support free offset and scale"):
		ss.set_hud_widget_cfg("minimap", saved_mm_cfg, false)
		return
	ss.set_hud_widget_cfg("minimap", saved_mm_cfg, false)


func _test_hud_4v4_countdown_and_clean_end() -> void:
	var orig_mode: int = GameRulesScript.play_mode
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG

	var mgr: Node = FreezeTagManagerScript.new()
	_cleanup_nodes.append(mgr)
	root.add_child(mgr)
	mgr.configure(4, 90.0, 5.0, true, 12.0)
	mgr.countdown_sec = 3.0
	mgr.runner_headstart_sec = 3.0
	for i in range(1, 5):
		mgr.register_player(i, "blue")
	for j in range(5, 9):
		mgr.register_player(j, "orange")
	mgr.start_match("blue")

	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.disable_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	_cleanup_nodes.append(sv)
	root.add_child(sv)

	var hud: Control = FreezeTagHudScript.new()
	sv.add_child(hud)
	hud.bind_manager(mgr, 1, "blue")
	await process_frame
	await process_frame

	if not _assert(hud._countdown_panel.visible and hud._lbl_cd_num.text == "3", "Countdown panel must appear in ROUND_COUNTDOWN"):
		GameRulesScript.play_mode = orig_mode
		return

	# Переводим в фазу форы (охотники видят отсчёт "ОХОТА ЧЕРЕЗ")
	mgr.tick(3.1)
	hud._refresh_from_manager()
	if not _assert(hud._countdown_panel.visible and hud._lbl_cd_caption.text.contains("ОХОТА"), "Hunter must see headstart countdown overlay"):
		GameRulesScript.play_mode = orig_mode
		return

	# Заканчиваем фору и замораживаем / убиваем пару игроков
	mgr.tick(3.1)
	mgr.update_player_position(1, Vector3(0.0, 2.0, 0.0))
	mgr.update_player_position(5, Vector3(0.1, 2.0, 0.0))
	mgr.tick(0.05) # 5 заморожен
	mgr.mark_player_dead(6) # 6 выбыл с респавном
	hud._refresh_from_manager()

	if not _assert(hud._orange_slots[0]["frost"].visible, "Frozen player slot must show FrostOverlay"):
		GameRulesScript.play_mode = orig_mode
		return
	if not _assert(hud._orange_slots[1]["dead"].visible and hud._orange_slots[1]["respawn_bg"].visible, "Dead player slot must show DeadOverlay + respawn timer"):
		GameRulesScript.play_mode = orig_mode
		return

	var top_rect := Rect2(hud._top_panel.position, hud._top_panel.size)
	var mm_rect := Rect2(hud.minimap.position, hud.minimap.size)
	var f3_rect := Rect2(16.0, 14.0, 210.0, 22.0)
	if not _assert(not top_rect.intersects(mm_rect) and not top_rect.intersects(f3_rect), "4v4 FreezeTopBar must not overlap minimap or F3 hint at 1280x720"):
		GameRulesScript.play_mode = orig_mode
		return

	# Проверка чистого финала + блокировки ввода зрителя при открытом EndGameScoreboard
	var d_wrap := Node3D.new()
	_cleanup_nodes.append(d_wrap)
	root.add_child(d_wrap)
	var d_hud := CanvasLayer.new()
	d_hud.name = "HUD"
	var fd := FakeMatchDrone.new()
	d_wrap.add_child(fd)
	fd.add_child(d_hud)
	var egs := Control.new()
	egs.name = "EndGameScoreboard"
	egs.visible = true
	fd.end_game_scoreboard = egs
	d_hud.add_child(egs)

	var spec = DroneFreezeSpectatorScript.new(fd)
	spec.enter_frozen(Vector3.ZERO, Basis.IDENTITY)
	if not _assert(spec.is_input_blocked(), "Spectator input must be blocked when EndGameScoreboard is visible"):
		GameRulesScript.play_mode = orig_mode
		return
	spec.reset_all()
	if not _assert(not spec.spectator_active and not spec._spec_bar.visible and not spec._ice_vignette.visible, "Spectator reset_all must hide bar and vignette"):
		GameRulesScript.play_mode = orig_mode
		return

	hud._on_match_ended("blue", false, {})
	if not _assert(not hud.visible and not hud._banner_panel.visible and not hud._countdown_panel.visible, "FreezeTagHud must hide cleanly at match end"):
		GameRulesScript.play_mode = orig_mode
		return

	GameRulesScript.play_mode = orig_mode


func _test_hitbox_shader_and_contracts() -> void:
	var ss: Node = root.get_node_or_null("SettingsService")
	var saved_hb: bool = bool(ss.show_drone_hitbox)
	var saved_col: Color = ss.drone_hitbox_color
	ss.show_drone_hitbox = true
	ss.drone_hitbox_color = Color(0.25, 0.95, 0.55, 1.0)

	var proxy: Node3D = RemoteDroneProxyScript.new()
	_cleanup_nodes.append(proxy)
	root.add_child(proxy)
	proxy.set_player_info(33, "HitboxProbe", "blue", "hybrid", false, "")
	proxy._refresh_debug_visual_settings()

	var ok_mesh: bool = _assert(proxy.hitbox_debug_mesh.mesh is ArrayMesh and proxy.hitbox_debug_mesh.mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_LINES, "Hitbox mesh must stay ArrayMesh PRIMITIVE_LINES")
	var ok_mat: bool = _assert(proxy.hitbox_debug_mesh.material_override is ShaderMaterial, "Hitbox must use ShaderMaterial for anti-clutter focus fade")
	var ok_std: bool = _assert(proxy._hitbox_mat_normal != null and absf(proxy._hitbox_mat_normal.albedo_color.g - 0.95) < 0.05, "Legacy _hitbox_mat_normal must stay synced with drone_hitbox_color")
	var ok_col: bool = _assert(proxy.collision_debug_mesh.material_override is ShaderMaterial, "Collision debug mesh must use Fresnel rim ShaderMaterial")

	ss.show_drone_hitbox = saved_hb
	ss.drone_hitbox_color = saved_col
	if not (ok_mesh and ok_mat and ok_std and ok_col):
		return


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	_test_role_colors_across_rounds()
	if _failed: return
	await _test_minimap_math_cache_and_hud_layout()
	if _failed: return
	await _test_hud_4v4_countdown_and_clean_end()
	if _failed: return
	_test_hitbox_shader_and_contracts()
	if _failed: return

	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	print("✅ PASS: test_p5b_freeze_stage48")
	quit(0)
