extends Node3D
## Визуальная модель гоночного FPV-дрона (стиль 5" freestyle/race quad).
##
## Структура:
##   - X-образная рама (4 луча + нижняя пластина)
##   - Центральный корпус (канопа) с батарейным отсеком
##   - 4 мотора на концах лучей
##   - 4 пропеллера (2 лопасти каждый)
##   - Курсовая FPV-камера (угол наклона 25 градусов)
##   - Антенна
##   - Командная раскраска акцентных деталей

# Ссылки на пропеллеры для вращения
var props: Array = []

# Командный материал (меняется при set_team_color)
var mat_team: StandardMaterial3D = null

# Нейтральные материалы
var _mat_carbon: StandardMaterial3D = null
var _mat_motor: StandardMaterial3D = null
var _mat_cam: StandardMaterial3D = null

# Массив MeshInstance3D окрашенных командным цветом
var _team_meshes: Array = []

# Угловая скорость вращения пропеллеров (рад/с)
const PROP_SPIN_SPEED: float = 25.0

func _ready() -> void:
	_build_materials()
	_build_frame()
	_build_canopy()
	_build_battery()
	_build_motors_and_props()
	_build_camera_mount()
	_build_antenna()

# ---------------------------------------------------------------------------
# Материалы
# ---------------------------------------------------------------------------

func _build_materials() -> void:
	# Карбон (рама, нижняя пластина)
	_mat_carbon = StandardMaterial3D.new()
	_mat_carbon.albedo_color = Color(0.08, 0.08, 0.10)
	_mat_carbon.metallic = 0.0
	_mat_carbon.roughness = 0.55

	# Мотор (тёмный металл)
	_mat_motor = StandardMaterial3D.new()
	_mat_motor.albedo_color = Color(0.12, 0.12, 0.14)
	_mat_motor.metallic = 0.85
	_mat_motor.roughness = 0.3

	# FPV-камера (чёрный пластик)
	_mat_cam = StandardMaterial3D.new()
	_mat_cam.albedo_color = Color(0.06, 0.06, 0.07)
	_mat_cam.metallic = 0.0
	_mat_cam.roughness = 0.8

	# Командный цвет (акцент) — начальный синий, меняется через set_team_color
	mat_team = StandardMaterial3D.new()
	mat_team.albedo_color = Color(0.15, 0.60, 1.00)
	mat_team.metallic = 0.2
	mat_team.roughness = 0.35
	mat_team.emission_enabled = true
	mat_team.emission = Color(0.08, 0.33, 0.55)
	mat_team.emission_energy_multiplier = 0.9

