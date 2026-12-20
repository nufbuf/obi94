@tool
extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	var da = DirAccess.open("custom_maps")
	if da:
		da.list_dir_begin()
		var fname = da.get_next()
		while fname != "":
			if fname.ends_with(".obimap"):
				var p = "custom_maps/" + fname
				var d = IO.read_map(p)
				var objs = d.get("objects", [])
				print("Map: ", fname, " count=", objs.size())
				for i in range(mini(objs.size(), 3)):
					var o = objs[i]
					print("  obj[", i, "]: type=", o.get("type"), " scale=", o.get("scale"), " has_paint=", o.has("paint_png"))
			fname = da.get_next()
	quit(0)
