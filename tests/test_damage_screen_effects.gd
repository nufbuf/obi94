extends SceneTree

func _init() -> void:
	print("==================================================")
	print("  TESTING DAMAGE SCREEN EFFECTS & CAMERA SHAKE    ")
	print("==================================================")

	# 1. Тест шейдера: загрузка и параметры
	var shader = load("res://shaders/damage_screen_fx.gdshader")
	if shader == null:
		printerr("❌ Failed to load damage_screen_fx.gdshader")
		quit(1)
		return
	print("✓ damage_screen_fx.gdshader successfully loaded")

	var mat = ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("vignette_intensity", 0.75)
	mat.set_shader_parameter("glitch_intensity", 0.5)
	mat.set_shader_parameter("low_hp_pulse", 0.3)
	assert(is_equal_approx(float(mat.get_shader_parameter("vignette_intensity")), 0.75), "Shader vignette_intensity param failed")
	assert(is_equal_approx(float(mat.get_shader_parameter("glitch_intensity")), 0.5), "Shader glitch_intensity param failed")
	assert(is_equal_approx(float(mat.get_shader_parameter("low_hp_pulse")), 0.3), "Shader low_hp_pulse param failed")
	print("✓ Shader parameters tested and valid")

	# 2. Загрузка карты и дрона
	const GameRules = preload("res://autoload/game_rules.gd")
	var scene = load(GameRules.MAP_PATH)
	if scene == null:
		printerr("❌ Failed to load map scene")
		quit(1)
		return

	var arena = scene.instantiate()
	root.add_child(arena)
	await process_frame

	var drone = arena.get_node_or_null("PlayerDrone")
	if drone == null:
		printerr("❌ Missing PlayerDrone in arena")
		quit(1)
		return

	drone.spawn_protection_time = 0.0
	drone.is_in_home_base = false

	# 3. Проверка оверлея урона
	drone._ensure_damage_fx_overlay()
	if drone._damage_fx_overlay == null:
		printerr("❌ _damage_fx_overlay was not created")
		quit(1)
		return
	if drone._damage_shader_mat == null:
		printerr("❌ _damage_shader_mat was not assigned")
		quit(1)
		return
	print("✓ Damage overlay and shader material initialized")

	# 4. Проверка получения урона
	drone.take_damage(35.0)
	await process_frame

	if not drone._damage_fx_overlay.visible:
		printerr("❌ DamageFxOverlay should be visible after taking damage")
		quit(1)
		return

	var vig = float(drone._damage_shader_mat.get_shader_parameter("vignette_intensity"))
	var glitch = float(drone._damage_shader_mat.get_shader_parameter("glitch_intensity"))
	if vig <= 0.0 or glitch <= 0.0:
		printerr("❌ Shader intensity parameters should be > 0 on damage. Got vig: %f, glitch: %f" % [vig, glitch])
		quit(1)
		return
	print("✓ Screen effects triggered on damage: vig=%.2f, glitch=%.2f" % [vig, glitch])

	# 5. Проверка травмы камеры и встряски
	if drone._camera_trauma <= 0.0:
		printerr("❌ _camera_trauma should be > 0 after taking damage")
		quit(1)
		return
	print("✓ Camera trauma active: %.2f" % drone._camera_trauma)

	drone._process_camera_shake(0.016)
	if drone.camera.h_offset == 0.0 and drone.camera.v_offset == 0.0 and drone.camera.rotation_degrees.z == 0.0:
		printerr("❌ Camera should have non-zero shake offset during trauma")
		quit(1)
		return
	print("✓ Camera shake jitter applied to camera offsets/roll")

	# 6. Проверка индикации критического HP (<30%)
	drone.current_hp = 15.0
	drone.update_hp_display()
	await process_frame
	var low_hp = float(drone._damage_shader_mat.get_shader_parameter("low_hp_pulse"))
	if low_hp <= 0.0:
		printerr("❌ low_hp_pulse should be > 0 at 15 HP")
		quit(1)
		return
	print("✓ Low HP pulse activated at 15 HP: %.2f" % low_hp)

	# 7. Проверка сброса при возрождении
	drone.respawn()
	await process_frame
	if drone._camera_trauma != 0.0:
		printerr("❌ Camera trauma should be 0 after respawn")
		quit(1)
		return
	if drone.camera.h_offset != 0.0 or drone.camera.v_offset != 0.0 or drone.camera.rotation_degrees.z != 0.0:
		printerr("❌ Camera offsets should be reset to 0 after respawn")
		quit(1)
		return
	if drone._damage_fx_overlay.visible:
		printerr("❌ DamageFxOverlay should be hidden after respawn")
		quit(1)
		return
	print("✓ Respawn successfully cleared all camera shake and damage overlays")

	print("==================================================")
	print("🎉 ALL DAMAGE SCREEN EFFECTS TESTS PASSED!        ")
	print("==================================================")
	quit(0)
