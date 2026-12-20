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
	
	var cam: Camera3D = editor.get_node_or_null("Camera3D")
	if cam:
		cam.global_position = Vector3(12.0, 13.0, 15.0)
		cam.look_at(Vector3(12.0, 12.6, 11.6))
	
	for f in range(5):
		await process_frame
		
	var img = root.get_texture().get_image()
	img.save_png("tests/phantom_screenshot.png")
	print("Saved tests/phantom_screenshot.png, size: ", img.get_size())
	
	# Check raycast from camera to object
	var from = cam.global_position
	var to = Vector3(12.0, 12.6, 11.6)
	var ss = editor.get_world_3d().direct_space_state
	var q = PhysicsRayQueryParameters3D.create(from, to + (to - from) * 2.0)
	var r = ss.intersect_ray(q)
	print("Raycast towards object hit: ", r)
	
	quit(0)
