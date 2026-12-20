extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	var d = IO.read_map("res://custom_maps/тест столбов.obimap")
	var objs = d.get("objects", [])
	print("First 20 objects of тест столбов.obimap:")
	for i in range(mini(objs.size(), 20)):
		var o = objs[i]
		print("  Obj ", i, ": type=", o.get("type"), " pos=", o.get("pos"), " scale=", o.get("scale"), " has_paint=", o.has("paint_png"), " name=", o.get("name", ""))
	quit()
