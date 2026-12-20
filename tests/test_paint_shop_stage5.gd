extends SceneTree

# ==============================================================================
# test_paint_shop_stage5.gd: Проверка Этапа 5 плана PLAN-paint-shop
#   5.1 [баг]: Гладкие нормали у сфер/цилиндров (unwrap_mesh_charts,
#              create_unwrapped_complex_mesh, _build_target_data can_reuse_uv),
#              UV dilation (padding + очистка мусора) и transparent RGB bleed
#              перед generate_mipmaps(), а также параметры SPECULAR/paint_roughness
#              в object_paint_layered.gdshader против бледности.
#   5.2:       Угол поворота текстуры основы (tex_rot 0..360°) в шейдерах,
#              TextureLib, CustomMapIO (вкл. MultiMesh и bp_pack/roundtrip .obimap)
#              и вкладке «Основа» PixelPainter.
# ==============================================================================

const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")
const PixelMeshUnwrap = preload("res://scripts/maps/painter/pixel_mesh_unwrap.gd")
const LAYERED_SHADER: Shader = preload("res://shaders/object_paint_layered.gdshader")
const SEAMLESS_SHADER: Shader = preload("res://shaders/object_seamless_tex.gdshader")

var _tmp_files: Array[String] = []
var _cleanup_nodes: Array[Node] = []


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()
	for fp in _tmp_files:
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fp))
	_tmp_files.clear()
	TextureLib.set_anti_pattern_allowed(true)
	TextureLib.set_textures({})
	TextureLib.clear_caches()
	PixelPainter.clear_session_history()


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _make_pattern_img(w: int, h: int, tint: Color) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var c := tint if ((x / 8 + y / 8) % 2 == 0) else tint.darkened(0.35)
			c.a = 1.0
			img.set_pixel(x, y, c)
	return img


func _check_sphere_smooth_normals(m: Mesh, label: String) -> bool:
	if not _check(m != null and m.get_surface_count() > 0, label + ": mesh is empty"):
		return false
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	if not _check(vs.size() >= 12 and ns.size() == vs.size(), label + ": normal array size mismatch"):
		return false
	var min_dot := 1.0
	for i in range(vs.size()):
		var v := vs[i]
		if v.length_squared() < 1e-6:
			continue
		var d := ns[i].normalized().dot(v.normalized())
		min_dot = minf(min_dot, d)
	return _check(min_dot > 0.985, "%s: sphere normals must be smooth radial (min_dot=%.4f)" % [label, min_dot])


func _check_cylinder_smooth_normals(m: Mesh, label: String) -> bool:
	if not _check(m != null and m.get_surface_count() > 0, label + ": mesh is empty"):
		return false
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	if not _check(vs.size() >= 12 and ns.size() == vs.size(), label + ": normal array size mismatch"):
		return false
	var side_checked := 0
	var min_dot := 1.0
	var max_ny := 0.0
	for i in range(vs.size()):
		var v := vs[i]
		if absf(ns[i].y) < 0.5:
			var r2 := Vector2(v.x, v.z)
			var n2 := Vector2(ns[i].x, ns[i].z)
			if r2.length_squared() > 1e-4 and n2.length_squared() > 1e-4:
				min_dot = minf(min_dot, n2.normalized().dot(r2.normalized()))
				max_ny = maxf(max_ny, absf(ns[i].y))
				side_checked += 1
	return _check(side_checked >= 12 and min_dot > 0.985 and max_ny < 0.05, "%s: cylinder side normals must be smooth radial (checked=%d, min_dot=%.4f, max_ny=%.4f)" % [label, side_checked, min_dot, max_ny])


