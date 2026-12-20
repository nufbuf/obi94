extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	# Step 1: Create a test map with 1 object: a block at (0, 2, 0)
	var map_path = "res://custom_maps/phantom_repro.obimap"
	var data = IO.new_map("Phantom Repro", "Test")
	data["arena_size"] = [120.0, 64.0, 180.0]
	IO.write_map(map_path, data, true, true)
	
	# Load editor
	IO.pending_mode = "edit"
	IO.pending_path = map_path
	var editor_scn = load("res://scenes/map_editor.tscn")
	var editor = editor_scn.instantiate()
	root.add_child(editor)
	
	await process_frame
	await process_frame
	
	# Place an object: block (default scale 1,1,1)
	print("Placing block...")
	editor.call("_set_tool", 0) # TOOL.BUILD
	editor.set("_sel_type", "block")
	editor.set("_sel_scale", Vector3(1.0, 1.0, 1.0))
	editor.set("_sel_color", Color.WHITE)
	editor.call("_place")
	
	await process_frame
	
	var objs: Array = editor.get("_data")["objects"]
	print("Objects after place: ", objs.size())
	var o0 = objs[0]
	print("Placed obj scale: ", o0.get("scale"))
	
	# Select object
	var n0 = editor.get("_nodes")[0]
	editor.get("_selected").clear()
	editor.get("_selected").append(n0)
	
	# Switch to scale tool and compress it to 0.2
	print("Compressing object to 0.2...")
	editor.call("_set_tool", 4) # TOOL.SCALE
	editor.call("_xf_start", Vector3(1, 1, 1))
	editor.call("_xf_apply", Vector3(0.2, 0.2, 0.2), Vector3.ZERO)
	editor.call("_xf_commit")
	
	await process_frame
	print("Objects after compress: scale=", o0.get("scale"))
	
	# Now paint on it
	print("Painting on object...")
	editor.call("_set_tool", 2) # TOOL.BRUSH
	# Simulate painting: pixel painter creates paint_png on o0
	var dummy_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	dummy_img.fill(Color.RED)
	var b64 := Marshalls.raw_to_base64(dummy_img.save_png_to_buffer())
	o0["paint_png"] = b64
	o0["paint_box"] = true
	o0["paint_unwrapped"] = true
	o0["paint_size"] = [0.2, 0.2, 0.2]
	
	# Save map
	print("Saving map...")
	editor.call("_save_sync_compile")
	
	# Free editor
	editor.queue_free()
	await process_frame
	await process_frame
	
	# Now reload map in editor!
	print("\n--- RELOADING MAP IN EDITOR ---")
	IO.pending_mode = "edit"
	IO.pending_path = map_path
	var editor2 = editor_scn.instantiate()
	root.add_child(editor2)
	
	await process_frame
	await process_frame
	
	print("Loaded editor children:")
	for ch in editor2.get_children():
		if ch is Node3D and ch.name != "TestArena" and not ch.name.begins_with("@Camera"):
			print("Child: ", ch.name, " class=", ch.get_class(), " vis=", ch.visible, " pos=", ch.position, " scale=", ch.scale)
			for sub in ch.get_children():
				print("   sub: ", sub.name, " class=", sub.get_class(), " vis=", sub.visible if "visible" in sub else "", " scale=", sub.scale if "scale" in sub else "")
				if sub is MeshInstance3D and sub.mesh:
					print("      mesh: ", sub.mesh.get_class(), " AABB=", sub.mesh.get_aabb())
				elif sub is CollisionShape3D and sub.shape:
					print("      shape: ", sub.shape.get_class(), " size=", sub.shape.size if "size" in sub.shape else "")
	
	# Check _ghost
	var ghost = editor2.get("_ghost")
	print("\n_ghost: ", ghost, " vis=", ghost.visible if ghost else "", " scale=", ghost.scale if ghost else "")
	if ghost:
		for ch in ghost.get_children():
			print("  ghost child: ", ch.name, " class=", ch.get_class(), " scale=", ch.scale if "scale" in ch else "")
			if ch is MeshInstance3D and ch.mesh:
				print("    mesh: ", ch.mesh.get_class(), " AABB=", ch.mesh.get_aabb())

	quit()
