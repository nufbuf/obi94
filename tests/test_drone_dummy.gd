@tool
extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	IO.pending_mode = "edit"
	IO.pending_path = ""
	
	var editor_scene = load("res://scenes/map_editor.tscn")
	var editor = editor_scene.instantiate()
	root.add_child(editor)
	
	for f in range(3):
		await process_frame
		
	# Select type drone
	editor._select_type("drone")
	print("_sel_type is now: ", editor._sel_type)
	
	# Place dummy drone at (0, 5, 0)
	var o = {"type": "drone", "pos": [0.0, 5.0, 0.0], "scale": [1.0, 1.0, 1.0], "rot": [0.0, 0.0, 0.0], "color": [1.0, 1.0, 1.0, 1.0]}
	(editor._data["objects"] as Array).append(o)
	var drone_node = editor._spawn_node(o)
	print("Spawned drone node: ", drone_node, " class=", drone_node.get_class(), " colliders count:")
	for ch in drone_node.get_children():
		print("  child: ", ch.name, " class=", ch.get_class())
		if ch is CollisionShape3D:
			print("    shape: ", ch.shape)
	
	# Try raycast to (0, 5, 0)
	var ss = editor.get_world_3d().direct_space_state
	var q = PhysicsRayQueryParameters3D.create(Vector3(0, 10, 0), Vector3(0, 0, 0))
	var r = ss.intersect_ray(q)
	print("Raycast to drone: ", r)
	if not r.is_empty():
		var idx = editor._opt_idx_of_ray(r)
		print("editor._opt_idx_of_ray(r): ", idx)
		
		# Now test selecting and deleting it
		editor._set_tool(editor.TOOL.SELECT)
		editor._select_obj(idx)
		print("Selected count: ", editor._selected.size())
		editor._del_sel()
		print("After _del_sel: objects in _data=", (editor._data["objects"] as Array).size(), " _nodes size=", editor._nodes.size())
	
	quit(0)
