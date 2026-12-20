extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	IO.pending_mode = "edit"
	IO.pending_path = "res://custom_maps/phantom_test.obimap"
	
	var editor_scn = load("res://scenes/map_editor.tscn")
	var editor = editor_scn.instantiate()
	root.add_child(editor)
	
	for f in range(30):
		await process_frame
	
	print("--- MAP EDITOR IN phantom_test.obimap ---")
	print("Objects in data: ", editor.get("_data")["objects"])
	print("Active tool: ", editor.get("_tool"))
	print("Active ui_mode: ", editor.get("_ui_mode"))
	print("Selected objects: ", editor.get("_selected"))
	
	# Check _ghost
	var ghost = editor.get("_ghost")
	print("_ghost: ", ghost)
	if ghost:
		print("  _ghost vis=", ghost.visible, " pos=", ghost.position, " scale=", ghost.scale)
		for ch in ghost.get_children():
			print("    ghost ch: ", ch.name, " vis=", ch.visible if "visible" in ch else "", " scale=", ch.scale if "scale" in ch else "")
			if ch is MeshInstance3D and ch.mesh:
				print("      mesh aabb=", ch.mesh.get_aabb())

	# Check ALL nodes in editor tree that are MeshInstance3D
	print("\nALL MeshInstance3Ds in editor:")
	var all_mis = editor.find_children("", "MeshInstance3D", true, false)
	for mi in all_mis:
		var parent = mi.get_parent()
		var gp = mi.global_position
		var gs = mi.global_transform.basis.get_scale()
		print("MI: ", mi.name, " inside: ", parent.name, " (", parent.get_class(), ") gpos=", gp, " gscale=", gs, " vis=", mi.is_visible_in_tree(), " mesh_aabb=", mi.mesh.get_aabb() if mi.mesh else "none")

	# Check ALL CollisionShape3Ds in editor
	print("\nALL CollisionShape3Ds in editor:")
	var all_cs = editor.find_children("", "CollisionShape3D", true, false)
	for cs in all_cs:
		var parent = cs.get_parent()
		print("CS: ", cs.name, " inside: ", parent.name, " gpos=", cs.global_position, " gscale=", cs.global_transform.basis.get_scale(), " shape=", cs.shape.get_class(), " size=", cs.shape.size if "size" in cs.shape else "")

	quit()
