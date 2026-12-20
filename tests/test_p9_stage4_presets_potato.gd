extends SceneTree

# ==============================================================================
# test_p9_stage4_presets_potato.gd:
# Тест Этапа 4 П9 — пресеты «Картошка» (5) и «Ультра» (6),
# рычаги Viewport/RenderingServer, вкладка графики с 3 тумблерами,
# лёгкие шейдеры, стекло и свет на пресете «Картошка».
# ==============================================================================

const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const SettingsScreenScript := preload("res://ui/settings/settings_screen.gd")
const ArenaScene := preload("res://maps/test_arena/map.tscn")
const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const BallScene := preload("res://scenes/world/football_ball.tscn")

const TMP_CFG_PATH := "user://test_p9_stage4_presets_tmp.cfg"

var _failed: int = 0
var _cleanup: Array[Node] = []


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_failed += 1


func _check(cond: bool, msg: String) -> bool:
	if cond:
		return true
	_fail(msg)
	return false


func _has_uniform(sh: Shader, u_name: String) -> bool:
	if sh == null:
		return false
	for u in sh.get_shader_uniform_list():
		if str(u.get("name", "")) == u_name:
			return true
	return false


func _cleanup_all() -> void:
	for n in _cleanup:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup.clear()
	var abs_p: String = ProjectSettings.globalize_path(TMP_CFG_PATH)
	if FileAccess.file_exists(abs_p):
		DirAccess.remove_absolute(abs_p)


func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   P9 STAGE 4: POTATO & ULTRA PRESETS, RS & SHADERS TEST")
	print("=".repeat(60))
	call_deferred("_run")


