extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	for name in ["Новая карта.obimap", "Новая карта_1.obimap", "Новая карта_2.obimap", "Новая карта_3.obimap", "Новая карта_4.obimap", "Новая карта_5.obimap"]:
		var p = "res://custom_maps/" + name
		var d = IO.read_map(p)
		var objs = d.get("objects", [])
		print("=== ", name, " (count=", objs.size(), ") ===")
		for i in range(mini(objs.size(), 5)):
			var o = objs[i]
			print("  Obj ", i, ": type=", o.get("type"), " pos=", o.get("pos"), " scale=", o.get("scale"), " has_paint=", o.has("paint_png"), " name=", o.get("name", ""))
		if objs.size() > 5:
			for i in range(objs.size() - 3, objs.size()):
				var o = objs[i]
				print("  Obj ", i, ": type=", o.get("type"), " pos=", o.get("pos"), " scale=", o.get("scale"), " has_paint=", o.has("paint_png"), " name=", o.get("name", ""))
	quit()
