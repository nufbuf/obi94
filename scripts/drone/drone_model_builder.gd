class_name DroneModelBuilder
extends RefCounted
## Процедурный сборщик X-образных 3D-моделей дронов для трёх классов (Этап 6 ТЗ)
## Поддерживает масштабирование, базовые цвета корпусов, эмблемы и командную обводку (Этап 7 ТЗ).

const TEAM_OUTLINE_SHADER = preload("res://shaders/team_outline.gdshader")
const CARRIER_OUTLINE_SHADER = preload("res://shaders/drone_outline_xray.gdshader")
const DroneModelRoot = preload("res://scripts/drone/drone_model_root.gd")
const DroneCinewhoopMeshScript = preload("res://scripts/drone/drone_cinewhoop_mesh.gd")

# Базовые рабочие цвета корпусов классов
const CLASS_COLORS: Dictionary = {
	"lightning": Color("#EDBB2B"), # Жёлтый
	"hybrid":    Color("#1E1E22"), # Тёмный графит/чёрный
	"tank":      Color("#2A5A1A")  # Тёмно-зелёный милитари
}

# Масштабы моделей относительно эталонного Гибрида (ТЗ 6.2)
const CLASS_SCALES: Dictionary = {
	"lightning": 0.85,
	"hybrid":    1.00,
	"tank":      1.20
}

# Вертикальный центр визуального меша DroneCinewhoopMesh (низ -0.011, верх батареи +0.052 -> центр +0.0205).
# Смещение совмещает визуальный центр корпуса с центром плоской коллизии (y = 0).
const VISUAL_CENTER_OFFSET_Y: float = -0.0205

static func get_visual_center_offset_y(model_scale: float = 1.0) -> float:
	return VISUAL_CENTER_OFFSET_Y * model_scale

# Верхняя эмблема класса (ТЗ 6.3)
const CLASS_EMBLEMS: Dictionary = {
	"lightning": "bolt",
	"hybrid":    "yin_yang",
	"tank":      "helmet"
}

# Командная обводка (ТЗ 7.1)
const OUTLINE_WIDTH: float = 0.015
const OUTLINE_COLORS: Dictionary = {
	"blue":   Color(0.15, 0.75, 1.0, 0.70), # #26BFFF (Голубой)
	"orange": Color(1.0, 0.541, 0.122, 0.70)  # #FF8A1F
}

static func get_class_scale(class_id: String) -> float:
	return CLASS_SCALES.get(class_id.to_lower(), 1.0)

static func get_class_color(class_id: String) -> Color:
	return CLASS_COLORS.get(class_id.to_lower(), CLASS_COLORS["hybrid"])

static func get_class_emblem(class_id: String) -> String:
	return CLASS_EMBLEMS.get(class_id.to_lower(), "yin_yang")

## Основной метод сборки модели дрона по классу (ТЗ 6.1)
static func build(class_id: String) -> Node3D:
	return build_cinewhoop(class_id, true)

## Ультра-лёгкая модель по референсам (1 корпус + 4 пропеллера = 5 нод на дрон).
static func build_cinewhoop(class_id: String, cast_shadows: bool = false, with_prop_blur: bool = true) -> Node3D:
	var cid: String = class_id.to_lower()
	if not CLASS_COLORS.has(cid):
		cid = "hybrid"

	var root := DroneModelRoot.new()
	root.name = "DroneModel_%s" % cid
	root.set_meta("class_id", cid)
	var sc: float = get_class_scale(cid)
	root.scale = Vector3(sc, sc, sc)

	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var body_mi := MeshInstance3D.new()
	body_mi.name = "BodyMesh"
	body_mi.mesh = DroneCinewhoopMeshScript.get_body_mesh()
	body_mi.cast_shadow = shadow_mode
	body_mi.layers = 4
	root.add_child(body_mi)

	var prop_mesh: ArrayMesh = DroneCinewhoopMeshScript.get_prop_mesh(with_prop_blur)
	var props: Array = []
	for i in DroneCinewhoopMeshScript.MOTOR_POSITIONS.size():
		var pmi := MeshInstance3D.new()
		pmi.name = "Prop_%d" % i
		pmi.mesh = prop_mesh
		pmi.position = DroneCinewhoopMeshScript.MOTOR_POSITIONS[i] + Vector3(0.0, 0.017, 0.0)
		pmi.rotation.y = float(i) * 0.75
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pmi.layers = 4
		root.add_child(pmi)
		props.append(pmi)

	var mat_team: StandardMaterial3D = DroneCinewhoopMeshScript.make_team_material(DroneCinewhoopMeshScript.COLOR_BLUE)
	DroneCinewhoopMeshScript.apply_materials(body_mi, props, mat_team)

	root.set_meta("props", props)
	root.set_meta("mat_team", mat_team)
	root.set_meta("body_mi", body_mi)

	var controller := _PropellerController.new()
	controller.name = "PropellerController"
	controller.props = props
	controller.mat_team = mat_team
	controller.body_mi = body_mi
	root.add_child(controller)
	return root

