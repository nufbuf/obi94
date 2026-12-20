class_name CombatVfx
extends RefCounted

## CombatVfx: Лёгкие процедурные 3D-эффекты для дуэли (касание/килл) и выбивания мяча (дым).
## Использует MultiMeshInstance3D + общие низкополигональные меши и строгий лимит активных нод.

const MAX_ACTIVE_VFX: int = 8
const DUEL_FX_DURATION: float = 0.48
const SMOKE_FX_DURATION: float = 0.55
const FREEZE_FX_DURATION: float = 0.55

static var _shared_sphere_mesh: SphereMesh = null
static var _shared_ring_mesh: TorusMesh = null

static func _ensure_shared_meshes() -> void:
	if _shared_sphere_mesh == null:
		_shared_sphere_mesh = SphereMesh.new()
		_shared_sphere_mesh.radius = 0.5
		_shared_sphere_mesh.height = 1.0
		_shared_sphere_mesh.radial_segments = 8
		_shared_sphere_mesh.rings = 4
	if _shared_ring_mesh == null:
		_shared_ring_mesh = TorusMesh.new()
		_shared_ring_mesh.inner_radius = 0.78
		_shared_ring_mesh.outer_radius = 1.0
		_shared_ring_mesh.rings = 12
		_shared_ring_mesh.ring_segments = 6

static func _get_active_vfx_list(parent: Node) -> Array:
	var raw: Variant = parent.get_meta("_active_combat_vfx", [])
	var list: Array = raw if raw is Array else []
	var alive: Array = []
	for item in list:
		if is_instance_valid(item) and item is Node3D and not (item as Node3D).is_queued_for_deletion():
			alive.append(item)
	parent.set_meta("_active_combat_vfx", alive)
	return alive

static func _enforce_vfx_cap(parent: Node) -> void:
	var alive: Array = _get_active_vfx_list(parent)
	while alive.size() >= MAX_ACTIVE_VFX:
		var oldest: Node3D = alive.pop_front() as Node3D
		if oldest and is_instance_valid(oldest):
			oldest.queue_free()
	parent.set_meta("_active_combat_vfx", alive)

static func _register_vfx(parent: Node, fx: Node3D) -> void:
	var alive: Array = _get_active_vfx_list(parent)
	alive.append(fx)
	parent.set_meta("_active_combat_vfx", alive)

## Создать 3D-эффект касания/килла в дуэли (вспышка, ударное кольцо, радиальные искры)
static func spawn_duel_touch_kill(parent: Node, pos: Vector3) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	_ensure_shared_meshes()
	_enforce_vfx_cap(parent)
	var fx := _DuelTouchKillFx.new()
	fx.name = "DuelTouchKillFx"
	fx.sphere_mesh = _shared_sphere_mesh
	fx.ring_mesh = _shared_ring_mesh
	fx.duration = DUEL_FX_DURATION
	parent.add_child(fx)
	if fx.is_inside_tree():
		fx.global_position = pos
	else:
		fx.position = pos
	_register_vfx(parent, fx)
	return fx

## Создать 3D-эффект облачка дыма и воздушной волны при выбивании мяча
static func spawn_ball_knockout_smoke(parent: Node, pos: Vector3, push_dir: Vector3 = Vector3.ZERO) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	_ensure_shared_meshes()
	_enforce_vfx_cap(parent)
	var fx := _BallKnockoutSmokeFx.new()
	fx.name = "BallKnockoutSmokeFx"
	fx.sphere_mesh = _shared_sphere_mesh
	fx.ring_mesh = _shared_ring_mesh
	fx.duration = SMOKE_FX_DURATION
	fx.push_dir = push_dir
	parent.add_child(fx)
	if fx.is_inside_tree():
		fx.global_position = pos
	else:
		fx.position = pos
	_register_vfx(parent, fx)
	return fx


## Создать 3D-эффект ледяной ударной волны и кристаллов при заморозке
static func spawn_freeze_burst(parent: Node, pos: Vector3) -> Node3D:
	return _spawn_freeze_vfx(parent, pos, false)


