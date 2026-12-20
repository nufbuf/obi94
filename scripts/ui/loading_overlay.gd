class_name LoadingOverlay
extends CanvasLayer
## Приоритетный оверлей загрузки на SceneTree.root (layer 128), переживает смену сцен.

const UITokens = preload("res://ui/ui_constants.gd")
const ChamferSB = preload("res://ui/theme/chamfer_style_box.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")
const UI_THEME_PATH: String = "res://ui/theme/ui_theme.tres"
const OVERLAY_NAME: StringName = &"ObiLoadingOverlay"
const OVERLAY_LAYER: int = 128
const SAFETY_TIMEOUT_SEC: float = 90.0

static var _instance: CanvasLayer = null

var _lbl_title: Label = null
var _lbl_status: Label = null
var _progress_bar: ProgressBar = null
var _wave_bars: Array[Panel] = []
var _wave_bar_dists: Array[int] = []
var _outer_ring: Panel = null
var _inner_ring: Panel = null
var _center_dot: Panel = null
var _scan_track: Panel = null
var _scan_beam: Panel = null

var _anim_t: float = 0.0
var _last_activity_msec: int = 0

static func _get_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func ensure_instance() -> CanvasLayer:
	if _instance != null and is_instance_valid(_instance) and (_instance.is_inside_tree() or _instance.has_meta(&"obi_loading_pending_add")):
		return _instance
	var tree: SceneTree = _get_tree()
	if tree == null or tree.root == null:
		return null
	var existing: Node = tree.root.get_node_or_null(NodePath(OVERLAY_NAME))
	if existing != null and existing is CanvasLayer and existing.has_meta(&"obi_loading_overlay"):
		_instance = existing as CanvasLayer
		return _instance
	var inst: CanvasLayer = new()
	inst.name = OVERLAY_NAME
	inst.layer = OVERLAY_LAYER
	inst.process_mode = Node.PROCESS_MODE_ALWAYS
	inst.visible = false
	inst.set_process(false)
	inst.set_meta(&"obi_loading_overlay", true)
	inst.call("_build_ui")
	_instance = inst
	if tree.root.is_node_ready():
		tree.root.add_child(inst)
	else:
		inst.set_meta(&"obi_loading_pending_add", true)
		tree.root.add_child.call_deferred(inst)
	return inst

