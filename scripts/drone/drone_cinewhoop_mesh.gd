class_name DroneCinewhoopMesh
extends RefCounted
## Процедурный генератор ультра-лёгкой 3D-модели дрона по референсам (синий/оранжевый).
## Весь корпус запекается ОДИН раз в статический ArrayMesh (6 поверхностей материалов),
## а пропеллеры — в один общий ArrayMesh (3 поверхности).
## На 1 дрон создаётся всего 5 MeshInstance3D (корпус + 4 пропеллера).

const SURF_DARK: int = 0
const SURF_MID: int = 1
const SURF_BLACK: int = 2
const SURF_WHITE: int = 3
const SURF_TEAM: int = 4
const SURF_LED: int = 5
const BODY_SURFACE_COUNT: int = 6

const PROP_SURF_HUB: int = 0
const PROP_SURF_BLADE: int = 1
const PROP_SURF_TIP: int = 2
const PROP_SURF_BLUR: int = 3
const PROP_SURFACE_COUNT: int = 4

const COLOR_BLUE: Color = Color(0.16, 0.58, 0.98)
const COLOR_ORANGE: Color = Color(1.00, 0.50, 0.10)

# Позиции центров моторов (X-конфигурация, перед = -Z)
const MOTOR_POSITIONS: Array[Vector3] = [
	Vector3(-0.102, 0.002, -0.088), # FL
	Vector3( 0.102, 0.002, -0.088), # FR
	Vector3(-0.102, 0.002,  0.088), # RL
	Vector3( 0.102, 0.002,  0.088), # RR
]

static var _cached_body_mesh: ArrayMesh = null
static var _cached_prop_mesh: ArrayMesh = null
static var _cached_prop_mesh_noblur: ArrayMesh = null
static var _base_materials: Dictionary = {}

## Возвращает единый кэшированный ArrayMesh корпуса дрона.
static func get_body_mesh() -> ArrayMesh:
	if _cached_body_mesh != null:
		return _cached_body_mesh
	_cached_body_mesh = _build_body_mesh()
	return _cached_body_mesh

## Возвращает единый кэшированный ArrayMesh одного 2-лопастного пропеллера.
static func get_prop_mesh(with_blur: bool = true) -> ArrayMesh:
	if with_blur:
		if _cached_prop_mesh != null:
			return _cached_prop_mesh
		_cached_prop_mesh = _build_prop_mesh(true)
		return _cached_prop_mesh
	if _cached_prop_mesh_noblur != null:
		return _cached_prop_mesh_noblur
	_cached_prop_mesh_noblur = _build_prop_mesh(false)
	return _cached_prop_mesh_noblur

## Возвращает базовые общие материалы (не изменять напрямую — клонировать при обводке).
static func _get_shared_base_mats() -> Dictionary:
	if not _base_materials.is_empty():
		return _base_materials

	var mat_dark := StandardMaterial3D.new()
	mat_dark.albedo_color = Color(0.24, 0.25, 0.27)
	mat_dark.roughness = 0.62
	mat_dark.metallic = 0.08

	var mat_mid := StandardMaterial3D.new()
	mat_mid.albedo_color = Color(0.46, 0.48, 0.51)
	mat_mid.roughness = 0.56
	mat_mid.metallic = 0.05

	var mat_black := StandardMaterial3D.new()
	mat_black.albedo_color = Color(0.08, 0.08, 0.10)
	mat_black.roughness = 0.45
	mat_black.metallic = 0.25

	var mat_white := StandardMaterial3D.new()
	mat_white.albedo_color = Color(0.92, 0.93, 0.95)
	mat_white.roughness = 0.42

	var mat_led := StandardMaterial3D.new()
	mat_led.albedo_color = Color(0.35, 1.0, 0.35)
	mat_led.emission_enabled = true
	mat_led.emission = Color(0.25, 0.95, 0.25)
	mat_led.emission_energy_multiplier = 1.6

	var mat_prop_blade := StandardMaterial3D.new()
	mat_prop_blade.albedo_color = Color(0.76, 0.78, 0.81)
	mat_prop_blade.roughness = 0.38
	mat_prop_blade.metallic = 0.05

	var mat_prop_blur := StandardMaterial3D.new()
	mat_prop_blur.albedo_color = Color(0.85, 0.87, 0.90, 0.14)
	mat_prop_blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_prop_blur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_prop_blur.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_prop_blur.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var mat_dead_dark := StandardMaterial3D.new()
	mat_dead_dark.albedo_color = Color(0.18, 0.18, 0.19)
	mat_dead_dark.roughness = 0.75

	var mat_dead_team := StandardMaterial3D.new()
	mat_dead_team.albedo_color = Color(0.32, 0.32, 0.34)
	mat_dead_team.roughness = 0.7

	_base_materials = {
		"dark": mat_dark,
		"mid": mat_mid,
		"black": mat_black,
		"white": mat_white,
		"led": mat_led,
		"prop_blade": mat_prop_blade,
		"prop_blur": mat_prop_blur,
		"dead_dark": mat_dead_dark,
		"dead_team": mat_dead_team,
	}
	return _base_materials

