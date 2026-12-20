class_name ButtonBindingManager
extends RefCounted

# ==============================================================================
# ButtonBindingManager: обработка назначения клавиш, кнопок пульта и тумблеров
# ==============================================================================

const I18nScript = preload("res://scripts/core/i18n.gd")

const ASK_PASS_SLOT := 100
const PASS_SLOT_BASE := 200
const CHAT_KEYS: Array[int] = [KEY_Y, KEY_ENTER, KEY_KP_ENTER]

const KBM_ACTION_ORDER: Array[String] = [
	"recenter",
	"yaw_strong_l",
	"yaw_strong_r",
	"yaw_weak_l",
	"yaw_weak_r",
	"thr_up",
	"thr_down",
	"thr_cut",
]

const KBM_ACTION_LABELS: Dictionary = {
	"recenter": "Recenter mouse",
	"yaw_strong_l": "Yaw left (strong)",
	"yaw_strong_r": "Yaw right (strong)",
	"yaw_weak_l": "Yaw left (weak)",
	"yaw_weak_r": "Yaw right (weak)",
	"thr_up": "Throttle up",
	"thr_down": "Throttle down",
	"thr_cut": "Throttle cut (0%)",
}

var listening_slot: int = -1
var listening_kbm_action: String = ""
var listen_start_time: float = 0.0
var listen_timer: float = 0.0
var listen_initial_axes: Dictionary = {}

var slot_labels: Array[Label] = []
var pass_slot_labels: Array[Label] = []
var ask_pass_label: Label = null
var lbl_prompt: Label = null
var kbm_action_labels: Dictionary = {}
var lbl_kbm_prompt: Label = null
var last_kbm_conflicts: Array[String] = []
var ss: Node = null


func is_listening() -> bool:
	return listening_slot != -1 or not listening_kbm_action.is_empty()


func handle_process(delta: float) -> void:
	if is_listening():
		listen_timer += delta
		if listen_timer >= 8.0:
			cancel_listening()


func handle_input(event: InputEvent, viewport: Viewport) -> void:
	if not is_listening():
		return

	if not listening_kbm_action.is_empty():
		if event is InputEventKey and event.pressed and not event.echo:
			var ke := event as InputEventKey
			if ke.keycode == KEY_ESCAPE:
				cancel_listening()
				if viewport != null:
					viewport.set_input_as_handled()
				return
			var code: int = ke.physical_keycode if ke.physical_keycode != 0 else ke.keycode
			var res: Dictionary = bind_kbm_key_direct(listening_kbm_action, code)
			if not bool(res.get("ok", false)):
				_play_bind_sfx("play_ui_error")
				if viewport != null:
					viewport.set_input_as_handled()
				return
			_play_bind_sfx("play_ui_confirm")
			stop_listening()
			if viewport != null:
				viewport.set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			cancel_listening()
			if viewport != null:
				viewport.set_input_as_handled()
			return
		if ss and ss.has_method("is_forbidden_key") and ss.is_forbidden_key(event.physical_keycode):
			if lbl_prompt:
				lbl_prompt.text = I18nScript.t("This key is already in use!")
				lbl_prompt.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			_play_bind_sfx("play_ui_error")
			if viewport != null:
				viewport.set_input_as_handled()
			return
		_commit_binding({"type": "key", "code": event.physical_keycode})
		stop_listening()
		if viewport != null:
			viewport.set_input_as_handled()
		return

	if event is InputEventMouseButton and event.pressed:
		if Time.get_ticks_msec() / 1000.0 - listen_start_time < 0.25:
			return
		_commit_binding({"type": "mouse", "button": event.button_index})
		stop_listening()
		if viewport != null:
			viewport.set_input_as_handled()
		return

	if event is InputEventJoypadButton and event.pressed:
		_commit_binding({"type": "joy_button", "button": event.button_index})
		stop_listening()
		if viewport != null:
			viewport.set_input_as_handled()
		return

	if event is InputEventJoypadMotion:
		if absf(event.axis_value) >= 0.6:
			if ss:
				var stick_axes = [ss.axis_throttle, ss.axis_yaw, ss.axis_pitch, ss.axis_roll]
				if event.axis in stick_axes:
					var now_b: int = Time.get_ticks_msec()
					if now_b - int(_last_stick_err_ms) >= 350:
						_last_stick_err_ms = now_b
						_play_bind_sfx("play_ui_error")
					return
			var init_val = listen_initial_axes.get(event.axis, 0.0)
			if signf(init_val) == signf(event.axis_value) and absf(init_val) >= 0.6:
				return
			var dir = 1 if event.axis_value > 0.0 else -1
			_commit_binding({"type": "joy_axis", "axis": event.axis, "dir": dir})
			stop_listening()
			if viewport != null:
				viewport.set_input_as_handled()
			return