func _add_mi(mesh: Mesh, mat: Material, pos: Vector3,
		rot_deg: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = sc
	mi.layers = 4
	add_child(mi)
	return mi

# ---------------------------------------------------------------------------
# Рама (нижняя пластина + 4 луча X-конфигурации)
# ---------------------------------------------------------------------------

func _build_frame() -> void:
	# Нижняя пластина
	var plate := BoxMesh.new()
	plate.size = Vector3(0.19, 0.008, 0.14)
	_add_mi(plate, _mat_carbon, Vector3(0.0, -0.012, 0.0))

	# 4 луча X-конфигурации
	_make_arm(Vector3(-0.105, 0.0,  0.075), -45.0)  # FL
	_make_arm(Vector3( 0.105, 0.0,  0.075),  45.0)  # FR
	_make_arm(Vector3(-0.105, 0.0, -0.075),  45.0)  # RL
	_make_arm(Vector3( 0.105, 0.0, -0.075), -45.0)  # RR

func _make_arm(tip_pos: Vector3, yaw_deg: float) -> void:
	var arm := BoxMesh.new()
	arm.size = Vector3(0.022, 0.010, 0.145)
	var mi := MeshInstance3D.new()
	mi.mesh = arm
	mi.material_override = _mat_carbon
	mi.position = tip_pos * 0.5
	mi.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	mi.layers = 4
	add_child(mi)

# ---------------------------------------------------------------------------
# Канопа (командный цвет)
# ---------------------------------------------------------------------------

func _build_canopy() -> void:
	var cap := CapsuleMesh.new()
	cap.radius = 0.046
	cap.height = 0.12
	var mi := _add_mi(cap, mat_team, Vector3(0.0, 0.028, 0.0), Vector3(90.0, 0.0, 0.0))
	_team_meshes.append(mi)

	var top := CapsuleMesh.new()
	top.radius = 0.040
	top.height = 0.055
	var mi2 := _add_mi(top, mat_team, Vector3(0.0, 0.052, 0.0),
			Vector3(90.0, 0.0, 0.0), Vector3(1.0, 1.0, 0.55))
	_team_meshes.append(mi2)

# ---------------------------------------------------------------------------
# Батарейный отсек с командными полосами
# ---------------------------------------------------------------------------

func _build_battery() -> void:
	var bat := BoxMesh.new()
	bat.size = Vector3(0.145, 0.028, 0.072)
	_add_mi(bat, _mat_carbon, Vector3(0.0, 0.018, 0.045))

	# Боковые полосы командного цвета
	for sx in [-0.074, 0.074]:
		var stripe := BoxMesh.new()
		stripe.size = Vector3(0.003, 0.032, 0.074)
		var smi := _add_mi(stripe, mat_team, Vector3(sx, 0.018, 0.045))
		_team_meshes.append(smi)

# ---------------------------------------------------------------------------
# Моторы и пропеллеры
# ---------------------------------------------------------------------------

const MOTOR_POSITIONS: Array = [
	Vector3(-0.105,  0.0,  0.075),   # FL
	Vector3( 0.105,  0.0,  0.075),   # FR
	Vector3(-0.105,  0.0, -0.075),   # RL
	Vector3( 0.105,  0.0, -0.075),   # RR
]

func _build_motors_and_props() -> void:
	for i in range(4):
		var mpos: Vector3 = MOTOR_POSITIONS[i]
		_build_motor(mpos)
		var prop := _build_prop(mpos + Vector3(0.0, 0.016, 0.0), i)
		props.append(prop)

func _build_motor(pos: Vector3) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.018
	cyl.bottom_radius = 0.020
	cyl.height = 0.022
	_add_mi(cyl, _mat_motor, pos + Vector3(0.0, 0.004, 0.0))

	var flange := CylinderMesh.new()
	flange.top_radius = 0.022
	flange.bottom_radius = 0.022
	flange.height = 0.005
	_add_mi(flange, _mat_motor, pos + Vector3(0.0, -0.005, 0.0))

func _build_prop(pos: Vector3, idx: int) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "Prop%d" % idx
	pivot.position = pos
	add_child(pivot)

	# Ступица пропеллера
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

	# 2 лопасти (двухлопастной пропеллер)
	for b in range(2):
		var blade := _make_blade()
		blade.rotation_degrees.y = b * 90.0
		pivot.add_child(blade)
		_team_meshes.append(blade)

	return pivot

func _make_blade() -> MeshInstance3D:
	var blade_mesh := BoxMesh.new()
	blade_mesh.size = Vector3(0.125, 0.004, 0.022)
	var mi := MeshInstance3D.new()
	mi.mesh = blade_mesh
	mi.material_override = mat_team
	mi.layers = 4
	# Небольшой угол атаки
	mi.rotation_degrees = Vector3(0.0, 0.0, 4.0)
	return mi

# ---------------------------------------------------------------------------
# FPV-камера на кронштейне (наклон 25 градусов)
# ---------------------------------------------------------------------------

func _build_camera_mount() -> void:
	# Кронштейн
	var bracket := BoxMesh.new()
	bracket.size = Vector3(0.018, 0.042, 0.010)
	_add_mi(bracket, _mat_carbon, Vector3(0.0, 0.022, -0.056))

	# Корпус камеры (наклонён вперёд)
	var cam_body := BoxMesh.new()
	cam_body.size = Vector3(0.024, 0.020, 0.028)
	_add_mi(cam_body, _mat_cam, Vector3(0.0, 0.030, -0.060), Vector3(25.0, 0.0, 0.0))

	# Линза
	var lens := CylinderMesh.new()
	lens.top_radius = 0.009
	lens.bottom_radius = 0.009
	lens.height = 0.004
	_add_mi(lens, _mat_motor, Vector3(0.0, 0.030, -0.075), Vector3(90.0, 0.0, 0.0))

# ---------------------------------------------------------------------------
# Антенна с кончиком командного цвета
# ---------------------------------------------------------------------------

func _build_antenna() -> void:
	# TZ v0.9 §8.2: Лишняя вертикальная палочка (антенна) удалена
	pass

# ---------------------------------------------------------------------------
# Командная раскраска
# ---------------------------------------------------------------------------

func set_team_color(col: Color) -> void:
	if not mat_team:
		return
	mat_team.albedo_color = col
	mat_team.emission = Color(col.r * 0.55, col.g * 0.55, col.b * 0.55)
	mat_team.emission_energy_multiplier = 1.1

# ---------------------------------------------------------------------------
# Анимация пропеллеров
# ---------------------------------------------------------------------------

## Вызывается из drone.gd каждый физический кадр.
## throttle: 0.0 (стоит) .. 1.0 (полный газ)
func spin_propellers(delta: float, throttle: float = 1.0) -> void:
	# Минимальное холостое вращение при армировании + зависимость от газа
	var speed_mult: float = 0.25 + throttle * 0.75
	# FL/RR — по часовой, FR/RL — против часовой (стандарт X-quad)
	for i in range(props.size()):
		var dir: float = 1.0 if (i == 0 or i == 3) else -1.0
		props[i].rotation.y += PROP_SPIN_SPEED * speed_mult * dir * delta

func _process(delta: float) -> void:
	# Автономное вращение при предпросмотре вне drone.gd
	spin_propellers(delta, 1.0)
