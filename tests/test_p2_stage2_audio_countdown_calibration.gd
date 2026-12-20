extends SceneTree

## test_p2_stage2_audio_countdown_calibration.gd: Проверка Этапа 2 (П2)
## 1) Мастер калибровки не содержит вызовов UI/финальных SFX и глушит клики кнопок.
## 2) SfxService.play_countdown_tick(pitch_scale) проигрывает 2D-звук countdown_tick.

func _init() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	printerr("FAIL: " + msg)
	quit(1)

func _run() -> void:
	print("\n==================================================")
	print("  TESTING P2 STAGE 2: SILENT CALIBRATION & COUNTDOWN TICK")
	print("==================================================")

	var wizard_src: String = FileAccess.get_file_as_string("res://ui/calibration_wizard.gd")
	if wizard_src.is_empty():
		_fail("Could not read res://ui/calibration_wizard.gd")
		return
	for forbidden in ["play_ui_confirm", "play_ui_error", "play_countdown_go", "_play_wizard_step_sfx"]:
		if wizard_src.contains(forbidden):
			_fail("calibration_wizard.gd must not contain SFX call: %s" % forbidden)
			return

	var wiz_script := load("res://ui/calibration_wizard.gd") as GDScript
	if wiz_script == null:
		_fail("calibration_wizard.gd must load")
		return
	var wiz: Control = wiz_script.new() as Control
	root.add_child(wiz)
	await process_frame

	for btn_name in ["btn_action", "btn_cancel", "btn_skip"]:
		var btn := wiz.get(btn_name) as BaseButton
		if btn == null:
			_fail("CalibrationWizard.%s must exist" % btn_name)
			return
		if not bool(btn.get_meta("no_ui_click", false)):
			_fail("CalibrationWizard.%s must have no_ui_click=true" % btn_name)
			return

	wiz.queue_free()
	await process_frame

	var sfx: Node = root.get_node_or_null("SfxService")
	if sfx == null:
		var sfx_script := load("res://scripts/autoload/sfx_service.gd") as GDScript
		if sfx_script == null:
			_fail("sfx_service.gd must load")
			return
		sfx = sfx_script.new()
		sfx.name = "SfxService"
		root.add_child(sfx)
		await process_frame

	sfx.play_countdown_tick(1.06)
	var found_tick := false
	for v in sfx._voices_2d:
		if v.is_active and v.key == "countdown_tick":
			var p := v.player as AudioStreamPlayer
			if p != null and absf(p.pitch_scale - 1.06) < 0.001:
				found_tick = true
				break
	if not found_tick:
		_fail("play_countdown_tick(1.06) must trigger active 2D voice with key=countdown_tick and pitch_scale=1.06")
		return

	print("PASS: CalibrationWizard is silent and SfxService.play_countdown_tick works")
	quit(0)
