extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")

func _init():
	var d = IO.read_map("res://custom_maps/тест столбов.obimap")
	var o100 = d["objects"][100]
	var sc = IO.vec3(o100.get("scale"), Vector3.ONE)
	
	print("o100 scale: ", sc)
	var base_m = IO.make_baked_base_mesh(o100, sc)
	print("make_baked_base_mesh AABB: ", base_m.get_aabb())
	
	var unwrap_m = PixelPainter.create_unwrapped_complex_mesh("baked", sc, o100.get("paint_uv", []), o100)
	print("create_unwrapped_complex_mesh AABB: ", unwrap_m.get_aabb())
	
	var n100 = IO.build_object(o100, true, false, true, true)
	print("build_object child count: ", n100.get_child_count())
	for ch in n100.get_children():
		print("  child: ", ch.name, " class=", ch.get_class(), " pos=", ch.position, " scale=", ch.scale)
		if ch is MeshInstance3D and ch.mesh:
			print("    mesh AABB=", ch.mesh.get_aabb())
		elif ch is CollisionShape3D and ch.shape:
			print("    shape class=", ch.shape.get_class())
			if ch.shape is BoxShape3D:
				print("    box size=", ch.shape.size)

	quit()