## Создать 3D-эффект раскола льда при разморозке
static func spawn_unfreeze_burst(parent: Node, pos: Vector3) -> Node3D:
	return _spawn_freeze_vfx(parent, pos, true)


static func _spawn_freeze_vfx(parent: Node, pos: Vector3, is_unfreeze: bool) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	_ensure_shared_meshes()
	_enforce_vfx_cap(parent)
	var fx := _FreezeBurstFx.new()
	fx.name = "UnfreezeBurstFx" if is_unfreeze else "FreezeBurstFx"
	fx.sphere_mesh = _shared_sphere_mesh
	fx.ring_mesh = _shared_ring_mesh
	fx.duration = FREEZE_FX_DURATION
	fx.is_unfreeze = is_unfreeze
	parent.add_child(fx)
	if fx.is_inside_tree():
		fx.global_position = pos
	else:
		fx.position = pos
	_register_vfx(parent, fx)
	return fx


class _DuelTouchKillFx:
	extends Node3D

	var sphere_mesh: SphereMesh = null
	var ring_mesh: TorusMesh = null
	var duration: float = 0.48
	var _time: float = 0.0
	var _light: OmniLight3D = null
	var _core_mi: MeshInstance3D = null
	var _core_mat: StandardMaterial3D = null
	var _ring_mi: MeshInstance3D = null
	var _ring_mat: StandardMaterial3D = null
	var _mm: MultiMesh = null
	var _sparks: Array[Dictionary] = []

	func _ready() -> void:
		top_level = true
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

		var ss: Node = get_node_or_null("/root/SettingsService")
		var low_gpu: bool = bool(ss.is_low_gpu_mode()) if (ss and ss.has_method("is_low_gpu_mode")) else false

		if not low_gpu:
			_light = OmniLight3D.new()
			_light.light_color = Color(0.45, 0.92, 1.0)
			_light.light_energy = 5.5
			_light.omni_range = 8.0
			add_child(_light)

		_core_mat = StandardMaterial3D.new()
		_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_core_mat.albedo_color = Color(1.0, 0.98, 0.85, 0.95)
		_core_mi = MeshInstance3D.new()
		_core_mi.mesh = sphere_mesh
		_core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_core_mi.material_override = _core_mat
		_core_mi.scale = Vector3(0.2, 0.2, 0.2)
		add_child(_core_mi)

		_ring_mat = StandardMaterial3D.new()
		_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ring_mat.albedo_color = Color(0.35, 0.95, 1.0, 0.92)
		_ring_mi = MeshInstance3D.new()
		_ring_mi.mesh = ring_mesh
		_ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring_mi.material_override = _ring_mat
		_ring_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_ring_mi.scale = Vector3(0.25, 0.25, 0.25)
		add_child(_ring_mi)

		var spark_count: int = 6 if low_gpu else 12
		var spark_mat := StandardMaterial3D.new()
		spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		spark_mat.vertex_color_use_as_albedo = true

		_mm = MultiMesh.new()
		_mm.transform_format = MultiMesh.TRANSFORM_3D
		_mm.use_colors = true
		_mm.instance_count = spark_count
		_mm.mesh = sphere_mesh

		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _mm
		mmi.material_override = spark_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

		var rng := RandomNumberGenerator.new()
		rng.randomize()
		for i in range(spark_count):
			var dir := Vector3(
				rng.randf_range(-1.0, 1.0),
				rng.randf_range(-0.6, 1.0),
				rng.randf_range(-1.0, 1.0)
			)
			if dir.length_squared() < 0.001:
				dir = Vector3.UP
			else:
				dir = dir.normalized()
			var speed: float = rng.randf_range(5.5, 11.5)
			var base_scale: float = rng.randf_range(0.11, 0.22)
			var col: Color = Color(0.42, 0.95, 1.0, 0.95) if (i % 2 == 0) else Color(1.0, 0.92, 0.55, 0.95)
			_sparks.append({
				"pos": Vector3.ZERO,
				"vel": dir * speed,
				"scale": base_scale,
				"color": col,
			})
			_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * base_scale), Vector3.ZERO))
			_mm.set_instance_color(i, col)

	func _process(delta: float) -> void:
		_time += delta
		if _time >= duration:
			queue_free()
			return

		if _light:
			_light.light_energy = maxf(0.0, (1.0 - _time / 0.22) * 5.5)

		if _core_mi and _core_mat:
			var pc: float = clampf(_time / 0.24, 0.0, 1.0)
			var sc: float = lerpf(0.2, 1.15, sin(pc * PI * 0.5))
			_core_mi.scale = Vector3(sc, sc, sc)
			_core_mat.albedo_color.a = (1.0 - pc) * 0.95

		if _ring_mi and _ring_mat:
			var pr: float = clampf(_time / 0.42, 0.0, 1.0)
			var r_sc: float = lerpf(0.25, 2.8, pow(pr, 0.45))
			_ring_mi.scale = Vector3(r_sc, r_sc, r_sc)
			_ring_mat.albedo_color.a = (1.0 - pr) * 0.92

		if _mm:
			var pf: float = clampf(_time / duration, 0.0, 1.0)
			var alpha: float = 1.0 - pf
			var damp: float = maxf(0.0, 1.0 - delta * 2.8)
			for i in range(_sparks.size()):
				var sp: Dictionary = _sparks[i]
				var vel: Vector3 = sp["vel"]
				vel *= damp
				var p: Vector3 = (sp["pos"] as Vector3) + vel * delta
				sp["vel"] = vel
				sp["pos"] = p
				var sc_sp: float = float(sp["scale"]) * lerpf(1.0, 0.3, pf)
				var col: Color = sp["color"]
				col.a = alpha * 0.95
				_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc_sp, sc_sp, sc_sp)), p))
				_mm.set_instance_color(i, col)


