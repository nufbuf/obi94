extends SceneTree

const DemoHudScript := preload("res://scripts/ui/demo_hud.gd")

var _nodes_to_free: Array[Node] = []


func _init() -> void:
	call_deferred("_run_tests")


func _cleanup() -> void:
	for n: Node in _nodes_to_free:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _is_descendant_of(node: Node, ancestor: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur == ancestor:
			return true
		cur = cur.get_parent()
	return false


func _collect_stylebox_flat_violations(node: Node, path_prefix: String, out: Array[String]) -> void:
	if node is PanelContainer or node is Panel:
		var sb: StyleBox = (node as Control).get_theme_stylebox("panel")
		if sb is StyleBoxFlat:
			out.append("%s (%s)" % [path_prefix + "/" + node.name, node.get_class()])
	for ch: Node in node.get_children():
		_collect_stylebox_flat_violations(ch, path_prefix + "/" + node.name, out)


func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   TESTING P7 STAGE 4: DEMO HUD CINEMA REDESIGN")
	print("=".repeat(60))

	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.disable_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	_nodes_to_free.append(sv)

	var dummy_viewer := Node.new()
	sv.add_child(dummy_viewer)

	var hud := DemoHudScript.new(dummy_viewer)
	sv.add_child(hud)
	await process_frame
	await process_frame

	var meta := {
		"duration_sec": 120.0,
		"events": [],
		"roster": [
			{"pid": 1, "name": "PilotAlpha", "team": "blue", "class_id": "hybrid", "is_bot": false},
			{"pid": 2, "name": "PilotBravo", "team": "orange", "class_id": "hybrid", "is_bot": false},
		],
		"chat_messages": [],
	}
	hud.setup_demo(meta)
	await process_frame
	await process_frame

	# 1. Единый нижний медиабар на 1280x720
	if not _check(hud._bottom_panel != null and hud._bottom_panel.visible, "_bottom_panel must exist and be visible"):
		return
	if not _check(_is_descendant_of(hud._timeline_slider, hud._bottom_panel), "_timeline_slider must be inside _bottom_panel"):
		return
	if not _check(_is_descendant_of(hud._player_panel, hud._bottom_panel), "_player_panel must be inside _bottom_panel"):
		return
	for ctrl: Control in [hud._btn_play_pause, hud._sld_speed, hud._btn_speed_reset, hud._btn_cam_mode, hud._lbl_target_info]:
		if not _check(ctrl != null and _is_descendant_of(ctrl, hud._bottom_panel), "Media control must live inside _bottom_panel"):
			return
		var r: Rect2 = ctrl.get_global_rect()
		if not _check(r.size.x > 0.0 and r.size.y > 0.0, "Media control '%s' must have non-zero rect on 1280x720" % ctrl.name):
			return
		if not _check(r.end.x <= 1280.0 and r.position.x >= 0.0, "Media control '%s' overflows 1280px width: %s" % [ctrl.name, str(r)]):
			return

	var bottom_rect: Rect2 = hud._bottom_panel.get_global_rect()
	if not _check(bottom_rect.end.x <= 1280.0 and bottom_rect.end.y <= 720.0, "_bottom_panel must fit inside 1280x720: %s" % str(bottom_rect)):
		return

	# Стики не перекрывают нижний медиабар (с учётом нижней подписи стика)
	for stk: Control in [hud._stick_left, hud._stick_right]:
		if not _check(stk != null, "Stick widget must exist"):
			return
		var sr: Rect2 = stk.get_global_rect()
		if not _check(sr.end.y <= bottom_rect.position.y, "Stick %s overlaps _bottom_panel (%s vs %s)" % [stk.name, str(sr), str(bottom_rect)]):
			return
		for ch: Node in stk.get_children():
			if ch is Label:
				var lr: Rect2 = (ch as Control).get_global_rect()
				if not _check(lr.end.y <= bottom_rect.position.y, "Stick label overlaps _bottom_panel (%s vs %s)" % [str(lr), str(bottom_rect)]):
					return
	print("✅ Test 1 PASS: Unified bottom media bar fits 1280x720 without stick overlap")

	# 2. Проверка компоновки на 1920x1080
	sv.size = Vector2i(1920, 1080)
	await process_frame
	await process_frame
	var bottom_rect_1080: Rect2 = hud._bottom_panel.get_global_rect()
	if not _check(bottom_rect_1080.end.x <= 1920.0 and bottom_rect_1080.end.y <= 1080.0, "_bottom_panel must fit inside 1920x1080"):
		return
	for stk: Control in [hud._stick_left, hud._stick_right]:
		var sr: Rect2 = stk.get_global_rect()
		if not _check(sr.end.y <= bottom_rect_1080.position.y, "Stick %s overlaps _bottom_panel at 1920x1080" % stk.name):
			return
	print("✅ Test 2 PASS: Layout fits 1920x1080 cleanly")

	# 3. Правый верхний угол: только Вид / Слои и Подсказки, скрыты по умолчанию
	if not _check(not _is_descendant_of(hud._player_panel, hud._right_root), "_player_panel must NOT be inside _right_root"):
		return
	var right_buttons: Array[Button] = []
	for ch: Node in hud._right_root.get_children():
		if ch is Button:
			right_buttons.append(ch as Button)
	if not _check(right_buttons.size() == 2, "Expected exactly 2 toggle buttons in _right_root, got %d" % right_buttons.size()):
		return
	if not _check(hud._btn_settings_toggle.text.begins_with("Вид / Слои"), "Expected 'Вид / Слои' toggle, got '%s'" % hud._btn_settings_toggle.text):
		return
	if not _check(hud._btn_hints_toggle.text.begins_with("Подсказки"), "Expected 'Подсказки' toggle, got '%s'" % hud._btn_hints_toggle.text):
		return
	if not _check(not hud._settings_panel.visible and not hud._hints_panel.visible, "Right panels must be collapsed by default"):
		return
	print("✅ Test 3 PASS: Top-right column holds only collapsed 'Вид / Слои' and 'Подсказки'")

	# 4. Индикатор режима камеры и пилота
	hud.update_playback_state(10.0, false, 1.0, "PilotAlpha", "1-е лицо", Vector4.ZERO, 0, 0, 110.0, -1, 1)
	if not _check(hud._btn_cam_mode.text.contains("1-Е ЛИЦО") and hud._btn_cam_mode.text.contains("[V]"), "Camera button text mismatch for 1st person: '%s'" % hud._btn_cam_mode.text):
		return
	if not _check(hud._lbl_target_info.text == "Пилот: PilotAlpha", "Target pilot text mismatch: '%s'" % hud._lbl_target_info.text):
		return

	hud.update_playback_state(11.0, false, 1.0, "PilotBravo", "3-е лицо", Vector4.ZERO, 0, 0, 109.0, -1, 2)
	if not _check(hud._btn_cam_mode.text.contains("3-Е ЛИЦО") and hud._btn_cam_mode.text.contains("[V]"), "Camera button text mismatch for 3rd person: '%s'" % hud._btn_cam_mode.text):
		return
	if not _check(hud._lbl_target_info.text == "Пилот: PilotBravo", "Target pilot text mismatch on switch: '%s'" % hud._lbl_target_info.text):
		return

	hud.update_playback_state(12.0, true, 1.0, "PilotBravo", "Свободная", Vector4.ZERO, 0, 0, 108.0, -1, 2)
	if not _check(hud._btn_cam_mode.text.contains("СВОБОДНАЯ") and hud._btn_cam_mode.text.contains("[V]"), "Camera button text mismatch for free cam: '%s'" % hud._btn_cam_mode.text):
		return
	if not _check(hud._lbl_target_info.text == "Свободная камера", "Target label must say 'Свободная камера', got '%s'" % hud._lbl_target_info.text):
		return
	print("✅ Test 4 PASS: Camera mode button and pilot indicator update properly")

	# 5. Стиль Acid Volt: никаких StyleBoxFlat (включая слоты чата), чат использует ChamferStyleBox
	var flat_violations: Array[String] = []
	_collect_stylebox_flat_violations(hud, "DemoHUD", flat_violations)
	if not _check(flat_violations.is_empty(), "Found forbidden StyleBoxFlat panels: %s" % ", ".join(flat_violations)):
		return
	if not _check(hud._chat_slots.size() > 0, "Chat slots must exist"):
		return
	var chat_sb: StyleBox = (hud._chat_slots[0]["panel"] as Control).get_theme_stylebox("panel")
	if not _check(chat_sb is ChamferStyleBox, "Chat slot panel must use ChamferStyleBox"):
		return
	print("✅ Test 5 PASS: Acid Volt style verified (0 StyleBoxFlat, chat uses ChamferStyleBox)")

	_cleanup()
	print("🎉 ALL P7 STAGE 4 DEMO HUD TESTS PASSED!")
	quit(0)