static func detect_kbm_key_conflicts(ss_node: Node, action_name: String, key_code: int) -> Array[String]:
	var conflicts: Array[String] = []
	if ss_node == null or key_code <= 0:
		return conflicts

	if "kbm_flight_bindings" in ss_node and ss_node.kbm_flight_bindings is Dictionary:
		var bindings: Dictionary = ss_node.kbm_flight_bindings
		for other_action_v in bindings.keys():
			var other_action: String = str(other_action_v)
			if other_action == action_name:
				continue
			if int(bindings[other_action_v]) == key_code:
				var label: String = I18nScript.t(str(KBM_ACTION_LABELS.get(other_action, other_action)))
				conflicts.append("KBM: %s" % label)

	if "throw_bindings" in ss_node and ss_node.throw_bindings is Array:
		for entry_v in ss_node.throw_bindings:
			if entry_v is Dictionary and str((entry_v as Dictionary).get("type", "")) == "key":
				if int((entry_v as Dictionary).get("code", 0)) == key_code:
					conflicts.append(I18nScript.t("Throw ball"))
					break

	if "pass_bindings" in ss_node and ss_node.pass_bindings is Array:
		for entry_v in ss_node.pass_bindings:
			if entry_v is Dictionary and str((entry_v as Dictionary).get("type", "")) == "key":
				if int((entry_v as Dictionary).get("code", 0)) == key_code:
					conflicts.append(I18nScript.t("Pass"))
					break

	if "ask_pass_binding" in ss_node and ss_node.ask_pass_binding is Dictionary:
		var ask_d: Dictionary = ss_node.ask_pass_binding
		if str(ask_d.get("type", "")) == "key" and int(ask_d.get("code", 0)) == key_code:
			conflicts.append(I18nScript.t("Request pass"))

	if key_code in CHAT_KEYS:
		conflicts.append(I18nScript.t("Chat"))

	return conflicts


func bind_kbm_key_direct(action_name: String, key_code: int) -> Dictionary:
	if ss == null or action_name.is_empty() or key_code <= 0:
		return {"ok": false, "error": "invalid", "conflicts": []}

	if ss.has_method("is_forbidden_key") and ss.is_forbidden_key(key_code):
		if lbl_kbm_prompt != null:
			lbl_kbm_prompt.text = I18nScript.t("This is a system key and cannot be rebound!")
			lbl_kbm_prompt.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
		return {"ok": false, "error": "forbidden", "conflicts": []}

	var conflicts: Array[String] = detect_kbm_key_conflicts(ss, action_name, key_code)
	last_kbm_conflicts = conflicts.duplicate()

	if "kbm_flight_bindings" in ss:
		var updated: Dictionary = (ss.kbm_flight_bindings as Dictionary).duplicate() if ss.kbm_flight_bindings is Dictionary else {}
		updated[action_name] = key_code
		ss.kbm_flight_bindings = updated
	if ss.has_method("save_settings"):
		ss.save_settings()
	if ss.has_signal("kbm_settings_changed"):
		ss.kbm_settings_changed.emit()

	refresh_buttons_ui()
	if lbl_kbm_prompt != null:
		var key_str: String = _describe_key_code(key_code)
		if conflicts.size() > 0:
			lbl_kbm_prompt.text = I18nScript.t("Assigned (%s), but conflicts with: %s") % [key_str, ", ".join(conflicts)]
			lbl_kbm_prompt.add_theme_color_override("font_color", Color(1.0, 0.78, 0.25))
		else:
			lbl_kbm_prompt.text = I18nScript.t("Key %s assigned to \"%s\".") % [key_str, I18nScript.t(str(KBM_ACTION_LABELS.get(action_name, action_name)))]
			lbl_kbm_prompt.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55))

	return {"ok": true, "error": "", "conflicts": conflicts}


func _commit_binding(entry: Dictionary) -> void:
	if not ss:
		return
	if listening_slot >= PASS_SLOT_BASE and ss.has_method("set_pass_binding"):
		ss.set_pass_binding(listening_slot - PASS_SLOT_BASE, entry)
	elif listening_slot == ASK_PASS_SLOT:
		ss.set_ask_pass_binding(entry)
	else:
		ss.set_throw_binding(listening_slot, entry)
	_play_bind_sfx("play_ui_confirm")