func _enter_tree() -> void:
	if has_meta(&"obi_loading_pending_add"):
		remove_meta(&"obi_loading_pending_add")

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.color = Color(UITokens.BG_MAIN.r, UITokens.BG_MAIN.g, UITokens.BG_MAIN.b, 0.94)
	if ResourceLoader.exists(UI_THEME_PATH):
		var ui_theme: Theme = load(UI_THEME_PATH) as Theme
		if ui_theme != null:
			bg.theme = ui_theme
	add_child(bg)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(cc)

	var pnl := PanelContainer.new()
	pnl.custom_minimum_size = Vector2(540.0, 0.0)
	var sb: ChamferSB = ChamferSB.new()
	sb.fill_color = UITokens.BG_PANEL
	sb.border_color = UITokens.ACCENT_PRIMARY
	sb.border_width = 2.0
	sb.cut_size = 14.0
	sb.corner_brackets = true
	sb.bracket_ratio = 0.25
	sb.shadow_enabled = true
	sb.shadow_color = UITokens.SHADOW_COLOR
	sb.content_margin_left = UITokens.SPACE_32
	sb.content_margin_right = UITokens.SPACE_32
	sb.content_margin_top = UITokens.SPACE_24
	sb.content_margin_bottom = UITokens.SPACE_24
	pnl.add_theme_stylebox_override("panel", sb)
	cc.add_child(pnl)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UITokens.SPACE_16)
	pnl.add_child(vb)

	_lbl_title = Label.new()
	_lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_title.theme_type_variation = &"LabelSection"
	_lbl_title.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	_lbl_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_lbl_title)

	var anim_row := HBoxContainer.new()
	anim_row.alignment = BoxContainer.ALIGNMENT_CENTER
	anim_row.add_theme_constant_override("separation", 18)
	anim_row.custom_minimum_size = Vector2(440.0, 64.0)
	vb.add_child(anim_row)

	var make_wave_group := func(dists: Array[int]) -> void:
		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 6)
		anim_row.add_child(hb)
		for dist_val: int in dists:
			var bar := Panel.new()
			var bh: float = 28.0
			bar.custom_minimum_size = Vector2(6.0, bh)
			bar.size = Vector2(6.0, bh)
			bar.pivot_offset = Vector2(3.0, bh * 0.5)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var b_sb := StyleBoxFlat.new()
			b_sb.bg_color = UITokens.ACCENT_PRIMARY
			b_sb.set_corner_radius_all(3)
			bar.add_theme_stylebox_override("panel", b_sb)
			bar.scale = Vector2(1.0, 0.35)
			bar.modulate = Color(1.0, 1.0, 1.0, 0.25)
			hb.add_child(bar)
			_wave_bars.append(bar)
			_wave_bar_dists.append(dist_val)

	var left_dists: Array[int] = [4, 3, 2, 1, 0]
	make_wave_group.call(left_dists)

	var core_box := Control.new()
	core_box.custom_minimum_size = Vector2(56.0, 56.0)
	core_box.size = Vector2(56.0, 56.0)
	core_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	anim_row.add_child(core_box)

	_outer_ring = Panel.new()
	_outer_ring.size = Vector2(44.0, 44.0)
	_outer_ring.position = Vector2(6.0, 6.0)
	_outer_ring.pivot_offset = Vector2(22.0, 22.0)
	var out_sb := StyleBoxFlat.new()
	out_sb.bg_color = Color(UITokens.ACCENT_PRIMARY.r, UITokens.ACCENT_PRIMARY.g, UITokens.ACCENT_PRIMARY.b, 0.08)
	out_sb.border_color = UITokens.ACCENT_PRIMARY
	out_sb.set_border_width_all(2)
	out_sb.set_corner_radius_all(8)
	_outer_ring.add_theme_stylebox_override("panel", out_sb)
	core_box.add_child(_outer_ring)

	_inner_ring = Panel.new()
	_inner_ring.size = Vector2(26.0, 26.0)
	_inner_ring.position = Vector2(15.0, 15.0)
	_inner_ring.pivot_offset = Vector2(13.0, 13.0)
	_inner_ring.rotation = PI * 0.25
	var in_sb := StyleBoxFlat.new()
	in_sb.bg_color = Color(UITokens.ACCENT_PRIMARY_HOVER.r, UITokens.ACCENT_PRIMARY_HOVER.g, UITokens.ACCENT_PRIMARY_HOVER.b, 0.22)
	in_sb.border_color = UITokens.ACCENT_SECONDARY
	in_sb.set_border_width_all(2)
	in_sb.set_corner_radius_all(4)
	_inner_ring.add_theme_stylebox_override("panel", in_sb)
	core_box.add_child(_inner_ring)

	_center_dot = Panel.new()
	_center_dot.size = Vector2(10.0, 10.0)
	_center_dot.position = Vector2(23.0, 23.0)
	_center_dot.pivot_offset = Vector2(5.0, 5.0)
	var dot_sb := StyleBoxFlat.new()
	dot_sb.bg_color = UITokens.ACCENT_PRIMARY
	dot_sb.set_corner_radius_all(5)
	_center_dot.add_theme_stylebox_override("panel", dot_sb)
	core_box.add_child(_center_dot)

	var right_dists: Array[int] = [0, 1, 2, 3, 4]
	make_wave_group.call(right_dists)

	_scan_track = Panel.new()
	_scan_track.custom_minimum_size = Vector2(460.0, 3.0)
	_scan_track.clip_contents = true
	var tr_sb := StyleBoxFlat.new()
	tr_sb.bg_color = Color(UITokens.BORDER_DEFAULT.r, UITokens.BORDER_DEFAULT.g, UITokens.BORDER_DEFAULT.b, 0.35)
	tr_sb.set_corner_radius_all(2)
	_scan_track.add_theme_stylebox_override("panel", tr_sb)
	vb.add_child(_scan_track)

	_scan_beam = Panel.new()
	_scan_beam.size = Vector2(110.0, 3.0)
	_scan_beam.position = Vector2(-110.0, 0.0)
	var bm_sb := StyleBoxFlat.new()
	bm_sb.bg_color = UITokens.ACCENT_PRIMARY
	bm_sb.set_corner_radius_all(2)
	_scan_beam.add_theme_stylebox_override("panel", bm_sb)
	_scan_track.add_child(_scan_beam)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(460.0, 26.0)
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = true
	_progress_bar.theme_type_variation = &"ProgressBarDefault"
	vb.add_child(_progress_bar)

	_lbl_status = Label.new()
	_lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_status.theme_type_variation = &"LabelCaption"
	_lbl_status.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_lbl_status)

