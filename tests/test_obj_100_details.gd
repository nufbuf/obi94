extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	var d = IO.read_map("res://custom_maps/тест столбов.obimap")
	var o = d["objects"][100]
	print("Obj 100 keys: ", o.keys())
	print("type: ", o.get("type"))
	print("scale: ", o.get("scale"))
	print("pos: ", o.get("pos"))
	print("parts count: ", o.get("parts", []).size())
	for p in o.get("parts", []):
		print("  part: type=", p.get("type"), " scale=", p.get("scale"), " pos=", p.get("pos"))
	quit()
