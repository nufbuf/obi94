class_name LensPostFX
extends CanvasLayer

const LENS_SHADER := preload("res://shaders/lens_fisheye.gdshader")

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _enabled_override: bool = true
var _connected_ss: Node = null


func _init() -> void:
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_nodes()


func _ready() -> void:
	_ensure_nodes()
	var ss: Node = _get_settings()
	if ss and ss.has_signal("lens_settings_changed"):
		var cb := Callable(self, "_on_lens_settings_changed")
		if not ss.is_connected("lens_settings_changed", cb):
			ss.connect("lens_settings_changed", cb)
		_connected_ss = ss
	apply_from_settings(ss)


func _exit_tree() -> void:
	if _connected_ss and is_instance_valid(_connected_ss) and _connected_ss.has_signal("lens_settings_changed"):
		var cb := Callable(self, "_on_lens_settings_changed")
		if _connected_ss.is_connected("lens_settings_changed", cb):
			_connected_ss.disconnect("lens_settings_changed", cb)
	_connected_ss = null


func _ensure_nodes() -> void:
	if _rect != null and is_instance_valid(_rect):
		return
	_rect = ColorRect.new()
	_rect.name = "LensRect"
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.color = Color.WHITE
	_rect.visible = false
	add_child(_rect)
	_mat = ShaderMaterial.new()
	_mat.shader = LENS_SHADER
	visible = false


func _get_settings() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/SettingsService")
	return null


func _on_lens_settings_changed() -> void:
	apply_from_settings()


func set_active_override(active: bool) -> void:
	_enabled_override = active
	apply_from_settings()


func apply_from_settings(ss: Node = null) -> void:
	_ensure_nodes()
	var settings_node: Node = ss if ss != null else _get_settings()
	var mode: int = 0
	var strength: float = 0.0
	if settings_node != null:
		var raw_mode: Variant = settings_node.get("lens_mode")
		if raw_mode != null:
			mode = int(raw_mode)
		var raw_strength: Variant = settings_node.get("lens_strength")
		if raw_strength != null:
			strength = clampf(float(raw_strength), 0.0, 1.0)
	if not _enabled_override or mode <= 0 or strength <= 0.001:
		visible = false
		_rect.visible = false
		_rect.material = null
		return
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = LENS_SHADER
	_mat.set_shader_parameter("lens_mode", mode)
	_mat.set_shader_parameter("strength", strength)
	_rect.material = _mat
	_rect.visible = true
	visible = true


func is_effect_active() -> bool:
	return visible and _rect != null and is_instance_valid(_rect) and _rect.visible and _rect.material != null
