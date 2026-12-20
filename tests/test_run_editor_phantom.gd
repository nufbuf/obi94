@tool
extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	IO.pending_mode = "edit"
	IO.pending_path = "custom_maps/phantom_test.obimap"
	
	var editor_scene = load("res://scenes/map_editor.tscn")
	var editor = editor_scene.instantiate()
	root.add_child(editor)
	
	await process_frame
	await process_frame
	await process_frame
	
	for mi in editor.find_children("", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree() and mi.name == "@MeshInstance3D@1411":
			var cur: Node = mi
			var path_str = ""
			while cur != null:
				path_str = cur.name + " (" + cur.get_class() + ") / " + path_str
				cur = cur.get_parent()
			print("Hierarchy: ", path_str)
	quit(0)
