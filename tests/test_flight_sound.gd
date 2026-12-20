extends SceneTree

# ==============================================================================
# Unit Test: Flight Sound Customizer & DroneSound Synthesis v2
# Tests character presets, new sound layers (subbass, rasp, detune),
# code export/import, distance attenuation, and panel instantiation.
# ==============================================================================

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const DroneSoundScript = preload("res://scripts/drone/drone_sound.gd")
const FlightSoundSettingsPanelScript = preload("res://scripts/ui/flight_sound_settings_panel.gd")

func _init() -> void:
	print("==================================================")
	print("     TESTING FLIGHT SOUND & CUSTOMIZER v2         ")
	print("==================================================")

	var failed_checks: int = 0

	# --------------------------------------------------------------------------
	# 1. SettingsService Defaults and Presets Check
	# --------------------------------------------------------------------------
	print("\n--- 1. SettingsService Defaults & Presets ---")
	var ss = SettingsServiceScript.new()
	var def_prof = ss.DEFAULT_FLIGHT_SOUND_PROFILE
	var required_keys = [
		"template_name", "min_pitch", "max_pitch", "pitch_multiplier", "base_freq",
		"motor_brightness", "motor_rasp", "motor_detune", "motor_volume",
		"whoosh_volume", "air_volume", "subbass_volume", "enable_motor",
		"enable_whoosh", "enable_air", "enable_subbass", "bus_lowpass_hz",
		"rpm_jitter", "smoothing", "pitch_variation", "distance_muffle", "doppler_mode"
	]

	var all_keys_present = true
	for k in required_keys:
		if not def_prof.has(k):
			printerr("❌ Missing key in DEFAULT_FLIGHT_SOUND_PROFILE: ", k)
			all_keys_present = false
			failed_checks += 1
	if all_keys_present:
		print("✓ All required keys present in DEFAULT_FLIGHT_SOUND_PROFILE")

	var factory_presets = ss.FACTORY_FLIGHT_SOUND_PRESETS
	var expected_preset_names = ["Мягкий гул", "Классический FPV", "Тяжёлый дрон", "Лёгкий дрон", "Разведчик", "Тихий"]
	for p_name in expected_preset_names:
		if not factory_presets.has(p_name):
			printerr("❌ Missing expected preset: ", p_name)
			failed_checks += 1
		else:
			var p_dict = factory_presets[p_name]
			if not p_dict.has("icon") or not p_dict.has("desc"):
				printerr("❌ Preset missing icon or desc: ", p_name)
				failed_checks += 1
	print("✓ All 6 character presets present with icons and descriptions")

	# --------------------------------------------------------------------------
	# 2. Template Saving, Loading, and Timestamps Check
	# --------------------------------------------------------------------------
	print("\n--- 2. Template Saving & Timestamps ---")
	var now_str = SettingsServiceScript.get_current_formatted_time()
	if now_str.is_empty() or now_str.length() < 10:
		printerr("❌ Invalid formatted time string: ", now_str)
		failed_checks += 1
	else:
		print("✓ Formatted timestamp generated: %s" % now_str)

	# Тестовое сохранение шаблона в памяти
	var test_tmpl_name = "Unit_Test_Preset"
	var custom_params = def_prof.duplicate(true)
	custom_params["base_freq"] = 145.0
	custom_params["motor_volume"] = 1.25
	custom_params["motor_rasp"] = 0.35

	ss.save_flight_sound_template(test_tmpl_name, custom_params)
	var tmpls = ss.get_flight_sound_templates()
	if not tmpls.has(test_tmpl_name):
		printerr("❌ Template was not saved into templates map")
		failed_checks += 1
	else:
		var entry = tmpls[test_tmpl_name]
		if entry.get("created_at", "").is_empty() or entry.get("modified_at", "").is_empty():
			printerr("❌ Template entry is missing created_at or modified_at timestamp")
			failed_checks += 1
		elif entry.get("params", {}).get("base_freq", 0.0) != 145.0:
			printerr("❌ Saved parameters mismatch")
			failed_checks += 1
		else:
			print("✓ Template saved with timestamps (created: %s, modified: %s)" % [entry["created_at"], entry["modified_at"]])

	# Экспорт и импорт кода
	var code = SettingsServiceScript.export_preset_code(custom_params)
	if not code.begins_with("OBIFPV:"):
		printerr("❌ Exported code does not begin with OBIFPV: prefix: ", code)
		failed_checks += 1
	else:
		var imported = SettingsServiceScript.import_preset_code(code)
		if imported.get("base_freq", 0.0) != 145.0 or imported.get("motor_rasp", 0.0) != 0.35:
			printerr("❌ Imported code mismatch: ", imported)
			failed_checks += 1
		else:
			print("✓ Preset code export and import verified successfully (%s)" % code.substr(0, 20))

	# Удаление шаблона
	ss.delete_flight_sound_template(test_tmpl_name)
	var tmpls_after = ss.get_flight_sound_templates()
	if tmpls_after.has(test_tmpl_name):
		printerr("❌ Template was not deleted")
		failed_checks += 1
	else:
		print("✓ Template deleted successfully")

	# --------------------------------------------------------------------------
	# 3. DroneSound Node & Synthesis Check
	# --------------------------------------------------------------------------
	print("\n--- 3. DroneSound Node & Synthesis ---")
	var ds_preview = DroneSoundScript.new()
	ds_preview.is_preview_mode = true
	ds_preview.relation = DroneSoundScript.Relation.LOCAL
	root.add_child(ds_preview)

	ds_preview.apply_sound_config(custom_params)
	if ds_preview.current_base_freq != 145.0:
		printerr("❌ DroneSound failed to apply base_freq")
		failed_checks += 1
	else:
		print("✓ DroneSound applied custom configuration (freq: 145 Hz)")

	ds_preview.set_throttle(0.0)
	ds_preview._process(0.016)
	if ds_preview._throttle_target != 0.0:
		printerr("❌ DroneSound throttle_target should be 0.0")
		failed_checks += 1
	else:
		print("✓ DroneSound throttle set to 0.0")

	ds_preview.set_throttle(1.0)
	ds_preview._process(0.016)
	if ds_preview._throttle_target != 1.0:
		printerr("❌ DroneSound throttle_target should be 1.0")
		failed_checks += 1
	else:
		print("✓ DroneSound throttle set to 1.0")

	# Проверка 3D-позиционирования теста
	ds_preview.set_test_position(50.0, -0.85, false, 1.15)
	if ds_preview.test_distance != 50.0 or ds_preview.test_pan != -0.85:
		printerr("❌ DroneSound test position failed")
		failed_checks += 1
	else:
		print("✓ DroneSound test position applied (50m, pan -0.85, doppler 1.15)")

	ds_preview.stop_sound()
	ds_preview.queue_free()

	# --------------------------------------------------------------------------
	# 4. FlightSoundSettingsPanel Instantiation Check
	# --------------------------------------------------------------------------
	print("\n--- 4. FlightSoundSettingsPanel Instantiation ---")
	var panel = FlightSoundSettingsPanelScript.new()
	root.add_child(panel)

	if panel.slider_throttle == null:
		printerr("❌ Panel slider_throttle is null")
		failed_checks += 1
	else:
		print("✓ Panel throttle slider initialized")

	if panel.btn_sound_toggle == null:
		printerr("❌ Panel btn_sound_toggle is null")
		failed_checks += 1
	else:
		print("✓ Panel test sound toggle button initialized: %s" % panel.btn_sound_toggle.text)

	if panel.btn_flyby == null:
		printerr("❌ Panel btn_flyby is null")
		failed_checks += 1
	else:
		print("✓ Panel flyby button initialized: %s" % panel.btn_flyby.text)

	if panel._preset_cards.size() < 6:
		printerr("❌ Expected 6 preset cards, found: ", panel._preset_cards.size())
		failed_checks += 1
	else:
		print("✓ Panel has all 6 preset cards initialized")

	panel.queue_free()
	ss.queue_free()

	# --------------------------------------------------------------------------
	# Результат
	# --------------------------------------------------------------------------
	print("\n==================================================")
	if failed_checks == 0:
		print("🎉 ALL FLIGHT SOUND v2 CHECKS PASSED SUCCESSFULLY!")
	else:
		printerr("❌ %d CHECKS FAILED!" % failed_checks)
	print("==================================================")

	quit(failed_checks)