func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   STAGE 5 PAINT SHOP VERIFICATION")
	print("=".repeat(60))

	# ------------------------------------------------------------------
	# Test 1: Гладкие нормали сфер и цилиндров после развёртки и переоткрытия
	# ------------------------------------------------------------------
	print("\n--- Test 1: Smooth normals on SphereMesh & CylinderMesh ---")
	var sp_default := SphereMesh.new()
	var sp_default_uw := PixelMeshUnwrap.unwrap_mesh_charts(sp_default, 256, true)
	if not _check_sphere_smooth_normals(sp_default_uw["mesh"] as Mesh, "unwrap_mesh_charts(SphereMesh)"):
		return

	var sp_mesh := CustomMapIO.make_mesh("sphere", Vector3.ONE)
	var sp_uw := PixelMeshUnwrap.unwrap_mesh_charts(sp_mesh, 256, true)
	if not _check_sphere_smooth_normals(sp_uw["mesh"] as Mesh, "unwrap_mesh_charts(sphere)"):
		return
	var sp_flat_uv := PixelMeshUnwrap.to_flat_uv(sp_uw["uvs"] as PackedVector2Array)
	var sp_rebuilt := PixelMeshUnwrap.create_unwrapped_complex_mesh("sphere", Vector3.ONE, sp_flat_uv)
	if not _check_sphere_smooth_normals(sp_rebuilt, "create_unwrapped_complex_mesh(sphere)"):
		return

	var cyl_mesh := CustomMapIO.make_mesh("column", Vector3.ONE)
	var cyl_uw := PixelMeshUnwrap.unwrap_mesh_charts(cyl_mesh, 256, true)
	if not _check_cylinder_smooth_normals(cyl_uw["mesh"] as Mesh, "unwrap_mesh_charts(column)"):
		return
	var cyl_flat_uv := PixelMeshUnwrap.to_flat_uv(cyl_uw["uvs"] as PackedVector2Array)
	var cyl_rebuilt := PixelMeshUnwrap.create_unwrapped_complex_mesh("column", Vector3.ONE, cyl_flat_uv)
	if not _check_cylinder_smooth_normals(cyl_rebuilt, "create_unwrapped_complex_mesh(column)"):
		return

	# Проверка ветки can_reuse_uv в PixelPainter даже если orig_mi имел старые плоские нормали
	var dummy_img := Image.create(int(sp_uw["img_w"]), int(sp_uw["img_h"]), false, Image.FORMAT_RGBA8)
	dummy_img.fill(Color(0.2, 0.4, 0.8, 1.0))
	var dummy_enc := CustomMapIO.encode_paint_image(dummy_img, "linear")
	var sp_faces := (sp_rebuilt as Mesh).get_faces()
	var flat_only_norms := PackedVector3Array()
	flat_only_norms.resize(sp_faces.size())
	for ti in range(int(sp_faces.size() / 3)):
		var fn := Plane(sp_faces[ti * 3], sp_faces[ti * 3 + 1], sp_faces[ti * 3 + 2]).normal
		flat_only_norms[ti * 3] = fn
		flat_only_norms[ti * 3 + 1] = fn
		flat_only_norms[ti * 3 + 2] = fn
	var stale_arr := []
	stale_arr.resize(Mesh.ARRAY_MAX)
	stale_arr[Mesh.ARRAY_VERTEX] = sp_faces
	stale_arr[Mesh.ARRAY_NORMAL] = flat_only_norms
	stale_arr[Mesh.ARRAY_TEX_UV] = sp_uw["uvs"]
	var stale_am := ArrayMesh.new()
	stale_am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stale_arr)
	var stale_node := Node3D.new()
	var stale_mi := MeshInstance3D.new()
	stale_mi.mesh = stale_am
	stale_node.add_child(stale_mi)
	_cleanup_nodes.append(stale_node)
	var stale_obj := {
		"type": "sphere",
		"pos": [0.0, 0.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0],
		"color": [1.0, 1.0, 1.0, 1.0],
		"paint_webp": str(dummy_enc["b64"]),
		"paint_uv": sp_flat_uv,
		"paint_layered": true,
		"paint_filter": "linear",
	}
	var host := Control.new()
	host.size = Vector2(1280, 720)
	root.add_child(host)
	_cleanup_nodes.append(host)
	var pp_sp := PixelPainter.new()
	host.add_child(pp_sp)
	pp_sp.setup_multi([stale_node], [stale_obj], {"textures": {}, "objects": [stale_obj]})
	_cleanup_nodes.append(pp_sp)
	await process_frame
	if not _check(pp_sp._targets.size() == 1, "PixelPainter must initialize sphere target"):
		return
	var td_sp: Dictionary = pp_sp._targets[0]
	if not _check_sphere_smooth_normals(td_sp["final_mesh"] as Mesh, "PixelPainter can_reuse_uv(sphere)"):
		return
	var uv_mask_sp = td_sp.get("uv_mask")
	var expected_mask_len := int(td_sp["img_w"]) * int(td_sp["img_h"])
	if not _check(uv_mask_sp is PackedByteArray and (uv_mask_sp as PackedByteArray).size() == expected_mask_len, "Sphere target must build uv_mask matching canvas size"):
		return
	var has_pad := false
	var has_inside := false
	for mv in (uv_mask_sp as PackedByteArray):
		if mv == 0:
			has_pad = true
		elif mv == 1:
			has_inside = true
	if not _check(has_pad and has_inside, "Sphere uv_mask must contain both padding (0) and chart interior (1)"):
		return
	print("  ✅ Test 1 PASS: Sphere/Cylinder smooth normals & uv_mask OK")

	# ------------------------------------------------------------------
	# Test 2: dilate_uv_padding & bleed_transparent_rgb + mipmaps
	# ------------------------------------------------------------------
	print("\n--- Test 2: UV padding dilation, transparent RGB bleed & mipmaps ---")
	var d_img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	d_img.fill(Color(0, 0, 0, 0))
	var d_mask := PackedByteArray()
	d_mask.resize(20 * 20)
	d_mask.fill(0)
	for py in range(6, 14):
		for px in range(6, 14):
			d_mask[py * 20 + px] = 1
			if px < 10:
				d_img.set_pixel(px, py, Color(0.9, 0.1, 0.1, 1.0))
	# Старый мусор в дальнем padding (0,0) (дистанция 6 px > radius 4) должен стереться
	d_img.set_pixel(0, 0, Color(0.0, 1.0, 0.0, 1.0))
	# И старый зелёный мусор у самого края (5,8) должен быть заменён красным от чарта, а не сохраниться зелёным
	d_img.set_pixel(5, 8, Color(0.0, 1.0, 0.0, 1.0))
	PixelMeshUnwrap.dilate_uv_padding(d_img, d_mask, 4)

	var trash_px := d_img.get_pixel(0, 0)
	var pad_near := d_img.get_pixel(5, 8)
	var pad_far4 := d_img.get_pixel(2, 8)
	var chart_unpainted := d_img.get_pixel(10, 8)
	if not _check(trash_px.a < 0.01, "Stale trash in far padding (0,0) must be cleared (a=%.3f)" % trash_px.a):
		return
	if not _check(pad_near.a > 0.99 and pad_near.r > 0.85 and pad_near.g < 0.15, "Stale padding 1px from painted chart edge must be replaced with chart bleed"):
		return
	if not _check(pad_far4.a > 0.99 and pad_far4.r > 0.85, "Padding within radius=4 must get RGBA bleed"):
		return
	if not _check(chart_unpainted.a < 0.01, "Unpainted chart interior (uv_mask==1) must remain transparent (a=%.3f)" % chart_unpainted.a):
		return

	var b_img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	b_img.fill(Color(0, 0, 0, 0))
	b_img.set_pixel(4, 4, Color(0.2, 0.8, 0.3, 1.0))
	PixelMeshUnwrap.bleed_transparent_rgb(b_img, 2)
	var bleed_px := b_img.get_pixel(5, 4)
	if not _check(bleed_px.a < 0.005 and bleed_px.g > 0.7 and bleed_px.r < 0.3, "bleed_transparent_rgb must keep alpha=0 while filling RGB (got %s)" % str(bleed_px)):
		return

	var b_enc := CustomMapIO.encode_paint_image(b_img, "linear")
	var b_tex := CustomMapIO.get_cached_paint_tex(str(b_enc.get("b64", "")), true)
	if not _check(b_tex != null and b_tex.get_image().has_mipmaps(), "get_cached_paint_tex must generate mipmaps"):
		return
	print("  ✅ Test 2 PASS: UV dilation, stale padding cleanup & RGB bleed OK")

	# ------------------------------------------------------------------
	# Test 3: Анти-бледность (SPECULAR и paint_roughness)
	# ------------------------------------------------------------------
	print("\n--- Test 3: Anti-paleness shader parameters ---")
	var mat_matte_obj := {
		"type": "block",
		"color": [1.0, 1.0, 1.0, 1.0],
		"paint_webp": str(dummy_enc["b64"]),
		"paint_filter": "linear",
		"paint_layered": true,
		"gloss": false,
	}
	var sm_matte := CustomMapIO.get_cached_layered_paint_material(mat_matte_obj, Color.WHITE, false, false)
	if not _check(sm_matte != null and sm_matte.shader == LAYERED_SHADER, "Layered shader material must build"):
		return
	if not _check(
		is_equal_approx(float(sm_matte.get_shader_parameter("paint_roughness")), 0.88)
		and is_equal_approx(float(sm_matte.get_shader_parameter("paint_specular")), 0.12)
		and is_equal_approx(float(sm_matte.get_shader_parameter("base_specular")), 0.5),
		"Matte layered material must set paint_roughness=0.88, paint_specular=0.12, base_specular=0.5"
	):
		return

	var mat_gloss_obj := mat_matte_obj.duplicate()
	mat_gloss_obj["gloss"] = true
	var sm_gloss := CustomMapIO.get_cached_layered_paint_material(mat_gloss_obj, Color.WHITE, false, false)
	if not _check(
		sm_gloss != null
		and is_equal_approx(float(sm_gloss.get_shader_parameter("paint_roughness")), 0.16)
		and is_equal_approx(float(sm_gloss.get_shader_parameter("paint_specular")), 0.75)
		and is_equal_approx(float(sm_gloss.get_shader_parameter("base_specular")), 0.85),
		"Gloss layered material must set paint_roughness=0.16, paint_specular=0.75, base_specular=0.85"
	):
		return
	print("  ✅ Test 3 PASS: Matte/Gloss SPECULAR & paint_roughness verified")

	# ------------------------------------------------------------------
	# Test 4: Угол поворота текстуры основы (tex_rot 0..360°)
	# ------------------------------------------------------------------
	print("\n--- Test 4: Base texture rotation (tex_rot 0..360°) ---")
	var tex_rec := TextureLib.build_from_image(_make_pattern_img(64, 64, Color(0.85, 0.35, 0.15)), "Кирпич Поворот", "Тест", 64, false)
	var tid := str(tex_rec.get("id", ""))
	if not _check(TextureLib.id_ok(tid), "Failed to build test TextureLib record"):
		return
	TextureLib.set_textures({tid: tex_rec})

	var m0 := TextureLib.get_object_material(tid, Color.WHITE, 0.5, false, 0.0, false, false, false, true, false, 0.0)
	var m45 := TextureLib.get_object_material(tid, Color.WHITE, 0.5, false, 0.0, false, false, false, true, false, 45.0)
	var m90 := TextureLib.get_object_material(tid, Color.WHITE, 0.5, false, 0.0, false, false, false, true, false, 90.0)
	var m360 := TextureLib.get_object_material(tid, Color.WHITE, 0.5, false, 0.0, false, false, false, true, false, 360.0)
	if not _check(m0 != null and m45 != null and m90 != null and m360 != null, "TextureLib.get_object_material failed"):
		return
	if not _check(m0.shader == SEAMLESS_SHADER and m45 != m90 and m0 == m360, "TextureLib material cache must separate rotations and normalize 360->0"):
		return
	if not _check(is_equal_approx(float(m45.get_shader_parameter("uv_rot")), 45.0) and is_equal_approx(float(m360.get_shader_parameter("uv_rot")), 0.0), "TextureLib uv_rot parameter mismatch"):
		return

	var lp_r0 := CustomMapIO.get_cached_layered_paint_material({
		"type": "block", "color": [1, 1, 1, 1], "tex_id": tid, "tex_rot": 0.0,
		"paint_webp": str(dummy_enc["b64"]), "paint_layered": true, "paint_filter": "linear",
	}, Color.WHITE, false, true)
	var lp_r135 := CustomMapIO.get_cached_layered_paint_material({
		"type": "block", "color": [1, 1, 1, 1], "tex_id": tid, "tex_rot": 135.0,
		"paint_webp": str(dummy_enc["b64"]), "paint_layered": true, "paint_filter": "linear",
	}, Color.WHITE, false, true)
	if not _check(lp_r0 != null and lp_r135 != null and lp_r0 != lp_r135 and is_equal_approx(float(lp_r135.get_shader_parameter("base_uv_rot")), 135.0), "Layered material cache must track base_uv_rot=135"):
		return

	# MultiMesh батчинг с разным tex_rot
	var mm_objs: Array = [
		{"type": "block", "pos": [0.0, 0.0, 0.0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1], "tex_id": tid, "tex_rot": 30.0},
		{"type": "block", "pos": [5.0, 0.0, 0.0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1], "tex_id": tid, "tex_rot": 60.0},
	]
	var mm_host := Node3D.new()
	root.add_child(mm_host)
	_cleanup_nodes.append(mm_host)
	var mm_rest: Array = []
	CustomMapIO._fast_build(mm_host, mm_objs, mm_rest, true)
	var rots_seen: Array[float] = []
	for ch in mm_host.get_children():
		if ch is MultiMeshInstance3D:
			var sm := (ch as MultiMeshInstance3D).material_override as ShaderMaterial
			if sm != null:
				rots_seen.append(float(sm.get_shader_parameter("uv_rot")))
	rots_seen.sort()
	if not _check(mm_rest.is_empty() and rots_seen.size() == 2 and is_equal_approx(rots_seen[0], 30.0) and is_equal_approx(rots_seen[1], 60.0), "MultiMesh batching must keep separate groups for tex_rot=30 and 60 (got %s)" % str(rots_seen)):
		return

	# Roundtrip .obimap и bp_pack
	var bp_obj := {"type": "block", "pos": [0, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1], "tex_id": tid, "tex_scale": 0.75, "tex_rot": 125.0}
	var bp_res := CustomMapIO.bp_pack("RotPart", [], [bp_obj], {})
	var bp_objs: Array = bp_res.get("objects", [])
	if not _check(bp_objs.size() == 1 and is_equal_approx(float((bp_objs[0] as Dictionary).get("tex_rot", 0.0)), 125.0), "bp_pack must preserve tex_rot"):
		return

	var tmp_map_path := "user://test_paint_shop_stage5_tmp.obimap"
	_tmp_files.append(tmp_map_path)
	var map_d := CustomMapIO.new_map("PaintShopStage5Test", "TestUser")
	map_d["textures"] = {tid: tex_rec}
	map_d["objects"] = [bp_obj.duplicate(true)]
	if not _check(CustomMapIO.write_map(tmp_map_path, map_d), "write_map failed for tex_rot test"):
		return
	var read_d := CustomMapIO.read_map(tmp_map_path)
	var rd_objs: Array = read_d.get("objects", [])
	if not _check(rd_objs.size() == 1 and is_equal_approx(float((rd_objs[0] as Dictionary).get("tex_rot", 0.0)), 125.0), "read_map must preserve tex_rot=125"):
		return

	# PixelPainter вкладка Основа: чтение tex_rot=75, изменение слайдера до 120, сохранение
	var box_n := Node3D.new()
	var box_mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0, 2.0, 2.0)
	box_mi.mesh = bm
	box_n.add_child(box_mi)
	_cleanup_nodes.append(box_n)
	var box_obj := {
		"type": "block", "pos": [0, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [0.8, 0.8, 0.8, 1.0],
		"tex_id": tid, "tex_scale": 0.5, "tex_rot": 75.0, "tex_random": false,
	}
	var pp_rot := PixelPainter.new()
	host.add_child(pp_rot)
	pp_rot.setup_multi([box_n], [box_obj], {"textures": {tid: tex_rec}, "objects": [box_obj]})
	_cleanup_nodes.append(pp_rot)
	await process_frame
	if not _check(pp_rot._slider_base_rot != null and is_equal_approx(pp_rot._slider_base_rot.value, 75.0), "Base rotation slider must initialize to tex_rot=75"):
		return
	var pm_rot := pp_rot._targets[0].get("prev_mat") as ShaderMaterial
	if not _check(pm_rot != null and is_equal_approx(float(pm_rot.get_shader_parameter("base_uv_rot")), 75.0), "Initial prev_mat base_uv_rot must be 75"):
		return

	TextureLib.set_anti_pattern_allowed(false)
	if not _check(pp_rot._chk_base_random != null and pp_rot._chk_base_random.text == "Случайный порядок", "Base random checkbox must be labeled 'Случайный порядок'"):
		return
	pp_rot._chk_base_random.button_pressed = true
	if not _check(bool(pm_rot.get_shader_parameter("use_anti_pattern")) == true, "PixelPainter random toggle ON must enable use_anti_pattern even on low gfx preset"):
		return
	pp_rot._chk_base_random.button_pressed = false
	if not _check(bool(pm_rot.get_shader_parameter("use_anti_pattern")) == false, "PixelPainter random toggle OFF must disable use_anti_pattern"):
		return
	var rand_ed_obj := {"type": "block", "pos": [0, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1], "tex_id": tid, "tex_random": true}
	var ed_node := CustomMapIO.build_object(rand_ed_obj, false, false, false, true)
	var play_node := CustomMapIO.build_object(rand_ed_obj, false, false, false, false)
	_cleanup_nodes.append(ed_node)
	_cleanup_nodes.append(play_node)
	var ed_sm := (ed_node.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	var play_sm := (play_node.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	if not _check(ed_sm != null and bool(ed_sm.get_shader_parameter("use_anti_pattern")) == true and play_sm != null and bool(play_sm.get_shader_parameter("use_anti_pattern")) == false, "Editor must show tex_random=true on low gfx preset while play mode keeps iGPU protection"):
		return
	TextureLib.set_anti_pattern_allowed(true)

	var captured := {"updates": []}
	pp_rot.base_materials_applied.connect(func(updates: Array, _added: Dictionary):
		captured["updates"] = updates
	)
	pp_rot._slider_base_rot.value = 120.0
	if not _check(is_equal_approx(float(pm_rot.get_shader_parameter("base_uv_rot")), 120.0), "Moving rotation slider to 120 must update prev_mat base_uv_rot"):
		return
	pp_rot._on_save_pressed()
	var captured_updates: Array = captured["updates"]
	if not _check(captured_updates.size() == 1 and is_equal_approx(float((captured_updates[0] as Dictionary).get("tex_rot", 0.0)), 120.0), "base_materials_applied must emit tex_rot=120"):
		return

	print("  ✅ Test 4 PASS: Full tex_rot pipeline (shaders, TextureLib, MultiMesh, .obimap, PixelPainter) OK")
	print("\n" + "=".repeat(60))
	print("✅ ALL STAGE 5 PAINT SHOP TESTS PASSED!")
	print("=".repeat(60))
	_cleanup()
	quit(0)