## Создаёт новый экземпляр командного материала (обновляется через set_team_color).
static func make_team_material(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	apply_team_color_to_mat(mat, col)
	return mat

static func apply_team_color_to_mat(mat: StandardMaterial3D, col: Color) -> void:
	mat.albedo_color = col
	mat.metallic = 0.12
	mat.roughness = 0.38
	mat.emission_enabled = true
	mat.emission = Color(col.r * 0.22, col.g * 0.22, col.b * 0.22)
	mat.emission_energy_multiplier = 0.85

## Применяет базовые материалы к MeshInstance3D корпуса и пропеллерам.
static func apply_materials(body_mi: MeshInstance3D, props: Array, mat_team: StandardMaterial3D) -> void:
	var base: Dictionary = _get_shared_base_mats()
	body_mi.set_surface_override_material(SURF_DARK, base["dark"])
	body_mi.set_surface_override_material(SURF_MID, base["mid"])
	body_mi.set_surface_override_material(SURF_BLACK, base["black"])
	body_mi.set_surface_override_material(SURF_WHITE, base["white"])
	body_mi.set_surface_override_material(SURF_TEAM, mat_team)
	body_mi.set_surface_override_material(SURF_LED, base["led"])

	for p in props:
		if p is MeshInstance3D:
			var pmi: MeshInstance3D = p
			pmi.set_surface_override_material(PROP_SURF_HUB, base["black"])
			pmi.set_surface_override_material(PROP_SURF_BLADE, base["prop_blade"])
			pmi.set_surface_override_material(PROP_SURF_TIP, mat_team)
			if pmi.mesh and pmi.mesh.get_surface_count() > PROP_SURF_BLUR:
				pmi.set_surface_override_material(PROP_SURF_BLUR, base["prop_blur"])

static func apply_dead_materials(body_mi: MeshInstance3D, props: Array, dead: bool, mat_team: StandardMaterial3D) -> void:
	var base: Dictionary = _get_shared_base_mats()
	if dead:
		body_mi.set_surface_override_material(SURF_DARK, base["dead_dark"])
		body_mi.set_surface_override_material(SURF_MID, base["dead_dark"])
		body_mi.set_surface_override_material(SURF_WHITE, base["dead_team"])
		body_mi.set_surface_override_material(SURF_TEAM, base["dead_team"])
		body_mi.set_surface_override_material(SURF_LED, base["black"])
		for p in props:
			if p is MeshInstance3D:
				(p as MeshInstance3D).set_surface_override_material(PROP_SURF_TIP, base["dead_team"])
	else:
		apply_materials(body_mi, props, mat_team)

# ---------------------------------------------------------------------------
# Построение геометрии корпуса
# ---------------------------------------------------------------------------

static func _build_body_mesh() -> ArrayMesh:
	var sts: Array[SurfaceTool] = []
	for i in BODY_SURFACE_COUNT:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts.append(st)

	_add_fuselage(sts)
	_add_canopy_and_camera(sts)
	_add_battery_and_antenna(sts)
	_add_arms_and_motors(sts)
	_add_octagonal_ducts(sts)
	_add_vents_and_rear_details(sts)

	var mesh := ArrayMesh.new()
	for st in sts:
		st.generate_normals()
		st.commit(mesh)
	return mesh

## Добавляет выпуклую треугольную/четырёхугольную грань (a, b, c, d — по часовой стрелке снаружи).
static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)