## Упрощённая 1-мешевая LOD-модель для удалённых дронов (≥ 18 м):
## ОДИН MeshInstance3D с 1 поверхностью (1 draw call) и vertex_color + командной эмиссией.
## Альфа вершины: 0.0 = цвет детали (карбон/класс/нос/низ), 1.0 = командная раскраска + эмиссия.
static var _simple_lod_meshes: Dictionary = {}
static var _simple_lod_shader: Shader = null

static func _get_simple_lod_shader() -> Shader:
	if _simple_lod_shader != null:
		return _simple_lod_shader
	_simple_lod_shader = Shader.new()
	_simple_lod_shader.code = """shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform vec4 team_color : source_color = vec4(0.16, 0.58, 0.98, 1.0);
uniform float emission_energy = 0.85;
uniform bool is_dead = false;
void fragment() {
	vec3 team_c = is_dead ? vec3(0.32, 0.32, 0.34) : team_color.rgb;
	vec3 base_c = is_dead ? mix(COLOR.rgb, vec3(0.22), 0.7) : COLOR.rgb;
	float mask = step(0.5, COLOR.a);
	ALBEDO = mix(base_c, team_c, mask);
	EMISSION = is_dead ? vec3(0.0) : (team_c * 0.22 * emission_energy * mask);
	ROUGHNESS = 0.5;
	METALLIC = 0.1;
}
"""
	return _simple_lod_shader

static func _append_colored_mesh(st: SurfaceTool, src_mesh: Mesh, xf: Transform3D, col: Color) -> void:
	var arrs: Array = src_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrs[Mesh.ARRAY_INDEX]
	var b_norm: Basis = xf.basis.inverse().transposed()
	st.set_color(col)
	if indices.is_empty():
		for i in range(verts.size()):
			st.set_normal((b_norm * norms[i]).normalized())
			st.add_vertex(xf * verts[i])
	else:
		for idx in indices:
			st.set_normal((b_norm * norms[idx]).normalized())
			st.add_vertex(xf * verts[idx])

static func _get_simple_lod_mesh(cid: String) -> ArrayMesh:
	if _simple_lod_meshes.has(cid):
		return _simple_lod_meshes[cid] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_carbon := Color(0.10, 0.10, 0.12, 0.0)
	var body_c: Color = get_class_color(cid)
	var col_canopy := Color(body_c.r, body_c.g, body_c.b, 0.0)
	var col_front := Color(0.92, 0.94, 0.98, 0.0)
	var col_bottom := Color(0.84, 0.85, 0.88, 0.0)
	var col_team := Color(1.0, 1.0, 1.0, 1.0)

	var arm := BoxMesh.new()
	arm.size = Vector3(0.022, 0.010, 0.272)
	_append_colored_mesh(st, arm, Transform3D(Basis(Vector3.UP, 2.20), Vector3.ZERO), col_carbon)
	_append_colored_mesh(st, arm, Transform3D(Basis(Vector3.UP, 0.942), Vector3.ZERO), col_carbon)
	var plate := BoxMesh.new()
	plate.size = Vector3(0.10, 0.012, 0.12)
	_append_colored_mesh(st, plate, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.004, 0.0)), col_carbon)
	var tail := BoxMesh.new()
	tail.size = Vector3(0.012, 0.012, 0.07)
	_append_colored_mesh(st, tail, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.10)), col_carbon)

	var motor := CylinderMesh.new()
	motor.top_radius = 0.02
	motor.bottom_radius = 0.022
	motor.height = 0.022
	motor.radial_segments = 8
	motor.rings = 1
	for sx in [-0.11, 0.11]:
		_append_colored_mesh(st, motor, Transform3D(Basis.IDENTITY, Vector3(sx, 0.006, 0.08)), col_carbon)
		_append_colored_mesh(st, motor, Transform3D(Basis.IDENTITY, Vector3(sx, 0.006, -0.08)), col_front)

	var canopy := BoxMesh.new()
	canopy.size = Vector3(0.07, 0.05, 0.13)
	_append_colored_mesh(st, canopy, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.03, 0.0)), col_canopy)

	var cam := BoxMesh.new()
	cam.size = Vector3(0.05, 0.04, 0.05)
	_append_colored_mesh(st, cam, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.03, -0.09)), col_front)

	var bottom := BoxMesh.new()
	bottom.size = Vector3(0.12, 0.004, 0.13)
	_append_colored_mesh(st, bottom, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.013, 0.0)), col_bottom)

	var stripe := BoxMesh.new()
	stripe.size = Vector3(0.008, 0.032, 0.095)
	for sx in [-0.039, 0.039]:
		_append_colored_mesh(st, stripe, Transform3D(Basis.IDENTITY, Vector3(sx, 0.03, 0.0)), col_team)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.05
	ring.outer_radius = 0.068
	ring.rings = 10
	ring.ring_segments = 4
	for sx in [-0.11, 0.11]:
		for sz in [-0.08, 0.08]:
			_append_colored_mesh(st, ring, Transform3D(Basis.IDENTITY, Vector3(sx, 0.024, sz)), col_team)

	var mesh: ArrayMesh = st.commit()
	_simple_lod_meshes[cid] = mesh
	return mesh

