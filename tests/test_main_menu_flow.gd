extends SceneTree

const LoadingOverlayScript = preload("res://scripts/ui/loading_overlay.gd")
const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const DemoViewerScript = preload("res://scripts/demo/demo_viewer.gd")
const MainMenuScript = preload("res://scripts/ui/main_menu.gd")
const CustomMapPlayerScene = preload("res://scenes/custom_map_play.tscn")
const MapEditorScene = preload("res://scenes/map_editor.tscn")


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	LoadingOverlayScript.hide_loading()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _count_overlays() -> int:
	var cnt: int = 0
	for ch: Node in root.get_children():
		if ch.name == LoadingOverlayScript.OVERLAY_NAME:
			cnt += 1
	return cnt


func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(54))
	print("   STAGE 4 LOADING OVERLAY VERIFICATION")
	print("=".repeat(54))

	# 1. Singleton на root, layer 128, PROCESS_MODE_ALWAYS, без дубликатов
	var ov1: LoadingOverlayScript = await LoadingOverlayScript.show_and_present("Тест загрузки", "Инициализация...", 15.0)
	if not _check(ov1 != null and ov1.is_inside_tree(), "LoadingOverlay must attach to SceneTree.root"):
		return
	if not _check(ov1.get_parent() == root, "LoadingOverlay parent must be root"):
		return
	if not _check(ov1.layer == 128, "LoadingOverlay layer must be 128, got %d" % ov1.layer):
		return
	if not _check(ov1.process_mode == Node.PROCESS_MODE_ALWAYS, "LoadingOverlay process_mode must be PROCESS_MODE_ALWAYS"):
		return
	if not _check(LoadingOverlayScript.is_loading_visible(), "LoadingOverlay must be visible after show_and_present"):
		return
	if not _check(LoadingOverlayScript.get_current_title() == "ТЕСТ ЗАГРУЗКИ", "Title mismatch: %s" % LoadingOverlayScript.get_current_title()):
		return
	if not _check(LoadingOverlayScript.get_current_status() == "Инициализация...", "Status mismatch"):
		return
	if not _check(is_equal_approx(LoadingOverlayScript.get_current_progress(), 15.0), "Progress mismatch"):
		return

	var ov2: LoadingOverlayScript = await LoadingOverlayScript.show_and_present("Второй вызов", "Шаг 2", 30.0)
	if not _check(ov1 == ov2 and _count_overlays() == 1, "Repeated show_and_present must reuse single overlay"):
		return
	print("  ✅ Singleton, layer 128, process_mode & single-instance OK")

	# 2. Переживание change_scene_to_packed
	var dummy_a := Node3D.new()
	var ps_a := PackedScene.new()
	ps_a.pack(dummy_a)
	dummy_a.free()
	var err_scn: Error = change_scene_to_packed(ps_a)
	if not _check(err_scn == OK, "change_scene_to_packed failed"):
		return
	await process_frame
	if not _check(is_instance_valid(ov1) and ov1.is_inside_tree() and ov1.get_parent() == root, "LoadingOverlay must survive scene change"):
		return
	if not _check(LoadingOverlayScript.is_loading_visible(), "LoadingOverlay must stay visible across scene change"):
		return
	print("  ✅ Survives change_scene_to_packed OK")

	# 3. update_progress (0..100 и < 0) + hide_loading
	LoadingOverlayScript.update_progress(72.5, "Шаг 3")
	if not _check(is_equal_approx(LoadingOverlayScript.get_current_progress(), 72.5) and ov1._progress_bar.visible, "Numeric progress update failed"):
		return
	LoadingOverlayScript.update_progress(-1.0, "Неопределённый шаг")
	if not _check(not ov1._progress_bar.visible and LoadingOverlayScript.get_current_status() == "Неопределённый шаг", "Indeterminate progress (<0) must hide ProgressBar"):
		return
	LoadingOverlayScript.hide_loading()
	if not _check(not LoadingOverlayScript.is_loading_visible() and not ov1.is_processing(), "hide_loading must hide overlay and disable _process"):
		return
	print("  ✅ update_progress & hide_loading OK")

	# 4. run_threaded
	await LoadingOverlayScript.show_and_present("Поток", "Старт...", 5.0)
	var thread_res: Variant = await LoadingOverlayScript.run_threaded(func() -> Dictionary:
		var sum_val: int = 0
		for i: int in range(100):
			sum_val += i
		return {"ok": true, "sum": sum_val}
	, "Расчёт", 10.0, 60.0)
	if not _check(thread_res is Dictionary and bool((thread_res as Dictionary).get("ok", false)) and int((thread_res as Dictionary).get("sum", 0)) == 4950, "run_threaded failed"):
		return
	print("  ✅ run_threaded WorkerThreadPool OK")

	# 5. Защита от залипания по таймауту
	ov1._last_activity_msec = Time.get_ticks_msec() - int((LoadingOverlayScript.SAFETY_TIMEOUT_SEC + 2.0) * 1000.0)
	ov1._process(0.016)
	if not _check(not LoadingOverlayScript.is_loading_visible() and not ov1.is_processing(), "Safety timeout must auto-hide stuck overlay"):
		return
	print("  ✅ Safety timeout auto-hide OK")

	# 6a. Интеграция: custom_map_player в режиме BUILTIN
	var saved_mode: String = CustomMapIO.pending_mode
	var saved_path: String = CustomMapIO.pending_path
	var saved_name: String = CustomMapIO.pending_name
	var saved_json: String = CustomMapIO.pending_json
	var saved_sf: bool = CustomMapIO.pending_simple_flight

	CustomMapIO.pending_mode = "play"
	CustomMapIO.pending_path = CustomMapIO.BUILTIN
	CustomMapIO.pending_simple_flight = false
	var cmp_node: Node = CustomMapPlayerScene.instantiate()
	root.add_child(cmp_node)
	current_scene = cmp_node
	var t_cmp0: int = Time.get_ticks_msec()
	var cmp_ready: bool = false
	while Time.get_ticks_msec() - t_cmp0 < 15000:
		var ar: Variant = cmp_node.get("_arena")
		if ar != null and is_instance_valid(ar) and (ar as Node).has_meta("map_info_summary"):
			cmp_ready = true
			break
		await process_frame
	if not _check(cmp_ready, "custom_map_player BUILTIN did not finish loading"):
		return
	if not _check(not LoadingOverlayScript.is_loading_visible(), "LoadingOverlay must be hidden after custom_map_player BUILTIN"):
		return
	cmp_node.queue_free()
	await process_frame
	print("  ✅ custom_map_player BUILTIN integration OK")

	# 6b. Интеграция: demo_viewer с пустым путём не оставляет LoadingOverlay
	DemoViewerScript.pending_demo_path = ""
	var dv_node: Node3D = Node3D.new()
	dv_node.set_script(DemoViewerScript)
	await LoadingOverlayScript.show_and_present("Перед демкой", "...", 10.0)
	root.add_child(dv_node)
	current_scene = dv_node
	await process_frame
	if not _check(not LoadingOverlayScript.is_loading_visible(), "demo_viewer empty path must hide LoadingOverlay"):
		return
	if not _check(dv_node.is_processing_unhandled_input(), "demo_viewer _load_failed must enable unhandled input for Esc"):
		return
	dv_node.queue_free()
	await process_frame
	print("  ✅ demo_viewer empty-path recovery OK")

	# 6c. Интеграция: main_menu скрывает случайно оставленный LoadingOverlay и использует show_and_present
	await LoadingOverlayScript.show_and_present("Залипшая плашка", "...", 50.0)
	var mm_node: Control = MainMenuScript.new()
	root.add_child(mm_node)
	current_scene = mm_node
	await process_frame
	if not _check(not LoadingOverlayScript.is_loading_visible(), "main_menu._ready must clear stale LoadingOverlay"):
		return
	mm_node.queue_free()
	await process_frame
	var mm_src: String = FileAccess.get_file_as_string("res://scripts/ui/main_menu.gd")
	if not _check(mm_src.contains("LoadingOverlayScript.show_and_present"), "main_menu.gd must call LoadingOverlayScript.show_and_present"):
		return
	print("  ✅ main_menu stale-overlay guard & transition wiring OK")

	# 6d. Интеграция: map_editor при запуске новой карты
	CustomMapIO.pending_mode = "new"
	CustomMapIO.pending_path = ""
	CustomMapIO.pending_name = "Stage4TestNewMap"
	var ed_node: Node = MapEditorScene.instantiate()
	root.add_child(ed_node)
	current_scene = ed_node
	var t_ed0: int = Time.get_ticks_msec()
	var ed_ready: bool = false
	while Time.get_ticks_msec() - t_ed0 < 15000:
		var ed_nodes: Variant = ed_node.get("_nodes")
		if ed_node.is_processing() and ed_nodes is Array:
			ed_ready = true
			break
		await process_frame
	if not _check(ed_ready, "map_editor new map did not finish _ready()"):
		return
	if not _check(not LoadingOverlayScript.is_loading_visible(), "LoadingOverlay must be hidden after map_editor ready"):
		return
	var created_map_path: String = str(ed_node.get("_path"))
	ed_node.queue_free()
	await process_frame
	await process_frame
	if created_map_path != "" and FileAccess.file_exists(created_map_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(created_map_path))

	CustomMapIO.pending_mode = saved_mode
	CustomMapIO.pending_path = saved_path
	CustomMapIO.pending_name = saved_name
	CustomMapIO.pending_json = saved_json
	CustomMapIO.pending_simple_flight = saved_sf
	LoadingOverlayScript.hide_loading()
	print("  ✅ map_editor new-map integration OK")

	# 7. Пошаговая сборка build_all_async, opt_freeze_build_async и custom_map_player (custom defer_custom_build)
	var sample_objs: Array = []
	for bi: int in range(10):
		sample_objs.append({
			"type": "block",
			"pos": [float(bi) * 3.0, 2.0, 0.0],
			"rot": [0.0, 0.0, 0.0],
			"scale": [1.5, 1.0, 1.5],
			"color": [0.6, 0.7, 0.8, 1.0]
		})
	var host_async := Node3D.new()
	root.add_child(host_async)
	var cb_state: Dictionary = {"last_ratio": -1.0}
	var async_ok: bool = await CustomMapIO.build_all_async(host_async, sample_objs, self, false, false, func(ratio: float, _txt: String) -> void:
		cb_state["last_ratio"] = ratio
	)
	if not _check(async_ok and host_async.get_child_count() > 0 and is_equal_approx(float(cb_state["last_ratio"]), 1.0), "build_all_async must build children and report final ratio 1.0"):
		host_async.queue_free()
		return
	host_async.queue_free()
	await process_frame

	var freeze_objs: Array = []
	for fi: int in range(CustomMapIO.OPT_FREEZE_MIN + 5):
		freeze_objs.append({
			"type": "block",
			"pos": [float(fi % 10) * 2.5, 1.5, float(int(fi / 10)) * 2.5],
			"rot": [0.0, 0.0, 0.0],
			"scale": [1.0, 1.0, 1.0],
			"color": [0.5, 0.5, 0.6, 1.0]
		})
	var host_fz := Node3D.new()
	root.add_child(host_fz)
	var fz_res: Dictionary = await CustomMapIO.opt_freeze_build_async(host_fz, freeze_objs, self)
	if not _check(not fz_res.is_empty() and fz_res.has("map") and fz_res.has("nodes") and (fz_res["nodes"] as Array).size() > 0, "opt_freeze_build_async must return populated map and nodes"):
		host_fz.queue_free()
		return
	host_fz.queue_free()
	await process_frame
	print("  ✅ build_all_async & opt_freeze_build_async OK")

	CustomMapIO.pending_mode = "net"
	CustomMapIO.pending_path = ""
	CustomMapIO.pending_name = "Stage4CustomAsync"
	CustomMapIO.pending_json = JSON.stringify({
		"name": "Stage4CustomAsync",
		"creator": "Test",
		"objects": [
			{"type": "block", "pos": [0.0, 2.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 1.0, 2.0], "color": [0.6, 0.6, 0.7, 1.0]},
			{"type": "block", "pos": [4.0, 2.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 1.0, 2.0], "color": [0.6, 0.6, 0.7, 1.0]}
		]
	})
	CustomMapIO.pending_simple_flight = false
	var cmp_custom: Node = CustomMapPlayerScene.instantiate()
	root.add_child(cmp_custom)
	current_scene = cmp_custom
	var t_cc0: int = Time.get_ticks_msec()
	var cc_ready: bool = false
	while Time.get_ticks_msec() - t_cc0 < 15000:
		var ar_c: Variant = cmp_custom.get("_arena")
		if ar_c != null and is_instance_valid(ar_c) and (ar_c as Node).has_meta("map_info_summary") and (ar_c as Node).get_node_or_null("PlayerDrone") != null:
			cc_ready = true
			break
		await process_frame
	if not _check(cc_ready, "custom_map_player custom async path did not finish setup and spawn PlayerDrone"):
		return
	if not _check(not LoadingOverlayScript.is_loading_visible(), "LoadingOverlay must be hidden after custom_map_player custom async path"):
		return
	cmp_custom.queue_free()
	await process_frame

	CustomMapIO.pending_mode = saved_mode
	CustomMapIO.pending_path = saved_path
	CustomMapIO.pending_name = saved_name
	CustomMapIO.pending_json = saved_json
	CustomMapIO.pending_simple_flight = saved_sf
	LoadingOverlayScript.hide_loading()
	print("  ✅ custom_map_player custom async defer_custom_build integration OK")

	# 8. Проверка load_resource_threaded
	var loaded_arena: Resource = await LoadingOverlayScript.load_resource_threaded("res://maps/test_arena/map.tscn", "Загрузка арены", 10.0, 40.0)
	if not _check(loaded_arena is PackedScene, "load_resource_threaded must return PackedScene for test_arena"):
		return
	print("  ✅ load_resource_threaded OK")

	print("\n🎉 ALL STAGE 4 LOADING OVERLAY CHECKS PASSED!")
	quit(0)
