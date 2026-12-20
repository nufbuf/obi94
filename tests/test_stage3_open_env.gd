extends SceneTree

# ==============================================================================
# test_stage3_open_env.gd: Тест Этапа 3 (солнце/время суток, палитры,
# кэшированная текстура облаков 256x256, шейдер плоского мира и контролы редактора)
# ==============================================================================

const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const ArenaScene := preload("res://maps/test_arena/map.tscn")
const ArenaScript := preload("res://maps/test_arena/map.gd")
const SkyShader := preload("res://shaders/flat_world_sky.gdshader")
const MapEditorScript := preload("res://scripts/maps/map_editor.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _has_uniform(sh: Shader, u_name: String) -> bool:
	for u in sh.get_shader_uniform_list():
		if str(u.get("name", "")) == u_name:
			return true
	return false

func _initialize() -> void:
	print("\n" + "=".repeat(56))
	print("   STAGE 3 OPEN WORLD ENVIRONMENT VERIFICATION")
	print("=".repeat(56))

	# 1. Схема open_env по умолчанию и нормализация
	var def_env: Dictionary = CustomMapIO.get_open_env({})
	if not _check(is_equal_approx(float(def_env["sun_elevation"]), 90.0), "Default sun_elevation != 90.0"): return
	if not _check(is_equal_approx(float(def_env["sun_azimuth"]), 32.0), "Default sun_azimuth != 32.0"): return
	if not _check(bool(def_env["clouds_enabled"]) == true, "Default clouds_enabled != true"): return
	if not _check(bool(def_env["clouds_moving"]) == true, "Default clouds_moving != true"): return
	if not _check(is_equal_approx(float(def_env["clouds_density"]), 0.5), "Default clouds_density != 0.5"): return
	if not _check(int(def_env["clouds_seed"]) == 0, "Default clouds_seed != 0"): return

	var clamped: Dictionary = CustomMapIO.normalize_open_env({
		"sun_elevation": -40.0,
		"sun_azimuth": -45.0,
		"clouds_enabled": false,
		"clouds_moving": false,
		"clouds_density": 2.5,
		"clouds_seed": 12345678
	})
	if not _check(is_equal_approx(float(clamped["sun_elevation"]), 1.0), "Elevation lower clamp failed"): return
	if not _check(is_equal_approx(float(clamped["sun_azimuth"]), 315.0), "Azimuth negative wrap failed"): return
	if not _check(bool(clamped["clouds_enabled"]) == false, "clouds_enabled false failed"): return
	if not _check(bool(clamped["clouds_moving"]) == false, "clouds_moving false failed"): return
	if not _check(is_equal_approx(float(clamped["clouds_density"]), 1.0), "clouds_density clamp failed"): return
	if not _check(int(clamped["clouds_seed"]) == 999999, "clouds_seed upper clamp failed"): return
	var over_az := CustomMapIO.normalize_open_env({"sun_elevation": 220.0, "sun_azimuth": 400.0, "clouds_density": -1.0, "clouds_seed": -5})
	if not _check(is_equal_approx(float(over_az["sun_elevation"]), 180.0), "Elevation upper clamp failed"): return
	if not _check(is_equal_approx(float(over_az["sun_azimuth"]), 40.0), "Azimuth >360 wrap failed"): return
	if not _check(is_equal_approx(float(over_az["clouds_density"]), 0.0), "clouds_density lower clamp failed"): return
	if not _check(int(over_az["clouds_seed"]) == 0, "clouds_seed lower clamp failed"): return
	print("  ✅ CustomMapIO open_env defaults & clamping OK")

	# 2. Сохранение и загрузка .obimap (round-trip)
	var tmp_path: String = "user://test_stage3_open_env_tmp.obimap"
	var map_data: Dictionary = CustomMapIO.new_map("Тест окружения", "Tester", CustomMapIO.MAP_TYPE_FOOTBALL, CustomMapIO.WORLD_MODE_OPEN)
	map_data["protected"] = false
	map_data["open_env"] = {
		"sun_elevation": 160.0,
		"sun_azimuth": 265.0,
		"clouds_enabled": true,
		"clouds_moving": false,
		"clouds_density": 0.78,
		"clouds_seed": 42
	}
	var wrote: bool = CustomMapIO.write_map(tmp_path, map_data)
	if not _check(wrote, "write_map failed for stage3 round-trip"): return
	var loaded: Dictionary = CustomMapIO.read_map(tmp_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
	if not _check(not loaded.is_empty(), "read_map returned empty dict"): return
	var l_env: Dictionary = CustomMapIO.get_open_env(loaded)
	if not _check(is_equal_approx(float(l_env["sun_elevation"]), 160.0), "Round-trip sun_elevation mismatch"): return
	if not _check(is_equal_approx(float(l_env["sun_azimuth"]), 265.0), "Round-trip sun_azimuth mismatch"): return
	if not _check(bool(l_env["clouds_enabled"]) == true, "Round-trip clouds_enabled mismatch"): return
	if not _check(bool(l_env["clouds_moving"]) == false, "Round-trip clouds_moving mismatch"): return
	if not _check(is_equal_approx(float(l_env["clouds_density"]), 0.78), "Round-trip clouds_density mismatch"): return
	if not _check(int(l_env["clouds_seed"]) == 42, "Round-trip clouds_seed mismatch"): return
	print("  ✅ .obimap open_env round-trip serialization OK")

	# 3. Палитры времени суток по всей дуге 1..180°
	var p_day: Dictionary = ArenaScript.compute_open_env_palette(90.0)
	if not _check((p_day["sky_top_color"] as Color).is_equal_approx(Color(0.12, 0.44, 0.85)), "Day 90 sky_top_color mismatch"): return
	if not _check((p_day["sky_horizon_color"] as Color).is_equal_approx(Color(0.66, 0.82, 0.95)), "Day 90 sky_horizon_color mismatch"): return
	if not _check((p_day["sun_color"] as Color).is_equal_approx(Color(1.0, 0.98, 0.94)), "Day 90 sun_color mismatch"): return
	if not _check((p_day["sun_light_color"] as Color).is_equal_approx(Color(1.0, 0.99, 0.96)), "Day 90 sun_light_color mismatch"): return
	if not _check(is_equal_approx(float(p_day["sun_light_energy"]), 1.45), "Day 90 sun_light_energy != 1.45"): return
	if not _check(is_equal_approx(float(p_day["ambient_energy_sky"]), 0.95), "Day 90 ambient_energy_sky != 0.95"): return
	if not _check(is_equal_approx(float(p_day["ambient_energy_fast"]), 1.00), "Day 90 ambient_energy_fast != 1.00"): return

	var p_dawn: Dictionary = ArenaScript.compute_open_env_palette(10.0)
	var p_morn: Dictionary = ArenaScript.compute_open_env_palette(45.0)
	var p_sunset: Dictionary = ArenaScript.compute_open_env_palette(160.0)
	var p_twi: Dictionary = ArenaScript.compute_open_env_palette(178.0)
	if not _check(not (p_dawn["sky_horizon_color"] as Color).is_equal_approx(p_day["sky_horizon_color"]), "Dawn and Day must have distinct palettes"): return
	if not _check(not (p_morn["sky_horizon_color"] as Color).is_equal_approx(p_day["sky_horizon_color"]), "Morning and Day must have distinct palettes"): return
	if not _check(not (p_sunset["sky_horizon_color"] as Color).is_equal_approx(p_day["sky_horizon_color"]), "Sunset and Day must have distinct palettes"): return
	if not _check(not (p_sunset["sky_horizon_color"] as Color).is_equal_approx(p_twi["sky_horizon_color"]), "Sunset and Twilight must have distinct palettes"): return
	print("  ✅ Time-of-day 1..180° palettes OK")

	# 4. Бесшовная 256x256 RGBA текстура облаков/гор и её кэширование
	var t0: int = Time.get_ticks_usec()
	var tex1: ImageTexture = ArenaScript.get_cloud_noise_texture()
	var gen_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var tex2: ImageTexture = ArenaScript.get_cloud_noise_texture()
	if not _check(tex1 != null and tex1 == tex2, "Cloud noise texture caching failed"): return
	var cimg: Image = tex1.get_image()
	if not _check(cimg != null and cimg.get_width() == 256 and cimg.get_height() == 256, "Cloud noise texture must be 256x256"): return
	if not _check(cimg.has_mipmaps(), "Cloud noise texture must have mipmaps"): return

	var min_ch: Array[float] = [1.0, 1.0, 1.0, 1.0]
	var max_ch: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for py in range(0, 256, 8):
		for px in range(0, 256, 8):
			var col: Color = cimg.get_pixel(px, py)
			var vals: Array[float] = [col.r, col.g, col.b, col.a]
			for ci in range(4):
				min_ch[ci] = minf(min_ch[ci], vals[ci])
				max_ch[ci] = maxf(max_ch[ci], vals[ci])
	for ci in range(4):
		if not _check((max_ch[ci] - min_ch[ci]) > 0.15, "Cloud noise channel %d has insufficient variance" % ci): return
	print("  ✅ Cloud noise 256x256 RGBA texture generated in %.2f ms & cached OK" % gen_ms)

	# 5. Проверка шейдера flat_world_sky.gdshader
	if not _check(SkyShader != null and not SkyShader.code.is_empty(), "flat_world_sky.gdshader failed to load"): return
	if not _check(SkyShader.code.find("perlin2d") < 0, "Expensive perlin2d must be removed from flat_world_sky.gdshader"): return
	for u_name in ["sun_dir_world", "horizon_glow_color", "horizon_glow_strength", "cloud_lit_color", "cloud_shadow_color", "cloud_noise_tex", "clouds_enabled", "cloud_density", "cloud_speed", "cloud_seed_offset", "cloud_rot_angle", "fast_sky", "night_mode"]:
		if not _check(_has_uniform(SkyShader, u_name), "Missing sky shader uniform: " + u_name): return
	print("  ✅ flat_world_sky.gdshader uniforms & optimization OK")

	# 6. Интеграция в TestArena: применение в редакторе, сумерки, ночной режим и сброс
	var ss = root.get_node_or_null("SettingsService")
	var orig_shadows: bool = true
	var orig_fast_sky: bool = false
	if ss:
		if "shadows_enabled" in ss:
			orig_shadows = bool(ss.shadows_enabled)
			ss.shadows_enabled = true
		if "fast_sky_enabled" in ss:
			orig_fast_sky = bool(ss.fast_sky_enabled)
			ss.fast_sky_enabled = false

	var arena = ArenaScene.instantiate()
	arena.name = "TestArena"
	arena.preview_only = true
	arena.editor_mode = true
	arena.custom_mode = true
	var cfg_default: Dictionary = CustomMapIO.new_map("Test", "Tester", CustomMapIO.MAP_TYPE_FOOTBALL, CustomMapIO.WORLD_MODE_OPEN)
	arena.apply_custom_world_config(cfg_default)
	root.add_child(arena)
	await process_frame

	var dl := arena.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	var we := arena.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var fl_mi := arena.get_node_or_null("Geometry/Floor/MeshInstance3D") as MeshInstance3D
	if not _check(dl != null and we != null and we.environment != null and fl_mi != null, "Arena lighting or floor missing (wm=%s dl=%s we=%s fl=%s)" % [str(arena.world_mode), str(dl), str(we), str(fl_mi)]): return
	var sky_mat := we.environment.sky.sky_material as ShaderMaterial
	var fl_mat := fl_mi.material_override as ShaderMaterial
	if not _check(sky_mat != null and fl_mat != null, "Sky or floor ShaderMaterial missing"): return

	if not _check(is_equal_approx(dl.light_energy, 1.45), "Default open DirectionalLight3D energy != 1.45"): return
	if not _check(dl.rotation_degrees.is_equal_approx(Vector3(-90.0, 32.0, 0.0)), "Default open DirectionalLight3D rotation mismatch"): return
	if not _check(we.environment.fog_light_color.is_equal_approx(Color(0.66, 0.82, 0.95)), "Default fog color mismatch"): return

	# Закат: 160° / 265°, статичные плотные облака с сидом 42
	arena.apply_open_world_env_dict({
		"sun_elevation": 160.0,
		"sun_azimuth": 265.0,
		"clouds_enabled": true,
		"clouds_moving": false,
		"clouds_density": 0.78,
		"clouds_seed": 42
	})
	var expected_sunset_pal: Dictionary = ArenaScript.compute_open_env_palette(160.0)
	if not _check(is_equal_approx(dl.light_energy, float(expected_sunset_pal["sun_light_energy"])), "Sunset light energy not applied"): return
	if not _check(dl.rotation_degrees.is_equal_approx(Vector3(-160.0, 265.0, 0.0)), "Sunset light rotation not applied"): return
	if not _check(is_equal_approx(float(sky_mat.get_shader_parameter("cloud_speed")), 0.0), "clouds_moving=false must set cloud_speed=0"): return
	if not _check(is_equal_approx(float(sky_mat.get_shader_parameter("cloud_density")), 0.78), "cloud_density=0.78 not synced"): return
	if not _check(not (sky_mat.get_shader_parameter("cloud_seed_offset") as Vector2).is_equal_approx(Vector2.ZERO), "Seed 42 must set non-zero cloud_seed_offset"): return
	if not _check(not is_equal_approx(float(sky_mat.get_shader_parameter("cloud_rot_angle")), 0.0), "Seed 42 must set non-zero cloud_rot_angle"): return
	if not _check((fl_mat.get_shader_parameter("horizon_color") as Color).is_equal_approx(expected_sunset_pal["sky_horizon_color"]), "Floor horizon_color must match sunset sky_horizon_color"): return

	# Сумерки (179°): свет не светит ниже 5° (clamp <= 175°), тени выключены > 178°, солнце на противоположном краю неба
	arena.apply_open_world_env_dict({
		"sun_elevation": 179.0,
		"sun_azimuth": 285.0,
		"clouds_enabled": false,
		"clouds_moving": true,
		"clouds_density": 0.2,
		"clouds_seed": 0
	})
	if not _check(is_equal_approx(dl.rotation_degrees.x, -175.0), "Twilight light pitch must clamp at -175°"): return
	if not _check(dl.shadow_enabled == false, "Twilight light shadows must be disabled above 178°"): return
	if not _check((sky_mat.get_shader_parameter("sun_dir_world") as Vector3).y >= 0.0, "179° sun_dir_world.y must stay near horizon"): return
	if not _check(bool(sky_mat.get_shader_parameter("clouds_enabled")) == false, "clouds_enabled=false not synced"): return

	# Переключение no_std_light должно корректно выключать и восстанавливать закат, а не 1.45
	arena.apply_open_world_env_dict({"sun_elevation": 160.0, "sun_azimuth": 265.0})
	arena.sync_open_world_night_mode(true)
	if not _check(is_equal_approx(dl.light_energy, 0.0), "Night mode must zero DirectionalLight3D energy"): return
	if not _check(is_equal_approx(float(sky_mat.get_shader_parameter("night_mode")), 1.0), "Night mode sky uniform != 1.0"): return
	if not _check(we.environment.fog_enabled == false, "Night mode must disable fog"): return
	arena.sync_open_world_night_mode(false)
	if not _check(is_equal_approx(dl.light_energy, float(expected_sunset_pal["sun_light_energy"])), "Restoring from night mode must keep custom sunset energy"): return
	if not _check(we.environment.fog_enabled == true, "Disabling night mode must re-enable fog"): return

	# Проверка сверхлёгкого режима fast_sky
	if ss and "fast_sky_enabled" in ss:
		ss.fast_sky_enabled = true
		arena._apply_graphics_settings()
		if not _check(bool(sky_mat.get_shader_parameter("fast_sky")) == true, "fast_sky uniform must become true"): return
		if not _check(we.environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR, "fast_sky must switch ambient to AMBIENT_SOURCE_COLOR"): return
		if not _check((we.environment.ambient_light_color as Color).is_equal_approx(expected_sunset_pal["ambient_color"]), "fast_sky ambient_light_color must follow sunset palette"): return
		ss.fast_sky_enabled = false
		arena._apply_graphics_settings()
		if not _check(bool(sky_mat.get_shader_parameter("fast_sky")) == false, "fast_sky uniform must restore to false"): return
		if not _check(we.environment.ambient_light_source == Environment.AMBIENT_SOURCE_SKY, "Non-fast_sky must restore AMBIENT_SOURCE_SKY"): return

	if ss:
		if "shadows_enabled" in ss:
			ss.shadows_enabled = orig_shadows
		if "fast_sky_enabled" in ss:
			ss.fast_sky_enabled = orig_fast_sky

	# 7. Хелперы редактора (editor_base + editor_ui_misc + editor_ui_build)
	var ed = MapEditorScript.new()
	ed._data = CustomMapIO.new_map("EdTest", "Tester", CustomMapIO.MAP_TYPE_FOOTBALL, CustomMapIO.WORLD_MODE_OPEN)
	root.remove_child(arena)
	ed.add_child(arena)
	ed._set_open_env_sun_azim(120.0)
	ed._apply_open_env_sun_preset("Рассвет", 10.0)
	if not _check(is_equal_approx(float(ed._data["open_env"]["sun_elevation"]), 10.0), "Editor preset sun_elevation failed"): return
	if not _check(is_equal_approx(float(ed._data["open_env"]["sun_azimuth"]), 120.0) and is_equal_approx(dl.rotation_degrees.y, 120.0), "Editor preset must preserve current azimuth"): return
	if not _check(ed._get_open_env_sun_preset_name(10.0) == "Рассвет", "Preset range 10° != Рассвет"): return
	if not _check(ed._get_open_env_sun_preset_name(45.0) == "Утро", "Preset range 45° != Утро"): return
	if not _check(ed._get_open_env_sun_preset_name(96.0) == "День", "Preset range 96° != День"): return
	if not _check(ed._get_open_env_sun_preset_name(160.0) == "Закат", "Preset range 160° != Закат"): return
	if not _check(ed._get_open_env_sun_preset_name(178.0) == "Сумерки", "Preset range 178° != Сумерки"): return
	ed._set_open_env_clouds_moving(false)
	ed._set_open_env_clouds_density(0.20)
	ed._randomize_open_env_clouds()
	if not _check(int(ed._data["open_env"]["clouds_seed"]) > 0, "Editor randomize clouds seed failed"): return
	ed._reset_open_env_defaults()
	if not _check(is_equal_approx(float(ed._data["open_env"]["sun_elevation"]), 90.0) and int(ed._data["open_env"]["clouds_seed"]) == 0, "Editor reset defaults failed"): return
	ed._data["no_std_light"] = true
	ed._std_light_apply()
	if not _check(is_equal_approx(dl.light_energy, 0.0), "Editor _std_light_apply(true) failed"): return
	ed._data["no_std_light"] = false
	ed._std_light_apply()
	if not _check(is_equal_approx(dl.light_energy, 1.45), "Editor _std_light_apply(false) failed"): return

	ed.free()
	print("  ✅ TestArena live updates, night toggle & editor helpers OK")

	print("✅ ALL STAGE 3 OPEN WORLD ENVIRONMENT TESTS PASSED!")
	quit(0)
