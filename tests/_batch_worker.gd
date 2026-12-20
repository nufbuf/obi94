extends SceneTree

const DEFAULT_PER_TEST_TIMEOUT_SEC: float = 2.0

var _per_test_timeout_sec: float = DEFAULT_PER_TEST_TIMEOUT_SEC
var _out_file_path: String = ""
var _out_lines: PackedStringArray = PackedStringArray()


func _init() -> void:
	call_deferred("_run_all")


func _emit_line(line: String) -> void:
	print(line)
	if not _out_file_path.is_empty():
		_out_lines.append(line)


func _flush_out_file() -> void:
	if _out_file_path.is_empty():
		return
	var f: FileAccess = FileAccess.open(_out_file_path, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_out_lines) + "\n")
		f.close()


func _parse_test_list() -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = 0
	while i < user_args.size():
		var arg: String = user_args[i]
		if arg == "--list" and i + 1 < user_args.size():
			var list_path: String = user_args[i + 1]
			var txt: String = FileAccess.get_file_as_string(list_path)
			for line in txt.split("\n"):
				var trimmed: String = line.strip_edges()
				if not trimmed.is_empty():
					result.append(trimmed)
			i += 2
			continue
		if arg == "--per-test-timeout" and i + 1 < user_args.size():
			_per_test_timeout_sec = maxf(0.5, float(user_args[i + 1]))
			i += 2
			continue
		if arg == "--out" and i + 1 < user_args.size():
			_out_file_path = user_args[i + 1]
			i += 2
			continue
		if arg.ends_with(".gd"):
			result.append(arg)
		i += 1
	return result


func _patch_test_source(src: String) -> String:
	var lines: PackedStringArray = src.split("\n")
	var out: PackedStringArray = PackedStringArray()
	var replaced_extends: bool = false
	var replaced_init: bool = false
	for line in lines:
		var stripped: String = line.strip_edges()
		if not replaced_extends and stripped.begins_with("extends SceneTree"):
			out.append(line.replace("extends SceneTree", "extends \"res://tests/_test_proxy.gd\""))
			replaced_extends = true
			continue
		if not replaced_init and stripped.begins_with("func _init("):
			out.append(line.replace("func _init(", "func _obi_test_run("))
			replaced_init = true
			continue
		if not replaced_init and stripped.begins_with("func _initialize("):
			out.append(line.replace("func _initialize(", "func _obi_test_run("))
			replaced_init = true
			continue
		out.append(line)
	return "\n".join(out)


func _run_all() -> void:
	var tests: PackedStringArray = _parse_test_list()
	if tests.is_empty():
		printerr("BATCH_WORKER: no tests provided")
		quit(1)
		return

	var base_root_children: Array[Node] = []
	for child in root.get_children():
		base_root_children.append(child)

	var any_failed: bool = false
	for test_path in tests:
		var ok: bool = await _run_single_test(test_path, base_root_children)
		if not ok:
			any_failed = true

	_flush_out_file()
	quit(1 if any_failed else 0)


func _run_single_test(test_path: String, base_root_children: Array[Node]) -> bool:
	_emit_line("@@OBI_TEST_START:%s" % test_path)
	var src: String = FileAccess.get_file_as_string(test_path)
	if src.is_empty():
		_emit_line("@@OBI_TEST_RESULT:%s:FAIL:empty_or_missing:0ms" % test_path)
		_flush_out_file()
		return false

	var patched: String = _patch_test_source(src)
	var scr: GDScript = GDScript.new()
	scr.source_code = patched
	var err: Error = scr.reload()
	if err != OK:
		_emit_line("@@OBI_TEST_RESULT:%s:FAIL:compile_error(%d):0ms" % [test_path, err])
		_flush_out_file()
		return false

	var inst: Variant = scr.new()
	if not (inst is Node):
		_emit_line("@@OBI_TEST_RESULT:%s:FAIL:not_a_node:0ms" % test_path)
		_flush_out_file()
		return false

	var test_node: Node = inst as Node
	test_node.set("_tree_ref", self)
	root.add_child(test_node)

	var t_test_start: int = Time.get_ticks_msec()
	if test_node.has_method("_obi_test_run"):
		test_node.call("_obi_test_run")

	var is_async: bool = (
		"await " in src
		or "func _process(" in src
		or "func _physics_process(" in src
		or "create_timer" in src
	)

	if not bool(test_node.get("_obi_finished")):
		if is_async:
			var t_start_msec: int = Time.get_ticks_msec()
			while not bool(test_node.get("_obi_finished")):
				var elapsed_sec: float = float(Time.get_ticks_msec() - t_start_msec) / 1000.0
				if elapsed_sec >= _per_test_timeout_sec:
					break
				await process_frame

	var finished: bool = bool(test_node.get("_obi_finished"))
	var exit_code: int = int(test_node.get("_obi_exit_code"))

	# Cleanup state for the next test in this worker
	paused = false
	var removed_any: bool = false
	for child in root.get_children():
		if child not in base_root_children:
			if child.get_parent() == root:
				root.remove_child(child)
			child.queue_free()
			removed_any = true
	if removed_any or is_async:
		await process_frame

	var dt_ms: int = Time.get_ticks_msec() - t_test_start
	if not finished:
		var reason: String = "TIMEOUT" if is_async else "NO_QUIT_OR_ASSERT"
		_emit_line("@@OBI_TEST_RESULT:%s:FAIL:%s:%dms" % [test_path, reason, dt_ms])
		_flush_out_file()
		return false
	if exit_code != 0:
		_emit_line("@@OBI_TEST_RESULT:%s:FAIL:exit_code=%d:%dms" % [test_path, exit_code, dt_ms])
		_flush_out_file()
		return false

	_emit_line("@@OBI_TEST_RESULT:%s:PASS:%dms" % [test_path, dt_ms])
	_flush_out_file()
	return true