static func build_simple(class_id: String) -> Node3D:
	var cid: String = class_id.to_lower()
	if not CLASS_COLORS.has(cid):
		cid = "hybrid"

	var root := DroneModelRoot.new()
	root.name = "DroneModel_%s_LOD" % cid
	root.set_meta("class_id", cid)
	var sc: float = get_class_scale(cid)
	root.scale = Vector3(sc, sc, sc)

	var simple_mat := ShaderMaterial.new()
	simple_mat.shader = _get_simple_lod_shader()
	simple_mat.set_shader_parameter("team_color", DroneCinewhoopMeshScript.COLOR_BLUE)
	simple_mat.set_shader_parameter("emission_energy", 0.85)
	simple_mat.set_shader_parameter("is_dead", false)

	var body_mi := MeshInstance3D.new()
	body_mi.name = "BodyMesh"
	body_mi.mesh = _get_simple_lod_mesh(cid)
	body_mi.material_override = simple_mat
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body_mi.layers = 4
	root.add_child(body_mi)

	var props: Array = []
	root.set_meta("props", props)
	root.set_meta("mat_team", simple_mat)
	root.set_meta("body_mi", body_mi)

	var controller := _PropellerController.new()
	controller.name = "PropellerController"
	controller.props = props
	controller.simple_mat = simple_mat
	controller.body_mi = body_mi
	root.add_child(controller)
	return root

static var _team_outline_materials: Dictionary = {}
static var _carrier_outline_material: ShaderMaterial = null

## Применить шейдер командной обводки Inverted Hull (ТЗ 7.1)
static func apply_team_outline(node: Node3D, team: String, width: float = OUTLINE_WIDTH) -> void:
	# Для нового цветного дрона (BodyMesh) рваная Inverted Hull обводка отключена —
	# команда и так чётко видна по цвету корпуса, а отключение экономит render pass.
	if node and is_instance_valid(node) and node.get_node_or_null("BodyMesh") != null:
		return
	var t_key: String = team.to_lower()
	var cache_key: String = "%s_%.4f" % [t_key, width]
	var mat: ShaderMaterial = _team_outline_materials.get(cache_key)
	if mat == null:
		var col: Color = OUTLINE_COLORS.get(t_key, OUTLINE_COLORS["blue"])
		mat = ShaderMaterial.new()
		mat.shader = TEAM_OUTLINE_SHADER
		mat.set_shader_parameter("outline_color", col)
		mat.set_shader_parameter("outline_width", width)
		_team_outline_materials[cache_key] = mat

	_apply_outline_recursive(node, mat)