func _process(delta: float) -> void:
	if not visible:
		set_process(false)
		return
	var now_msec: int = Time.get_ticks_msec()
	if now_msec - _last_activity_msec > int(SAFETY_TIMEOUT_SEC * 1000.0):
		var tree: SceneTree = _get_tree()
		if tree != null and tree.root != null:
			var gl: Node = tree.root.get_node_or_null("GameLog")
			if gl != null and gl.has_method("warn"):
				gl.warn(&"UI", "loading_overlay_safety_timeout", {
					"title": _lbl_title.text if _lbl_title != null else "",
					"status": _lbl_status.text if _lbl_status != null else ""
				})
		hide_loading()
		return

	var real_dt: float = clampf(delta / maxf(Engine.time_scale, 0.001), 0.0, 0.1)
	_anim_t += real_dt

	for i: int in range(_wave_bars.size()):
		var bar: Panel = _wave_bars[i]
		var dist: int = _wave_bar_dists[i]
		var wave_k: float = 0.5 + 0.5 * sin(_anim_t * 4.5 - float(dist) * 0.65)
		bar.scale = Vector2(1.0, lerpf(0.30, 1.15, wave_k))
		bar.modulate = Color(1.0, 1.0, 1.0, lerpf(0.24, 1.0, wave_k))

	if _outer_ring != null:
		_outer_ring.rotation = fmod(_anim_t * (TAU / 2.2), TAU)
		var pulse_k: float = 0.5 + 0.5 * sin(_anim_t * (PI / 0.55))
		var out_sc: float = lerpf(0.95, 1.08, pulse_k)
		_outer_ring.scale = Vector2(out_sc, out_sc)
	if _inner_ring != null:
		_inner_ring.rotation = PI * 0.25 - fmod(_anim_t * (TAU / 1.5), TAU)
	if _center_dot != null:
		var dot_pulse_k: float = 0.5 + 0.5 * sin(_anim_t * (PI / 0.55))
		var dot_sc: float = lerpf(0.80, 1.35, dot_pulse_k)
		_center_dot.scale = Vector2(dot_sc, dot_sc)
	if _scan_beam != null and _scan_track != null:
		var track_w: float = maxf(_scan_track.size.x, 460.0)
		var beam_k: float = 0.5 - 0.5 * cos(_anim_t * (PI / 0.95))
		_scan_beam.position.x = lerpf(-110.0, track_w, beam_k)

static func show_loading(title: String, status: String = "", pct: float = 0.0) -> CanvasLayer:
	var inst: CanvasLayer = ensure_instance()
	if inst == null:
		return null
	var lbl_t: Label = inst.get("_lbl_title") as Label
	if lbl_t != null:
		lbl_t.text = title.to_upper()
	var lbl_s: Label = inst.get("_lbl_status") as Label
	if lbl_s != null:
		lbl_s.text = status
	var pb: ProgressBar = inst.get("_progress_bar") as ProgressBar
	if pb != null:
		if pct < 0.0:
			pb.visible = false
		else:
			pb.visible = true
			pb.value = clampf(pct, 0.0, 100.0)
	inst.visible = true
	inst.set_process(true)
	inst.set("_last_activity_msec", Time.get_ticks_msec())
	return inst

static func present_frame() -> void:
	var tree: SceneTree = _get_tree()
	if tree == null:
		return
	if _instance != null and is_instance_valid(_instance) and not _instance.is_inside_tree():
		await tree.process_frame
	if DisplayServer.get_name() == "headless":
		return
	await tree.process_frame
	if _instance != null and is_instance_valid(_instance) and _instance.is_inside_tree():
		await RenderingServer.frame_post_draw

