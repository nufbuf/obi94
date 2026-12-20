@tool
extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	var d = IO.read_map("custom_maps/phantom_repro.obimap")
	print("phantom_repro.obimap keys: ", d.keys())
	var objs = d.get("objects", [])
	print("Objects count: ", objs.size())
	for i in range(objs.size()):
		var o = objs[i]
		print("Obj ", i, ": type=", o.get("type"), " pos=", o.get("pos"), " scale=", o.get("scale"), " has_paint=", o.has("paint_png"), " paint_sz=", o.get("paint_size"), " parts=", (o.get("parts", []) as Array).size() if o.has("parts") else "no_parts")
		if o.has("paint_png"):
			print("  paint_png length: ", str(o.get("paint_png")).length())
		for k in o.keys():
			if k not in ["type", "pos", "scale", "color", "rot", "paint_png"]:
				print("  extra key: ", k, " = ", o[k])
	quit(0)
