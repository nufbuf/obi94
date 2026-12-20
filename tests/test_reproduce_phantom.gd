extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	IO.pending_mode = "edit"
	IO.pending_path = ""
	
	var editor_scn = load("res://scenes/map_editor.tscn")
	var editor = editor_scn.instantiate()
	root.add_child(editor)
	
	await process_frame
	await process_frame
	
	print("Checking ALL children of editor on fresh start:")
	for ch in editor.get_children():
		print("Child: ", ch.name, " (", ch.get_class(), ") pos=", ch.position if "position" in ch else "", " scale=", ch.scale if "scale" in ch else "", " vis=", ch.visible if "visible" in ch else "")
		for sub in ch.get_children():
			print("   sub: ", sub.name, " (", sub.get_class(), ") pos=", sub.position if "position" in sub else "", " scale=", sub.scale if "scale" in sub else "")
	quit()