func _run() -> void:
	await process_frame

	# 1. Проверка изолированного SettingsService и переключения всех 7 пресетов (0..6)
	var ss: Node = SettingsServiceScript.new()
	ss.save_path = TMP_CFG_PATH
	root.add_child(ss)
	_cleanup.append(ss)

	_check(SettingsServiceScript.SETTINGS_SCHEMA_VERSION == 3, "SETTINGS_SCHEMA_VERSION must remain 3")
	_check(SettingsServiceScript.GFX_PRESET_LOW == 0, "GFX_PRESET_LOW must be 0")
	_check(SettingsServiceScript.GFX_PRESET_BALANCED == 1, "GFX_PRESET_BALANCED must be 1")
	_check(SettingsServiceScript.GFX_PRESET_HIGH == 2, "GFX_PRESET_HIGH must be 2")
	_check(SettingsServiceScript.GFX_PRESET_CUSTOM == 3, "GFX_PRESET_CUSTOM must be 3")
	_check(SettingsServiceScript.GFX_PRESET_ESPORTS == 4, "GFX_PRESET_ESPORTS must be 4")
	_check(SettingsServiceScript.GFX_PRESET_POTATO == 5, "GFX_PRESET_POTATO must be 5")
	_check(SettingsServiceScript.GFX_PRESET_ULTRA == 6, "GFX_PRESET_ULTRA must be 6")

	# 1a. Картошка (5)
	ss.set_graphics_preset(SettingsServiceScript.GFX_PRESET_POTATO)
	_check(ss.graphics_quality_preset == 5 and ss.is_potato_preset(), "POTATO preset active")
	_check(is_equal_approx(ss.render_scale, 0.55) and ss.anti_aliasing == 0, "POTATO render_scale=0.55, AA=0")
	_check(not ss.shadows_enabled and not ss.glow_enabled and ss.fast_sky_enabled, "POTATO disables shadows/glow and enables fast_sky")
	_check(ss.is_low_gpu_mode() and ss.get_graphics_tier() == 0 and not ss.is_anti_pattern_allowed(), "POTATO tier=0, anti_pattern=false")
	_check(is_equal_approx(ss.get_arena_camera_far(), 300.0) and is_equal_approx(ss.get_open_world_camera_far(), 1200.0), "POTATO camera_far must be 300/1200")
	_check(is_equal_approx(root.mesh_lod_threshold, 4.0), "POTATO mesh_lod_threshold must be 4.0")
	_check(root.positional_shadow_atlas_size == 0, "POTATO positional_shadow_atlas_size must be 0")
	_check(root.anisotropic_filtering_level == Viewport.ANISOTROPY_DISABLED, "POTATO anisotropy must be DISABLED")
	_check(not root.use_debanding, "POTATO use_debanding must be false")

	# 1b. Киберспорт (4)
	ss.set_graphics_preset(SettingsServiceScript.GFX_PRESET_ESPORTS)
	_check(ss.is_esports_preset() and not ss.is_potato_preset() and not ss.is_anti_pattern_allowed(), "ESPORTS preset flags")
	_check(is_equal_approx(ss.render_scale, 0.70) and ss.anti_aliasing == 0 and ss.low_latency_mode, "ESPORTS values")
	_check(is_equal_approx(root.mesh_lod_threshold, 3.0) and root.positional_shadow_atlas_size == 0, "ESPORTS RS/viewport params")

	# 1c. Низкие (0)
	ss.set_graphics_preset(SettingsServiceScript.GFX_PRESET_LOW)
	_check(ss.is_low_gpu_mode() and not ss.is_anti_pattern_allowed(), "LOW preset flags")
	_check(is_equal_approx(ss.render_scale, 0.75) and ss.anti_aliasing == 1, "LOW values")
	_check(is_equal_approx(root.mesh_lod_threshold, 2.5) and root.positional_shadow_atlas_size == 0, "LOW RS/viewport params")

	# 1d. Баланс (1)
	ss.set_graphics_preset(SettingsServiceScript.GFX_PRESET_BALANCED)
	_check(not ss.is_low_gpu_mode() and ss.get_graphics_tier() == 1 and not ss.is_anti_pattern_allowed(), "BALANCED tier=1, anti_pattern=false")
	_check(is_equal_approx(ss.render_scale, 0.85) and ss.anti_aliasing == 1 and ss.shadows_enabled and ss.glow_enabled, "BALANCED values")
	_check(is_equal_approx(root.mesh_lod_threshold, 1.5) and root.positional_shadow_atlas_size == 1024 and root.anisotropic_filtering_level == Viewport.ANISOTROPY_2X, "BALANCED RS/viewport params")

	# 1e. Высокие (2)
	ss.set_graphics_preset(SettingsServiceScript.GFX_PRESET_HIGH)
	_check(ss.get_graphics_tier() == 2 and ss.is_anti_pattern_allowed(), "HIGH tier=2, anti_pattern=true")
	_check(is_equal_approx(ss.render_scale, 1.0) and ss.anti_aliasing == 2 and ss.shadows_enabled and ss.glow_enabled and not ss.fast_sky_enabled, "HIGH values")
	_check(is_equal_approx(root.mesh_lod_threshold, 1.0) and root.positional_shadow_atlas_size == 2048 and root.anisotropic_filtering_level == Viewport.ANISOTROPY_4X and root.use_debanding, "HIGH RS/viewport params")

	# 1f. Ультра (6)
	ss.set_graphics_preset(SettingsServiceScript.GFX_PRESET_ULTRA)
	_check(ss.is_ultra_preset() and ss.get_graphics_tier() >= 2 and ss.is_anti_pattern_allowed(), "ULTRA tier>=2, anti_pattern=true")
	_check(is_equal_approx(ss.render_scale, 1.0) and ss.anti_aliasing == 2 and ss.shadows_enabled and ss.glow_enabled and not ss.fast_sky_enabled, "ULTRA values")
	_check(is_equal_approx(root.mesh_lod_threshold, 0.5) and root.positional_shadow_atlas_size == 4096 and root.anisotropic_filtering_level == Viewport.ANISOTROPY_8X and root.use_debanding, "ULTRA RS/viewport params")

	# 1g. Сохранение и повторная загрузка пресетов 5 и 6
	ss.save_settings(TMP_CFG_PATH)
	var ss_reload: Node = SettingsServiceScript.new()
	ss_reload.save_path = TMP_CFG_PATH
	root.add_child(ss_reload)
	_cleanup.append(ss_reload)
	_check(ss_reload.graphics_quality_preset == SettingsServiceScript.GFX_PRESET_ULTRA and ss_reload.is_ultra_preset(), "ULTRA preset must reload cleanly")

	# 1h. Ручные тумблеры переводят в CUSTOM (3)
	ss.set_shadows_enabled(false, true)
	_check(ss.graphics_quality_preset == SettingsServiceScript.GFX_PRESET_CUSTOM and not ss.shadows_enabled and root.positional_shadow_atlas_size == 0, "set_shadows_enabled(false) switches to CUSTOM and zeroes shadow atlas")
	ss.set_glow_enabled(false, true)
	_check(ss.graphics_quality_preset == SettingsServiceScript.GFX_PRESET_CUSTOM and not ss.glow_enabled, "set_glow_enabled(false) keeps CUSTOM")
	ss.set_fast_sky_enabled(true, true)
	_check(ss.graphics_quality_preset == SettingsServiceScript.GFX_PRESET_CUSTOM and ss.fast_sky_enabled, "set_fast_sky_enabled(true) keeps CUSTOM")
	print("  ✅ All 7 presets (0..6) & Viewport/RenderingServer knobs OK")

	# 2. Проверка UI вкладки «Графика» (порядок пресетов + 3 тумблера)
	var root_ss: Node = root.get_node_or_null("SettingsService")
	var orig_preset: int = int(root_ss.graphics_quality_preset) if root_ss else 2
	var orig_scale: float = float(root_ss.render_scale) if root_ss else 1.0
	var orig_aa: int = int(root_ss.anti_aliasing) if root_ss else 1
	var orig_sh: bool = bool(root_ss.shadows_enabled) if root_ss else true
	var orig_gl: bool = bool(root_ss.glow_enabled) if root_ss else true
	var orig_fs: bool = bool(root_ss.fast_sky_enabled) if root_ss else false
	var orig_ll: bool = bool(root_ss.low_latency_mode) if root_ss else false
	var orig_save_path: String = str(root_ss.save_path) if root_ss else ""
	if root_ss:
		root_ss.save_path = TMP_CFG_PATH

	if root_ss:
		var scr := SettingsScreenScript.new()
		root.add_child(scr)
		_cleanup.append(scr)
		await process_frame

		var opt_preset := scr.find_child("PresetOption", true, false) as OptionButton
		var chk_shadows := scr.find_child("ShadowsCheck", true, false) as CheckBox
		var chk_glow := scr.find_child("GlowCheck", true, false) as CheckBox
		var chk_fast_sky := scr.find_child("FastSkyCheck", true, false) as CheckBox
		_check(opt_preset != null and chk_shadows != null and chk_glow != null and chk_fast_sky != null, "graphics_tab must expose PresetOption and 3 toggles")
		if opt_preset != null:
			var expected_ids: Array[int] = [5, 4, 0, 1, 2, 6, 3]
			var actual_ids: Array[int] = []
			for i in range(opt_preset.item_count):
				actual_ids.append(opt_preset.get_item_id(i))
			_check(actual_ids == expected_ids, "PresetOption order must be [5, 4, 0, 1, 2, 6, 3], got %s" % str(actual_ids))

			# Выбираем «Картошка» через UI
			var idx_potato := opt_preset.get_item_index(SettingsServiceScript.GFX_PRESET_POTATO)
			opt_preset.select(idx_potato)
			opt_preset.item_selected.emit(idx_potato)
			await process_frame
			_check(root_ss.is_potato_preset(), "Selecting Potato in UI must activate GFX_PRESET_POTATO")
			_check(not chk_shadows.button_pressed and not chk_glow.button_pressed and chk_fast_sky.button_pressed, "Potato preset must sync checkboxes (shadows=off, glow=off, fast_sky=on)")

			# Выбираем «Ультра» через UI
			var idx_ultra := opt_preset.get_item_index(SettingsServiceScript.GFX_PRESET_ULTRA)
			opt_preset.select(idx_ultra)
			opt_preset.item_selected.emit(idx_ultra)
			await process_frame
			_check(root_ss.is_ultra_preset(), "Selecting Ultra in UI must activate GFX_PRESET_ULTRA")
			_check(chk_shadows.button_pressed and chk_glow.button_pressed and not chk_fast_sky.button_pressed, "Ultra preset must sync checkboxes (shadows=on, glow=on, fast_sky=off)")

			# Ручное переключение тумблера переводит пресет в CUSTOM
			chk_shadows.button_pressed = false
			await process_frame
			_check(root_ss.graphics_quality_preset == SettingsServiceScript.GFX_PRESET_CUSTOM, "Toggling ShadowsCheck must switch SettingsService to CUSTOM")
			_check(opt_preset.get_selected_id() == SettingsServiceScript.GFX_PRESET_CUSTOM, "Toggling ShadowsCheck must select CUSTOM in PresetOption")
		print("  ✅ GraphicsTab UI order & 3 toggles OK")

	# 3. Проверка шейдеров, стекла, света арены/дронов и OmniLight3D мяча на Картошке
	var sh_flat := load("res://shaders/flat_world_ground.gdshader") as Shader
	var sh_grid := load("res://shaders/arena_grid.gdshader") as Shader
	var sh_plasma := load("res://shaders/plasma_bounds.gdshader") as Shader
	_check(_has_uniform(sh_flat, "simple_grid"), "flat_world_ground.gdshader must have uniform simple_grid")
	_check(_has_uniform(sh_grid, "simple_grid"), "arena_grid.gdshader must have uniform simple_grid")
	_check(_has_uniform(sh_plasma, "simple_mode"), "plasma_bounds.gdshader must have uniform simple_mode")

	if root_ss:
		root_ss.set_graphics_preset(SettingsServiceScript.GFX_PRESET_POTATO)

	var glass_potato := CustomMapIO.get_glass_material(Color(0.5, 0.8, 1.0, 0.35), false, true)
	_check(glass_potato.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and glass_potato.cull_mode == BaseMaterial3D.CULL_BACK, "Potato glass preserves ALPHA and CULL_BACK")
	_check(glass_potato.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and is_zero_approx(glass_potato.metallic_specular), "Potato glass disables heavy PBR specular/shading")

	# Закрытая арена: свет и сетка
	var arena := ArenaScene.instantiate()
	arena.preview_only = true
	arena.custom_mode = false
	arena.world_mode = CustomMapIO.WORLD_MODE_ARENA
	root.add_child(arena)
	_cleanup.append(arena)
	await process_frame

	var floor_mi := arena.get_node_or_null("Geometry/Floor/MeshInstance3D") as MeshInstance3D
	var floor_mat := floor_mi.get_active_material(0) as ShaderMaterial if floor_mi != null else null
	_check(floor_mat != null, "Arena floor ShaderMaterial exists")
	if floor_mat != null:
		_check(bool(floor_mat.get_shader_parameter("simple_grid")) == true, "Arena grid simple_grid must be true on POTATO")
	for cl in arena._ceiling_lights:
		_check(not cl.visible, "Ceiling lights must be hidden on POTATO")
	for rl in arena._goal_ring_lights:
		_check(not rl.visible, "Goal ring lights must be hidden on POTATO")

	# Открытый мир + plasma_bounds
	var open_arena := ArenaScene.instantiate()
	open_arena.set_process(false)
	open_arena.preview_only = false
	open_arena.editor_mode = false
	open_arena.demo_mode = false
	open_arena.duel_mode = false
	open_arena.apply_custom_world_config({
		"world_mode": CustomMapIO.WORLD_MODE_OPEN,
		"map_type": CustomMapIO.MAP_TYPE_FOOTBALL,
		"bounds": {"enabled": true, "shape": "box", "pos": [0, 50, 0], "size": [100, 60, 100], "rot": [0, 0, 0], "ceiling": true, "fade_dist": 30.0}
	})
	root.add_child(open_arena)
	_cleanup.append(open_arena)
	open_arena.rebuild_open_bounds()
	await process_frame
	_check(open_arena._plasma_bounds_mat != null and bool(open_arena._plasma_bounds_mat.get_shader_parameter("simple_mode")) == true, "plasma_bounds simple_mode must be true on POTATO")

	# RemoteDroneProxy: beacon_light выключен на Картошке, но xray_mesh сохранён; на Высоких beacon_light включается
	var proxy := RemoteDroneProxyScript.new()
	root.add_child(proxy)
	_cleanup.append(proxy)
	proxy.set_player_info(77, "CarrierBot", "blue", "hybrid", true)
	proxy.set_has_ball(true)
	_check(proxy.beacon_light != null and not proxy.beacon_light.visible, "Carrier beacon_light must be hidden on POTATO")
	_check(proxy.xray_mesh != null and proxy.xray_mesh.visible, "Team/carrier xray outline must remain visible on POTATO")

	# Мяч: OmniLight3D сохранён
	var ball := BallScene.instantiate()
	root.add_child(ball)
	_cleanup.append(ball)
	await process_frame
	var ball_light := ball.get_node_or_null("OmniLight3D") as OmniLight3D
	_check(ball_light != null, "Ball OmniLight3D must be preserved on POTATO")

	# Переключаем обратно на Ультра: свет, обводка, шейдеры и стекло возвращаются
	if root_ss:
		root_ss.set_graphics_preset(SettingsServiceScript.GFX_PRESET_ULTRA)
		await process_frame
		_check(proxy.beacon_light.visible, "Carrier beacon_light must re-enable on ULTRA")
		_check(bool(open_arena._plasma_bounds_mat.get_shader_parameter("simple_mode")) == false, "plasma_bounds simple_mode must disable on ULTRA")
		if floor_mi != null:
			var floor_mat_ultra := floor_mi.get_active_material(0) as ShaderMaterial
			_check(floor_mat_ultra != null and bool(floor_mat_ultra.get_shader_parameter("simple_grid")) == false, "Arena grid simple_grid must disable on ULTRA")
		for rl in arena._goal_ring_lights:
			_check(rl.visible, "Goal ring lights must re-enable on ULTRA")
		var glass_ultra := CustomMapIO.get_glass_material(Color(0.5, 0.8, 1.0, 0.35), false, true)
		_check(glass_ultra.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and glass_ultra.metallic_specular > 0.5, "ULTRA glass restores PBR shading and specular")
	print("  ✅ Shaders, glass, arena/proxy lights & ball OmniLight3D OK")

	# Восстанавливаем SettingsService
	if root_ss:
		root_ss.graphics_quality_preset = orig_preset
		root_ss.render_scale = orig_scale
		root_ss.anti_aliasing = orig_aa
		root_ss.shadows_enabled = orig_sh
		root_ss.glow_enabled = orig_gl
		root_ss.fast_sky_enabled = orig_fs
		root_ss.low_latency_mode = orig_ll
		root_ss.apply_display_settings()
		root_ss.save_path = orig_save_path

	_cleanup_all()
	if _failed > 0:
		printerr("\n❌ P9 STAGE 4 TESTS FAILED (%d checks)" % _failed)
		quit(1)
		return
	print("\n🎉 ALL P9 STAGE 4 TESTS PASSED!")
	quit(0)
