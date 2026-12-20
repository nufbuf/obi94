extends SceneTree

# ==============================================================================
# test_stage2_room_browser.gd: Проверка Этапа 2 — экономный авто-опрос списка
# комнат, адаптивный интервал, rooms_unchanged, фокус окна и UI без мерцания.
# ==============================================================================

const DispatcherScript := preload("res://scripts/net/online_dispatcher_client.gd")
const ConnectDialogScript := preload("res://scripts/ui/net_connect_dialog.gd")

var _cleanup_nodes: Array[Node] = []

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	quit(1)

func _initialize() -> void:
	_run_tests()

func _run_tests() -> void:
	print("\n" + "=".repeat(54))
	print("   TESTING STAGE 2: SMART ROOM BROWSER & UI")
	print("=".repeat(54))

	# 1. Тест OnlineDispatcherClient: активность, фокус, rooms_unchanged, адаптивный интервал
	var disp: Node = DispatcherScript.new()
	_cleanup_nodes.append(disp)
	disp.my_client_id = "c_test_client"
	disp._app_focused = true

	if disp._should_auto_poll_rooms():
		_fail("Auto-poll must be inactive before set_room_browser_active(true)")
		return

	disp.set_room_browser_active(true)
	if not disp._should_auto_poll_rooms():
		_fail("Auto-poll must be active when browser is active and window focused")
		return
	if absf(disp.get_room_browser_interval_sec() - 4.0) > 0.01:
		_fail("Expected initial poll interval 4.0s, got %s" % str(disp.get_room_browser_interval_sec()))
		return

	# Потеря фокуса должна сразу останавливать авто-опрос
	disp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	if disp._should_auto_poll_rooms() or not disp.is_room_browser_paused_by_focus():
		_fail("Auto-poll must pause when application loses focus")
		return

	# Возврат фокуса возобновляет авто-опрос и сбрасывает интервал на 4.0 с
	disp._room_browser_interval_sec = 12.0
	disp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	if not disp._should_auto_poll_rooms() or disp.is_room_browser_paused_by_focus():
		_fail("Auto-poll must resume on focus in")
		return
	if absf(disp.get_room_browser_interval_sec() - 4.0) > 0.01:
		_fail("Expected interval reset to 4.0s on focus in")
		return

	# В лобби / матче (_hosted_room не пустой) опрос должен быть выключен
	disp._hosted_room = {"code": "OBI-111"}
	if disp._should_auto_poll_rooms():
		_fail("Auto-poll must be disabled while hosting a room")
		return
	disp._hosted_room.clear()

	# Проверка обработки rooms_list + rooms_unchanged + совместимости со старым воркером
	var sig_stats: Dictionary = {"rooms_updated": 0, "checked": 0, "last_changed": false}
	disp.rooms_updated.connect(func(_rooms: Array):
		sig_stats["rooms_updated"] = int(sig_stats["rooms_updated"]) + 1
	)
	disp.room_browser_checked.connect(func(changed: bool, _interval: float):
		sig_stats["checked"] = int(sig_stats["checked"]) + 1
		sig_stats["last_changed"] = changed
	)

	var sample_room := {
		"code": "OBI-777",
		"host_client_id": "c_other_host",
		"room_name": "Тест Арена",
		"host_name": "Пилот1",
		"mode_key": "duel_1v1:serious",
		"mode_title": "Дуэль 1 на 1",
		"is_serious": true,
		"map_name": "Стандартная арена",
		"players": 1,
		"max_players": 2,
		"is_public": true,
		"is_started": false,
		"host_score": 80
	}

	disp._handle_server_message({"type": "rooms_list", "rooms": [sample_room], "hash": "hash_abc"})
	if int(sig_stats["rooms_updated"]) != 1 or disp.cached_rooms.size() != 1:
		_fail("Expected 1 rooms_updated and 1 cached room, got %d / %d" % [int(sig_stats["rooms_updated"]), disp.cached_rooms.size()])
		return
	if disp._cloud_rooms_hash != "hash_abc" or not bool(sig_stats["last_changed"]):
		_fail("Expected hash_abc stored and changed=true")
		return

	# Искусственно состарим seen_msec, чтобы проверить продление жизни при rooms_unchanged
	disp._known_rooms["OBI-777"]["seen_msec"] = Time.get_ticks_msec() - 20000
	for expected_iv in [6.0, 8.0, 10.0, 12.0, 12.0]:
		disp._handle_server_message({"type": "rooms_unchanged", "hash": "hash_abc"})
		if absf(disp.get_room_browser_interval_sec() - expected_iv) > 0.01:
			_fail("Expected adaptive interval %s, got %s" % [str(expected_iv), str(disp.get_room_browser_interval_sec())])
			return
	if int(sig_stats["rooms_updated"]) != 1:
		_fail("rooms_unchanged must NOT emit rooms_updated (count=%d)" % int(sig_stats["rooms_updated"]))
		return
	if bool(sig_stats["last_changed"]):
		_fail("rooms_unchanged must emit room_browser_checked(false, ...)")
		return
	if Time.get_ticks_msec() - int(disp._known_rooms["OBI-777"]["seen_msec"]) > 1000:
		_fail("rooms_unchanged must refresh seen_msec of cloud rooms")
		return

	# Обратная совместимость со старым воркером (rooms_list без поля hash)
	disp._handle_server_message({"type": "rooms_list", "rooms": [sample_room]})
	if disp._cloud_rooms_hash != "" or int(sig_stats["rooms_updated"]) != 1:
		_fail("Legacy rooms_list without hash must clear hash and avoid duplicate rooms_updated when unchanged")
		return

	print("✅ Test 1 PASS: OnlineDispatcherClient adaptive polling, focus pause & rooms_unchanged")

	# 2. Тест NetConnectDialog: перерисовка только при изменении fingerprint + cooldown 1.5с
	var dlg: Control = ConnectDialogScript.new()
	_cleanup_nodes.append(dlg)
	dlg._build_ui()

	dlg._on_rooms_updated([sample_room])
	if dlg._rooms_vbox.get_child_count() != 1:
		_fail("Expected 1 room row in UI, got %d" % dlg._rooms_vbox.get_child_count())
		return
	var first_row_id: int = dlg._rooms_vbox.get_child(0).get_instance_id()

	# Повторный вызов с теми же данными не должен пересоздавать ноды!
	dlg._on_rooms_updated([sample_room.duplicate()])
	if dlg._rooms_vbox.get_child_count() != 1 or dlg._rooms_vbox.get_child(0).get_instance_id() != first_row_id:
		_fail("UI must NOT rebuild room rows when fingerprint is unchanged")
		return

	# Изменение числа игроков должно перестроить таблицу
	var updated_room: Dictionary = sample_room.duplicate()
	updated_room["players"] = 2
	dlg._on_rooms_updated([updated_room])
	if dlg._rooms_vbox.get_child_count() != 1 or dlg._rooms_vbox.get_child(0).get_instance_id() == first_row_id:
		_fail("UI must rebuild room rows when player count changes")
		return

	# Проверка cooldown 1.5с у кнопки «Обновить список»
	dlg._on_manual_refresh_rooms_pressed()
	if not dlg._btn_refresh_rooms.disabled or dlg._refresh_cooldown_timer <= 1.0:
		_fail("Manual refresh button must enter 1.5s cooldown")
		return
	dlg._process(1.6)
	if dlg._btn_refresh_rooms.disabled or dlg._refresh_cooldown_timer > 0.0:
		_fail("Manual refresh button must re-enable after 1.5s")
		return

	print("✅ Test 2 PASS: NetConnectDialog fingerprint skip & 1.5s refresh cooldown")

	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()

	print("🎉 ALL STAGE 2 ROOM BROWSER TESTS PASSED!")
	quit(0)
