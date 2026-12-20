@tool
extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	for map_path in ["custom_maps/76.obimap", "custom_maps/phantom_test.obimap", "custom_maps/Новая карта_9.obimap"]:
		var d = IO.read_map(map_path)
		var objs = d.get("objects", [])
		print("=== Map: ", map_path, " objs count: ", objs.size(), " ===")
		for i in range(objs.size()):
			var o = objs[i]
			print("  Obj ", i, ": type=", o.get("type"), " pos=", o.get("pos"), " scale=", o.get("scale"), " has_paint=", o.has("paint_png"), " paint_sz=", o.get("paint_size"), " parts=", (o.get("parts", []) as Array).size() if o.has("parts") else "no_parts")
			for k in o.keys():
				if k not in ["type", "pos", "scale", "color", "rot", "paint_png"]:
					print("    ", k, " = ", o[k])
	quit(0)
