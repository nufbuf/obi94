extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	var d = IO.read_map("res://custom_maps/тест столбов.obimap")
	var objs = d.get("objects", [])
	print("тест столбов.obimap objects count: ", objs.size())
	for i in range(objs.size()):
		var o = objs[i]
		var sc = IO.vec3(o.get("scale"), Vector3.ONE)
		var has_paint = o.has("paint_png")
		if has_paint or sc.length() < 0.8:
			print("Obj ", i, ": type=", o.get("type"), " pos=", o.get("pos"), " scale=", sc, " has_paint=", has_paint, " name=", o.get("name", ""))
	quit()
