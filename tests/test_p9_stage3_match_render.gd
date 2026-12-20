extends SceneTree

# ==============================================================================
# test_p9_stage3_match_render.gd:
# Тест Этапа 3 П9 — рендер матча 4v4 / 5v5:
# - DroneModelBuilder.build_simple(): 1 меш, 1 surface (1 draw call), BodyMesh/props/mat_team/apply_team_outline
# - RemoteDroneProxy: гибридный LOD (< 18 м cinewhoop, >= 18 м 1-мешевый LOD) и xray_mesh без теней/GI
# - _DroneExplosionFx: осколки через 1 MultiMeshInstance3D
# - DroneTrail: режимы качества по пресету и отключение на Картошке без удаления ноды
# - test_arena: cast_shadow = OFF / gi_mode = DISABLED на статике, Torus 32x16, 1 меш туннеля + 16 коллизий
# - football_ball.tscn: SphereMesh 24x12, OmniLight3D и emission сохранены
# - shaders/lens_fisheye.gdshader: filter_linear вместо filter_linear_mipmap
# ==============================================================================

const DroneModelBuilderScript := preload("res://scripts/drone/drone_model_builder.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const DroneTrailScript := preload("res://scripts/drone_trail.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")

var _failed: int = 0
var _cleanup: Array[Node] = []


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_failed += 1


func _check(cond: bool, msg: String) -> bool:
	if cond:
		return true
	_fail(msg)
	return false


func _free_all() -> void:
	for n in _cleanup:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup.clear()


func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   P9 STAGE 3: MATCH RENDER, LOD, TRAILS & ARENA TEST")
	print("=".repeat(60))
	call_deferred("_run")


func _run() -> void:
	await process_frame

	# 1. DroneModelBuilder.build_simple() (1 draw call, BodyMesh/props/mat_team/apply_team_outline)
	var simple := DroneModelBuilderScript.build_simple("hybrid")
	_cleanup.append(simple)
	if not _check(simple != null, "build_simple must return Node3D"):
		_finish()
		return
	var body_mi := simple.get_node_or_null("BodyMesh") as MeshInstance3D
	_check(body_mi != null, "build_simple must preserve BodyMesh child")
	if body_mi != null:
		_check(body_mi.mesh != null and body_mi.mesh.get_surface_count() == 1, "build_simple BodyMesh must have 1 surface (1 draw call)")
		_check(body_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "build_simple cast_shadow must be OFF")
		_check(body_mi.gi_mode == GeometryInstance3D.GI_MODE_DISABLED, "build_simple gi_mode must be DISABLED")
		_check(body_mi.layers == 4, "build_simple layers must stay 4")
	_check(simple.has_meta("props") and simple.get_meta("props") is Array, "build_simple must preserve props meta")
	_check(simple.has_meta("mat_team") and simple.get_meta("mat_team") != null, "build_simple must preserve mat_team meta")
	DroneModelBuilderScript.apply_team_outline(simple, "orange")
	if body_mi != null and body_mi.material_override != null:
		_check(body_mi.material_override.next_pass == null, "apply_team_outline must not add extra pass on BodyMesh")
	simple.set_team_color(Color(1.0, 0.5, 0.1))
	simple.set_dead_visual(true)
	simple.set_dead_visual(false)

	var cine_noblur := DroneModelBuilderScript.build_cinewhoop("hybrid", false, false)
	_cleanup.append(cine_noblur)
	var prop0 := cine_noblur.get_node_or_null("Prop_0") as MeshInstance3D
	_check(prop0 != null and prop0.mesh != null and prop0.mesh.get_surface_count() == 3, "build_cinewhoop without blur must omit PROP_SURF_BLUR (3 surfaces)")
	print("  ✅ DroneModelBuilder simple LOD & noblur props verified")

	# 2. RemoteDroneProxy hybrid LOD & xray_mesh
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.0, 5.0)
	root.add_child(cam)
	_cleanup.append(cam)
	cam.current = true

	var proxy := RemoteDroneProxyScript.new()
	proxy.position = Vector3.ZERO
	root.add_child(proxy)
	_cleanup.append(proxy)
	proxy.set_player_info(42, "BotLOD", "blue", "hybrid", true)

	_check(proxy.xray_mesh != null, "RemoteDroneProxy must have xray_mesh")
	if proxy.xray_mesh != null:
		_check(proxy.xray_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "xray_mesh cast_shadow must be OFF")
		_check(proxy.xray_mesh.gi_mode == GeometryInstance3D.GI_MODE_DISABLED, "xray_mesh gi_mode must be DISABLED")

	proxy._process(0.016)
	_check(not proxy._is_far_lod, "Proxy at 5m (< 18m) must use near cinewhoop LOD")
	_check(proxy._near_model != null and proxy._near_model.visible and proxy._far_model != null and not proxy._far_model.visible, "Near model visible and far model hidden at 5m")

	cam.position = Vector3(0.0, 0.0, 22.0)
	proxy._process(0.016)
	_check(proxy._is_far_lod, "Proxy at 22m (>= 18m) must switch to far 1-mesh LOD")
	_check(proxy._far_model != null and proxy._far_model.visible and proxy._near_model != null and not proxy._near_model.visible, "Far model visible and near model hidden at 22m")
	_check(proxy.drone_model == proxy._far_model, "drone_model must reference active far LOD")

	cam.position = Vector3(0.0, 0.0, 10.0)
	proxy._process(0.016)
	_check(not proxy._is_far_lod and proxy._near_model.visible and not proxy._far_model.visible, "Proxy returning to 10m (< 18m) must switch back to near LOD")
	print("  ✅ RemoteDroneProxy hybrid LOD & xray_mesh verified")

	# 3. _DroneExplosionFx MultiMeshInstance3D
	var fx_host := Node3D.new()
	root.add_child(fx_host)
	_cleanup.append(fx_host)
	var fx := DroneModelBuilderScript.spawn_explosion(fx_host, Vector3.ZERO, false)
	_check(fx != null, "spawn_explosion must return Node3D")
	if fx != null:
		var mmi_count: int = 0
		var mi_count: int = 0
		var debris_mmi: MultiMeshInstance3D = null
		for ch in fx.get_children():
			if ch is MultiMeshInstance3D:
				mmi_count += 1
				debris_mmi = ch as MultiMeshInstance3D
			elif ch is MeshInstance3D:
				mi_count += 1
		_check(mmi_count == 1, "Explosion FX must use 1 MultiMeshInstance3D for debris (got %d)" % mmi_count)
		_check(mi_count == 2, "Explosion FX must only have core + ring MeshInstance3D (got %d)" % mi_count)
		if debris_mmi != null:
			_check(debris_mmi.multimesh != null and debris_mmi.multimesh.instance_count >= 6, "Debris MultiMesh must contain debris instances")
	print("  ✅ _DroneExplosionFx MultiMesh verified")

	# 4. DroneTrail quality modes & Potato disable
	var ss := root.get_node_or_null("SettingsService")
	var saved_preset: int = int(ss.graphics_quality_preset) if (ss and "graphics_quality_preset" in ss) else 2
	var trail := DroneTrailScript.new()
	trail.name = "DroneTrail"
	root.add_child(trail)
	_cleanup.append(trail)
	_check(trail is GPUParticles3D, "DroneTrail must extend GPUParticles3D")
	_check(is_equal_approx(DroneTrailScript.TRAIL_LIFETIME, 0.70), "DroneTrail TRAIL_LIFETIME must remain 0.70")
	_check(DroneTrailScript.TRAIL_COLOR == Color(1.0, 1.0, 1.0, 0.80), "DroneTrail TRAIL_COLOR must remain white 0.80 alpha")

	if ss and "graphics_quality_preset" in ss:
		ss.graphics_quality_preset = 0 # LOW
		trail.apply_quality_preset()
		_check(trail._active_max_points < DroneTrailScript.MAX_POINTS and trail._linear_mode, "Low preset must reduce MAX_POINTS and enable linear_mode")

		ss.graphics_quality_preset = 5 # Potato
		trail.apply_quality_preset()
		_check(not trail.emitting and not trail.visible and is_instance_valid(trail), "Potato preset must disable emitting and visibility without removing DroneTrail")

		ss.graphics_quality_preset = saved_preset
		trail.apply_quality_preset()
		_check(trail.visible, "Restoring non-Potato preset must restore DroneTrail visibility")
	print("  ✅ DroneTrail preset scaling & Potato mode verified")

	# 5. TestArena static shadows/GI, Torus 32x16 & merged tunnel visual mesh + 16 collisions
	var arena_scene := load(GameRulesScript.MAP_PATH) as PackedScene
	_check(arena_scene != null, "test_arena/map.tscn must load")
	if arena_scene != null:
		var arena := arena_scene.instantiate() as Node3D
		root.add_child(arena)
		_cleanup.append(arena)
		await process_frame
		for slab_name in ["Floor", "Ceiling", "WallPosX", "WallNegX", "WallPosZ", "WallNegZ"]:
			var mi := arena.get_node_or_null("Geometry/%s/MeshInstance3D" % slab_name) as MeshInstance3D
			_check(mi != null, "Arena slab %s must have MeshInstance3D" % slab_name)
			if mi != null:
				_check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s cast_shadow must be OFF" % slab_name)
				_check(mi.gi_mode == GeometryInstance3D.GI_MODE_DISABLED, "%s gi_mode must be DISABLED" % slab_name)
		for g_name in ["Goal_blue", "Goal_orange"]:
			var ring_vis := arena.get_node_or_null("Goals/%s/RingVisual" % g_name) as MeshInstance3D
			var round_fr := arena.get_node_or_null("Goals/%s/CollarFront/RoundFrame" % g_name) as MeshInstance3D
			var tunnel_vis := arena.get_node_or_null("Goals/%s/PocketGeometry/TunnelVisualMesh" % g_name) as MeshInstance3D
			var pocket := arena.get_node_or_null("Goals/%s/PocketGeometry" % g_name)
			if _check(ring_vis != null and ring_vis.mesh is TorusMesh, "%s RingVisual must have TorusMesh" % g_name):
				var tm := ring_vis.mesh as TorusMesh
				_check(tm.rings == 32 and tm.ring_segments == 16, "%s RingVisual TorusMesh must be 32x16" % g_name)
				_check(ring_vis.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and ring_vis.gi_mode == GeometryInstance3D.GI_MODE_DISABLED, "%s RingVisual shadow/GI must be disabled" % g_name)
			if _check(round_fr != null and round_fr.mesh is TorusMesh, "%s RoundFrame must have TorusMesh" % g_name):
				var rm := round_fr.mesh as TorusMesh
				_check(rm.rings == 32 and rm.ring_segments == 16, "%s RoundFrame TorusMesh must be 32x16" % g_name)
				_check(round_fr.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and round_fr.gi_mode == GeometryInstance3D.GI_MODE_DISABLED, "%s RoundFrame shadow/GI must be disabled" % g_name)
			_check(tunnel_vis != null and tunnel_vis.mesh != null, "%s PocketGeometry must have merged TunnelVisualMesh" % g_name)
			if tunnel_vis != null:
				_check(tunnel_vis.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and tunnel_vis.gi_mode == GeometryInstance3D.GI_MODE_DISABLED, "%s TunnelVisualMesh shadow/GI must be disabled" % g_name)
			if pocket != null:
				var seg_bodies: int = 0
				var seg_meshes: int = 0
				for s_i in range(16):
					var sb := pocket.get_node_or_null("TunnelSeg_%d" % s_i) as StaticBody3D
					if sb != null and sb.get_node_or_null("CollisionShape3D") != null:
						seg_bodies += 1
						for ch in sb.get_children():
							if ch is MeshInstance3D:
								seg_meshes += 1
				_check(seg_bodies == 16, "%s must preserve all 16 TunnelSeg StaticBody3D collisions (got %d)" % [g_name, seg_bodies])
				_check(seg_meshes == 0, "%s TunnelSeg collision nodes must not carry separate MeshInstance3D" % g_name)
	print("  ✅ TestArena shadows/GI, Torus 32x16 & tunnel merge verified")

	# 6. football_ball.tscn
	var ball_scene := load("res://scenes/world/football_ball.tscn") as PackedScene
	_check(ball_scene != null, "football_ball.tscn must load")
	if ball_scene != null:
		var ball := ball_scene.instantiate() as Node3D
		_cleanup.append(ball)
		var ball_mi := ball.get_node_or_null("MeshInstance3D") as MeshInstance3D
		var ball_light := ball.get_node_or_null("OmniLight3D") as OmniLight3D
		_check(ball_light != null, "football_ball must keep OmniLight3D")
		if _check(ball_mi != null and ball_mi.mesh is SphereMesh, "football_ball MeshInstance3D must have SphereMesh"):
			var sm := ball_mi.mesh as SphereMesh
			_check(sm.radial_segments == 24 and sm.rings == 12, "football_ball SphereMesh must be 24x12")
			var mat := sm.material as StandardMaterial3D
			_check(mat != null and mat.emission_enabled, "football_ball material must keep emission enabled")
	print("  ✅ football_ball.tscn 24x12 mesh & lighting verified")

	# 7. lens_fisheye.gdshader
	var lens_shader := load("res://shaders/lens_fisheye.gdshader") as Shader
	_check(lens_shader != null, "lens_fisheye.gdshader must load")
	if lens_shader != null:
		_check(lens_shader.code.contains("filter_linear"), "lens_fisheye.gdshader must use filter_linear")
		_check(not lens_shader.code.contains("filter_linear_mipmap"), "lens_fisheye.gdshader must not use filter_linear_mipmap")
		var smat := ShaderMaterial.new()
		smat.shader = lens_shader
		_check(smat.shader == lens_shader, "lens_fisheye ShaderMaterial assigns cleanly")
	print("  ✅ lens_fisheye.gdshader filter_linear verified")

	_finish()


func _finish() -> void:
	_free_all()
	print("\n" + "=".repeat(60))
	if _failed == 0:
		print("🎉 ALL P9 STAGE 3 TESTS PASSED!")
		print("=".repeat(60))
		quit(0)
	else:
		printerr("❌ P9 STAGE 3 TESTS FAILED: %d error(s)" % _failed)
		print("=".repeat(60))
		quit(1)
