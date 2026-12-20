extends SceneTree

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")

var _nodes_to_free: Array[Node] = []


func _cleanup() -> void:
	for n in _nodes_to_free:
		if is_instance_valid(n):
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


func _point_to_ray_dist(pt: Vector3, ray_origin: Vector3, ray_dir: Vector3) -> float:
	var v: Vector3 = pt - ray_origin
	var proj: float = v.dot(ray_dir)
	var closest: Vector3 = ray_origin + ray_dir * proj
	return pt.distance_to(closest)


func _init() -> void:
	print("--- Running test_display_scale_stage1.gd ---")
	await process_frame

	# 1. Настройки [display] в project.godot
	if not _check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 1920, "viewport_width must be 1920"):
		return
	if not _check(int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 1080, "viewport_height must be 1080"):
		return
	if not _check(str(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items", "stretch/mode must be canvas_items"):
		return
	if not _check(str(ProjectSettings.get_setting("display/window/stretch/aspect")) == "expand", "stretch/aspect must be expand"):
		return

	# 2. Закрепление content_scale и 3D-масштаба в SettingsService._apply_viewport_render_settings()
	var ss: Node = root.get_node_or_null("SettingsService")
	var created_local_ss: bool = false
	if ss == null:
		ss = SettingsServiceScript.new()
		ss.save_path = "user://test_display_scale_stage1_unused.cfg"
		root.add_child(ss)
		_nodes_to_free.append(ss)
		created_local_ss = true

	var orig_render_scale: float = float(ss.get("render_scale"))
	ss.call("_apply_viewport_render_settings")

	if not _check(root.content_scale_size == Vector2i(1920, 1080), "root.content_scale_size must be 1920x1080"):
		return
	if not _check(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS, "root.content_scale_mode must be CONTENT_SCALE_MODE_CANVAS_ITEMS"):
		return
	if not _check(root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND, "root.content_scale_aspect must be CONTENT_SCALE_ASPECT_EXPAND"):
		return
	if not _check(is_equal_approx(root.content_scale_factor, 1.0), "root.content_scale_factor must be 1.0"):
		return

	# 3. Проверка переключения render_scale (FSR <-> BILINEAR) и восстановления сбитого content_scale
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_factor = 2.0

	ss.set("render_scale", 0.75)
	ss.call("_apply_viewport_render_settings")
	if not _check(is_equal_approx(root.scaling_3d_scale, 0.75), "scaling_3d_scale must be 0.75"):
		return
	if not _check(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR, "scaling_3d_mode must be FSR at 0.75"):
		return
	if not _check(root.content_scale_size == Vector2i(1920, 1080), "content_scale_size must recover to 1920x1080"):
		return
	if not _check(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS, "content_scale_mode must recover to CANVAS_ITEMS"):
		return
	if not _check(root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND, "content_scale_aspect must recover to EXPAND"):
		return
	if not _check(is_equal_approx(root.content_scale_factor, 1.0), "content_scale_factor must recover to 1.0"):
		return

	ss.set("render_scale", 1.0)
	ss.call("_apply_viewport_render_settings")
	if not _check(is_equal_approx(root.scaling_3d_scale, 1.0), "scaling_3d_scale must be 1.0"):
		return
	if not _check(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR, "scaling_3d_mode must be BILINEAR at 1.0"):
		return

	# Восстанавливаем исходный render_scale без записи в settings.cfg
	ss.set("render_scale", orig_render_scale)
	ss.call("_apply_viewport_render_settings")
	if created_local_ss:
		_cleanup()

	# 4. Round-trip 3D-проекции Camera3D в логическом вьюпорте
	var scene_root := Node3D.new()
	root.add_child(scene_root)
	_nodes_to_free.append(scene_root)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 2.0, 10.0)
	scene_root.add_child(cam)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	cam.current = true
	await process_frame

	var test_points: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(3.5, 1.2, -4.0),
		Vector3(-4.2, -0.8, 2.5),
	]
	for wp in test_points:
		var sp: Vector2 = cam.unproject_position(wp)
		var ro: Vector3 = cam.project_ray_origin(sp)
		var rd: Vector3 = cam.project_ray_normal(sp)
		var dist: float = _point_to_ray_dist(wp, ro, rd)
		if not _check(dist < 0.01, "Camera3D unproject/project_ray round-trip error too high: %.4f" % dist):
			return

	# 5. Регрессия editor_giz.gd: warp_mouse только через Viewport, без Input.warp_mouse(
	var giz_txt: String = FileAccess.get_file_as_string("res://scripts/maps/editor/editor_giz.gd")
	if not _check(not giz_txt.is_empty(), "Must read editor_giz.gd"):
		return
	if not _check(not giz_txt.contains("Input.warp_mouse("), "editor_giz.gd must not call Input.warp_mouse("):
		return
	if not _check(giz_txt.contains("warp_mouse("), "editor_giz.gd must call get_viewport().warp_mouse("):
		return

	_cleanup()
	print("✅ test_display_scale_stage1.gd PASSED")
	quit(0)