class _BallKnockoutSmokeFx:
	extends Node3D

	var sphere_mesh: SphereMesh = null
	var ring_mesh: TorusMesh = null
	var duration: float = 0.55
	var push_dir: Vector3 = Vector3.ZERO
	var _time: float = 0.0
	var _ring_mi: MeshInstance3D = null
	var _ring_mat: StandardMaterial3D = null
	var _mm: MultiMesh = null
	var _puffs: Array[Dictionary] = []

	func _ready() -> void:
		top_level = true
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

		var ss: Node = get_node_or_null("/root/SettingsService")
		var low_gpu: bool = bool(ss.is_low_gpu_mode()) if (ss and ss.has_method("is_low_gpu_mode")) else false

		_ring_mat = StandardMaterial3D.new()
		_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ring_mat.albedo_color = Color(0.92, 0.96, 1.0, 0.65)
		_ring_mi = MeshInstance3D.new()
		_ring_mi.mesh = ring_mesh
		_ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring_mi.material_override = _ring_mat
		_ring_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_ring_mi.scale = Vector3(0.2, 0.2, 0.2)
		add_child(_ring_mi)

		var puff_count: int = 5 if low_gpu else 9
		var smoke_mat := StandardMaterial3D.new()
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke_mat.vertex_color_use_as_albedo = true

		_mm = MultiMesh.new()
		_mm.transform_format = MultiMesh.TRANSFORM_3D
		_mm.use_colors = true
		_mm.instance_count = puff_count
		_mm.mesh = sphere_mesh

		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _mm
		mmi.material_override = smoke_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var dir_bias: Vector3 = push_dir.normalized() if push_dir.length_squared() > 0.001 else Vector3.ZERO
		for i in range(puff_count):
			var rand_dir := Vector3(
				rng.randf_range(-1.0, 1.0),
				rng.randf_range(-0.3, 0.9),
				rng.randf_range(-1.0, 1.0)
			)
			if rand_dir.length_squared() < 0.001:
				rand_dir = Vector3.UP
			else:
				rand_dir = rand_dir.normalized()
			var puff_dir: Vector3 = (rand_dir + dir_bias * 0.45).normalized()
			var start_pos: Vector3 = rand_dir * rng.randf_range(0.05, 0.22)
			var speed: float = rng.randf_range(2.4, 5.2)
			var shade: float = rng.randf_range(0.82, 0.94)
			var col := Color(shade, shade + 0.02, shade + 0.05, 0.78)
			var s_start: float = rng.randf_range(0.20, 0.30)
			var s_end: float = rng.randf_range(0.62, 0.85)
			_puffs.append({
				"pos": start_pos,
				"vel": puff_dir * speed + Vector3(0.0, 0.8, 0.0),
				"s_start": s_start,
				"s_end": s_end,
				"color": col,
			})
			_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(s_start, s_start, s_start)), start_pos))
			_mm.set_instance_color(i, col)

	func _process(delta: float) -> void:
		_time += delta
		if _time >= duration:
			queue_free()
			return

		if _ring_mi and _ring_mat:
			var pr: float = clampf(_time / 0.32, 0.0, 1.0)
			var r_sc: float = lerpf(0.2, 2.1, pow(pr, 0.45))
			_ring_mi.scale = Vector3(r_sc, r_sc, r_sc)
			_ring_mat.albedo_color.a = (1.0 - pr) * 0.65

		if _mm:
			var pf: float = clampf(_time / duration, 0.0, 1.0)
			var alpha: float = (1.0 - pf) * (1.0 - pf) * 0.78
			var damp: float = maxf(0.0, 1.0 - delta * 3.6)
			var grow_t: float = sin(pf * PI * 0.5)
			for i in range(_puffs.size()):
				var pf_data: Dictionary = _puffs[i]
				var vel: Vector3 = pf_data["vel"]
				vel *= damp
				vel.y += 0.9 * delta
				var p: Vector3 = (pf_data["pos"] as Vector3) + vel * delta
				pf_data["vel"] = vel
				pf_data["pos"] = p
				var sc_p: float = lerpf(float(pf_data["s_start"]), float(pf_data["s_end"]), grow_t)
				var col: Color = pf_data["color"]
				col.a = alpha
				_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc_p, sc_p, sc_p)), p))
				_mm.set_instance_color(i, col)


