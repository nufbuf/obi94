@tool
extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	IO.pending_mode = "edit"
	IO.pending_path = "custom_maps/phantom_repro.obimap"
	
	var editor_scene = load("res://scenes/map_editor.tscn")
	var editor = editor_scene.instantiate()
	root.add_child(editor)
	
	for f in range(5):
		await process_frame
	
	print("--- Non-Arena, Non-UI MeshInstances ---")
	for mi in editor.find_children("", "MeshInstance3D", true, false):
		if not (mi is MeshInstance3D):
			continue
		var path_str = mi.get_path()
		if "/TestArena/" in str(path_str) or "/CanvasLayer" in str(path_str):
			continue
		var aabb = mi.mesh.get_aabb() if mi.mesh else AABB()
		print("MI: path=", path_str, " gpos=", mi.global_position, " gscale=", mi.global_basis.get_scale(), " vis=", mi.is_visible_in_tree(), " aabb=", aabb)
		
	print("--- Children directly under MapEditor ---")
	for ch in editor.get_children():
		if ch.name not in ["TestArena", "Camera3D"]:
			print("  Child: ", ch.name, " class=", ch.get_class(), " vis=", ch.visible if "visible" in ch else "N/A")
			if ch is Node3D:
				print("    pos=", ch.position, " sc=", ch.scale)
	quit(0)