## Применить шейдер обводки носителя мяча (сквозь стены)
static func apply_carrier_outline(node: Node3D, width: float = 0.022) -> void:
	var mat: ShaderMaterial = _carrier_outline_material
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = CARRIER_OUTLINE_SHADER
		mat.set_shader_parameter("outline_color", Color(1.0, 0.92, 0.15, 0.95))
		mat.set_shader_parameter("outline_width", width)
		_carrier_outline_material = mat

	_apply_outline_recursive(node, mat)

## Снять обводку (например, при гибели дрона)
static func remove_outline(node: Node3D) -> void:
	if not node or not is_instance_valid(node):
		return
	_remove_outline_recursive(node)

static func _remove_outline_recursive(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		if mi.material_override is Material:
			(mi.material_override as Material).next_pass = null
		elif mi.mesh and mi.get_surface_override_material_count() > 0:
			var sm: Material = mi.get_surface_override_material(0)
			if sm is StandardMaterial3D and sm.has_meta("_unique_outline"):
				(sm as StandardMaterial3D).next_pass = null
		elif mi.mesh and mi.mesh.surface_get_material(0) is StandardMaterial3D:
			(mi.mesh.surface_get_material(0) as StandardMaterial3D).next_pass = null
	for child in n.get_children():
		_remove_outline_recursive(child)

## Создать процедурный декоративный 3D-взрыв дрона без коллизии
static func spawn_explosion(parent: Node, pos: Vector3, play_sound: bool = true) -> Node3D:
	if not parent or not is_instance_valid(parent):
		return null
	var fx = _DroneExplosionFx.new()
	fx.name = "DroneExplosionFx"
	parent.add_child(fx)
	fx.global_position = pos
	if play_sound:
		var sfx = fx.get_node_or_null("/root/SfxService")
		if sfx and sfx.has_method("play_death"):
			sfx.play_death()
	return fx

static func _apply_outline_recursive(n: Node, outline_mat: ShaderMaterial) -> void:
	if n.name.begins_with("Prop_"):
		return
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		if mi.material_override is Material:
			var mat: Material = mi.material_override
			if mat.next_pass != outline_mat:
				mat.next_pass = outline_mat
		elif mi.mesh and mi.get_surface_override_material_count() > 0:
			var sm: Material = mi.get_surface_override_material(0)
			if sm is StandardMaterial3D:
				var std_mat: StandardMaterial3D = sm
				if not std_mat.has_meta("_unique_outline"):
					std_mat = std_mat.duplicate()
					std_mat.set_meta("_unique_outline", true)
					mi.set_surface_override_material(0, std_mat)
				if std_mat.next_pass != outline_mat:
					std_mat.next_pass = outline_mat
		elif mi.mesh and mi.mesh.surface_get_material(0) is StandardMaterial3D:
			var std_mat: StandardMaterial3D = mi.mesh.surface_get_material(0)
			if std_mat.next_pass != outline_mat:
				std_mat.next_pass = outline_mat

	for child in n.get_children():
		_apply_outline_recursive(child, outline_mat)


# ══════════════════════════════════════════════════════════════════════════════
# Внутренний процедурный сборщик геометрии
# ══════════════════════════════════════════════════════════════════════════════
class _DroneModelInstance:
	extends RefCounted

	var class_id: String
	var body_color: Color
	var emblem_text: String
	var root: Node3D = null
	var props: Array = []
	var _team_meshes: Array = []

	var mat_body: StandardMaterial3D = null
	var mat_team: StandardMaterial3D = null
	var mat_carbon: StandardMaterial3D = null
	var mat_metal: StandardMaterial3D = null
	var mat_bottom_light: StandardMaterial3D = null

	const PROP_SPIN_SPEED: float = 25.0

	func _init(p_class_id: String, p_color: Color, p_emblem: String) -> void:
		class_id = p_class_id
		body_color = p_color
		emblem_text = p_emblem

	func build_on(p_root: Node3D) -> void:
		root = p_root
		_setup_materials()
		_build_x_frame()
		_build_canopy()
		_build_bottom_surface()
		_build_motors_and_props()
		_build_camera_and_antenna()
		_build_emblem()

		# Привязываем методы управления к root через скрипт-обёртку или Callable
		root.set_meta("props", props)
		root.set_meta("mat_team", mat_team)
		root.set_meta("mat_body", mat_body)

		# Добавляем контроллер вращения пропеллеров в корень
		var controller := _PropellerController.new()
		controller.name = "PropellerController"
		controller.props = props
		controller.mat_team = mat_team
		controller.mat_carbon = mat_carbon
		controller.mat_bottom_light = mat_bottom_light
		root.add_child(controller)

	func _setup_materials() -> void:
		# Материал корпуса класса
		mat_body = StandardMaterial3D.new()
		mat_body.albedo_color = body_color
		mat_body.roughness = 0.4
		mat_body.metallic = 0.2

		# Карбон для структурных балок
		mat_carbon = StandardMaterial3D.new()
		mat_carbon.albedo_color = Color(0.10, 0.10, 0.12)
		mat_carbon.roughness = 0.6
		mat_carbon.metallic = 0.0

		# Тёмный металл (моторы, кронштейны)
		mat_metal = StandardMaterial3D.new()
		mat_metal.albedo_color = Color(0.15, 0.15, 0.18)
		mat_metal.roughness = 0.25
		mat_metal.metallic = 0.85

		# Светлый фон для нижней пластины (ТЗ 6.3)
		mat_bottom_light = StandardMaterial3D.new()
		mat_bottom_light.albedo_color = Color(0.85, 0.85, 0.88)
		mat_bottom_light.roughness = 0.5

		# Командный цвет (по умолчанию голубой, меняется через set_team_color)
		mat_team = StandardMaterial3D.new()
		mat_team.albedo_color = Color(0.15, 0.75, 1.0)
		mat_team.emission_enabled = true
		mat_team.emission = Color(0.08, 0.41, 0.55)
		mat_team.emission_energy_multiplier = 1.0

	func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3,
			rot_deg: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = pos
		mi.rotation_degrees = rot_deg
		mi.scale = sc
		mi.layers = 4
		root.add_child(mi)
		return mi

	func _build_x_frame() -> void:
		# Центральная пластина рамы
		var center_plate := BoxMesh.new()
		center_plate.size = Vector3(0.18, 0.008, 0.14)
		_add_mesh(center_plate, mat_carbon, Vector3(0.0, -0.010, 0.0))

		# 4 луча X-образной формы с вырезами
		_make_arm(Vector3(-0.11, 0.0,  0.08), -45.0)
		_make_arm(Vector3( 0.11, 0.0,  0.08),  45.0)
		_make_arm(Vector3(-0.11, 0.0, -0.08),  45.0)
		_make_arm(Vector3( 0.11, 0.0, -0.08), -45.0)

	func _make_arm(tip_pos: Vector3, yaw_deg: float) -> void:
		var arm := BoxMesh.new()
		arm.size = Vector3(0.024, 0.010, 0.15)
		var mi := _add_mesh(arm, mat_carbon, tip_pos * 0.5, Vector3(0.0, yaw_deg, 0.0))

		# Закруглённые диски на концах лучей (под моторами)
		var disk := CylinderMesh.new()
		disk.top_radius = 0.025
		disk.bottom_radius = 0.025
		disk.height = 0.008
		_add_mesh(disk, mat_carbon, tip_pos + Vector3(0.0, -0.004, 0.0))

	func _build_canopy() -> void:
		# Центральная канопа цвета класса
		var cap := CapsuleMesh.new()
		cap.radius = 0.048
		cap.height = 0.13
		_add_mesh(cap, mat_body, Vector3(0.0, 0.028, 0.0), Vector3(90.0, 0.0, 0.0))

		var cap_top := CapsuleMesh.new()
		cap_top.radius = 0.042
		cap_top.height = 0.06
		_add_mesh(cap_top, mat_body, Vector3(0.0, 0.050, 0.0), Vector3(90.0, 0.0, 0.0))

		# Командные боковые акценты
		for sx in [-0.052, 0.052]:
			var acc := BoxMesh.new()
			acc.size = Vector3(0.004, 0.024, 0.08)
			var mi := _add_mesh(acc, mat_team, Vector3(sx, 0.028, 0.0))
			_team_meshes.append(mi)

	func _build_bottom_surface() -> void:
		# Нижняя поверхность: светлый фон (ТЗ 6.3)
		var bg := BoxMesh.new()
		bg.size = Vector3(0.12, 0.002, 0.13)
		_add_mesh(bg, mat_bottom_light, Vector3(0.0, -0.015, 0.0))

		# Продольные полосы цвета класса на светлом фоне
		for sx in [-0.035, 0.035]:
			var stripe := BoxMesh.new()
			stripe.size = Vector3(0.012, 0.003, 0.128)
			_add_mesh(stripe, mat_body, Vector3(sx, -0.016, 0.0))

	func _build_motors_and_props() -> void:
		var motor_positions = [
			Vector3(-0.11, 0.0,  0.08),  # FL
			Vector3( 0.11, 0.0,  0.08),  # FR
			Vector3(-0.11, 0.0, -0.08),  # RL
			Vector3( 0.11, 0.0, -0.08)   # RR
		]

		for i in range(4):
			var pos: Vector3 = motor_positions[i]

			# Корпус мотора
			var mot := CylinderMesh.new()
			mot.top_radius = 0.019
			mot.bottom_radius = 0.021
			mot.height = 0.022
			_add_mesh(mot, mat_metal, pos + Vector3(0.0, 0.006, 0.0))

			# Пропеллер
			var pivot := Node3D.new()
			pivot.name = "Prop_%d" % i
			pivot.position = pos + Vector3(0.0, 0.018, 0.0)
			root.add_child(pivot)
			props.append(pivot)

			# Ступица
			var hub := CylinderMesh.new()
			hub.top_radius = 0.009
			hub.bottom_radius = 0.009
			hub.height = 0.008
			var hub_mi := MeshInstance3D.new()
			hub_mi.mesh = hub
			hub_mi.material_override = mat_team
			hub_mi.layers = 4
			pivot.add_child(hub_mi)
			_team_meshes.append(hub_mi)

			# Лопасти
			for b in range(2):
				var blade := BoxMesh.new()
				blade.size = Vector3(0.125, 0.004, 0.022)
				var bmi := MeshInstance3D.new()
				bmi.mesh = blade
				bmi.material_override = mat_team
				bmi.layers = 4
				bmi.rotation_degrees = Vector3(0.0, b * 90.0, 4.0)
				pivot.add_child(bmi)
				_team_meshes.append(bmi)

	func _build_camera_and_antenna() -> void:
		# FPV-камера (наклон 25 градусов)
		var cam_body := BoxMesh.new()
		cam_body.size = Vector3(0.025, 0.022, 0.028)
		_add_mesh(cam_body, mat_metal, Vector3(0.0, 0.032, -0.065), Vector3(25.0, 0.0, 0.0))

		var lens := CylinderMesh.new()
		lens.top_radius = 0.009
		lens.bottom_radius = 0.009
		lens.height = 0.004
		_add_mesh(lens, mat_carbon, Vector3(0.0, 0.032, -0.080), Vector3(90.0, 0.0, 0.0))

		# TZ v0.9 §8.2: Лишняя вертикальная палочка (антенна) удалена с визуальной модели дрона
		pass

	func _build_emblem() -> void:
		# Верхняя декаль/эмблема (ТЗ 6.3)
		var sp := Sprite3D.new()
		sp.name = "EmblemDecal"
		sp.texture = UIIcons.get_icon(emblem_text)
		sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		# Горизонтальное расположение на крышке канопы
		sp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		sp.position = Vector3(0.0, 0.066, -0.005)
		sp.modulate = Color(1.0, 1.0, 1.0, 0.95)
		sp.pixel_size = 0.0024
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		root.add_child(sp)


# ══════════════════════════════════════════════════════════════════════════════
# Контроллер анимации и цвета на ноде
# ══════════════════════════════════════════════════════════════════════════════
class _PropellerController:
	extends Node

	var props: Array = []
	var mat_team: StandardMaterial3D = null
	var simple_mat: ShaderMaterial = null
	var mat_carbon: StandardMaterial3D = null
	var mat_bottom_light: StandardMaterial3D = null
	var body_mi: MeshInstance3D = null
	var autonomous: bool = false
	const PROP_SPIN_SPEED: float = 155.0

	func _process(delta: float) -> void:
		if autonomous:
			spin_propellers(delta, 1.0)

	func spin_propellers(delta: float, throttle: float = 1.0) -> void:
		var t: float = clampf(throttle, 0.0, 1.0)
		var speed_mult: float = 0.18 + t * 0.82
		for i in range(props.size()):
			var dir: float = 1.0 if (i == 0 or i == 3) else -1.0
			if is_instance_valid(props[i]):
				props[i].rotation.y += PROP_SPIN_SPEED * speed_mult * dir * delta

	func set_team_color(col: Color) -> void:
		if simple_mat != null:
			simple_mat.set_shader_parameter("team_color", col)
		if mat_team:
			if body_mi != null:
				DroneCinewhoopMeshScript.apply_team_color_to_mat(mat_team, col)
			else:
				mat_team.albedo_color = col
				mat_team.emission = Color(col.r * 0.55, col.g * 0.55, col.b * 0.55)
				mat_team.emission_energy_multiplier = 1.1

	func set_dead_visual(dead: bool) -> void:
		if simple_mat != null:
			simple_mat.set_shader_parameter("is_dead", dead)
			return
		if body_mi != null:
			DroneCinewhoopMeshScript.apply_dead_materials(body_mi, props, dead, mat_team)
			return
		if dead:
			if mat_team:
				mat_team.albedo_color = Color(0.35, 0.35, 0.35)
				mat_team.emission_enabled = false
			if mat_carbon:
				mat_carbon.albedo_color = Color(0.20, 0.20, 0.22)
			if mat_bottom_light:
				mat_bottom_light.emission_enabled = false
		else:
			if mat_team:
				mat_team.emission_enabled = true
			if mat_carbon:
				mat_carbon.albedo_color = Color(0.12, 0.12, 0.13)
			if mat_bottom_light:
				mat_bottom_light.emission_enabled = true

# DroneModelRoot is now in scripts/drone/drone_model_root.gd (class_name DroneModelRoot)
# Вынесен из inner class для корректной работы has_method() в Godot 4 headless

# ══════════════════════════════════════════════════════════════════════════════
# Декоративный 3D-эффект взрыва дрона (без коллизии)
# ══════════════════════════════════════════════════════════════════════════════
class _DroneExplosionFx:
	extends Node3D

	static var _shared_core_mesh: SphereMesh = null
	static var _shared_ring_mesh: TorusMesh = null
	static var _shared_debris_mesh: BoxMesh = null
	static var _shared_debris_mat: StandardMaterial3D = null

	var _time: float = 0.0
	const DURATION: float = 0.65

	var _core_mi: MeshInstance3D = null
	var _core_mat: StandardMaterial3D = null
	var _ring_mi: MeshInstance3D = null
	var _ring_mat: StandardMaterial3D = null
	var _light: OmniLight3D = null
	var _debris_mmi: MultiMeshInstance3D = null
	var _debris_mm: MultiMesh = null
	var _debris: Array[Dictionary] = []

	static func _ensure_shared_meshes() -> void:
		if _shared_core_mesh == null:
			_shared_core_mesh = SphereMesh.new()
			_shared_core_mesh.radius = 0.35
			_shared_core_mesh.height = 0.70
			_shared_core_mesh.radial_segments = 16
			_shared_core_mesh.rings = 8
		if _shared_ring_mesh == null:
			_shared_ring_mesh = TorusMesh.new()
			_shared_ring_mesh.inner_radius = 0.45
			_shared_ring_mesh.outer_radius = 0.65
			_shared_ring_mesh.rings = 20
			_shared_ring_mesh.ring_segments = 10
		if _shared_debris_mesh == null:
			_shared_debris_mesh = BoxMesh.new()
			_shared_debris_mesh.size = Vector3.ONE
		if _shared_debris_mat == null:
			_shared_debris_mat = StandardMaterial3D.new()
			_shared_debris_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_shared_debris_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_shared_debris_mat.vertex_color_use_as_albedo = true
			_shared_debris_mat.albedo_color = Color.WHITE

	func _ready() -> void:
		top_level = true
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_ensure_shared_meshes()

		var ss: Node = get_node_or_null("/root/SettingsService")
		var low_gpu: bool = bool(ss.is_low_gpu_mode()) if (ss and ss.has_method("is_low_gpu_mode")) else false

		# 1. Вспышка света (пропускается на Киберспорте/Низких для экономии кластерного прохода)
		if not low_gpu:
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.65, 0.2)
			_light.light_energy = 6.0
			_light.omni_range = 9.0
			add_child(_light)

		# 2. Огненное ядро
		_core_mat = StandardMaterial3D.new()
		_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_core_mat.albedo_color = Color(1.0, 0.55, 0.08, 0.95)
		_core_mi = MeshInstance3D.new()
		_core_mi.mesh = _shared_core_mesh
		_core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_core_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_core_mi.material_override = _core_mat
		_core_mi.scale = Vector3(0.2, 0.2, 0.2)
		add_child(_core_mi)

		# 3. Ударное кольцо
		_ring_mat = StandardMaterial3D.new()
		_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ring_mat.albedo_color = Color(1.0, 0.85, 0.25, 0.85)
		_ring_mi = MeshInstance3D.new()
		_ring_mi.mesh = _shared_ring_mesh
		_ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_ring_mi.material_override = _ring_mat
		_ring_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_ring_mi.scale = Vector3(0.3, 0.3, 0.3)
		add_child(_ring_mi)

		# 4. Разлетающиеся обломки/искры в одном MultiMeshInstance3D (1 draw call)
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var debris_count: int = 6 if low_gpu else 14

		_debris_mm = MultiMesh.new()
		_debris_mm.transform_format = MultiMesh.TRANSFORM_3D
		_debris_mm.use_colors = true
		_debris_mm.mesh = _shared_debris_mesh
		_debris_mm.instance_count = debris_count

		_debris_mmi = MultiMeshInstance3D.new()
		_debris_mmi.name = "DebrisMultiMesh"
		_debris_mmi.multimesh = _debris_mm
		_debris_mmi.material_override = _shared_debris_mat
		_debris_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_debris_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_debris_mmi.custom_aabb = AABB(Vector3(-8.0, -8.0, -8.0), Vector3(16.0, 16.0, 16.0))
		add_child(_debris_mmi)

		for i in range(debris_count):
			var sz: float = rng.randf_range(0.03, 0.07)
			var is_spark: bool = rng.randf() > 0.4
			var base_col := Color(1.0, 0.65, 0.1, 0.95) if is_spark else Color(0.18, 0.18, 0.20, 0.95)
			_debris_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sz, sz, sz)), Vector3.ZERO))
			_debris_mm.set_instance_color(i, base_col)

			var dir := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.3, 1.2), rng.randf_range(-1.0, 1.0)).normalized()
			var speed: float = rng.randf_range(4.5, 9.5)
			var axis := Vector3(rng.randf(), rng.randf(), rng.randf()).normalized()
			_debris.append({
				"pos": Vector3.ZERO,
				"vel": dir * speed,
				"axis": axis,
				"angle": 0.0,
				"rot_speed": rng.randf_range(5.0, 15.0),
				"scale": sz,
				"color": base_col,
			})

	func _process(delta: float) -> void:
		_time += delta
		if _time >= DURATION:
			queue_free()
			return

		# Анимация вспышки света
		if _light:
			_light.light_energy = maxf(0.0, (1.0 - _time / 0.30) * 6.0)

		# Анимация огненного ядра
		if _core_mi and _core_mat:
			var p = clampf(_time / 0.35, 0.0, 1.0)
			var sc = lerpf(0.2, 1.25, sin(p * PI * 0.5))
			_core_mi.scale = Vector3(sc, sc, sc)
			_core_mat.albedo_color.a = (1.0 - p) * 0.95

		# Анимация ударного кольца
		if _ring_mi and _ring_mat:
			var pr = clampf(_time / 0.45, 0.0, 1.0)
			var r_sc = lerpf(0.3, 2.2, pow(pr, 0.4))
			_ring_mi.scale = Vector3(r_sc, r_sc, r_sc)
			_ring_mat.albedo_color.a = (1.0 - pr) * 0.85

		# Анимация осколков в MultiMesh
		if _debris_mm == null:
			return
		var p_deb: float = clampf(_time / DURATION, 0.0, 1.0)
		var alpha_deb: float = 1.0 - p_deb
		for i in range(_debris.size()):
			var d: Dictionary = _debris[i]
			var vel: Vector3 = d["vel"]
			vel += Vector3(0.0, -8.0, 0.0) * delta
			d["vel"] = vel
			var pos: Vector3 = d["pos"] + vel * delta
			d["pos"] = pos
			var angle: float = float(d["angle"]) + float(d["rot_speed"]) * delta
			d["angle"] = angle
			var sz: float = float(d["scale"])
			var basis := Basis(d["axis"], angle).scaled(Vector3(sz, sz, sz))
			_debris_mm.set_instance_transform(i, Transform3D(basis, pos))
			var c: Color = d["color"]
			_debris_mm.set_instance_color(i, Color(c.r, c.g, c.b, c.a * alpha_deb))
