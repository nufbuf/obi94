@tool
extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	IO.pending_mode = "edit"
	IO.pending_path = "custom_maps/phantom_repro.obimap"
	
	var editor_scene = load("res://scenes/map_editor.tscn")
	var editor = editor_scene.instantiate()
	root.add_child(editor)
	
	await process_frame
	await process_frame
	await process_frame
	
	print("--- Scene tree around pos (12, 12.6, 11.6) ---")
	for mi in editor.find_children("", "MeshInstance3D", true, false):
		if mi is MeshInstance3D and mi.is_inside_tree() and mi.is_visible_in_tree():
			var gp = mi.global_position
			if gp.distance_to(Vector3(12.0, 12.6, 11.6)) < 15.0:
				var m_aabb = mi.mesh.get_aabb() if mi.mesh else AABB()
				print("Nearby MI: ", mi.name, " parent=", mi.get_parent().name, "(", mi.get_parent().get_class(), ") gp=", gp, " scale=", mi.global_basis.get_scale(), " aabb=", m_aabb)
	
	print("--- All StaticBody3D near (12, 12.6, 11.6) ---")
	for sb in editor.find_children("", "StaticBody3D", true, false):
		if sb is StaticBody3D:
			var gp = sb.global_position
			if gp.distance_to(Vector3(12.0, 12.6, 11.6)) < 15.0:
				print("Nearby SB: ", sb.name, " gp=", gp)
				for ch in sb.get_children():
					if ch is CollisionShape3D:
						print("  CS: ", ch.shape)
					elif ch is MeshInstance3D:
						print("  MI: ", ch.name, " mesh_aabb=", ch.mesh.get_aabb() if ch.mesh else "null")

	print("--- Editor _ghost check ---")
	if editor.get("_ghost") != null:
		var g = editor._ghost
		print("Ghost exists! vis=", g.visible, " pos=", g.position, " sc=", g.scale)
		for ch in g.find_children("", "MeshInstance3D", true, false):
			print("  Ghost MI: ", ch.name, " aabb=", ch.mesh.get_aabb() if ch.mesh else "null")
	else:
		print("Ghost is null")
	
	quit(0)