static func _add_box(st: SurfaceTool, size: Vector3, xf: Transform3D) -> void:
	var box := BoxMesh.new()
	box.size = size
	st.append_from(box, 0, xf)

static func _add_cyl(st: SurfaceTool, r_top: float, r_bot: float, h: float, segs: int, xf: Transform3D) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = r_top
	cyl.bottom_radius = r_bot
	cyl.height = h
	cyl.radial_segments = segs
	cyl.rings = 1
	st.append_from(cyl, 0, xf)

## Основной корпус (тёмно-серые борта/нос/хвост + светло-серый низ и задняя площадка).
static func _add_fuselage(sts: Array[SurfaceTool]) -> void:
	# Основная тёмно-серая "лодочка" корпуса (поднята до y=0.025, без щели под батареей)
	var hull_bot := BoxMesh.new()
	hull_bot.size = Vector3(0.084, 0.034, 0.145)
	sts[SURF_DARK].append_from(hull_bot, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.008, 0.002)))

	# Передний сужающийся отсек (до камеры)
	var nose_blk := BoxMesh.new()
	nose_blk.size = Vector3(0.056, 0.032, 0.044)
	sts[SURF_DARK].append_from(nose_blk, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.007, -0.084)))

	# Скошенные боковые переходники спереди (соединяют узкий нос с широкой серединой)
	for sx in [-1.0, 1.0]:
		var xf := Transform3D(Basis(Vector3.UP, sx * 0.42), Vector3(sx * 0.034, 0.008, -0.072))
		_add_box(sts[SURF_DARK], Vector3(0.018, 0.033, 0.042), xf)

	# Задний сужающийся отсек
	var tail_blk := BoxMesh.new()
	tail_blk.size = Vector3(0.056, 0.032, 0.044)
	sts[SURF_DARK].append_from(tail_blk, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.007, 0.086)))

	for sx in [-1.0, 1.0]:
		var xf := Transform3D(Basis(Vector3.UP, -sx * 0.42), Vector3(sx * 0.034, 0.008, 0.074))
		_add_box(sts[SURF_DARK], Vector3(0.018, 0.033, 0.042), xf)

	# Светло-серая нижняя пластина (как на BOTTOM референсе)
	_add_box(sts[SURF_MID], Vector3(0.068, 0.004, 0.135), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.009, 0.0)))
	_add_box(sts[SURF_MID], Vector3(0.046, 0.004, 0.045), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.009, -0.078)))
	_add_box(sts[SURF_MID], Vector3(0.046, 0.004, 0.045), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.009, 0.080)))

	# Светло-серая верхняя хвостовая площадка за батареей
	_add_box(sts[SURF_MID], Vector3(0.058, 0.010, 0.046), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.022, 0.080)))

