extends SceneTree

# ==============================================================================
# test_pause_menu.gd: Проверка PauseMenu (Esc-меню, ТЗ 5.4) — headless
# ==============================================================================

const PauseMenu = preload("res://ui/pause_menu.gd")

func _init() -> void:
	print("==================================================")
	print("   TESTING PAUSE MENU (Phase 5)                  ")
	print("==================================================")

	_test_pause_menu_structure()
	_test_pause_menu_open_close()
	_test_pause_menu_settings_navigation()
	_test_drone_no_old_pause_menu()
	_test_solo_setup_screen_structure()
	_test_solo_setup_screen_signals()

	print("\n==================================================")
	print("🎉 ALL PAUSE MENU TESTS PASSED!")
	print("==================================================")
	quit(0)


func _test_pause_menu_structure() -> void:
	var pm = PauseMenu.new()
	root.add_child(pm)
	await process_frame

	assert(not pm.visible, "PauseMenu must start hidden")
	# Проверяем наличие дочерних элементов (построено в _ready)
	assert(pm.get_child_count() >= 2, "PauseMenu must have at least bg + center children")
	pm.queue_free()
	print("✓ PauseMenu: скрыто при старте, дети построены")


func _test_pause_menu_open_close() -> void:
	var pm = PauseMenu.new()
	root.add_child(pm)
	await process_frame

	# Открыть
	pm.open(false)
	assert(pm.visible, "PauseMenu must be visible after open()")

	# Сигнал resumed
	var resumed = false
	pm.resumed.connect(func(): resumed = true)
	pm._on_resume_pressed()
	assert(not pm.visible, "PauseMenu must hide on resume")
	assert(resumed, "resumed signal must fire")

	pm.queue_free()
	print("✓ PauseMenu: open/close/resume работает")


func _test_pause_menu_settings_navigation() -> void:
	var pm = PauseMenu.new()
	root.add_child(pm)
	await process_frame

	assert(pm.process_mode == Node.PROCESS_MODE_ALWAYS, "PauseMenu must have PROCESS_MODE_ALWAYS")

	# Открываем в одиночном режиме -> ставит paused = true
	pm.open(false)
	assert(pm.visible, "PauseMenu must be visible")
	assert(paused, "Game tree must be paused on open(false)")

	# Переходим в Настройки
	pm._on_settings_pressed()
	assert(pm._settings_panel.visible, "Settings panel must be visible")
	assert(not pm._main_card.visible, "Main card must be hidden in settings")

	# Возвращаемся из Настроек
	pm._on_settings_back_pressed()
	assert(not pm._settings_panel.visible, "Settings panel must be hidden after back")
	assert(pm._main_card.visible, "Main card must be visible after back")

	# Возобновляем игру
	pm._on_resume_pressed()
	assert(not pm.visible, "PauseMenu must hide")
	assert(not paused, "Game tree must be unpaused after resume")

	pm.queue_free()
	print("✓ PauseMenu: навигация по Настройкам и unpause работают корректно")


func _test_drone_no_old_pause_menu() -> void:
	var drone_res = load("res://scenes/player_drone.tscn")
	assert(drone_res != null, "player_drone.tscn must load")
	var drone = drone_res.instantiate()
	root.add_child(drone)
	await process_frame

	# Проверяем, что старое меню паузы удалено из дерева нод
	var old_pm = drone.get_node_or_null("HUD/PauseMenu")
	assert(old_pm == null, "Old HUD/PauseMenu node must NOT exist in player_drone.tscn")

	drone.queue_free()
	print("✓ PlayerDrone: старое HUD/PauseMenu полностью отсутствует")


func _test_solo_setup_screen_structure() -> void:
	const SoloSetup = preload("res://ui/solo_setup_screen.gd")
	var ss = SoloSetup.new()
	root.add_child(ss)
	await process_frame

	# Кнопки команд должны существовать
	assert(ss._btn_blue != null, "SoloSetup: _btn_blue must exist")
	assert(ss._btn_orange != null, "SoloSetup: _btn_orange must exist")

	# Кнопки классов
	assert(ss._btn_classes.has("lightning"), "SoloSetup: lightning btn must exist")
	assert(ss._btn_classes.has("hybrid"),    "SoloSetup: hybrid btn must exist")
	assert(ss._btn_classes.has("tank"),      "SoloSetup: tank btn must exist")

	# Класс данные загружены
	assert(ss._class_defs.size() == 3, "SoloSetup: all 3 class defs must load")

	# По умолчанию: blue team, hybrid class
	assert(ss._selected_team == "blue",    "Default team must be blue")
	assert(ss._selected_class_id == "hybrid", "Default class must be hybrid")

	ss.queue_free()
	print("✓ SoloSetupScreen: структура и дефолты верны")


func _test_solo_setup_screen_signals() -> void:
	const SoloSetup = preload("res://ui/solo_setup_screen.gd")
	var ss = SoloSetup.new()
	root.add_child(ss)
	await process_frame

	# Тест смены команды
	ss._on_team_selected("orange")
	assert(ss._selected_team == "orange", "Team selection must update to orange")

	# Тест смены класса
	ss._on_class_selected("lightning")
	assert(ss._selected_class_id == "lightning", "Class must update to lightning")

	# Тест сигнала start_requested
	var got_team = ""
	var got_class = null
	ss.start_requested.connect(func(t, c): got_team = t; got_class = c)
	ss._on_start_pressed()
	assert(got_team == "orange", "start_requested must carry 'orange', got: %s" % got_team)
	assert(got_class != null, "start_requested must carry ClassDef")
	assert(got_class.class_id == "lightning", "ClassDef must be lightning, got: %s" % got_class.class_id)

	# Тест сигнала cancelled
	var cancelled = false
	ss.cancelled.connect(func(): cancelled = true)
	ss.cancelled.emit()
	assert(cancelled, "cancelled signal must fire")

	ss.queue_free()
	print("✓ SoloSetupScreen: сигналы и выбор работают")
