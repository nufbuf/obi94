extends SceneTree

func _init() -> void:
	print("\n============================================================")
	print("   TEST: NO INVALID TWEEN DELAY CALLS IN REPO (TZ v12 §5)")
	print("============================================================\n")
	
	var dir_queue: Array[String] = ["res://"]
	var invalid_files: Array[String] = []
	var scanned_files: int = 0
	
	while not dir_queue.is_empty():
		var current_path = dir_queue.pop_front()
		var dir = DirAccess.open(current_path)
		if not dir:
			continue
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			if file_name.begins_with("."):
				file_name = dir.get_next()
				continue
			var full_path = current_path.path_join(file_name)
			if dir.current_is_dir():
				if file_name != ".godot" and file_name != "codebase_contexts" and file_name != "build":
					dir_queue.append(full_path)
			else:
				if file_name.ends_with(".gd") and file_name != "test_no_invalid_tween_calls.gd":
					scanned_files += 1
					var fa = FileAccess.open(full_path, FileAccess.READ)
					if fa:
						var text = fa.get_as_text()
						if "tween_delay" in text:
							invalid_files.append(full_path)
			file_name = dir.get_next()
		dir.list_dir_end()
		
	if invalid_files.is_empty():
		print("✓ PASS: Scanned %d scripts, zero occurrences of 'tween_delay' found!" % scanned_files)
		quit(0)
	else:
		printerr("❌ FAIL: Found 'tween_delay' in %d files: %s" % [invalid_files.size(), str(invalid_files)])
		quit(1)
