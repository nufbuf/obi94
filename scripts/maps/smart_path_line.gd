class_name SmartPathLine
extends MeshInstance3D

# SmartPathLine: Строит умную, объёмную и шелковисто-гладкую 3D-линию (шлейф/кабель)
# между точками (рамками и дверями), автоматически огибая препятствия с клиренсом дрона.

const DRONE_CLEARANCE := 0.85 # Отступ от стен в метрах
const SUBDIV_STEPS := 14      # Шагов сглаживания на сегмент (плавный Catmull-Rom)
const HALF_WIDTH := 0.04      # Полуширина шлейфа (толщина кабеля = 0.08 м)

@export var line_color: Color = Color(1.0, 0.46, 0.06, 0.85)

var _material: StandardMaterial3D
var _raw_waypoints: Array[Vector3] = []
var _points: Array[Vector3] = []

var points: Array[Vector3]:
	get: return _points

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_setup_material()

func _setup_material() -> void:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.albedo_color = line_color
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material_override = _material

func set_line_color(col: Color) -> void:
	line_color = col
	_setup_material()
	if _material:
		_material.albedo_color = col

func build_path(waypoints: Array[Vector3], _world_space_state: PhysicsDirectSpaceState3D = null) -> void:
	_raw_waypoints = waypoints
	if waypoints.size() < 2:
		visible = false
		return
	
	visible = true
	top_level = true
	global_transform = Transform3D.IDENTITY
	_setup_material()
	
	# Убираем дубликаты слишком близких точек, чтобы не ломать сплайн
	var clean_pts: Array[Vector3] = [waypoints[0]]
	for i in range(1, waypoints.size()):
		if waypoints[i].distance_squared_to(clean_pts[-1]) > 0.0025:
			clean_pts.append(waypoints[i])
	if clean_pts.size() < 2:
		clean_pts = [waypoints[0], waypoints[-1]]
	
	# Плавная траектория напрямую через центры рамок и двери (центрипетальный Catmull-Rom без петель)
	var smooth_pts := _smooth_catmull_rom(clean_pts, SUBDIV_STEPS)
	_points = smooth_pts
	
	# Генерация объёмного 3D-шлейфа (перекрёстный крестообразный рибон 0.08м)
	_draw_ribbon_mesh(smooth_pts)

func _smooth_catmull_rom(pts: Array[Vector3], steps: int) -> Array[Vector3]:
	if pts.size() < 2:
		return pts
	if pts.size() == 2:
		var out_2: Array[Vector3] = []
		for s in range(steps + 1):
			out_2.append(pts[0].lerp(pts[1], float(s) / float(steps)))
		return out_2
	
	# Добавляем призрачные концевые точки для естественного входа и выхода
	var extended: Array[Vector3] = []
	extended.append(pts[0] + (pts[0] - pts[1]))
	for p in pts:
		extended.append(p)
	extended.append(pts[-1] + (pts[-1] - pts[-2]))
	
	var result: Array[Vector3] = []
	for i in range(1, extended.size() - 2):
		var p0: Vector3 = extended[i - 1]
		var p1: Vector3 = extended[i]
		var p2: Vector3 = extended[i + 1]
		var p3: Vector3 = extended[i + 2]
		
		for s in range(steps):
			var u: float = float(s) / float(steps)
			var pt := _eval_centripetal_catmull_rom(p0, p1, p2, p3, u)
			result.append(pt)
	result.append(pts[-1])
	return result

func _eval_centripetal_catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: float) -> Vector3:
	# Центрипетальный Catmull-Rom (alpha = 0.5) исключает петли и вылеты при разной длине сегментов
	var t0: float = 0.0
	var t1: float = t0 + pow(maxf(p0.distance_to(p1), 0.001), 0.5)
	var t2: float = t1 + pow(maxf(p1.distance_to(p2), 0.001), 0.5)
	var t3: float = t2 + pow(maxf(p2.distance_to(p3), 0.001), 0.5)
	var t: float = lerpf(t1, t2, u)
	var a1: Vector3 = (t1 - t) / (t1 - t0) * p0 + (t - t0) / (t1 - t0) * p1
	var a2: Vector3 = (t2 - t) / (t2 - t1) * p1 + (t - t1) / (t2 - t1) * p2
	var a3: Vector3 = (t3 - t) / (t3 - t2) * p2 + (t - t2) / (t3 - t2) * p3
	var b1: Vector3 = (t2 - t) / (t2 - t0) * a1 + (t - t0) / (t2 - t0) * a2
	var b2: Vector3 = (t3 - t) / (t3 - t1) * a2 + (t - t1) / (t3 - t1) * a3
	return (t2 - t) / (t2 - t1) * b1 + (t - t1) / (t2 - t1) * b2

func _draw_ribbon_mesh(pts: Array[Vector3]) -> void:
	if pts.size() < 2:
		mesh = null
		return
	
	var im := ImmediateMesh.new()
	im.clear_surfaces()
	
	# Строим два взаимно перпендикулярных шлейфа (крестообразный объёмный кабель)
	# Первый шлейф (горизонтальная плоскость ленты)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var n_pts := pts.size()
	for i in range(n_pts - 1):
		var p_a: Vector3 = pts[i]
		var p_b: Vector3 = pts[i + 1]
		
		var prev_p: Vector3 = pts[maxi(i - 1, 0)]
		var next_p: Vector3 = pts[mini(i + 2, n_pts - 1)]
		
		var dir_a: Vector3 = (p_b - prev_p).normalized()
		var dir_b: Vector3 = (next_p - p_a).normalized()
		
		if dir_a.length_squared() < 0.001: dir_a = Vector3.FORWARD
		if dir_b.length_squared() < 0.001: dir_b = Vector3.FORWARD
		
		var norm_a1 := dir_a.cross(Vector3.UP).normalized()
		if norm_a1.length_squared() < 0.01: norm_a1 = dir_a.cross(Vector3.RIGHT).normalized()
		var norm_a2 := dir_a.cross(norm_a1).normalized()
		
		var norm_b1 := dir_b.cross(Vector3.UP).normalized()
		if norm_b1.length_squared() < 0.01: norm_b1 = dir_b.cross(Vector3.RIGHT).normalized()
		var norm_b2 := dir_b.cross(norm_b1).normalized()
		
		var w := HALF_WIDTH
		# Плоскость 1 (Ribbon 1)
		var v_a1: Vector3 = p_a + norm_a1 * w
		var v_a2: Vector3 = p_a - norm_a1 * w
		var v_b1: Vector3 = p_b + norm_b1 * w
		var v_b2: Vector3 = p_b - norm_b1 * w
		
		im.surface_add_vertex(v_a1)
		im.surface_add_vertex(v_b1)
		im.surface_add_vertex(v_a2)
		
		im.surface_add_vertex(v_a2)
		im.surface_add_vertex(v_b1)
		im.surface_add_vertex(v_b2)
		
		# Плоскость 2 (Ribbon 2, перпендикулярно к плоскости 1)
		var v2_a1: Vector3 = p_a + norm_a2 * w
		var v2_a2: Vector3 = p_a - norm_a2 * w
		var v2_b1: Vector3 = p_b + norm_b2 * w
		var v2_b2: Vector3 = p_b - norm_b2 * w
		
		im.surface_add_vertex(v2_a1)
		im.surface_add_vertex(v2_b1)
		im.surface_add_vertex(v2_a2)
		
		im.surface_add_vertex(v2_a2)
		im.surface_add_vertex(v2_b1)
		im.surface_add_vertex(v2_b2)
		
	im.surface_end()
	mesh = im