func start_listening(slot: int, input_router: Node = null) -> void:
	listening_kbm_action = ""
	listening_slot = slot
	listen_start_time = Time.get_ticks_msec() / 1000.0
	listen_timer = 0.0
	listen_initial_axes.clear()
	var dev_id = input_router.device_id if input_router else 0
	for i in range(16):
		listen_initial_axes[i] = Input.get_joy_axis(dev_id, i)
	refresh_buttons_ui()


func start_listening_kbm(action_name: String) -> void:
	listening_slot = -1
	listening_kbm_action = action_name
	listen_start_time = Time.get_ticks_msec() / 1000.0
	listen_timer = 0.0
	refresh_buttons_ui()


func stop_listening() -> void:
	listening_slot = -1
	listening_kbm_action = ""
	refresh_buttons_ui()


func cancel_listening() -> void:
	listening_slot = -1
	listening_kbm_action = ""
	_play_bind_sfx("play_ui_back")
	refresh_buttons_ui()


var _last_stick_err_ms: int = 0


func _play_bind_sfx(method: String) -> void:
	var loop = Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root:
		var sfx = (loop as SceneTree).root.get_node_or_null("SfxService")
		if sfx and sfx.has_method(method):
			sfx.call(method)


func _describe_key_code(code: int) -> String:
	if code <= 0:
		return I18nScript.t("Unassigned")
	var key_str: String = OS.get_keycode_string(code)
	return key_str if not key_str.is_empty() else I18nScript.t("Key %d") % code


func refresh_buttons_ui() -> void:
	if not ss:
		return
	for i in range(3):
		if i < slot_labels.size():
			var lbl = slot_labels[i]
			if i == listening_slot:
				lbl.text = I18nScript.t("Press a button or switch… (Esc to cancel)")
				lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
			else:
				var entry = ss.throw_bindings[i] if i < ss.throw_bindings.size() else {}
				lbl.text = ss.describe_binding(entry)
				lbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.95))

	for i in range(3):
		if i < pass_slot_labels.size():
			var plbl = pass_slot_labels[i]
			if (PASS_SLOT_BASE + i) == listening_slot:
				plbl.text = I18nScript.t("Press a button or key… (Esc to cancel)")
				plbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
			else:
				var pentry: Dictionary = ss.pass_bindings[i] if ("pass_bindings" in ss and i < ss.pass_bindings.size()) else {}
				plbl.text = ss.describe_binding(pentry)
				plbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.95))

	if ask_pass_label != null:
		if listening_slot == ASK_PASS_SLOT:
			ask_pass_label.text = I18nScript.t("Press a button or key… (Esc to cancel)")
			ask_pass_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		else:
			var aentry: Dictionary = ss.ask_pass_binding if ("ask_pass_binding" in ss and ss.ask_pass_binding is Dictionary) else {}
			ask_pass_label.text = ss.describe_binding(aentry)
			ask_pass_label.add_theme_color_override("font_color", Color(0.85, 0.90, 0.95))

	var kbm_map: Dictionary = ss.kbm_flight_bindings if ("kbm_flight_bindings" in ss and ss.kbm_flight_bindings is Dictionary) else {}
	for action_v in kbm_action_labels.keys():
		var action_name: String = str(action_v)
		var klbl: Label = kbm_action_labels[action_v] as Label
		if klbl == null:
			continue
		if listening_kbm_action == action_name:
			klbl.text = I18nScript.t("Press a key… (Esc)")
			klbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		else:
			var code: int = int(kbm_map.get(action_name, 0))
			klbl.text = _describe_key_code(code)
			klbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.95))

	if lbl_prompt:
		if listening_slot != -1:
			var target_name: String = I18nScript.t("pass request")
			if listening_slot >= PASS_SLOT_BASE:
				target_name = I18nScript.t("pass slot %d") % (listening_slot - PASS_SLOT_BASE + 1)
			elif listening_slot != ASK_PASS_SLOT:
				target_name = I18nScript.t("throw slot %d") % (listening_slot + 1)
			lbl_prompt.text = I18nScript.t("Waiting for input for %s (Esc to cancel)...") % target_name
			lbl_prompt.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		else:
			lbl_prompt.text = I18nScript.t("Click \"Assign\" to bind a button, switch, or key.")
			lbl_prompt.add_theme_color_override("font_color", Color(0.5, 0.6, 0.7))

	if lbl_kbm_prompt != null and not listening_kbm_action.is_empty():
		lbl_kbm_prompt.text = I18nScript.t("Press a new key for \"%s\" (Esc to cancel)...") % I18nScript.t(str(KBM_ACTION_LABELS.get(listening_kbm_action, listening_kbm_action)))
		lbl_kbm_prompt.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
