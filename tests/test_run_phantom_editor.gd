extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	IO.pending_mode = "edit"
	IO.pending_path = "res://custom_maps/phantom_test.obimap"
	
	var editor_scn = load("res://scenes/map_editor.tscn")
	var editor = editor_scn.instantiate()
	root.add_child(editor)
	
	await process_frame
	await process_frame
	
	print("--- MAP EDITOR LOADED phantom_test.obimap ---")
	print("Editor _nodes size: ", editor.get("_nodes").size())
	for i in range(editor.get("_nodes").size()):
		var n = editor.get("_nodes")[i]
		print("Node ", i, ": ", n, " pos=", n.position if n else "", " scale=", n.scale if n else "")
		if n:
			for ch in n.get_children():
				print("   child: ", ch.name, " (", ch.get_class(), ") scale=", ch.scale if "scale" in ch else "")
				if ch is MeshInstance3D and ch.mesh:
					print("      mesh: ", ch.mesh.get_class(), " aabb=", ch.mesh.get_aabb())

	print("\n--- GHOST in editor ---")
	var ghost = editor.get("_ghost")
	print("_ghost: ", ghost, " visible=", ghost.visible if ghost else "", " pos=", ghost.position if ghost else "", " scale=", ghost.scale if ghost else "")
	if ghost:
		for ch in ghost.get_children():
			print("   ghost child: ", ch.name, " (", ch.get_class(), ") scale=", ch.scale if "scale" in ch else "")
			if ch is MeshInstance3D and ch.mesh:
				print("      mesh: ", ch.mesh.get_class(), " aabb=", ch.mesh.get_aabb())

	print("\n--- All direct 3D children of editor ---")
	for ch in editor.get_children():
		if ch is Node3D and ch.name != "TestArena" and not ch.name.begins_with("@Camera"):
			print("Child3D: ", ch.name, " (", ch.get_class(), ") vis=", ch.visible, " pos=", ch.position, " scale=", ch.scale)
			for sub in ch.get_children():
				print("   sub: ", sub.name, " (", sub.get_class(), ") vis=", sub.visible if "visible" in sub else "", " scale=", sub.scale if "scale" in sub else "")

	quit()
