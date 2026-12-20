extends SceneTree

# ==============================================================================
# Unit/Integration Test: GameLog (запись, flush, blackbox, ротация,
# дедупликация и компактный экспорт для ИИ).
# ==============================================================================

func _init() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	await process_frame
	print("==================================================")
	print("               TESTING GAME_LOG                   ")
	print("==================================================")

	var failed_checks: int = 0
	var gl: Node = root.get_node_or_null("GameLog")
	if gl == null:
		printerr("❌ Autoload GameLog not found at /root/GameLog")
		quit(1)
		return

	# 1. Инициализация сессии и запись + фоновый flush
	print("\n--- 1. Session dir, logging & background flush ---")
	gl.set_category_enabled(gl.CAT_MAP, true)
	gl.set_category_enabled(gl.CAT_SYS, true)
	gl.info(gl.CAT_MAP, "test_map_loaded", {"name": "test_arena", "objects": 42})
	gl.warn(gl.CAT_MAP, "test_map_warn", {"code": 7})
	gl.error(gl.CAT_SYS, "test_sys_error", {"detail": "boom"})
	gl.flush()

	var session_dir: String = gl.get_session_global_dir_path()
	if not DirAccess.dir_exists_absolute(session_dir):
		printerr("❌ Session directory does not exist: ", session_dir)
		failed_checks += 1
	else:
		print("✓ Session directory exists: ", session_dir)

	var all_lines: PackedStringArray = gl._read_session_all_lines()
	var joined: String = "\n".join(all_lines)
	if not joined.contains("test_map_loaded") or not joined.contains("test_sys_error"):
		printerr("❌ Flushed log lines missing expected events")
		failed_checks += 1
	else:
		print("✓ Log events flushed to disk (%d lines)" % all_lines.size())

	# 2. Фильтрация категорий
	print("\n--- 2. Category filtering ---")
	var prev_audio_on: bool = gl.is_category_enabled(gl.CAT_AUDIO_UI)
	gl.set_category_enabled(gl.CAT_AUDIO_UI, false)
	if gl.is_active(gl.CAT_AUDIO_UI, gl.Level.INFO):
		printerr("❌ Disabled category should not be active for INFO")
		failed_checks += 1
	else:
		print("✓ Disabled category skips INFO before string formatting")
	gl.set_category_enabled(gl.CAT_AUDIO_UI, prev_audio_on)

	# 3. Blackbox буфер и сброс
	print("\n--- 3. Blackbox ring buffer & dump ---")
	for i in range(15):
		gl.blackbox(gl.CAT_FLIGHT, "bb_tick", "thr=%.2f" % (float(i) * 0.05))
	var snap: Array[Dictionary] = gl.get_blackbox_snapshot(5)
	if snap.size() != 5:
		printerr("❌ Expected 5 blackbox items, got %d" % snap.size())
		failed_checks += 1
	else:
		print("✓ Blackbox snapshot respects max_items (5)")

	gl.dump_blackbox("test_unit_dump", true)
	gl.flush()
	var bb_path: String = session_dir.path_join("blackbox.log")
	if not FileAccess.file_exists(bb_path):
		printerr("❌ blackbox.log was not created on dump_blackbox()")
		failed_checks += 1
	else:
		print("✓ blackbox.log created on dump_blackbox()")

	# 4. Дедупликация и окно событий
	print("\n--- 4. Deduplication & timeline window ---")
	var sample_entries: Array[Dictionary] = []
	for _i in range(4):
		sample_entries.append(gl._parse_log_line("[00:00:01.000] [INF] [MAP] same_event | x=1"))
	sample_entries.append(gl._parse_log_line("[00:00:02.000] [ERR] [SYS] fatal_err | code=500"))
	var deduped: Array[Dictionary] = gl._deduplicate_log_entries(sample_entries)
	if deduped.size() != 2 or int(deduped[0].get("count", 0)) != 4 or not str(deduped[0].get("display", "")).contains("×4"):
		printerr("❌ Deduplication failed: ", deduped)
		failed_checks += 1
	else:
		print("✓ Consecutive identical entries deduplicated (×4)")

	var many_entries: Array[Dictionary] = []
	for idx in range(300):
		var lvl_str := "ERR" if idx == 150 else "INF"
		many_entries.append({
			"raw": "[00:00:%02d.000] [%s] [SYS] ev_%d" % [idx % 60, lvl_str, idx],
			"norm": "[%s] [SYS] ev_%d" % [lvl_str, idx],
			"lvl": lvl_str,
			"cat": "SYS",
			"count": 1,
			"display": "[00:00:%02d.000] [%s] [SYS] ev_%d" % [idx % 60, lvl_str, idx],
		})
	var win: PackedStringArray = gl._select_timeline_window(many_entries, 80)
	var win_joined: String = "\n".join(win)
	if not win_joined.contains("ev_150") or not win_joined.contains("ev_0") or not win_joined.contains("пропущено для компактности"):
		printerr("❌ Timeline window did not preserve head/error-context/omission marker")
		failed_checks += 1
	else:
		print("✓ Timeline window preserves head, error context, tail and omission marker")

	# 5. Экспорт для ИИ
	print("\n--- 5. AI export ---")
	var cats: Array[StringName] = [gl.CAT_MAP, gl.CAT_SYS]
	var report_path: String = gl.export_for_ai(cats, 120)
	if report_path.is_empty() or not FileAccess.file_exists(report_path):
		printerr("❌ export_for_ai failed to create report: ", report_path)
		failed_checks += 1
	else:
		var rf := FileAccess.open(report_path, FileAccess.READ)
		var rtxt := rf.get_as_text() if rf else ""
		if rf:
			rf.close()
		if not rtxt.contains("ОШИБКИ И ПРЕДУПРЕЖДЕНИЯ") or not rtxt.contains("ХРОНОЛОГИЯ СОБЫТИЙ") or not rtxt.contains("BLACKBOX"):
			printerr("❌ AI report missing required sections")
			failed_checks += 1
		else:
			print("✓ AI report exported with all sections: ", report_path)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(report_path))

	# 6. Ротация (проверка, что не падает и не удаляет текущую сессию)
	print("\n--- 6. Session rotation safety ---")
	gl._rotate_old_sessions()
	if not DirAccess.dir_exists_absolute(session_dir):
		printerr("❌ Current session dir was deleted by rotation!")
		failed_checks += 1
	else:
		print("✓ Rotation preserves current active session")

	gl.shutdown()

	print("\n==================================================")
	if failed_checks > 0:
		printerr("❌ GAME_LOG TEST FAILED WITH %d ERRORS" % failed_checks)
		quit(1)
	else:
		print("✅ ALL GAME_LOG TESTS PASSED!")
		quit(0)
