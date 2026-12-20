extends SceneTree

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const GameRulesScript = preload("res://autoload/game_rules.gd")
const BotBrainScript = preload("res://scripts/bots/bot_brain.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const MapScript = preload("res://maps/test_arena/map.gd")
const EditorSelScript = preload("res://scripts/maps/editor/editor_sel.gd")
const SpawnPitchPreviewScript = preload("res://scripts/ui/spawn_pitch_preview.gd")

const TEST_CFG := "user://test_p4_stage4_settings.cfg"

var _failed: int = 0
var _nodes_to_free: Array[Node] = []
var _autoload_ss_backup: Node = null
var _prev_play_mode: int = GameRulesScript.PlayMode.FOOTBALL
var _prev_player_touch: float = 1.5
var _prev_net_active: bool = false


func _cleanup() -> void:
	for n in _nodes_to_free:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	if _autoload_ss_backup != null and is_instance_valid(_autoload_ss_backup):
		_autoload_ss_backup.name = "SettingsService"
	_autoload_ss_backup = null
	GameRulesScript.play_mode = _prev_play_mode
	GameRulesScript.player_touch_radius = _prev_player_touch
	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm != null and "is_network_active" in nm:
		nm.is_network_active = _prev_net_active
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


func _check(cond: bool, msg: String) -> bool:
	if cond:
		print("✓ " + msg)
		return true
	printerr("❌ FAIL: " + msg)
	_failed += 1
	return false


func _swap_in_test_settings() -> Node:
	var existing := root.get_node_or_null("SettingsService")
	if existing != null and _autoload_ss_backup == null:
		_autoload_ss_backup = existing
		existing.name = "_SettingsServiceBackup"
	var ss: Node = SettingsServiceScript.new()
	ss.name = "SettingsService"
	ss.save_path = TEST_CFG
	root.add_child(ss)
	_nodes_to_free.append(ss)
	return ss


func _init() -> void:
	print("==================================================")
	print("  TESTING P4 STAGE 4 GAMEPLAY OPTIONS (O5-O8)")
	print("==================================================")
	call_deferred("_run")


func _run() -> void:
	_prev_play_mode = GameRulesScript.play_mode
	_prev_player_touch = GameRulesScript.player_touch_radius
	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm != null and "is_network_active" in nm:
		_prev_net_active = bool(nm.is_network_active)

	await process_frame
	var ss: Node = _swap_in_test_settings()
	await process_frame

	await _test_o5_duel_spawn_direction()
	await _test_o7_spawn_pitch_stand(ss)
	await _test_o6_collision_and_hitbox(ss)
	await _test_o8_zone_settings_and_shaders(ss)

	_cleanup()
	print("--------------------------------------------------")
	if _failed == 0:
		print("🎉 ALL P4 STAGE 4 GAMEPLAY OPTIONS TESTS PASSED!")
		quit(0)
	else:
		printerr("❌ FAILED CHECKS: %d" % _failed)
		quit(1)


func _test_o5_duel_spawn_direction() -> void:
	print("\n--- 1. O5 Duel Spawn Direction & Legacy Compatibility ---")
	var ed_m: Node3D = CustomMapIOScript._build_duel_marker(
		{"pos": [2.0, 3.0, 4.0], "rot": [25.0, 90.0, -15.0]},
		"duel_spawn_1",
		false,
		true
	)
	_check(ed_m != null, "Editor duel_spawn_1 marker created")
	if ed_m != null:
		var arrow: Node3D = ed_m.get_node_or_null("SpawnDirArrow") as Node3D
		_check(arrow != null, "Editor duel_spawn_1 has SpawnDirArrow")
		if arrow != null:
			var tip: Node3D = arrow.get_node_or_null("ArrowTip") as Node3D
			_check(tip != null and tip.position.z < -0.9, "SpawnDirArrow tip points forward along -Z")
		_check(
			absf(ed_m.rotation_degrees.x) < 0.01 and absf(ed_m.rotation_degrees.z) < 0.01 and absf(ed_m.rotation_degrees.y - 90.0) < 0.1,
			"Editor duel_spawn_1 zeroes X/Z tilt and keeps Y yaw"
		)
		ed_m.free()

	var ghost_m: Node3D = CustomMapIOScript._build_duel_marker(
		{"pos": [0.0, 1.0, 0.0], "rot": [30.0, -45.0, 20.0]},
		"duel_spawn_2",
		true,
		false
	)
	_check(ghost_m != null and ghost_m.get_node_or_null("SpawnDirArrow") != null, "Ghost duel_spawn_2 also shows SpawnDirArrow")
	if ghost_m != null:
		ghost_m.free()

	var leg_m: Node3D = CustomMapIOScript._build_duel_marker(
		{"pos": [5.0, 1.0, -5.0], "rot_y": 135.0},
		"duel_spawn_1",
		false,
		false
	)
	_check(leg_m != null and leg_m.is_in_group("duel_spawn_1"), "Legacy duel_spawn_1 without rot array builds gameplay marker")
	if leg_m != null:
		_check(absf(leg_m.rotation_degrees.y - 135.0) < 0.1 and absf(leg_m.rotation_degrees.x) < 0.01, "Legacy rot_y preserved cleanly")
		leg_m.free()

	# Проверка BotBrain._spawn_xf() обнуляет X/Z на спавне
	GameRulesScript.play_mode = GameRulesScript.PlayMode.DUEL
	var tilted_marker := Node3D.new()
	tilted_marker.position = Vector3(10.0, 2.0, -10.0)
	tilted_marker.rotation_degrees = Vector3(35.0, 72.0, -25.0)
	tilted_marker.add_to_group("duel_spawn_1")
	root.add_child(tilted_marker)
	_nodes_to_free.append(tilted_marker)

	var bot_proxy: Node3D = RemoteDroneProxyScript.new()
	bot_proxy.team = "orange"
	var bot := BotBrainScript.new()
	bot.setup(bot_proxy, 2, 0)
	root.add_child(bot_proxy)
	root.add_child(bot)
	_nodes_to_free.append(bot_proxy)
	_nodes_to_free.append(bot)
	await process_frame

	var bot_xf: Transform3D = bot._spawn_xf()
	_check(bot_xf.basis.y.distance_to(Vector3.UP) < 0.001, "BotBrain._spawn_xf() zeroes X/Z tilt (up == Vector3.UP)")
	var expected_fwd: Vector3 = Basis(Vector3.UP, tilted_marker.global_transform.basis.get_euler().y) * Vector3.FORWARD
	_check(
		(-bot_xf.basis.z).distance_to(expected_fwd) < 0.01,
		"BotBrain._spawn_xf() preserves Y yaw forward direction"
	)

	_nodes_to_free.erase(bot)
	_nodes_to_free.erase(bot_proxy)
	_nodes_to_free.erase(tilted_marker)
	root.remove_child(bot)
	bot.free()
	root.remove_child(bot_proxy)
	bot_proxy.free()
	root.remove_child(tilted_marker)
	tilted_marker.free()
	await process_frame

	# Проверка фильтрации дубликатов duel_spawn_1/2 в редакторе
	var existing_spawns := [{"type": "duel_spawn_1"}, {"type": "block"}]
	var paste_batch := [{"type": "duel_spawn_1"}, {"type": "duel_spawn_2"}, {"type": "duel_spawn_2"}, {"type": "block"}]
	var filt_res: Dictionary = EditorSelScript.filter_unique_duel_spawns(paste_batch, existing_spawns)
	var filt_objs: Array = filt_res.get("objs", [])
	_check(
		int(filt_res.get("skipped", 0)) == 2 and filt_objs.size() == 2
		and str(filt_objs[0].get("type", "")) == "duel_spawn_2"
		and str(filt_objs[1].get("type", "")) == "block",
		"filter_unique_duel_spawns keeps max 1 duel_spawn_1 and 1 duel_spawn_2"
	)


func _test_o7_spawn_pitch_stand(ss: Node) -> void:
	print("\n--- 2. O7 Spawn Pitch Stand (Drone Launch Angle) ---")
	var gp_sig_cnt: Array[int] = [0]
	var cb := func() -> void: gp_sig_cnt[0] += 1
	ss.gameplay_options_changed.connect(cb)

	ss.set_spawn_pitch_deg(-15.0)
	_check(is_equal_approx(ss.spawn_pitch_deg, 0.0), "spawn_pitch_deg clamps negative to 0.0")
	ss.set_spawn_pitch_deg(95.0)
	_check(is_equal_approx(ss.spawn_pitch_deg, 60.0), "spawn_pitch_deg clamps >60 to 60.0")
	ss.set_spawn_pitch_deg(30.0)
	_check(is_equal_approx(ss.spawn_pitch_deg, 30.0) and gp_sig_cnt[0] == 3, "set_spawn_pitch_deg emits gameplay_options_changed")
	ss.save_settings(TEST_CFG)

	var ss_reload: Node = SettingsServiceScript.new()
	ss_reload.save_path = TEST_CFG
	root.add_child(ss_reload)
	await process_frame
	_check(is_equal_approx(ss_reload.spawn_pitch_deg, 30.0), "spawn_pitch_deg persists across save/load")
	ss_reload.free()

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	var arena_env := Node3D.new()
	root.add_child(arena_env)
	_nodes_to_free.append(arena_env)

	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var floor_cs := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(40.0, 1.0, 40.0)
	floor_cs.shape = floor_box
	floor_body.add_child(floor_cs)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	arena_env.add_child(floor_body)

	var spawns_node := Node3D.new()
	spawns_node.name = "Spawns"
	var sp_marker := Node3D.new()
	sp_marker.name = "blue_1"
	sp_marker.position = Vector3(0.0, 0.04, 0.0)
	sp_marker.rotation_degrees = Vector3(12.0, 0.0, -8.0)
	spawns_node.add_child(sp_marker)
	arena_env.add_child(spawns_node)

	var drone_scene: PackedScene = load("res://scenes/player_drone.tscn")
	var player_drone: CharacterBody3D = drone_scene.instantiate() as CharacterBody3D
	arena_env.add_child(player_drone)
	await physics_frame
	await physics_frame

	var aligned_t: Transform3D = player_drone.get_aligned_spawn_transform(sp_marker.global_transform)
	_check(aligned_t.basis.y.distance_to(Vector3.UP) < 0.001, "get_aligned_spawn_transform contract remains flat")

	var launch_t: Transform3D = player_drone.get_launch_spawn_transform(sp_marker.global_transform, true)
	_check(launch_t.basis.y.z < -0.45, "get_launch_spawn_transform tilts thrust vector forward (-Z) at 30 deg")
	_check(launch_t.origin.y >= 0.08, "get_launch_spawn_transform lifts drone cleanly above floor (y=%.3f)" % launch_t.origin.y)

	var y_before: float = player_drone.global_position.y
	for _i in range(10):
		await physics_frame
	var tilt_deg: float = rad_to_deg(player_drone.global_transform.basis.y.angle_to(Vector3.UP))
	_check(
		absf(tilt_deg - 30.0) < 0.5 and absf(player_drone.global_position.y - y_before) < 0.005,
		"DISARMED drone holds 30 deg spawn stand pose without dropping (tilt=%.2f)" % tilt_deg
	)
	_check(
		player_drone.get_node_or_null("CollisionDebugMesh") == null and player_drone.get_node_or_null("HitboxDebugMesh") == null,
		"PlayerDrone does not spawn debug spheres around local FPV camera"
	)

	_nodes_to_free.erase(arena_env)
	root.remove_child(arena_env)
	arena_env.free()
	await physics_frame

	# Проверка миниатюры тестовой комнаты от 1-го лица SpawnPitchPreview
	var preview: Control = SpawnPitchPreviewScript.new()
	preview.size = Vector2(320.0, 132.0)
	root.add_child(preview)
	_nodes_to_free.append(preview)
	preview.set_angles(0.0, 25.0, 90.0)
	_check(is_equal_approx(preview.get_net_camera_pitch_deg(), 25.0), "SpawnPitchPreview net angle (0, 25) == +25 deg")
	preview.set_angles(25.0, 25.0, 90.0)
	_check(is_equal_approx(preview.get_net_camera_pitch_deg(), 0.0), "SpawnPitchPreview net angle (25, 25) == 0 deg")
	preview.set_angles(45.0, 25.0, 100.0)
	_check(is_equal_approx(preview.get_net_camera_pitch_deg(), -20.0), "SpawnPitchPreview net angle (45, 25) == -20 deg")
	ss.camera_angle = 25.0
	preview.bind_settings(ss)
	await process_frame
	_check(is_equal_approx(preview.spawn_pitch_deg, 30.0) and is_equal_approx(preview.get_net_camera_pitch_deg(), -5.0), "SpawnPitchPreview syncs with SettingsService")
	_nodes_to_free.erase(preview)
	root.remove_child(preview)
	preview.free()
	await process_frame

	ss.gameplay_options_changed.disconnect(cb)


func _test_o6_collision_and_hitbox(ss: Node) -> void:
	print("\n--- 3. O6 Drone Collision & Hitbox Visualization ---")
	ss.set_show_drone_collision(true)
	ss.set_show_drone_hitbox(true)
	ss.save_settings(TEST_CFG)

	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm != null and "is_network_active" in nm:
		nm.is_network_active = false
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.player_touch_radius = 1.70

	var holder := Node3D.new()
	root.add_child(holder)
	_nodes_to_free.append(holder)

	var bot_proxy: Node3D = RemoteDroneProxyScript.new()
	holder.add_child(bot_proxy)
	bot_proxy.set_player_info(9001, "Bot1", "blue", "hybrid", true)

	var player_proxy: Node3D = RemoteDroneProxyScript.new()
	holder.add_child(player_proxy)
	player_proxy.set_player_info(2, "RemotePilot", "orange", "hybrid", false)
	await process_frame

	var bot_col: MeshInstance3D = bot_proxy.get_node_or_null("CollisionDebugMesh") as MeshInstance3D
	var bot_hb: MeshInstance3D = bot_proxy.get_node_or_null("HitboxDebugMesh") as MeshInstance3D
	var pl_col: MeshInstance3D = player_proxy.get_node_or_null("CollisionDebugMesh") as MeshInstance3D
	_check(bot_col != null and bot_col.visible and bot_col.mesh is SphereMesh, "Bot proxy shows SphereMesh collision debug")
	if bot_col != null and bot_col.mesh is SphereMesh:
		_check(is_equal_approx((bot_col.mesh as SphereMesh).radius, GameRulesScript.DRONE_RADIUS), "Bot collision sphere radius == 0.22m")
	_check(pl_col != null and pl_col.visible and pl_col.mesh is ArrayMesh, "Remote player proxy shows 48-vertex flat hull ArrayMesh")
	_check(bot_hb != null and bot_hb.visible and is_equal_approx(bot_hb.scale.x, 1.70), "Hitbox sphere reflects GameRules.get_player_touch_radius() == 1.70m")

	GameRulesScript.player_touch_radius = 2.10
	await process_frame
	_check(is_equal_approx(bot_hb.scale.x, 2.10), "Hitbox sphere updates dynamically when touch radius changes")

	bot_proxy.set_anti_bus_shrunk(true)
	_check(is_equal_approx(bot_hb.scale.x, GameRulesScript.ANTI_BUS_TACKLE_SHRINK_RADIUS), "Hitbox sphere shrinks to 0.55m on anti-bus")

	bot_proxy.die()
	_check(not bot_col.visible and not bot_hb.visible, "Dead proxy hides collision and hitbox debug meshes")

	bot_proxy.reset_drone()
	_check(bot_col.visible and bot_hb.visible and is_equal_approx(bot_hb.scale.x, 2.10), "Reset proxy restores collision and normal hitbox radius")

	ss.set_show_drone_collision(false)
	ss.set_show_drone_hitbox(false)
	await process_frame
	_check(not bot_col.visible and not bot_hb.visible, "Toggling flags off hides collision and hitbox meshes")

	_nodes_to_free.erase(holder)
	root.remove_child(holder)
	holder.free()
	await process_frame


func _test_o8_zone_settings_and_shaders(ss: Node) -> void:
	print("\n--- 4. O8 Zone Color, Alpha >= 15%, Distance & Always Visible ---")
	var z_sig_cnt: Array[int] = [0]
	var cb := func() -> void: z_sig_cnt[0] += 1
	ss.zone_settings_changed.connect(cb)

	ss.set_zone_alpha(0.02)
	_check(is_equal_approx(ss.zone_alpha, 0.15), "zone_alpha clamps strictly >= 0.15")
	ss.set_zone_color(Color(0.95, 0.25, 0.15, 0.5))
	_check(is_equal_approx(ss.zone_color.r, 0.95) and is_equal_approx(ss.zone_color.a, 1.0), "set_zone_color stores RGB cleanly")
	ss.set_zone_vis_distance(0.0)
	_check(is_equal_approx(ss.zone_vis_distance, 0.0), "zone_vis_distance 0.0 selects map default")
	ss.set_zone_vis_distance(115.0)
	_check(is_equal_approx(ss.zone_vis_distance, 115.0), "zone_vis_distance supports manual meters")
	ss.set_zone_always_visible(true)
	_check(ss.zone_always_visible and z_sig_cnt[0] == 5, "zone_settings_changed emitted for each zone setter")
	ss.save_settings(TEST_CFG)

	var ss_reload: Node = SettingsServiceScript.new()
	ss_reload.save_path = TEST_CFG
	root.add_child(ss_reload)
	await process_frame
	_check(
		is_equal_approx(ss_reload.zone_alpha, 0.15)
		and is_equal_approx(ss_reload.zone_color.r, 0.95)
		and is_equal_approx(ss_reload.zone_vis_distance, 115.0)
		and ss_reload.zone_always_visible,
		"Zone settings persist across save/load"
	)
	ss_reload.free()

	var sh_duel: Shader = load("res://shaders/duel_zone.gdshader")
	var sh_bounds: Shader = load("res://shaders/plasma_bounds.gdshader")
	_check(sh_duel != null and not sh_duel.code.is_empty(), "duel_zone.gdshader loads cleanly")
	_check(sh_bounds != null and not sh_bounds.code.is_empty(), "plasma_bounds.gdshader loads cleanly")

	ss.set_zone_vis_distance(0.0)
	ss.set_zone_always_visible(false)
	var arena := Node3D.new()
	arena.set_script(MapScript)
	arena.set_process(false)
	arena.world_mode = CustomMapIOScript.WORLD_MODE_OPEN
	arena.editor_mode = false
	arena.demo_mode = false
	arena.duel_mode = false
	arena.preview_only = true
	root.add_child(arena)
	_nodes_to_free.append(arena)
	arena.preview_only = false
	arena.apply_custom_world_config({
		"world_mode": CustomMapIOScript.WORLD_MODE_OPEN,
		"map_type": CustomMapIOScript.MAP_TYPE_FOOTBALL,
		"bounds": {
			"enabled": true,
			"shape": "box",
			"pos": [0.0, 50.0, 0.0],
			"size": [120.0, 80.0, 120.0],
			"rot": [0.0, 0.0, 0.0],
			"ceiling": true,
			"fade_dist": 38.0
		}
	})
	arena.rebuild_open_bounds()
	await process_frame

	var p_mat: ShaderMaterial = arena._plasma_bounds_mat
	_check(p_mat != null, "map.gd caches _plasma_bounds_mat")
	if p_mat != null:
		_check(is_equal_approx(float(p_mat.get_shader_parameter("fade_far")), 38.0), "zone_vis_distance=0 uses map fade_dist (38m)")
		_check(is_equal_approx(float(p_mat.get_shader_parameter("always_visible")), 0.0), "always_visible defaults to 0.0")
		_check(is_equal_approx(float(p_mat.get_shader_parameter("alpha_base")), 0.15), "alpha_base >= 0.15 applied to material")
		ss.set_zone_vis_distance(120.0)
		ss.set_zone_always_visible(true)
		ss.set_zone_alpha(0.65)
		_check(
			is_equal_approx(float(p_mat.get_shader_parameter("fade_far")), 120.0)
			and is_equal_approx(float(p_mat.get_shader_parameter("always_visible")), 1.0)
			and is_equal_approx(float(p_mat.get_shader_parameter("alpha_base")), 0.65),
			"map.gd updates plasma shader live on zone_settings_changed"
		)

	_nodes_to_free.erase(arena)
	root.remove_child(arena)
	arena.free()
	await process_frame
	ss.zone_settings_changed.disconnect(cb)
