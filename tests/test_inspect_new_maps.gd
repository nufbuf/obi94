@tool
extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	for name in ["Новая карта_6", "Новая карта_7", "Новая карта_8"]:
		var p = "custom_maps/" + name + ".obimap"
		var d = IO.read_map(p)
		print("--- Map: ", name, " ---")
		var objs = d.get("objects", [])
		print("count=", objs.size())
		for i in range(objs.size()):
			var o = objs[i]
			print("  [", i, "]: type=", o.get("type"), " pos=", o.get("pos"), " scale=", o.get("scale"), " has_paint=", o.has("paint_png"), " paint_sz=", o.get("paint_size"))
	quit(0)
