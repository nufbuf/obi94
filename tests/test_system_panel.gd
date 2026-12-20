extends SceneTree

# ==============================================================================
# test_system_panel.gd: ТЗ v0.7 P7.1, P8
# Проверка: панель H скрыта по умолчанию, переключается по H, состав строк
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING SYSTEM PANEL (KEY H) (v0.7 P7.1)")
	print("=".repeat(50))

	# 1. Загружаем арену
	var scene = load(GameRules.MAP_PATH)
	assert(scene != null, "Failed to load MAP_PATH scene")
	var arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena

	await process_frame
	await physics_frame

	var drone = arena.find_child("PlayerDrone", true, false)
	assert(drone != null, "PlayerDrone not found in arena")

	var panel = drone.get("_system_info_panel") as CanvasItem
	var hint = drone.get("_system_hint_label") as Label
	var tilt = drone.get("tilt_label") as Label
	var fps_lbl = drone.get("_fps_line_label") as Label

	assert(panel != null, "_system_info_panel must exist in PlayerDrone")
	assert(hint != null, "_system_hint_label must exist in PlayerDrone")
	assert(tilt != null, "tilt_label must exist in PlayerDrone")

	# --------------------------------------------------------------------------
	# Test 1: Панель скрыта по умолчанию, подсказка "Системные данные — H" видна
	# --------------------------------------------------------------------------
	print("\n--- Test 1: System info panel is hidden by default ---")
	assert(panel.visible == false, "System info panel must be HIDDEN by default")
	assert(hint.visible == true, "System hint label must be VISIBLE when panel is hidden")
	assert(hint.text == "Системные данные — F3 или H", "Hint label text mismatch: %s" % hint.text)
	print("✓ Test 1 PASS: Panel hidden, hint visible")

	# --------------------------------------------------------------------------
	# Test 2: Нажатие KEY_H открывает панель, подсказка скрывается
	# --------------------------------------------------------------------------
	print("\n--- Test 2: Pressing KEY_H opens system panel ---")
	var ev_h = InputEventKey.new()
	ev_h.pressed = true
	ev_h.keycode = KEY_H
	drone._unhandled_input(ev_h)
	await process_frame

	assert(panel.visible == true, "System info panel must be VISIBLE after pressing H")
	assert(hint.visible == false, "System hint label must be HIDDEN when panel is open")

	# Проверяем строки панели
	var full_text = tilt.text
	print("Panel contents:\n" + full_text)
	assert(full_text.contains("Пульт:"), "Panel must contain 'Пульт:' line")
	assert(full_text.contains("HP:"), "Panel must contain 'HP:' line")
	assert(full_text.contains("Статус:"), "Panel must contain 'Статус:' line")
	assert(fps_lbl != null and fps_lbl.visible, "FPS line label must be in panel")

	# Проверяем отсутствие удалённых упоминаний
	assert(not full_text.contains("[F]"), "Panel must NOT mention '[F]'")
	assert(not full_text.contains("[K]"), "Panel must NOT mention '[K]'")
	assert(not full_text.contains("Режим ввода"), "Panel must NOT mention 'Режим ввода'")
	assert(not full_text.contains("Армировать"), "Panel must NOT mention 'Армировать'")
	print("✓ Test 2 PASS: Panel opens, contains required info, no forbidden strings")

	# --------------------------------------------------------------------------
	# Test 3: Повторное нажатие KEY_H скрывает панель
	# --------------------------------------------------------------------------
	print("\n--- Test 3: Pressing KEY_H again hides system panel ---")
	drone._unhandled_input(ev_h)
	await process_frame

	assert(panel.visible == false, "System info panel must be HIDDEN after pressing H again")
	assert(hint.visible == true, "System hint label must be VISIBLE again")
	print("✓ Test 3 PASS: Panel hidden again on toggle")

	arena.queue_free()
	print("\n" + "=".repeat(50))
	print("🎉 ALL SYSTEM PANEL TESTS PASSED!")
	print("=".repeat(50))
	quit(0)
