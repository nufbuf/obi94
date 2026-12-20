extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")

func _init():
	# Test 1: Load Obj 100 from тест столбов
	var d := IO.read_map("res://custom_maps/тест столбов.obimap")
	var o100 = d["objects"][100]
	var n100 = IO.build_object(o100, true, false, true, true)
	print("--- Obj 100 (baked) ---")
	print("n100: class=", n100.get_class(), " pos=", n100.position, " scale=", n100.scale)
	for ch in n100.get_children():
		print("  child: ", ch.name, " (", ch.get_class(), ") visible=", ch.visible if "visible" in ch else "N/A")
		if ch is MeshInstance3D and ch.mesh:
			print("    mesh AABB=", ch.mesh.get_aabb(), " xf=", ch.transform)
		elif ch is CollisionShape3D and ch.shape:
			print("    shape: ", ch.shape.get_class())
			if ch.shape is BoxShape3D:
				print("      box size: ", ch.shape.size)

	# Test 2: Standard box object created at scale 1, compressed to 0.2, painted
	var obox = {
		"type": "block",
		"pos": [0, 2, 0],
		"scale": [0.2, 0.2, 0.2],
		"color": [1, 1, 1, 1],
		"paint_png": o100["paint_png"],
		"paint_size": [0.4, 0.4, 0.4],
		"paint_box": true,
		"paint_unwrapped": true
	}
	var nbox = IO.build_object(obox, true, false, true, true)
	print("\n--- Standard Block compressed & painted ---")
	print("nbox: class=", nbox.get_class(), " pos=", nbox.position, " scale=", nbox.scale)
	for ch in nbox.get_children():
		print("  child: ", ch.name, " (", ch.get_class(), ") visible=", ch.visible if "visible" in ch else "N/A")
		if ch is MeshInstance3D and ch.mesh:
			print("    mesh AABB=", ch.mesh.get_aabb(), " xf=", ch.transform)
		elif ch is CollisionShape3D and ch.shape:
			print("    shape: ", ch.shape.get_class())
			if ch.shape is BoxShape3D:
				print("      box size: ", ch.shape.size)

	quit()
