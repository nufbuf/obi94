extends SceneTree

const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const ConfirmDialogScene := preload("res://ui/components/confirm_dialog.tscn")
const LabeledToggleScene := preload("res://ui/components/labeled_toggle.tscn")
const InfoTipButtonScript := preload("res://ui/components/info_tip_button.gd")
const CollapsibleSectionScript := preload("res://ui/components/collapsible_section.gd")
const NumericStepperScript := preload("res://ui/components/numeric_stepper.gd")
const SettingsSearchIndexScript := preload("res://ui/components/settings_search_index.gd")


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _init() -> void:
	print("--- Running test_p6_stage2_ui_foundation.gd ---")

	# 1. Логотип и баннер-заглушки
	if not _check(FileAccess.file_exists("res://ui/textures/logo_title.png"), "logo_title.png must exist"):
		return
	var logo_img := Image.new()
	if not _check(logo_img.load(ProjectSettings.globalize_path("res://ui/textures/logo_title.png")) == OK, "logo_title.png must be a valid PNG"):
		return
	if not _check(logo_img.get_width() >= 300 and logo_img.get_height() >= 60, "logo_title.png dimensions unexpected"):
		return

	if not _check(FileAccess.file_exists("res://docs/brand/banner.png"), "docs/brand/banner.png must exist"):
		return
	var banner_img := Image.new()
	if not _check(banner_img.load(ProjectSettings.globalize_path("res://docs/brand/banner.png")) == OK, "banner.png must be a valid PNG"):
		return
	if not _check(banner_img.get_width() >= 1000 and banner_img.get_height() >= 250, "banner.png dimensions unexpected"):
		return

	# Проверка, что MainMenu реально создаёт графический LogoTitleRect даже без .import
	var main_menu_scene: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	if not _check(main_menu_scene != null, "main_menu.tscn must load"):
		return
	var mm: Control = main_menu_scene.instantiate() as Control
	root.add_child(mm)
	await process_frame
	var logo_rect: TextureRect = mm.find_child("LogoTitleRect", true, false) as TextureRect
	if not _check(logo_rect != null and logo_rect.texture != null, "MainMenu must display LogoTitleRect with non-null texture"):
		return
	mm.queue_free()

	# 2. Глобальная тема в project.godot и ui_theme.tres
	var custom_theme_path: String = str(ProjectSettings.get_setting("gui/theme/custom", ""))
	if not _check(custom_theme_path == "res://ui/theme/ui_theme.tres", "project.godot gui/theme/custom must point to res://ui/theme/ui_theme.tres, got '%s'" % custom_theme_path):
		return
	var th: Theme = load("res://ui/theme/ui_theme.tres") as Theme
	if not _check(th != null, "ui_theme.tres must load cleanly"):
		return
	var cb_focus: StyleBox = th.get_stylebox("focus", "CheckBox")
	if not _check(cb_focus != null and not (cb_focus is StyleBoxEmpty), "CheckBox focus style must not be StyleBoxEmpty"):
		return
	if not _check(th.get_stylebox("panel", "AcceptDialog") != null, "AcceptDialog panel style must exist"):
		return

	# 3. Семантические константы UI
	if not _check(UI.STATE_WARNING.a > 0.9 and UI.STATE_FREEZE.a > 0.9, "Semantic colors must exist in UI"):
		return
	if not _check(UI.AXIS_ROLL != UI.AXIS_PITCH and UI.AXIS_YAW != UI.AXIS_THROTTLE, "Axis colors must be distinct"):
		return

	# 4. Pause-safe диалог и защита от гонки open()/close_animated()
	var dlg := ConfirmDialogScene.instantiate() as AcidConfirmDialog
	root.add_child(dlg)
	await process_frame
	if not _check(dlg.process_mode == Node.PROCESS_MODE_ALWAYS, "AcidConfirmDialog must use PROCESS_MODE_ALWAYS"):
		return
	paused = true
	dlg.open("TEST", "Body", "OK")
	if not _check(dlg.visible, "Dialog must become visible after open()"):
		return
	dlg.close_animated()
	# Сразу повторно открываем до завершения close_animated() — visible должен остаться true
	dlg.open("TEST2", "Body2", "OK2")
	await create_timer(UI.ANIM_CLOSE + 0.08, true).timeout
	if not _check(dlg.visible, "Dialog race guard: open() after close_animated() must stay visible"):
		return
	if not _check(is_equal_approx(dlg.modulate.a, 1.0), "Pause-safe open tween must reach alpha 1.0 while paused"):
		return
	paused = false
	dlg.queue_free()

	# 5. LabeledToggle focus / disabled
	var tog := LabeledToggleScene.instantiate() as LabeledToggle
	root.add_child(tog)
	await process_frame
	tog.disabled = true
	var tog_on_btn: Button = tog.get_node("ToggleFrame/Segments/OnButton") as Button
	if not _check(tog_on_btn.disabled, "LabeledToggle disabled must disable inner buttons"):
		return
	tog.disabled = false
	tog_on_btn.grab_focus()
	await process_frame
	var tog_frame: PanelContainer = tog.get_node("ToggleFrame") as PanelContainer
	var tog_sb: StyleBox = tog_frame.get_theme_stylebox("panel")
	if not _check(tog_sb is ChamferStyleBox and (tog_sb as ChamferStyleBox).border_color.is_equal_approx(UI.ACCENT_PRIMARY), "LabeledToggle focus must highlight border with ACCENT_PRIMARY"):
		return
	tog.queue_free()

	# 6. 0-оверхед скрытых панелей
	var ctrl_panel := ControllerPanel.new()
	ctrl_panel.visible = false
	root.add_child(ctrl_panel)
	await process_frame
	if not _check(not ctrl_panel.is_processing() and not ctrl_panel.is_processing_input(), "Hidden ControllerPanel must disable _process and _input"):
		return
	ctrl_panel.visible = true
	await process_frame
	if not _check(ctrl_panel.is_processing() and ctrl_panel.is_processing_input(), "Visible ControllerPanel must enable _process and _input"):
		return
	ctrl_panel.visible = false
	await process_frame
	if not _check(not ctrl_panel.is_processing() and not ctrl_panel.is_processing_input(), "Re-hidden ControllerPanel must disable _process and _input"):
		return
	ctrl_panel.queue_free()

	var sound_panel := FlightSoundSettingsPanel.new()
	sound_panel.visible = false
	root.add_child(sound_panel)
	await process_frame
	if not _check(not sound_panel.is_processing(), "FlightSoundSettingsPanel must not process when idle/hidden"):
		return
	sound_panel.queue_free()

	var stick_vis := StickVisualizer.new()
	stick_vis.visible = false
	root.add_child(stick_vis)
	await process_frame
	if not _check(not stick_vis.is_processing(), "Hidden StickVisualizer must disable _process"):
		return
	stick_vis.visible = true
	await process_frame
	if not _check(stick_vis.is_processing(), "Visible StickVisualizer must enable _process"):
		return
	stick_vis.queue_free()

	var wizard := CalibrationWizard.new()
	wizard.visible = false
	root.add_child(wizard)
	await process_frame
	if not _check(not wizard.is_processing(), "Hidden idle CalibrationWizard must disable _process"):
		return
	wizard.queue_free()

	# 7. Новые UI-компоненты: InfoTipButton, CollapsibleSection, NumericStepper, SettingsSearchIndex
	var tip := InfoTipButtonScript.new()
	tip.setup("Описание параметра", "Заголовок")
	root.add_child(tip)
	await process_frame
	if not _check(tip.custom_minimum_size.y >= UI.MIN_CLICK_H and tip.tooltip_text.find("Описание параметра") != -1, "InfoTipButton setup & min size check"):
		return
	tip.queue_free()

	var sec := CollapsibleSectionScript.new()
	sec.title_text = "ТЕСТ СЕКЦИЯ"
	var inner_lbl := Label.new()
	sec.add_content(inner_lbl)
	root.add_child(sec)
	await process_frame
	if not _check(not sec.expanded and not sec.get_node("ContentPanel").visible, "CollapsibleSection starts collapsed"):
		return
	var sec_toggled: Array[bool] = [false]
	sec.toggled.connect(func(v: bool) -> void: sec_toggled[0] = v)
	sec.set_expanded(true, true)
	if not _check(sec.expanded and sec_toggled[0] and sec.get_node("ContentPanel").visible, "CollapsibleSection expand must emit signal and show content"):
		return
	sec.queue_free()

	var stepper := NumericStepperScript.new()
	stepper.min_value = 0.0
	stepper.max_value = 80.0
	stepper.step = 5.0
	stepper.suffix = "°"
	stepper.set_value_no_signal(25.0)
	root.add_child(stepper)
	await process_frame
	var last_val: Array[float] = [-1.0]
	stepper.value_changed.connect(func(v: float) -> void: last_val[0] = v)
	stepper.get_node("PlusButton").emit_signal("pressed")
	if not _check(is_equal_approx(stepper.value, 30.0) and is_equal_approx(last_val[0], 30.0), "NumericStepper + button must increment"):
		return
	stepper.set_value(200.0, true)
	if not _check(is_equal_approx(stepper.value, 80.0), "NumericStepper must clamp to max_value"):
		return
	stepper.queue_free()

	var idx := SettingsSearchIndexScript.new()
	idx.register("cam_tilt", "camera_hud", "Наклон камеры", PackedStringArray(["tilt", "угол", "ёлка"]))
	idx.register("rates_roll", "rates", "Скорость Roll", PackedStringArray(["рейты", "вращение"]))
	var res_ru: Array[Dictionary] = idx.search("ЕЛКА")
	if not _check(res_ru.size() == 1 and str(res_ru[0]["id"]) == "cam_tilt", "SettingsSearchIndex must normalize ё->е and case"):
		return
	var res_filtered: Array[Dictionary] = idx.search("камеры", PackedStringArray(["rates"]))
	if not _check(res_filtered.is_empty(), "SettingsSearchIndex must respect allowed_sections filter"):
		return

	# 8. SettingsService.set_camera_angle + camera_angle_changed + подписка drone.gd
	var ss: Node = root.get_node_or_null("SettingsService")
	var created_ss: bool = false
	if ss == null:
		ss = SettingsServiceScript.new()
		ss.name = "SettingsService"
		root.add_child(ss)
		created_ss = true
	var orig_cam_angle: float = float(ss.camera_angle)
	var emitted_angle: Array[float] = [-1.0]
	ss.camera_angle_changed.connect(func(deg: float) -> void: emitted_angle[0] = deg)
	ss.set_camera_angle(95.0)
	if not _check(is_equal_approx(ss.camera_angle, 80.0) and is_equal_approx(emitted_angle[0], 80.0), "set_camera_angle must clamp to 80 and emit camera_angle_changed"):
		return
	ss.set_camera_angle(-10.0)
	if not _check(is_equal_approx(ss.camera_angle, 0.0) and is_equal_approx(emitted_angle[0], 0.0), "set_camera_angle must clamp to 0"):
		return

	var drone_scene: PackedScene = load("res://scenes/player_drone.tscn") as PackedScene
	var drone: Node = drone_scene.instantiate()
	root.add_child(drone)
	await process_frame
	ss.set_camera_angle(37.0)
	if not _check(is_equal_approx(float(drone.get("camera_tilt_angle")), 37.0), "drone camera_tilt_angle must update on camera_angle_changed"):
		return
	if not _check(is_equal_approx(float(drone.camera.rotation_degrees.x), 37.0), "drone camera.rotation_degrees.x must update on camera_angle_changed"):
		return

	ss.set_camera_angle(orig_cam_angle)
	drone.queue_free()
	if created_ss:
		ss.queue_free()
	print("✅ test_p6_stage2_ui_foundation.gd PASSED")
	quit(0)