## Скошенная верхняя канопа (цвет команды) + передняя FPV-камера в нише.
static func _add_canopy_and_camera(sts: Array[SurfaceTool]) -> void:
	# Передняя цветная скошенная панель-канопа (стык в стык с площадкой на z=-0.024, без Z-fighting)
	var canopy_xf := Transform3D(Basis(Vector3.RIGHT, -0.36), Vector3(0.0, 0.030, -0.056))
	_add_box(sts[SURF_TEAM], Vector3(0.0558, 0.017, 0.068), canopy_xf)

	# Верхняя цветная площадка перед батареей (ровно от z=-0.024 до z=-0.004, не залезает в батарею)
	_add_box(sts[SURF_TEAM], Vector3(0.056, 0.024, 0.020), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.038, -0.014)))

	# Цветные боковые окантовки носовой ниши камеры (хорошо видны на FRONT и 3/4)
	for sx in [-1.0, 1.0]:
		_add_box(sts[SURF_TEAM], Vector3(0.007, 0.030, 0.016), Transform3D(Basis.IDENTITY, Vector3(sx * 0.026, 0.006, -0.100)))
	_add_box(sts[SURF_TEAM], Vector3(0.058, 0.006, 0.016), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.007, -0.100)))

	# Ниша и корпус камеры (выдвинута на 1.5мм вперёд, без Z-fighting)
	_add_box(sts[SURF_BLACK], Vector3(0.042, 0.026, 0.017), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.006, -0.099)))
	var lens_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5 + 0.18), Vector3(0.0, 0.007, -0.108))
	_add_cyl(sts[SURF_BLACK], 0.014, 0.015, 0.018, 12, lens_xf)
	# Тёмно-серое кольцо вокруг объектива
	var ring_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5 + 0.18), Vector3(0.0, 0.007, -0.104))
	_add_cyl(sts[SURF_DARK], 0.016, 0.016, 0.007, 12, ring_xf)

## Верхний аккумулятор (цвет команды), тёмный ремешок и наклонная VTX-антенна.
static func _add_battery_and_antenna(sts: Array[SurfaceTool]) -> void:
	# Батарея сверху
	_add_box(sts[SURF_TEAM], Vector3(0.056, 0.026, 0.080), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.037, 0.036)))

	# Ремешок батареи (тёмно-серый, чуть шире и выше)
	_add_box(sts[SURF_DARK], Vector3(0.062, 0.030, 0.016), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.037, 0.034)))

	# VTX-антенна сзади (наклон назад-вверх +Z, +Y под углом ~38 deg)
	var ant_xf := Transform3D(Basis(Vector3.RIGHT, 0.66), Vector3(0.0, 0.046, 0.112))
	_add_box(sts[SURF_BLACK], Vector3(0.010, 0.046, 0.006), ant_xf)
	# Основание антенны
	_add_box(sts[SURF_DARK], Vector3(0.014, 0.012, 0.014), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.028, 0.097)))

## 4 луча с командным цветом, белым кольцом и тёмной внешней частью + 4 мотора.
static func _add_arms_and_motors(sts: Array[SurfaceTool]) -> void:
	for m_pos in MOTOR_POSITIONS:
		var root_pos := Vector3(signf(m_pos.x) * 0.030, 0.001, signf(m_pos.z) * 0.028)
		var dir: Vector3 = m_pos - root_pos
		var full_len: float = dir.length()
		var yaw: float = atan2(dir.x, dir.z)
		var rot_y := Basis(Vector3.UP, yaw)

		# 1. Внутренняя часть луча (цвет команды, 48% длины)
		var inner_len: float = full_len * 0.48
		var inner_center: Vector3 = root_pos + dir.normalized() * (inner_len * 0.5)
		_add_box(sts[SURF_TEAM], Vector3(0.022, 0.012, inner_len), Transform3D(rot_y, inner_center))

		# 2. Белая полоска-кольцо (8% длины)
		var stripe_len: float = full_len * 0.08
		var stripe_center: Vector3 = root_pos + dir.normalized() * (inner_len + stripe_len * 0.5)
		_add_box(sts[SURF_WHITE], Vector3(0.023, 0.0125, stripe_len), Transform3D(rot_y, stripe_center))

		# 3. Внешняя часть луча до мотора (тёмно-серый, 44% длины)
		var outer_len: float = full_len * 0.44
		var outer_center: Vector3 = root_pos + dir.normalized() * (inner_len + stripe_len + outer_len * 0.5)
		_add_box(sts[SURF_DARK], Vector3(0.022, 0.011, outer_len), Transform3D(rot_y, outer_center))

		# Мотор (статор + площадка + центральный вал)
		_add_cyl(sts[SURF_DARK], 0.015, 0.015, 0.008, 10, Transform3D(Basis.IDENTITY, m_pos + Vector3(0.0, -0.002, 0.0)))
		_add_cyl(sts[SURF_BLACK], 0.013, 0.014, 0.014, 10, Transform3D(Basis.IDENTITY, m_pos + Vector3(0.0, 0.008, 0.0)))
		_add_cyl(sts[SURF_MID], 0.004, 0.004, 0.008, 6, Transform3D(Basis.IDENTITY, m_pos + Vector3(0.0, 0.017, 0.0)))

