extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	for name in ["Столб.obibp", "Красный столбик.obibp", "Белая балка.obibp", "Красная балка.obibp"]:
		var p = "res://templates/" + name
		var d = IO.bp_read(p)
		print("=== ", name, " ===")
		print("  d keys: ", d.keys())
		print("  type: ", d.get("type"))
		print("  scale: ", d.get("scale"))
		var objs = d.get("objects", [])
		print("  objs count: ", objs.size())
		for obj in objs:
			print("    obj type=", obj.get("type"), " scale=", obj.get("scale"), " has_paint=", obj.has("paint_png"), " pos=", obj.get("pos"))
	quit()
