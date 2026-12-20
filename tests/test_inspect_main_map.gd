@tool
extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	var d = IO.read_map("custom_maps/Основная карта.obimap")
	var objs = d.get("objects", [])
	for i in range(objs.size()):
		print("obj[", i, "]: ", objs[i])
	quit(0)
