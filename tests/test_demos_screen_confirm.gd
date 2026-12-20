extends SceneTree

func _init() -> void:
	print("--- Running Test for Demos Screen Delete Confirmation ---")
	var ds_script = load("res://scripts/ui/demos_screen.gd")
	assert(ds_script != null, "demos_screen.gd must load")
	var ds = ds_script.new()
	assert(ds != null, "DemosScreen must instantiate")
	root.add_child(ds)
	ds._ready()

	# Create a dummy demo file
	var test_path: String = "user://test_demo_to_delete.obidemo"
	var f := FileAccess.open(test_path, FileAccess.WRITE)
	assert(f != null, "Creating dummy demo file must succeed")
	f.store_string("dummy demo content")
	f.close()

	ds._demos_data = [{
		"file_path": test_path,
		"map_name": "Тестовая карта",
		"datetime": "2026-11-09 12:00"
	}]
	ds._selected_idx = 0

	# 1. Trigger delete button pressed
	ds._on_delete_pressed()

	# Verify confirmation dialog is prepared and file is NOT yet deleted
	assert(ds._pending_delete_path == test_path, "Pending delete path must match test_path")
	assert(ds._confirm_dialog != null, "ConfirmationDialog must exist")
	assert(ds._confirm_dialog.dialog_text.contains("Тестовая карта"), "Dialog text must mention map name")
	assert(FileAccess.file_exists(test_path), "File must NOT be deleted before confirmation")

	# 2. Trigger confirmation
	ds._confirm_dialog.confirmed.emit()

	# Verify file is now deleted
	assert(not FileAccess.file_exists(test_path), "File must be deleted after confirmation")
	assert(ds._pending_delete_path == "", "Pending delete path must be cleared")

	print("✓ Demos Screen Delete Confirmation test PASSED successfully!")
	ds.queue_free()
	quit(0)
