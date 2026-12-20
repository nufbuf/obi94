extends SceneTree

# ==============================================================================
# test_input_router.gd: Проверка InputRouter (ТЗ B1)
# ==============================================================================

func _init() -> void:
	print("==================================================")
	print("   TESTING INPUT ROUTER (ТЗ B1)")
	print("==================================================")

	var failed: int = 0

	# Автолоады недоступны в headless SceneTree.
	# Создаём InputRouter вручную без parent "/root/..."
	var InputRouterClass = load("res://scripts/autoload/input_router.gd")
	var router = InputRouterClass.new()
	router.name = "InputRouter"
	root.add_child(router)
	print("✓ InputRouter created and added to root")

	# ----------------------------------------------------------
	# Test 1: без устройств device_id == -1, has_device() == false
	# ----------------------------------------------------------
	print("\n--- Test 1: No device → device_id == -1, has_device() == false ---")
	router.debug_axis_provider = Callable()
	await process_frame  # дать _ready() сработать

	var no_real_device = (Input.get_connected_joypads().size() == 0)
	if no_real_device:
		if router.device_id != -1:
			printerr("❌ Test 1 FAIL: device_id should be -1 with no connected joypads, got: %d" % router.device_id)
			failed += 1
		elif router.has_device():
			printerr("❌ Test 1 FAIL: has_device() should be false with no connected joypads")
			failed += 1
		else:
			print("✅ Test 1 PASS: No device → device_id = -1, has_device() = false")
	else:
		print("⚠ Test 1 SKIP: Real joypads detected in headless (unusual env)")

	# ----------------------------------------------------------
	# Test 2: с debug_axis_provider → has_device() == true, get_axis() возвращает значения
	# ----------------------------------------------------------
	print("\n--- Test 2: debug_axis_provider → has_device() == true, get_axis() returns provider value ---")
	var mock_values: Dictionary = {0: 0.75, 1: -0.5, 2: 0.3, 3: 0.9}
	router.debug_axis_provider = func(dev_id: int, axis_idx: int) -> float:
		return mock_values.get(axis_idx, 0.0)

	if not router.has_device():
		printerr("❌ Test 2 FAIL: has_device() should be true when debug_axis_provider is valid")
		failed += 1
	elif not is_equal_approx(router.get_axis(0), 0.75):
		printerr("❌ Test 2 FAIL: get_axis(0) should return 0.75, got: %f" % router.get_axis(0))
		failed += 1
	elif not is_equal_approx(router.get_axis(1), -0.5):
		printerr("❌ Test 2 FAIL: get_axis(1) should return -0.5, got: %f" % router.get_axis(1))
		failed += 1
	elif not is_equal_approx(router.get_axis(3), 0.9):
		printerr("❌ Test 2 FAIL: get_axis(3) should return 0.9, got: %f" % router.get_axis(3))
		failed += 1
	else:
		print("✅ Test 2 PASS: debug_axis_provider works — has_device() = true, get_axis() returns mock values")



	# ----------------------------------------------------------
	# Test 4: SettingsService.device_guid сохраняется и загружается
	# ----------------------------------------------------------
	print("\n--- Test 4: SettingsService.device_guid save/load ---")
	var SSClass = load("res://scripts/autoload/settings_service.gd")
	var ss = SSClass.new()
	ss.name = "SettingsServiceTest4"
	root.add_child(ss)

	var test_guid = "TEST-GUID-12345"
	ss.device_guid = test_guid
	var tmp_path = "user://test_input_router_settings.cfg"
	ss.save_settings(tmp_path)

	# Сброс и перезагрузка
	ss.device_guid = ""
	ss.load_settings(tmp_path)

	if ss.device_guid != test_guid:
		printerr("❌ Test 4 FAIL: device_guid not persisted. Expected '%s', got '%s'" % [test_guid, ss.device_guid])
		failed += 1
	else:
		print("✅ Test 4 PASS: device_guid '%s' saved and loaded correctly" % ss.device_guid)

	# Удалить временный файл
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

	# Сброс провайдера
	router.debug_axis_provider = Callable()

	print("\n==================================================")
	if failed == 0:
		print("🎉 ALL INPUT ROUTER TESTS PASSED!")
		print("==================================================")
		quit(0)
	else:
		printerr("❌ %d TEST(S) FAILED!" % failed)
		quit(1)
