extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	IO.pending_mode = "edit"
	IO.pending_path = "res://custom_maps/тест столбов.obimap"
	
	var editor_scn = load("res://scenes/map_editor.tscn")
	var editor = editor_scn.instantiate()
	root.add_child(editor)
	
	# Wait a frame or two for _load_spawn_all and _ready
	await process_frame
	await process_frame
	await process_frame
	
	print("Editor loaded! Checking children of editor:")
	print("Editor child count: ", editor.get_child_count())
	print("Nodes array size: ", editor.get("_nodes").size())
	print("Frozen map size: ", editor.get("_frozen").size())
	
	var nodes: Array = editor.get("_nodes")
	for i in range(maxi(0, nodes.size() - 15), nodes.size()):
		var n = nodes[i]
		if n == null:
			print("Node %d: NULL (frozen)" % i)
		else:
			var mi = n.get_child(0) if n.get_child_count() > 0 else null
			var aabb_sz = mi.mesh.get_aabb().size if mi != null and mi.mesh != null else Vector3.ZERO
			print("Node %d: name=%s pos=%s scale=%s aabb_sz=%s" % [i, n.name, n.position, n.scale, aabb_sz])
			
	# Check all other children directly attached to editor
	print("\nDirect children of editor that are NOT in _nodes:")
	var node_set := {}
	for n in nodes:
		if n != null:
			node_set[n] = true
	for ch in editor.get_children():
		if not node_set.has(ch):
			var mi_desc = ""
			if ch is MeshInstance3D:
				mi_desc = " MeshInstance3D aabb=" + str(ch.mesh.get_aabb() if ch.mesh else "")
			elif ch is MultiMeshInstance3D:
				mi_desc = " MultiMeshInstance3D count=" + str(ch.multimesh.instance_count if ch.multimesh else 0)
			print("Child: %s (%s) visible=%s pos=%s%s" % [ch.name, ch.get_class(), ch.visible if "visible" in ch else "N/A", ch.position if "position" in ch else "N/A", mi_desc])
			if ch.name == "MultiMeshInstance3D" or ch is MultiMeshInstance3D:
				# inspect multimesh instances
				var mm: MultiMesh = ch.multimesh
				if mm:
					print("  MM instance_count=%d mesh=%s" % [mm.instance_count, mm.mesh])
					for inst_idx in range(mini(5, mm.instance_count)):
						print("    inst %d: xf=%s" % [inst_idx, mm.get_instance_transform(inst_idx)])
	
	quit()