## 4 восьмиугольных дакта с цветной полосой по внешнему ободу и перемычками между передними и задними.
static func _add_octagonal_ducts(sts: Array[SurfaceTool]) -> void:
	var r_in: float = 0.056
	var r_out: float = 0.066
	var y_bot: float = -0.008
	var y_top: float = 0.015
	var y_band_bot: float = 0.000
	var y_band_top: float = 0.008
	var segs: int = 8
	var offset_ang: float = PI / 8.0 # Плоские грани по X и Z (как на TOP референсе)

	for m_pos in MOTOR_POSITIONS:
		var cx: float = m_pos.x
		var cz: float = m_pos.z
		for i in segs:
			var a0: float = offset_ang + float(i) * TAU / float(segs)
			var a1: float = offset_ang + float(i + 1) * TAU / float(segs)
			var c0 := Vector3(cos(a0), 0.0, sin(a0))
			var c1 := Vector3(cos(a1), 0.0, sin(a1))

			var p_in0 := Vector3(cx, 0.0, cz) + c0 * r_in
			var p_in1 := Vector3(cx, 0.0, cz) + c1 * r_in
			var p_out0 := Vector3(cx, 0.0, cz) + c0 * r_out
			var p_out1 := Vector3(cx, 0.0, cz) + c1 * r_out

			# Внутренняя стенка (тёмно-серая, нормаль внутрь, CW из центра)
			_add_quad(
				sts[SURF_DARK],
				Vector3(p_in0.x, y_bot, p_in0.z),
				Vector3(p_in0.x, y_top, p_in0.z),
				Vector3(p_in1.x, y_top, p_in1.z),
				Vector3(p_in1.x, y_bot, p_in1.z)
			)

			# Верхняя кромка дакта (цвет команды, нормаль вверх +Y, CW сверху)
			_add_quad(
				sts[SURF_TEAM],
				Vector3(p_in0.x, y_top, p_in0.z),
				Vector3(p_in1.x, y_top, p_in1.z),
				Vector3(p_out1.x, y_top, p_out1.z),
				Vector3(p_out0.x, y_top, p_out0.z)
			)

			# Нижняя кромка дакта (тёмно-серая, нормаль вниз -Y, CW снизу)
			_add_quad(
				sts[SURF_DARK],
				Vector3(p_out0.x, y_bot, p_out0.z),
				Vector3(p_out1.x, y_bot, p_out1.z),
				Vector3(p_in1.x, y_bot, p_in1.z),
				Vector3(p_in0.x, y_bot, p_in0.z)
			)

			# Внешняя стенка из 3 поясов (нормаль наружу, CW снаружи)
			_add_quad(
				sts[SURF_DARK],
				Vector3(p_out1.x, y_bot, p_out1.z),
				Vector3(p_out1.x, y_band_bot, p_out1.z),
				Vector3(p_out0.x, y_band_bot, p_out0.z),
				Vector3(p_out0.x, y_bot, p_out0.z)
			)
			_add_quad(
				sts[SURF_TEAM],
				Vector3(p_out1.x, y_band_bot, p_out1.z),
				Vector3(p_out1.x, y_band_top, p_out1.z),
				Vector3(p_out0.x, y_band_top, p_out0.z),
				Vector3(p_out0.x, y_band_bot, p_out0.z)
			)
			_add_quad(
				sts[SURF_DARK],
				Vector3(p_out1.x, y_band_top, p_out1.z),
				Vector3(p_out1.x, y_top, p_out1.z),
				Vector3(p_out0.x, y_top, p_out0.z),
				Vector3(p_out0.x, y_band_top, p_out0.z)
			)

	# Перемычки между передним и задним дактом с каждой стороны (как на TOP и BOTTOM)
	for sx in [-1.0, 1.0]:
		_add_box(sts[SURF_DARK], Vector3(0.008, 0.008, 0.056), Transform3D(Basis.IDENTITY, Vector3(sx * 0.102, 0.002, 0.0)))

