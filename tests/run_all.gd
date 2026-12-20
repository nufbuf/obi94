extends SceneTree

# ==============================================================================
# Master Test Runner for obi94
# Runs all unit tests in parallel batches via _batch_worker.gd (<= 30s).
# Exits with 0 if all tests pass, != 0 if any test fails.
# ==============================================================================

const TESTS_DIR: String = "res://tests/"
const WORKER_SCRIPT: String = "res://tests/_batch_worker.gd"
const TMP_DIR: String = "user://_obi_run_all/"
const NUM_WORKERS: int = 10
const PER_TEST_TIMEOUT_SEC: float = 1.5
const TOTAL_TIMEOUT_SEC: float = 28.0


func _is_diag_test(file_name: String) -> bool:
	if file_name.begins_with("test_inspect_") or file_name.begins_with("test_reproduce_") or file_name.begins_with("test_run_"):
		return true
	var txt: String = FileAccess.get_file_as_string(TESTS_DIR + file_name)
	if "[ОТЛОЖЕНО]" in txt:
		return true
	var has_check: bool = ("assert" in txt) or ("printerr" in txt) or ("quit(1)" in txt) or ("FAIL" in txt)
	return not has_check


func _init() -> void:
	var t_start: int = Time.get_ticks_msec()
	print("==================================================")
	print("        OBI94 FAST PARALLEL TEST RUNNER           ")
	print("==================================================")

	var dir: DirAccess = DirAccess.open(TESTS_DIR)
	if dir == null:
		printerr("❌ Could not open tests directory: ", TESTS_DIR)
		quit(1)
		return

	var test_files: Array[String] = []
	var skipped_diag: int = 0
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.begins_with("test_") and file_name.ends_with(".gd"):
			if _is_diag_test(file_name):
				skipped_diag += 1
			else:
				test_files.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()

	test_files.sort()
	print("Found %d tests (skipped %d diag), running in %d parallel batches..." % [test_files.size(), skipped_diag, NUM_WORKERS])

	if test_files.is_empty():
		print("ALL TESTS PASSED SUCCESSFULLY!")
		quit(0)
		return

	var tmp_abs: String = ProjectSettings.globalize_path(TMP_DIR)
	DirAccess.make_dir_recursive_absolute(tmp_abs)

	var workers: int = mini(NUM_WORKERS, test_files.size())
	var chunks: Array[PackedStringArray] = []
	for w in range(workers):
		chunks.append(PackedStringArray())
	for i in range(test_files.size()):
		chunks[i % workers].append(TESTS_DIR + test_files[i])

	var exe_path: String = OS.get_executable_path()
	var pids: Array[int] = []
	var out_files: Array[String] = []

	for w in range(workers):
		var list_path: String = TMP_DIR + "list_%d.txt" % w
		var out_path: String = TMP_DIR + "out_%d.txt" % w
		var f: FileAccess = FileAccess.open(list_path, FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(chunks[w]) + "\n")
			f.close()
		if FileAccess.file_exists(out_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(out_path))

		var args: PackedStringArray = [
			"--headless",
			"--path", ".",
			"-s", WORKER_SCRIPT,
			"--",
			"--list", list_path,
			"--per-test-timeout", "%.2f" % PER_TEST_TIMEOUT_SEC,
			"--out", out_path,
		]
		var pid: int = OS.create_process(exe_path, args)
		pids.append(pid)
		out_files.append(out_path)

	var elapsed: float = 0.0
	while elapsed < TOTAL_TIMEOUT_SEC:
		var any_alive: bool = false
		for pid in pids:
			if pid > 0 and OS.is_process_running(pid):
				any_alive = true
				break
		if not any_alive:
			break
		OS.delay_msec(100)
		elapsed += 0.1

	for pid in pids:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)

	var passed_map: Dictionary = {}
	var failed_map: Dictionary = {}
	for w in range(workers):
		var txt: String = FileAccess.get_file_as_string(out_files[w])
		for line in txt.split("\n"):
			if line.begins_with("@@OBI_TEST_RESULT:"):
				var rest: String = line.substr(len("@@OBI_TEST_RESULT:"))
				if ":PASS:" in rest:
					var t_path: String = rest.split(":PASS:", true, 1)[0]
					passed_map[t_path] = true
				elif ":FAIL:" in rest:
					var parts: PackedStringArray = rest.split(":FAIL:", true, 1)
					failed_map[parts[0]] = parts[1]

	var total_passed: int = 0
	var total_failed: int = 0
	var failed_names: Array[String] = []
	for t_file in test_files:
		var full_path: String = TESTS_DIR + t_file
		if passed_map.has(full_path):
			total_passed += 1
		else:
			total_failed += 1
			var reason: String = str(failed_map.get(full_path, "TIMEOUT_OR_NO_RESULT"))
			failed_names.append("%s (%s)" % [t_file, reason])

	# Cleanup temp files
	for w in range(workers):
		for p in [TMP_DIR + "list_%d.txt" % w, TMP_DIR + "out_%d.txt" % w]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	var dt_sec: float = float(Time.get_ticks_msec() - t_start) / 1000.0
	print("\n==================================================")
	print("TEST RUN SUMMARY (%.2fs):" % dt_sec)
	print("  TOTAL:  %d" % (total_passed + total_failed))
	print("  PASSED: %d" % total_passed)
	print("  FAILED: %d" % total_failed)

	if total_failed > 0:
		print("\nFailed tests:")
		for fn in failed_names:
			print("  - %s" % fn)
		print("==================================================")
		quit(1)
	else:
		print("ALL TESTS PASSED SUCCESSFULLY!")
		print("==================================================")
		quit(0)
