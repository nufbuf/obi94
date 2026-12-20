extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	var d = IO.read_map("res://custom_maps/phantom_test.obimap")
	var o0 = d["objects"][0]
	var n = IO.build_object(o0, true, false, true, true)
	print("Obj 0 node children:")
	for ch in n.get_children():
		print("  child: ", ch.name, " (", ch.get_class(), ") pos=", ch.position, " scale=", ch.scale)
		if ch is MeshInstance3D and ch.mesh:
			print("    mesh AABB=", ch.mesh.get_aabb())
		elif ch is CollisionShape3D and ch.shape:
			print("    shape: ", ch.shape.get_class())
			if ch.shape is ConvexPolygonShape3D:
				var pts = (ch.shape as ConvexPolygonShape3D).points
				var min_p = pts[0]
				var max_p = pts[0]
				for p in pts:
					min_p = min_p.min(p)
					max_p = max_p.max(p)
				print("    convex bounds: ", min_p, " to ", max_p, " size=", max_p - min_p)
	quit()