static func show_and_present(title: String, status: String = "", pct: float = 0.0) -> CanvasLayer:
	var inst: CanvasLayer = show_loading(title, status, pct)
	await present_frame()
	return inst

static func update_progress(pct: float, status: String = "", title: String = "") -> void:
	if _instance == null or not is_instance_valid(_instance):
		return
	_instance.set("_last_activity_msec", Time.get_ticks_msec())
	var lbl_t: Label = _instance.get("_lbl_title") as Label
	if title != "" and lbl_t != null:
		lbl_t.text = title.to_upper()
	var lbl_s: Label = _instance.get("_lbl_status") as Label
	if status != "" and lbl_s != null:
		lbl_s.text = status
	var pb: ProgressBar = _instance.get("_progress_bar") as ProgressBar
	if pb != null:
		if pct < 0.0:
			pb.visible = false
		else:
			pb.visible = true
			pb.value = clampf(pct, 0.0, 100.0)

static func update_and_present(pct: float, status: String = "", title: String = "") -> void:
	update_progress(pct, status, title)
	await present_frame()

static func hide_loading() -> void:
	if _instance != null and is_instance_valid(_instance):
		_instance.visible = false
		_instance.set_process(false)

static func is_loading_visible() -> bool:
	return _instance != null and is_instance_valid(_instance) and _instance.visible

static func get_current_title() -> String:
	if _instance == null or not is_instance_valid(_instance):
		return ""
	var lbl_t: Label = _instance.get("_lbl_title") as Label
	return lbl_t.text if lbl_t != null else ""

static func get_current_status() -> String:
	if _instance == null or not is_instance_valid(_instance):
		return ""
	var lbl_s: Label = _instance.get("_lbl_status") as Label
	return lbl_s.text if lbl_s != null else ""

static func get_current_progress() -> float:
	if _instance == null or not is_instance_valid(_instance):
		return 0.0
	var pb: ProgressBar = _instance.get("_progress_bar") as ProgressBar
	return pb.value if pb != null else 0.0

static func run_threaded(job: Callable, status_prefix: String = "Loading", start_pct: float = 10.0, max_pct: float = 55.0) -> Variant:
	var res: Dictionary = {"v": null}
	var tid: int = WorkerThreadPool.add_task(func() -> void: res["v"] = job.call())
	var t0: int = Time.get_ticks_msec()
	var tree: SceneTree = _get_tree()
	while not WorkerThreadPool.is_task_completed(tid):
		var dt: int = Time.get_ticks_msec() - t0
		var pct: float = minf(max_pct, start_pct + float(dt) * 0.02)
		update_progress(pct, I18nScript.t(status_prefix) + ".".repeat(1 + int(float(dt) / 400.0) % 4))
		if tree != null:
			await tree.process_frame
		else:
			OS.delay_msec(5)
	WorkerThreadPool.wait_for_task_completion(tid)
	return res["v"]

static func load_resource_threaded(path: String, status_prefix: String = "Loading resources", start_pct: float = -1.0, max_pct: float = -1.0) -> Resource:
	if path.is_empty():
		return null
	if DisplayServer.get_name() == "headless" or ResourceLoader.has_cached(path):
		return load(path)
	var req_err: Error = ResourceLoader.load_threaded_request(path)
	if req_err != OK:
		return load(path)
	var tree: SceneTree = _get_tree()
	var prog: Array = [0.0]
	var t0: int = Time.get_ticks_msec()
	while true:
		var st: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path, prog)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			return ResourceLoader.load_threaded_get(path)
		if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			return load(path)
		var dt: int = Time.get_ticks_msec() - t0
		if start_pct >= 0.0 and max_pct >= start_pct:
			var frac: float = clampf(float(prog[0]) if not prog.is_empty() else 0.0, 0.0, 1.0)
			var pct: float = lerpf(start_pct, max_pct, frac)
			update_progress(pct, status_prefix + ".".repeat(1 + int(float(dt) / 400.0) % 4))
		elif status_prefix != "":
			update_progress(get_current_progress(), status_prefix + ".".repeat(1 + int(float(dt) / 400.0) % 4))
		if tree != null:
			await tree.process_frame
		else:
			OS.delay_msec(5)
	return load(path)
