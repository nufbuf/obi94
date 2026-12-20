extends SceneTree

func _init() -> void:
	print("--- Running Test for Task 6: FOV Slider & Camera Sync ---")
	var SSClass = load("res://scripts/autoload/settings_service.gd")
	var ss = SSClass.new()
	ss.name = "SettingsService"
	root.add_child(ss)

	# 1. Bounds check on SettingsService
	assert(ss.FOV_MIN == 60.0, "FOV_MIN must be 60.0")
	assert(ss.FOV_MAX == 120.0, "FOV_MAX must be 120.0")

	ss.set_fov(50.0) # below min
	assert(ss.fov_angle == 60.0, "set_fov(50) should clamp to 60, got %f" % ss.fov_angle)

	ss.set_fov(135.0) # above max
	assert(ss.fov_angle == 120.0, "set_fov(135) should clamp to 120, got %f" % ss.fov_angle)

	# 2. Check signal and drone camera sync
	var drone_scene = load("res://scenes/player_drone.tscn")
	var drone = drone_scene.instantiate()
	root.add_child(drone)
	await process_frame

	ss.set_fov(75.0)
	assert(drone.fov_angle == 75.0, "drone.fov_angle should update to 75.0, got %f" % drone.fov_angle)
	assert(drone.camera.fov == 75.0, "drone.camera.fov should update to 75.0, got %f" % drone.camera.fov)

	ss.set_fov(105.0)
	assert(drone.fov_angle == 105.0, "drone.fov_angle should update to 105.0, got %f" % drone.fov_angle)
	assert(drone.camera.fov == 105.0, "drone.camera.fov should update to 105.0, got %f" % drone.camera.fov)

	# 3. Check PauseMenu slider
	var PMClass = load("res://ui/pause_menu.gd")
	var pm = PMClass.new()
	root.add_child(pm)
	await process_frame

	# Find FOV slider (60..120, step 1)
	var sliders = pm.find_children("", "HSlider", true, false)
	var fov_slider: HSlider = null
	for s in sliders:
		if s.min_value == 60.0 and s.max_value == 120.0 and s.step == 1.0:
			fov_slider = s
			break
	assert(fov_slider != null, "FOV slider with 60..120 range must exist in PauseMenu")
	
	fov_slider.value = 95.0
	assert(ss.fov_angle == 95.0, "Slider change should update ss.fov_angle")
	assert(drone.fov_angle == 95.0, "Slider change should update drone.fov_angle")
	assert(drone.camera.fov == 95.0, "Slider change should update drone.camera.fov")

	pm.queue_free()
	drone.queue_free()
	ss.queue_free()
	print("✓ Task 6 FOV slider & Camera sync verified successfully!")
	quit(0)
