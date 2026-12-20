extends SceneTree

const IO = preload("res://scripts/maps/custom_map_io.gd")

func _init():
	var m = IO.make_mesh("pillar", Vector3.ONE)
	print("pillar unit mesh AABB: ", m.get_aabb())
	var m_scaled = IO.make_mesh("pillar", Vector3(4.594973, 17.871431, 4.594973))
	print("pillar scaled part AABB: ", m_scaled.get_aabb())
	quit()
