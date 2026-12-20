extends SceneTree

const DemoViewerScript := preload("res://scripts/demo/demo_viewer.gd")
const DemoHudScript := preload("res://scripts/ui/demo_hud.gd")
const PreviewTrashHelperScript := preload("res://scripts/ui/preview_trash_helper.gd")

var _nodes_to_free: Array[Node] = []
var _had_ui_prefs: bool = false
var _orig_ui_prefs_bytes: PackedByteArray = PackedByteArray()
var _orig_pending_demo_path: String = ""


func _init() -> void:
	call_deferred("_run_tests")


func _cleanup() -> void:
	for n: Node in _nodes_to_free:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()

	DemoViewerScript.pending_demo_path = _orig_pending_demo_path
	var g_prefs: String = ProjectSettings.globalize_path(PreviewTrashHelperScript.UI_PREFS_PATH)
	if _had_ui_prefs:
		PreviewTrashHelperScript.ensure_dir(PreviewTrashHelperScript.PREVIEW_CACHE_DIR)
		var f := FileAccess.open(PreviewTrashHelperScript.UI_PREFS_PATH, FileAccess.WRITE)
		if f:
			f.store_buffer(_orig_ui_prefs_bytes)
			f.close()
	elif FileAccess.file_exists(PreviewTrashHelperScript.UI_PREFS_PATH):
		DirAccess.remove_absolute(g_prefs)
	PreviewTrashHelperScript._ui_prefs_loaded = false
	PreviewTrashHelperScript._ui_prefs = {}


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   TESTING STAGE 5: DEMO FLY SLIDER & WHEEL SYNC (O9)")
	print("=".repeat(60))

	if root != null:
		root.size = Vector2i(1920, 1080)

	_orig_pending_demo_path = DemoViewerScript.pending_demo_path
	if FileAccess.file_exists(PreviewTrashHelperScript.UI_PREFS_PATH):
		_had_ui_prefs = true
		_orig_ui_prefs_bytes = FileAccess.get_file_as_string(PreviewTrashHelperScript.UI_PREFS_PATH).to_utf8_buffer()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PreviewTrashHelperScript.UI_PREFS_PATH))
	PreviewTrashHelperScript._ui_prefs_loaded = false
	PreviewTrashHelperScript._ui_prefs = {}

	# 1. Инициализация и единый диапазон 2..150
	DemoViewerScript.pending_demo_path = ""
	var viewer: Node3D = DemoViewerScript.new()
	root.add_child(viewer)
	_nodes_to_free.append(viewer)
	await process_frame
	await process_frame

	var hud: Control = viewer._hud
	if not _check(hud != null, "DemoViewer._hud must be created"):
		return
	if not _check(is_equal_approx(float(viewer._free_cam_speed), 25.0), "Default _free_cam_speed must be 25.0"):
		return
	if not _check(hud._sld_fly != null and hud._lbl_fly != null, "DemoHUD fly slider and label must exist"):
		return
	if not _check(is_equal_approx(hud._sld_fly.min_value, 2.0) and is_equal_approx(hud._sld_fly.max_value, 150.0), "Fly slider range must be 2..150"):
		return
	if not _check(is_equal_approx(hud._sld_fly.value, 25.0) and hud._lbl_fly.text == "Полёт: 25", "Initial fly slider/label mismatch"):
		return
	print("✅ Test 1 PASS: Unified range 2..150 & initial sync")

	# 2. Неизменность ширины меток и геометрии ползунков во всём диапазоне
	hud._settings_panel.visible = true
	await process_frame
	await process_frame

	var font: Font = DemoHudScript.UITheme.get_font("font", "Label")
	var font_size: int = DemoHudScript.UITheme.get_font_size("font_size", "Label")
	if font_size <= 0:
		font_size = 20

	var fly_lbl_min_x: float = hud._lbl_fly.get_combined_minimum_size().x
	var fly_lbl_sz_x: float = hud._lbl_fly.size.x
	var fly_sld_pos_x: float = hud._sld_fly.position.x
	var fly_sld_sz_x: float = hud._sld_fly.size.x
	if font != null:
		var req_fly_w: float = font.get_string_size("Полёт: 150", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if not _check(hud._lbl_fly.custom_minimum_size.x > req_fly_w, "lbl_fly custom_minimum_size.x (%.1f) must exceed 'Полёт: 150' width (%.1f)" % [hud._lbl_fly.custom_minimum_size.x, req_fly_w]):
			return

	for val: float in [2.0, 9.0, 10.0, 25.0, 99.0, 100.0, 150.0, 2.0]:
		hud._sld_fly.value = val
		await process_frame
		if not _check(absf(hud._lbl_fly.get_combined_minimum_size().x - fly_lbl_min_x) < 0.01, "lbl_fly combined min width changed at %s" % str(val)):
			return
		if not _check(absf(hud._lbl_fly.size.x - fly_lbl_sz_x) < 0.01, "lbl_fly size.x changed at %s" % str(val)):
			return
		if not _check(absf(hud._sld_fly.position.x - fly_sld_pos_x) < 0.01, "sld_fly position.x shifted at %s" % str(val)):
			return
		if not _check(absf(hud._sld_fly.size.x - fly_sld_sz_x) < 0.01, "sld_fly size.x changed at %s" % str(val)):
			return

	var fov_lbl_min_x: float = hud._lbl_fov.get_combined_minimum_size().x
	var fov_sld_pos_x: float = hud._sld_fov.position.x
	if font != null:
		var req_fov_w: float = font.get_string_size("FOV: 130", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if not _check(hud._lbl_fov.custom_minimum_size.x > req_fov_w, "lbl_fov custom_minimum_size.x must exceed 'FOV: 130'"):
			return
	for val: float in [50.0, 99.0, 100.0, 130.0]:
		hud._sld_fov.value = val
		await process_frame
		if not _check(absf(hud._lbl_fov.get_combined_minimum_size().x - fov_lbl_min_x) < 0.01, "lbl_fov combined min width changed at %s" % str(val)):
			return
		if not _check(absf(hud._sld_fov.position.x - fov_sld_pos_x) < 0.01, "sld_fov position.x shifted at %s" % str(val)):
			return

	var rsc_lbl_min_x: float = hud._lbl_rscale.get_combined_minimum_size().x
	var rsc_sld_pos_x: float = hud._sld_rscale.position.x
	if font != null:
		var req_rsc_w: float = font.get_string_size("Список: 150%", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if not _check(hud._lbl_rscale.custom_minimum_size.x > req_rsc_w, "lbl_rscale custom_minimum_size.x must exceed 'Список: 150%%'"):
			return
	for val: float in [60.0, 95.0, 100.0, 150.0]:
		hud._sld_rscale.value = val
		await process_frame
		if not _check(absf(hud._lbl_rscale.get_combined_minimum_size().x - rsc_lbl_min_x) < 0.01, "lbl_rscale combined min width changed at %s" % str(val)):
			return
		if not _check(absf(hud._sld_rscale.position.x - rsc_sld_pos_x) < 0.01, "sld_rscale position.x shifted at %s" % str(val)):
			return
	print("✅ Test 2 PASS: Label widths and slider positions stay fixed across all values")

	# 3. Отложенное сохранение demo_roster_scale (нет записи на диск во время drag)
	if FileAccess.file_exists(PreviewTrashHelperScript.UI_PREFS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PreviewTrashHelperScript.UI_PREFS_PATH))
	PreviewTrashHelperScript._ui_prefs_loaded = false
	PreviewTrashHelperScript._ui_prefs = {}
	hud._rscale_dirty = false
	if hud._rscale_save_timer:
		hud._rscale_save_timer.stop()

	hud._sld_rscale.drag_started.emit()
	for r_val: float in [70.0, 85.0, 115.0, 140.0]:
		hud._sld_rscale.value = r_val
		await process_frame
		if not _check(not FileAccess.file_exists(PreviewTrashHelperScript.UI_PREFS_PATH), "ui_prefs.json must NOT be written during drag at %s" % str(r_val)):
			return
	if not _check(hud._rscale_dirty, "_rscale_dirty must be true while dragging"):
		return
	if not _check(is_equal_approx(float(hud._players_scale), 1.40), "_players_scale must update immediately to 1.40"):
		return

	hud._sld_rscale.drag_ended.emit(true)
	await process_frame
	if not _check(not hud._rscale_dirty, "_rscale_dirty must reset after drag_ended"):
		return
	if not _check(FileAccess.file_exists(PreviewTrashHelperScript.UI_PREFS_PATH), "ui_prefs.json must be written after drag_ended"):
		return
	var saved_scale: float = float(PreviewTrashHelperScript.get_ui_pref("demo_roster_scale", 0.0))
	if not _check(is_equal_approx(saved_scale, 1.40), "Expected saved demo_roster_scale 1.40, got %.3f" % saved_scale):
		return
	print("✅ Test 3 PASS: Deferred demo_roster_scale disk write on drag_ended")

	# 4. Синхронизация колёсика мыши (2..150), отсутствие рекурсии и дублирования над ползунком
	hud.set_free_cam_speed(25.0)
	viewer._free_cam_speed = 25.0
	var speed_sig_count: Array[int] = [0]
	hud.free_cam_speed_changed.connect(func(_v: float) -> void:
		speed_sig_count[0] += 1
	)

	var ev_up := InputEventMouseButton.new()
	ev_up.button_index = MOUSE_BUTTON_WHEEL_UP
	ev_up.pressed = true
	ev_up.position = Vector2(400.0, 400.0)
	viewer._unhandled_input(ev_up)
	if not _check(is_equal_approx(float(viewer._free_cam_speed), 30.0) and is_equal_approx(hud._sld_fly.value, 30.0) and hud._lbl_fly.text == "Полёт: 30", "Wheel up failed to sync 25 -> 30"):
		return
	if not _check(speed_sig_count[0] == 0, "Wheel sync must NOT emit free_cam_speed_changed recursively"):
		return

	var ev_up_rel := InputEventMouseButton.new()
	ev_up_rel.button_index = MOUSE_BUTTON_WHEEL_UP
	ev_up_rel.pressed = false
	ev_up_rel.position = Vector2(400.0, 400.0)
	viewer._unhandled_input(ev_up_rel)
	if not _check(is_equal_approx(float(viewer._free_cam_speed), 30.0), "Wheel release must not double-step speed"):
		return

	viewer._set_free_cam_speed(148.0, true)
	viewer._unhandled_input(ev_up)
	if not _check(is_equal_approx(float(viewer._free_cam_speed), 150.0) and is_equal_approx(hud._sld_fly.value, 150.0), "Wheel up must clamp to 150.0"):
		return

	viewer._set_free_cam_speed(4.0, true)
	var ev_down := InputEventMouseButton.new()
	ev_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	ev_down.pressed = true
	ev_down.position = Vector2(400.0, 400.0)
	viewer._unhandled_input(ev_down)
	if not _check(is_equal_approx(float(viewer._free_cam_speed), 2.0) and is_equal_approx(hud._sld_fly.value, 2.0), "Wheel down must clamp to 2.0"):
		return
	if not _check(speed_sig_count[0] == 0, "Wheel clamp tests must not emit recursive signals"):
		return

	# Над самим ползунком при свободном курсоре _unhandled_input не дублирует шаг
	viewer._set_free_cam_speed(50.0, true)
	viewer._is_mouse_captured = false
	var ev_over_sld := InputEventMouseButton.new()
	ev_over_sld.button_index = MOUSE_BUTTON_WHEEL_UP
	ev_over_sld.pressed = true
	ev_over_sld.position = hud._sld_fly.get_global_rect().get_center()
	viewer._unhandled_input(ev_over_sld)
	if not _check(is_equal_approx(float(viewer._free_cam_speed), 50.0), "Wheel over sld_fly with visible cursor must NOT be handled by viewer"):
		return

	# При зажатой ПКМ (mouse captured) колёсико работает независимо от координат
	viewer._is_mouse_captured = true
	viewer._unhandled_input(ev_over_sld)
	if not _check(is_equal_approx(float(viewer._free_cam_speed), 55.0) and is_equal_approx(hud._sld_fly.value, 55.0), "Wheel while mouse captured must adjust speed to 55"):
		return
	viewer._is_mouse_captured = false

	# Прямое изменение слайдера обновляет viewer и стреляет сигналом ровно 1 раз
	hud._sld_fly.value = 137.0
	if not _check(is_equal_approx(float(viewer._free_cam_speed), 137.0) and hud._lbl_fly.text == "Полёт: 137" and speed_sig_count[0] == 1, "Direct slider update sync failed"):
		return
	print("✅ Test 4 PASS: Mouse wheel sync (2..150), no recursion, no slider overlap double-step")

	# 5. Ползунок скорости воспроизведения (0.10x..4.00x, шаг 0.05x, кнопка сброса 1.0x)
	if not _check(hud._sld_speed != null and hud._lbl_speed != null and hud._btn_speed_reset != null, "Playback speed slider, label and reset button must exist"):
		return
	if not _check(is_equal_approx(hud._sld_speed.min_value, 0.1) and is_equal_approx(hud._sld_speed.max_value, 4.0) and is_equal_approx(hud._sld_speed.step, 0.05), "Playback speed slider must be 0.1..4.0 step 0.05"):
		return
	if not _check(is_equal_approx(hud._sld_speed.value, 1.0) and hud._lbl_speed.text == "Скорость: 1.00x", "Initial playback speed slider/label mismatch"):
		return
	if not _check(hud._player_panel != null and hud._player_panel.visible, "Player panel must be visible"):
		return
	await process_frame

	var spd_lbl_min_x: float = hud._lbl_speed.get_combined_minimum_size().x
	var spd_lbl_sz_x: float = hud._lbl_speed.size.x
	var spd_sld_pos_x: float = hud._sld_speed.position.x
	var spd_sld_sz_x: float = hud._sld_speed.size.x
	if font != null:
		var req_spd_w: float = font.get_string_size("Скорость: 4.00x", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		if not _check(hud._lbl_speed.custom_minimum_size.x > req_spd_w, "lbl_speed custom_minimum_size.x (%.1f) must exceed 'Скорость: 4.00x' width (%.1f)" % [hud._lbl_speed.custom_minimum_size.x, req_spd_w]):
			return

	for sp: float in [0.1, 0.25, 0.5, 0.75, 1.0, 2.0, 4.0]:
		hud._sld_speed.value = sp
		await process_frame
		var expected_txt: String = "Скорость: %.2fx" % sp
		if not _check(is_equal_approx(float(viewer._playback_speed), sp), "Expected viewer._playback_speed %.2f, got %.3f" % [sp, float(viewer._playback_speed)]):
			return
		if not _check(hud._lbl_speed.text == expected_txt, "Expected lbl_speed '%s', got '%s'" % [expected_txt, hud._lbl_speed.text]):
			return
		if not _check(absf(hud._lbl_speed.get_combined_minimum_size().x - spd_lbl_min_x) < 0.01, "lbl_speed combined min width changed at %.2f" % sp):
			return
		if not _check(absf(hud._lbl_speed.size.x - spd_lbl_sz_x) < 0.01, "lbl_speed size.x changed at %.2f" % sp):
			return
		if not _check(absf(hud._sld_speed.position.x - spd_sld_pos_x) < 0.01, "sld_speed position.x shifted at %.2f" % sp):
			return
		if not _check(absf(hud._sld_speed.size.x - spd_sld_sz_x) < 0.01, "sld_speed size.x changed at %.2f" % sp):
			return

	# Явная проверка промежуточного значения 0.75x и кнопки сброса 1.0x
	hud._sld_speed.value = 0.75
	if not _check(is_equal_approx(float(viewer._playback_speed), 0.75) and hud._lbl_speed.text == "Скорость: 0.75x", "Intermediate speed 0.75x check failed"):
		return
	hud._btn_speed_reset.pressed.emit()
	if not _check(is_equal_approx(hud._sld_speed.value, 1.0) and is_equal_approx(float(viewer._playback_speed), 1.0) and hud._lbl_speed.text == "Скорость: 1.00x", "Speed reset button 1.0x failed"):
		return

	# Колёсико над ползунком скорости воспроизведения не меняет скорость свободной камеры
	viewer._set_free_cam_speed(50.0, true)
	viewer._is_mouse_captured = false
	var ev_over_speed := InputEventMouseButton.new()
	ev_over_speed.button_index = MOUSE_BUTTON_WHEEL_UP
	ev_over_speed.pressed = true
	ev_over_speed.position = hud._sld_speed.get_global_rect().get_center()
	viewer._unhandled_input(ev_over_speed)
	if not _check(is_equal_approx(float(viewer._free_cam_speed), 50.0), "Wheel over sld_speed with visible cursor must NOT adjust _free_cam_speed"):
		return
	print("✅ Test 5 PASS: Playback speed slider (0.10x..4.00x, 0.75x, 1.0x reset, no overlap)")

	# 6. Сброс отложенного сохранения demo_roster_scale при выходе из дерева (_exit_tree)
	hud._sld_rscale.value = 120.0
	if not _check(hud._rscale_dirty and hud._rscale_save_timer != null and not hud._rscale_save_timer.is_stopped(), "Timer must be running on non-drag rscale change"):
		return
	viewer.get_parent().remove_child(viewer)
	_nodes_to_free.erase(viewer)
	viewer.free()
	await process_frame
	var flushed_scale: float = float(PreviewTrashHelperScript.get_ui_pref("demo_roster_scale", 0.0))
	if not _check(is_equal_approx(flushed_scale, 1.20), "Expected demo_roster_scale 1.20 flushed on _exit_tree, got %.3f" % flushed_scale):
		return
	print("✅ Test 6 PASS: Deferred demo_roster_scale flushed on _exit_tree")

	_cleanup()
	print("🎉 ALL STAGE 5 DEMO FLY SLIDER TESTS PASSED!")
	quit(0)