## Вентиляционные прорези (/// на носу, боках и дне) и детали задней стенки (порт + зелёный LED).
static func _add_vents_and_rear_details(sts: Array[SurfaceTool]) -> void:
	# 3 прорези на носу канопы (наклон -0.36 + диагональ ///)
	var canopy_rot := Basis(Vector3.RIGHT, -0.36) * Basis(Vector3.UP, 0.25)
	for i in [-1, 0, 1]:
		var xf := Transform3D(canopy_rot, Vector3(float(i) * 0.008, 0.033, -0.068))
		_add_box(sts[SURF_BLACK], Vector3(0.003, 0.003, 0.011), xf)

	# 3 прорези на каждом боку корпуса
	for sx in [-1.0, 1.0]:
		for i in [-1, 0, 1]:
			var xf := Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(sx * 0.0425, 0.012, float(i) * 0.008))
			_add_box(sts[SURF_BLACK], Vector3(0.002, 0.011, 0.003), xf)

	# 3 прорези на дне корпуса (диагональ ///)
	var bot_rot := Basis(Vector3.UP, 0.25)
	for i in [-1, 0, 1]:
		_add_box(sts[SURF_BLACK], Vector3(0.003, 0.002, 0.012), Transform3D(bot_rot, Vector3(float(i) * 0.008, -0.0112, 0.0)))

	# Задняя панель (REAR): чёрный порт снизу и 2 зелёных LED
	_add_box(sts[SURF_BLACK], Vector3(0.018, 0.009, 0.004), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.001, 0.108)))
	_add_box(sts[SURF_LED], Vector3(0.007, 0.005, 0.004), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.012, 0.108)))
	_add_box(sts[SURF_LED], Vector3(0.006, 0.005, 0.004), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.025, 0.103)))

# ---------------------------------------------------------------------------
# Построение геометрии 2-лопастного пропеллера с цветным кончиком
# ---------------------------------------------------------------------------

static func _build_prop_mesh(with_blur: bool = true) -> ArrayMesh:
	var surf_count: int = PROP_SURFACE_COUNT if with_blur else (PROP_SURFACE_COUNT - 1)
	var sts: Array[SurfaceTool] = []
	for i in surf_count:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts.append(st)

	# Ступица
	_add_cyl(sts[PROP_SURF_HUB], 0.0055, 0.006, 0.006, 8, Transform3D.IDENTITY)

	# 2 лопасти (вдоль +X и -X) с лёгким углом атаки и цветной полосой у кончика
	for sx in [-1.0, 1.0]:
		var pitch := Basis(Vector3.RIGHT, sx * 0.18)
		# Основная светло-серая часть лопасти
		var blade_xf := Transform3D(pitch, Vector3(sx * 0.024, 0.0, 0.0))
		_add_box(sts[PROP_SURF_BLADE], Vector3(0.036, 0.0018, 0.010), blade_xf)
		# Кончик лопасти (цвет команды)
		var tip_xf := Transform3D(pitch, Vector3(sx * 0.046, 0.0, 0.0))
		_add_box(sts[PROP_SURF_TIP], Vector3(0.008, 0.0020, 0.0085), tip_xf)

	# Лёгкий полупрозрачный диск-блюр для эффекта сверхбыстрого вращения
	if with_blur:
		_add_cyl(sts[PROP_SURF_BLUR], 0.049, 0.049, 0.0008, 12, Transform3D.IDENTITY)

	var mesh := ArrayMesh.new()
	for st in sts:
		st.generate_normals()
		st.commit(mesh)
	return mesh