class _FreezeBurstFx:
	extends Node3D

	var sphere_mesh: SphereMesh = null
	var ring_mesh: TorusMesh = null
	var duration: float = 0.55
	var is_unfreeze: bool = false
	var _time: float = 0.0
	var _core_mi: MeshInstance3D = null
	var _core_mat: StandardMaterial3D = null
	var _ring_mi: MeshInstance3D = null
	var _ring_mat: StandardMaterial3D = null
	var _mm: MultiMesh = null
	var _shards: Array[Dictionary] = []

	func _ready() -> void:
		top_level = true
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

		var ss: Node = get_node_or_null("/root/SettingsService")
		var low_gpu: bool = bool(ss.is_low_gpu_mode()) if (ss and ss.has_method("is_low_gpu_mode")) else false

		_core_mat = StandardMaterial3D.new()
		_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_core_mat.albedo_color = Color(0.75, 1.0, 0.92, 0.92) if is_unfreeze else Color(0.88, 0.98, 1.0, 0.92)
		_core_mi = MeshInstance3D.new()
		_core_mi.mesh = sphere_mesh
		_core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_core_mi.material_override = _core_mat
		_core_mi.scale = Vector3(0.35, 0.35, 0.35)
		add_child(_core_mi)

		_ring_mat = StandardMaterial3D.new()
		_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ring_mat.albedo_color = Color(0.53, 1.0, 0.87, 0.92) if is_unfreeze else Color(0.26, 0.85, 1.0, 0.94)
		_ring_mi = MeshInstance3D.new()
		_ring_mi.mesh = ring_mesh
		_ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring_mi.material_override = _ring_mat
		_ring_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_ring_mi.scale = Vector3(0.35, 0.35, 0.35)
		add_child(_ring_mi)

		var shard_count: int = 6 if low_gpu else 12
		var shard_mat := StandardMaterial3D.new()
		shard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shard_mat.vertex_color_use_as_albedo = true

		_mm = MultiMesh.new()
		_mm.transform_format = MultiMesh.TRANSFORM_3D
		_mm.use_colors = true
		_mm.instance_count = shard_count
		_mm.mesh = sphere_mesh

		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _mm
		mmi.material_override = shard_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

		var rng := RandomNumberGenerator.new()
		rng.randomize()
		for i in range(shard_count):
			var ang: float = TAU * float(i) / float(shard_count) + rng.randf_range(-0.18, 0.18)
			var elev: float = rng.randf_range(-0.45, 0.75)
			var dir := Vector3(cos(ang), elev, sin(ang)).normalized()
			var speed: float = rng.randf_range(6.0, 12.0)
			var base_s: float = rng.randf_range(0.14, 0.24)
			var col: Color
			if is_unfreeze:
				col = Color(0.55, 1.0, 0.88, 0.95) if (i % 2 == 0) else Color(1.0, 1.0, 1.0, 0.95)
			else:
				col = Color(0.28, 0.86, 1.0, 0.95) if (i % 2 == 0) else Color(0.86, 0.98, 1.0, 0.95)
			var up_ref: Vector3 = Vector3.FORWARD if absf(dir.dot(Vector3.UP)) > 0.9 else Vector3.UP
			var right_v: Vector3 = dir.cross(up_ref).normalized()
			var fwd_v: Vector3 = right_v.cross(dir).normalized()
			var shard_basis := Basis(right_v, dir, fwd_v).orthonormalized()
			_shards.append({
				"pos": dir * 0.35,
				"vel": dir * speed,
				"scale": base_s,
				"basis": shard_basis,
				"color": col,
			})
			var sc_vec := Vector3(base_s * 0.55, base_s * 1.9, base_s * 0.55)
			_mm.set_instance_transform(i, Transform3D(shard_basis.scaled(sc_vec), dir * 0.35))
			_mm.set_instance_color(i, col)

	func _process(delta: float) -> void:
		_time += delta
		if _time >= duration:
			queue_free()
			return

		if _core_mi and _core_mat:
			var pc: float = clampf(_time / 0.26, 0.0, 1.0)
			var sc: float = lerpf(0.35, 1.65, sin(pc * PI * 0.5))
			_core_mi.scale = Vector3(sc, sc, sc)
			_core_mat.albedo_color.a = (1.0 - pc) * 0.90

		if _ring_mi and _ring_mat:
			var pr: float = clampf(_time / 0.48, 0.0, 1.0)
			var r_sc: float = lerpf(0.35, 3.3, pow(pr, 0.45))
			_ring_mi.scale = Vector3(r_sc, r_sc, r_sc)
			_ring_mat.albedo_color.a = (1.0 - pr) * 0.92

		if _mm:
			var pf: float = clampf(_time / duration, 0.0, 1.0)
			var alpha: float = (1.0 - pf) * 0.95
			var damp: float = maxf(0.0, 1.0 - delta * 3.0)
			for i in range(_shards.size()):
				var sh: Dictionary = _shards[i]
				var vel: Vector3 = sh["vel"]
				vel *= damp
				var p: Vector3 = (sh["pos"] as Vector3) + vel * delta
				sh["vel"] = vel
				sh["pos"] = p
				var s_cur: float = float(sh["scale"]) * lerpf(1.0, 0.35, pf)
				var sc_vec := Vector3(s_cur * 0.55, s_cur * 1.9, s_cur * 0.55)
				var col: Color = sh["color"]
				col.a = alpha
				_mm.set_instance_transform(i, Transform3D((sh["basis"] as Basis).scaled(sc_vec), p))
				_mm.set_instance_color(i, col)
