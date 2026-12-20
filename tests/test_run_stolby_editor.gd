extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	IO.pending_mode = "edit"
	IO.pending_path = "res://custom_maps/тест столбов.obimap"
	
	var editor_scn = load("res://scenes/map_editor.tscn")
	var editor = editor_scn.instantiate()
	root.add_child(editor)
	
	for frame in range(10):
		await process_frame
	
	print("--- MAP EDITOR LOADED тест столбов.obimap ---")
	var objs: Array = editor.get("_data")["objects"]
	var nodes: Array = editor.get("_nodes")
	var frozen: Dictionary = editor.get("_frozen")
	var frozen_res: Dictionary = editor.get("_frozen_res")
	
	print("Total objs: ", objs.size(), " nodes: ", nodes.size(), " frozen: ", frozen.size())
	print("Frozen_res keys: ", frozen_res.keys())
	if frozen_res.has("nodes"):
		print("Frozen nodes count: ", frozen_res["nodes"].size())
		for fn in frozen_res["nodes"]:
			print("  Frozen node: ", fn.name, " class=", fn.get_class(), " vis=", fn.visible)
			if fn is MultiMeshInstance3D:
				print("    MM count=", fn.multimesh.instance_count, " mesh=", fn.multimesh.mesh)
	
	# Look at obj 100
	print("\nChecking Obj 100:")
	var n100 = nodes[100]
	print("Node 100: ", n100, " frozen? ", frozen.has(100))
	if n100:
		print("  n100 pos=", n100.position, " scale=", n100.scale, " vis=", n100.visible)
		for ch in n100.get_children():
			print("    ch: ", ch.name, " class=", ch.get_class(), " pos=", ch.position, " scale=", ch.scale, " vis=", ch.visible if "visible" in ch else "")
			if ch is MeshInstance3D and ch.mesh:
				print("      mesh aabb=", ch.mesh.get_aabb(), " xf=", ch.transform)

	# Now check ALL children of editor that are MeshInstance3D or MultiMeshInstance3D or Node3D
	print("\nChecking ALL 3D children in editor root:")
	for ch in editor.get_children():
		if ch is Node3D and ch.name != "TestArena" and not ch.name.begins_with("@Camera"):
			print("Root 3D child: ", ch.name, " class=", ch.get_class(), " vis=", ch.visible, " pos=", ch.position, " scale=", ch.scale)
			for sub in ch.get_children():
				if sub is MeshInstance3D or sub is CollisionShape3D:
					print("   sub: ", sub.name, " class=", sub.get_class(), " vis=", sub.visible if "visible" in sub else "", " scale=", sub.scale if "scale" in sub else "")
					if sub is MeshInstance3D and sub.mesh:
						print("      mesh AABB=", sub.mesh.get_aabb())

	quit()
