extends SceneTree

# Тест проекционного наложения картинок (Этап 1 PLAN-overlay-projection):
# 1) юнит-тест _project_texel_to_overlay();
# 2) интеграционный тест _build_texel_3d_map() + _update_overlay_render() на 5 базовых фигурах.

const PP_SCRIPT = preload("res://scripts/maps/pixel_painter.gd")
const GAME_RULES = preload("res://autoload/game_rules.gd")
const IO_SCRIPT = preload("res://scripts/maps/custom_map_io.gd")
const ED_SEL_SCRIPT = preload("res://scripts/maps/editor/editor_sel.gd")
const CG_SCRIPT = preload("res://scripts/maps/cage_deform.gd")
const SCULPT_SCRIPT = preload("res://scripts/maps/sculpt_mesh.gd")

func _init() -> void:
	print("--- Running test_overlay_projection.gd ---")
	var ok := true
	ok = _test_project_math() and ok
	ok = _test_5shapes_projection() and ok
	ok = _test_mip_pyramid() and ok
	ok = _test_atlas_overflow_and_padding() and ok
	ok = _test_texel_map_coverage() and ok
	ok = _test_occlusion_concave_shapes() and ok
	ok = _test_pipe_transform_no_spikes() and ok
	ok = _test_9_reference_shapes_and_modes() and ok
	ok = _test_smooth_surface_normal() and ok
	ok = _test_cut_holes_and_deform_paint() and ok
	if not ok:
		printerr("--- OVERLAY PROJECTION TESTS FAILED ---")
		quit(1)
		return
	print("--- ALL OVERLAY PROJECTION TESTS PASSED ---")
	quit(0)

func _test_project_math() -> bool:
	var origin := Vector3.ZERO
	var forward := Vector3(0.0, 0.0, -1.0)
	var right := Vector3(1.0, 0.0, 0.0)
	var up := Vector3(0.0, 1.0, 0.0)

	# 1. Центр лицевой стороны (facing == 1.0) -> (0.5, 0.5, 1.0)
	var c := PP_SCRIPT._project_texel_to_overlay(
		Vector3.ZERO, Vector3(0.0, 0.0, 1.0),
		origin, forward, right, up,
		2.0, 2.0, Vector2.ZERO, false, false, false
	)
	if not is_equal_approx(c.x, 0.5) or not is_equal_approx(c.y, 0.5) or not is_equal_approx(c.z, 1.0):
		printerr("  [FAIL] math center: got %s" % str(c))
		return false

	# 2. Обратная сторона (facing <= 0.05) -> z == 0.0
	var b := PP_SCRIPT._project_texel_to_overlay(
		Vector3.ZERO, Vector3(0.0, 0.0, -1.0),
		origin, forward, right, up,
		2.0, 2.0, Vector2.ZERO, false, false, false
	)
	if b.z != 0.0:
		printerr("  [FAIL] math back: expected z=0, got %s" % str(b))
		return false
	var edge_back := PP_SCRIPT._project_texel_to_overlay(
		Vector3.ZERO, Vector3(0.999, 0.0, 0.04).normalized(),
		origin, forward, right, up,
		2.0, 2.0, Vector2.ZERO, false, false, false
	)
	if edge_back.z != 0.0:
		printerr("  [FAIL] math threshold back: expected z=0, got %s" % str(edge_back))
		return false

	# 3. Скользящий угол (facing == 0.2) -> 0.0 < z < 1.0
	var grazing_n := Vector3(sqrt(1.0 - 0.04), 0.0, 0.2)
	var g := PP_SCRIPT._project_texel_to_overlay(
		Vector3.ZERO, grazing_n,
		origin, forward, right, up,
		2.0, 2.0, Vector2.ZERO, false, false, false
	)
	if g.z <= 0.0 or g.z >= 1.0:
		printerr("  [FAIL] math grazing: expected 0 < z < 1, got %s" % str(g))
		return false

	# 4. Вне постера: без тайлинга -> 0, с тайлингом -> u,v in [0, 1) и z > 0
	var out_no_tile := PP_SCRIPT._project_texel_to_overlay(
		Vector3(2.3, -1.4, 0.0), Vector3(0.0, 0.0, 1.0),
		origin, forward, right, up,
		2.0, 2.0, Vector2.ZERO, false, false, false
	)
	if out_no_tile.z != 0.0:
		printerr("  [FAIL] math out_no_tile: expected z=0, got %s" % str(out_no_tile))
		return false
	var out_tile := PP_SCRIPT._project_texel_to_overlay(
		Vector3(2.3, -1.4, 0.0), Vector3(0.0, 0.0, 1.0),
		origin, forward, right, up,
		2.0, 2.0, Vector2.ZERO, false, false, true
	)
	if out_tile.z <= 0.0 or out_tile.x < 0.0 or out_tile.x >= 1.0 or out_tile.y < 0.0 or out_tile.y >= 1.0:
		printerr("  [FAIL] math out_tile: got %s" % str(out_tile))
		return false

	# 5. Зеркалирование и сдвиг
	var flip_res := PP_SCRIPT._project_texel_to_overlay(
		Vector3(0.5, 0.25, 0.0), Vector3(0.0, 0.0, 1.0),
		origin, forward, right, up,
		2.0, 2.0, Vector2(0.1, -0.1), true, true, false
	)
	# qx=0.5, offset.x=0.1 -> u_raw = 0.2 + 0.5 = 0.7 -> flip_x -> 0.3
	# qy=0.25, offset.y=-0.1 -> v_raw = -0.175 + 0.5 = 0.325 -> flip_y -> 0.675
	if not is_equal_approx(flip_res.x, 0.3) or not is_equal_approx(flip_res.y, 0.675) or not is_equal_approx(flip_res.z, 1.0):
		printerr("  [FAIL] math flip+offset: expected (0.3, 0.675, 1.0), got %s" % str(flip_res))
		return false

	print("  [OK] _project_texel_to_overlay() math checks")
	return true

func _test_5shapes_projection() -> bool:
	var pp = PP_SCRIPT.new()
	var loaded_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	loaded_img.fill(Color(1.0, 0.0, 0.0, 1.0))

	var ok := true

	# 1. Растянутый блок с поворотом и смещением
	var box_sz := Vector3(4.0, 1.5, 0.8)
	var box_layout: Dictionary = PP_SCRIPT.calc_uniform_box_layout(box_sz)
	var box_mesh: ArrayMesh = PP_SCRIPT.create_unwrapped_box_mesh(box_sz)
	var box_xf := Transform3D(Basis(Vector3(0.0, 1.0, 0.0), deg_to_rad(35.0)) * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(15.0)), Vector3(1.2, -0.5, 0.4))
	ok = _check_shape_render(pp, loaded_img, "Блок (растянутый + transform)", box_mesh, box_layout["img_w"], box_layout["img_h"], Vector3(0.0, 0.0, 0.4), box_xf) and ok

	# 2. Цилиндр
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.8
	cyl.bottom_radius = 0.8
	cyl.height = 4.0
	cyl.radial_segments = 24
	cyl.rings = 1
	var cyl_res: Dictionary = PP_SCRIPT.unwrap_mesh_charts(cyl)
	ok = _check_shape_render(pp, loaded_img, "Цилиндр", cyl_res["mesh"], cyl_res["img_w"], cyl_res["img_h"], Vector3(0.0, 0.0, 0.8), Transform3D.IDENTITY) and ok

	# 3. Сфера
	var sph := SphereMesh.new()
	sph.radius = 1.4
	sph.height = 2.8
	sph.radial_segments = 24
	sph.rings = 12
	var sph_res: Dictionary = PP_SCRIPT.unwrap_mesh_charts(sph)
	ok = _check_shape_render(pp, loaded_img, "Сфера", sph_res["mesh"], sph_res["img_w"], sph_res["img_h"], Vector3(0.0, 0.0, 1.4), Transform3D.IDENTITY) and ok

	# 4. Конус
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.2
	cone.height = 2.4
	cone.radial_segments = 24
	cone.rings = 2
	var cone_res: Dictionary = PP_SCRIPT.unwrap_mesh_charts(cone)
	ok = _check_shape_render(pp, loaded_img, "Конус", cone_res["mesh"], cone_res["img_w"], cone_res["img_h"], Vector3(0.0, 0.0, 0.6), Transform3D.IDENTITY) and ok

	# 5. Капсула
	var cap := CapsuleMesh.new()
	cap.radius = 0.9
	cap.height = 3.2
	cap.radial_segments = 24
	cap.rings = 8
	var cap_res: Dictionary = PP_SCRIPT.unwrap_mesh_charts(cap)
	ok = _check_shape_render(pp, loaded_img, "Капсула", cap_res["mesh"], cap_res["img_w"], cap_res["img_h"], Vector3(0.0, 0.0, 0.9), Transform3D.IDENTITY) and ok

	pp.free()
	return ok

func _check_shape_render(
	pp,
	loaded_img: Image,
	label: String,
	final_mesh: Mesh,
	img_w: int,
	img_h: int,
	hit_local: Vector3,
	mi_xf: Transform3D
) -> bool:
	var mi := MeshInstance3D.new()
	mi.mesh = final_mesh
	mi.transform = mi_xf

	var texel_map: Dictionary = pp._build_texel_3d_map(final_mesh, img_w, img_h)
	var p_pos: PackedVector3Array = texel_map["pos"]
	var p_nrm: PackedVector3Array = texel_map["nrm"]
	var p_coords: PackedInt32Array = texel_map["coords"]
	if p_pos.is_empty():
		printerr("  [FAIL] %s: пустой texel_map" % label)
		mi.free()
		return false

	var base_img := Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
	base_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var target_img: Image = base_img.duplicate() as Image
	var tex := ImageTexture.create_from_image(target_img)

	var td := {
		"mesh_instance": mi,
		"img": target_img,
		"tex": tex,
		"base_img_before_overlay": base_img,
		"texel_pos": p_pos,
		"texel_nrm": p_nrm,
		"texel_coords": p_coords
	}

	pp._targets.clear()
	pp._targets.append(td)
	pp._loaded_img = loaded_img
	pp._overlay_active = true
	pp._overlay_base_size = Vector2(1.2, 1.2)
	pp._overlay_scale_all = 1.0
	pp._overlay_scale_x = 1.0
	pp._overlay_scale_y = 1.0
	pp._overlay_rot = 0.0
	pp._overlay_offset = Vector2.ZERO
	pp._overlay_flip_x = false
	pp._overlay_flip_y = false
	pp._overlay_opacity = 1.0
	pp._overlay_tile = false

	var forward_l := Vector3(0.0, 0.0, -1.0)
	var right_l := Vector3(1.0, 0.0, 0.0)
	var up_l := Vector3(0.0, 1.0, 0.0)

	pp._overlay_pos = mi_xf * hit_local
	pp._overlay_dir = (mi_xf.basis * forward_l).normalized()
	pp._overlay_right = (mi_xf.basis * right_l).normalized()
	pp._overlay_up = (mi_xf.basis * up_l).normalized()

	pp._update_overlay_render()

	var painted_front := 0
	var painted_back := 0
	for i in range(p_pos.size()):
		var qx := p_coords[i * 2]
		var qy := p_coords[i * 2 + 1]
		var px := target_img.get_pixel(qx, qy)
		var facing := p_nrm[i].dot(-forward_l)
		if px.a > 0.05 and px.r > 0.5:
			if facing <= PP_SCRIPT.OVERLAY_FACING_MIN:
				painted_back += 1
			else:
				painted_front += 1

	if painted_front == 0:
		printerr("  [FAIL] %s: не закрашено ни одного лицевого текселя (total=%d)" % [label, p_pos.size()])
		mi.free()
		return false
	if painted_back > 0:
		printerr("  [FAIL] %s: закрашены обратные тексели (%d)" % [label, painted_back])
		mi.free()
		return false

	# Проверка тайлинга
	pp._overlay_tile = true
	pp._update_overlay_render()
	var tile_painted := 0
	for i in range(p_pos.size()):
		var qx := p_coords[i * 2]
		var qy := p_coords[i * 2 + 1]
		var px := target_img.get_pixel(qx, qy)
		if px.a > 0.05 and px.r > 0.5:
			tile_painted += 1

	mi.free()

	if tile_painted < painted_front:
		printerr("  [FAIL] %s: при тайлинге закрашено меньше текселей (%d < %d)" % [label, tile_painted, painted_front])
		return false

	print("  [OK] %s: front=%d, back=0, tile=%d (texels=%d)" % [label, painted_front, tile_painted, p_pos.size()])
	return true

func _test_mip_pyramid() -> bool:
	# 1. Шахматная доска 512x512 (1 px чёрный/белый) -> пирамида из 10 уровней, без алиасинга
	var checker := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	for y in range(512):
		for x in range(512):
			var c := Color.WHITE if ((x + y) % 2) == 0 else Color.BLACK
			checker.set_pixel(x, y, c)

	var mips: Array[Image] = PP_SCRIPT._build_overlay_mip_pyramid(checker)
	if mips.size() != 10:
		printerr("  [FAIL] mip count for 512x512: expected 10, got %d" % mips.size())
		return false
	var last_mip: Image = mips[mips.size() - 1]
	if last_mip.get_width() != 1 or last_mip.get_height() != 1:
		printerr("  [FAIL] mip last size: expected 1x1, got %dx%d" % [last_mip.get_width(), last_mip.get_height()])
		return false

	var c1 := mips[1].get_pixel(128, 128)
	var c3 := mips[3].get_pixel(32, 32)
	if absf(c1.r - 0.5) >= 0.05 or absf(c3.r - 0.5) >= 0.05:
		printerr("  [FAIL] mip checkerboard averaging: lvl1=%s, lvl3=%s" % [str(c1), str(c3)])
		return false

	# 2. Нечётный и неквадратный размер 300x15 -> корректное завершение в 1x1
	var odd_img := Image.create(300, 15, false, Image.FORMAT_RGBA8)
	odd_img.fill(Color(0.25, 0.75, 0.5, 1.0))
	var odd_mips: Array[Image] = PP_SCRIPT._build_overlay_mip_pyramid(odd_img)
	var odd_last: Image = odd_mips[odd_mips.size() - 1]
	if odd_last.get_width() != 1 or odd_last.get_height() != 1:
		printerr("  [FAIL] odd mip last size: expected 1x1, got %dx%d" % [odd_last.get_width(), odd_last.get_height()])
		return false

	# 3. Бенчмарк 2048x2048 -> строится без заметной задержки (< 2000 мс)
	var big_img := Image.create(2048, 2048, false, Image.FORMAT_RGBA8)
	big_img.fill(Color(0.4, 0.6, 0.8, 1.0))
	var t0 := Time.get_ticks_msec()
	var big_mips: Array[Image] = PP_SCRIPT._build_overlay_mip_pyramid(big_img)
	var dt := Time.get_ticks_msec() - t0
	if big_mips.size() != 12 or big_mips[big_mips.size() - 1].get_size() != Vector2i(1, 1):
		printerr("  [FAIL] 2048x2048 mip pyramid invalid size=%d" % big_mips.size())
		return false
	if dt >= 2000:
		printerr("  [FAIL] 2048x2048 mip pyramid too slow: %d ms" % dt)
		return false
	print("  [OK] mip pyramid 2048x2048 built in %d ms (%d levels)" % [dt, big_mips.size()])

	# 4. Выбор уровня _select_overlay_mip_level()
	var dens := GAME_RULES.PIXEL_DENSITY
	var w_1x := 512.0 / dens
	if PP_SCRIPT._select_overlay_mip_level(512, 512, w_1x, w_1x, dens, 10) != 0:
		printerr("  [FAIL] mip select 1:1 should be 0")
		return false
	if PP_SCRIPT._select_overlay_mip_level(512, 512, w_1x * 3.0, w_1x * 3.0, dens, 10) != 0:
		printerr("  [FAIL] mip select magnification should be 0")
		return false
	if PP_SCRIPT._select_overlay_mip_level(512, 512, w_1x * 0.5, w_1x * 0.5, dens, 10) != 1:
		printerr("  [FAIL] mip select 2x minification should be 1")
		return false
	if PP_SCRIPT._select_overlay_mip_level(512, 512, w_1x / 8.0, w_1x / 8.0, dens, 10) != 3:
		printerr("  [FAIL] mip select 8x minification should be 3")
		return false
	if PP_SCRIPT._select_overlay_mip_level(512, 512, w_1x * 0.5, w_1x / 8.0, dens, 10) != 3:
		printerr("  [FAIL] mip select non-uniform (2x/8x) should be 3")
		return false
	if PP_SCRIPT._select_overlay_mip_level(512, 512, 0.01, 0.01, dens, 10) != 9:
		printerr("  [FAIL] mip select extreme minification should clamp to 9")
		return false

	# 5. Интеграционная проверка: сильное уменьшение шахматки 512x512 на блоке 2x2x0.5
	var pp = PP_SCRIPT.new()
	var box_sz := Vector3(2.0, 2.0, 0.5)
	var box_layout: Dictionary = PP_SCRIPT.calc_uniform_box_layout(box_sz)
	var box_mesh: ArrayMesh = PP_SCRIPT.create_unwrapped_box_mesh(box_sz)
	var img_w: int = box_layout["img_w"]
	var img_h: int = box_layout["img_h"]
	var mi := MeshInstance3D.new()
	mi.mesh = box_mesh

	var texel_map: Dictionary = pp._build_texel_3d_map(box_mesh, img_w, img_h)
	var p_pos: PackedVector3Array = texel_map["pos"]
	var p_nrm: PackedVector3Array = texel_map["nrm"]
	var p_coords: PackedInt32Array = texel_map["coords"]
	var base_img := Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
	base_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var target_img: Image = base_img.duplicate() as Image
	var tex := ImageTexture.create_from_image(target_img)

	pp._targets.clear()
	pp._targets.append({
		"mesh_instance": mi,
		"img": target_img,
		"tex": tex,
		"base_img_before_overlay": base_img,
		"texel_pos": p_pos,
		"texel_nrm": p_nrm,
		"texel_coords": p_coords,
		"density": float(box_layout.get("density", dens))
	})
	pp._loaded_img = checker
	pp._overlay_active = true
	pp._overlay_base_size = Vector2(1.0, 1.0)
	pp._overlay_scale_all = 1.0
	pp._overlay_scale_x = 1.0
	pp._overlay_scale_y = 1.0
	pp._overlay_rot = 0.0
	pp._overlay_offset = Vector2.ZERO
	pp._overlay_flip_x = false
	pp._overlay_flip_y = false
	pp._overlay_opacity = 1.0
	pp._overlay_tile = false
	pp._overlay_pos = Vector3(0.0, 0.0, 0.25)
	pp._overlay_dir = Vector3(0.0, 0.0, -1.0)
	pp._overlay_right = Vector3(1.0, 0.0, 0.0)
	pp._overlay_up = Vector3(0.0, 1.0, 0.0)

	pp._update_overlay_render()

	var painted_count := 0
	for i in range(p_pos.size()):
		if p_nrm[i].dot(Vector3(0.0, 0.0, 1.0)) <= PP_SCRIPT.OVERLAY_FACING_MIN:
			continue
		var qx := p_coords[i * 2]
		var qy := p_coords[i * 2 + 1]
		var px := target_img.get_pixel(qx, qy)
		if px.a > 0.5:
			painted_count += 1
			if px.r < 0.4 or px.r > 0.6:
				printerr("  [FAIL] checkerboard render aliasing at (%d,%d): got %s" % [qx, qy, str(px)])
				mi.free()
				pp.free()
				return false

	if painted_count == 0:
		printerr("  [FAIL] checkerboard integration painted 0 texels")
		mi.free()
		pp.free()
		return false

	var sample_c: Color = pp._overlay_sample_color(Vector2.ZERO, 1.0, 1.0, 512, 512)
	mi.free()
	pp.free()
	if sample_c.r < 0.4 or sample_c.r > 0.6:
		printerr("  [FAIL] _overlay_sample_color checkerboard aliasing: got %s" % str(sample_c))
		return false

	print("  [OK] mip pyramid math & integration checks (%d front texels averaged ~0.5)" % painted_count)
	return true

func _check_rects_spacing(rects: Array, img_w: int, img_h: int, min_pad: int, label: String) -> bool:
	for i in range(rects.size()):
		var r: Rect2i = rects[i]
		if r.size.x < 1 or r.size.y < 1:
			printerr("  [FAIL] %s: empty rect #%d: %s" % [label, i, str(r)])
			return false
		if r.position.x < min_pad or r.position.y < min_pad or r.end.x + min_pad > img_w or r.end.y + min_pad > img_h:
			printerr("  [FAIL] %s: rect #%d %s violates border pad %d (img %dx%d)" % [label, i, str(r), min_pad, img_w, img_h])
			return false
		for j in range(i + 1, rects.size()):
			var b: Rect2i = rects[j]
			var sep_x := r.end.x + min_pad <= b.position.x or b.end.x + min_pad <= r.position.x
			var sep_y := r.end.y + min_pad <= b.position.y or b.end.y + min_pad <= r.position.y
			if not sep_x and not sep_y:
				printerr("  [FAIL] %s: rects #%d %s and #%d %s gap < %d" % [label, i, str(r), j, str(b), min_pad])
				return false
	return true

func _test_atlas_overflow_and_padding() -> bool:
	# 1. Крупный цилиндр, который без нормализации переполнял бы 2048 px
	var big_cyl := CylinderMesh.new()
	big_cyl.top_radius = 30.0
	big_cyl.bottom_radius = 30.0
	big_cyl.height = 60.0
	big_cyl.radial_segments = 32
	big_cyl.rings = 4
	var cyl_res: Dictionary = PP_SCRIPT.unwrap_mesh_charts(big_cyl)
	var cw: int = cyl_res["img_w"]
	var ch: int = cyl_res["img_h"]
	var cdens: float = float(cyl_res["density"])
	var cuvs: PackedVector2Array = cyl_res["uvs"]
	var ccharts: Array = cyl_res["charts"]
	if cw > 2048 or ch > 2048 or cw < 64 or ch < 64:
		printerr("  [FAIL] big cylinder atlas out of bounds: %dx%d" % [cw, ch])
		return false
	if cdens >= GAME_RULES.PIXEL_DENSITY:
		printerr("  [FAIL] big cylinder density should be reduced below %.2f, got %.2f" % [GAME_RULES.PIXEL_DENSITY, cdens])
		return false
	for uv in cuvs:
		if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
			printerr("  [FAIL] big cylinder UV out of [0,1]: %s" % str(uv))
			return false
	var crects: Array = []
	for ch_d in ccharts:
		crects.append(ch_d["rect"])
	if not _check_rects_spacing(crects, cw, ch, 2, "big_cylinder"):
		return false

	# 2. Коробки (обычная и огромная 100x50x30) — отступы >= 2 и размер <= 2048
	for box_sz in [Vector3(2.0, 1.0, 0.5), Vector3(100.0, 50.0, 30.0)]:
		var bl: Dictionary = PP_SCRIPT.calc_uniform_box_layout(box_sz)
		var bw: int = bl["img_w"]
		var bh: int = bl["img_h"]
		if bw > 2048 or bh > 2048:
			printerr("  [FAIL] huge box %s atlas > 2048: %dx%d" % [str(box_sz), bw, bh])
			return false
		if not _check_rects_spacing(bl["rects"], bw, bh, 2, "box_%s" % str(box_sz)):
			return false

	# 3. Совместимость resample_painted_object() для paint_v=2 (без отступов) и paint_v=3 (с отступами)
	var face_colors: Array[Color] = [
		Color(1.0, 0.1, 0.1, 1.0),
		Color(0.1, 1.0, 0.1, 1.0),
		Color(0.1, 0.1, 1.0, 1.0),
		Color(1.0, 1.0, 0.1, 1.0),
		Color(1.0, 0.1, 1.0, 1.0),
		Color(0.1, 1.0, 1.0, 1.0),
	]
	var old_sz := Vector3(1.0, 1.0, 1.0)
	var new_sz := Vector3(2.0, 1.5, 0.8)
	var new_layout: Dictionary = PP_SCRIPT.calc_uniform_box_layout(new_sz)
	for src_pv in [2, 3]:
		var src_pad := 0 if src_pv == 2 else 2
		var old_layout: Dictionary = PP_SCRIPT.calc_uniform_box_layout(old_sz, src_pad)
		var old_img := Image.create(old_layout["img_w"], old_layout["img_h"], false, Image.FORMAT_RGBA8)
		old_img.fill(Color(0.0, 0.0, 0.0, 0.0))
		for fi in range(6):
			old_img.fill_rect(old_layout["rects"][fi], face_colors[fi])
		var od := {
			"type": "block",
			"paint_v": src_pv,
			"paint_png": Marshalls.raw_to_base64(old_img.save_png_to_buffer()),
			"paint_size": [old_sz.x, old_sz.y, old_sz.z],
		}
		PP_SCRIPT.resample_painted_object(od, new_sz, old_sz)
		if int(od.get("paint_v", 0)) != 3:
			printerr("  [FAIL] resample paint_v=%d should upgrade to 3, got %s" % [src_pv, str(od.get("paint_v"))])
			return false
		var res_img := Image.new()
		if res_img.load_png_from_buffer(Marshalls.base64_to_raw(str(od["paint_png"]))) != OK:
			printerr("  [FAIL] resample paint_v=%d failed to decode png" % src_pv)
			return false
		if res_img.get_width() != int(new_layout["img_w"]) or res_img.get_height() != int(new_layout["img_h"]):
			printerr("  [FAIL] resample paint_v=%d size mismatch: %dx%d vs %dx%d" % [src_pv, res_img.get_width(), res_img.get_height(), new_layout["img_w"], new_layout["img_h"]])
			return false
		for fi in range(6):
			var r: Rect2i = new_layout["rects"][fi]
			var center_px := res_img.get_pixel(r.position.x + int(r.size.x / 2), r.position.y + int(r.size.y / 2))
			var exp_c := face_colors[fi]
			if absf(center_px.r - exp_c.r) > 0.02 or absf(center_px.g - exp_c.g) > 0.02 or absf(center_px.b - exp_c.b) > 0.02 or absf(center_px.a - exp_c.a) > 0.02:
				printerr("  [FAIL] resample paint_v=%d face %d color mismatch: got %s expected %s" % [src_pv, fi, str(center_px), str(exp_c)])
				return false
		if res_img.get_pixel(0, 0).a > 0.01:
			printerr("  [FAIL] resample paint_v=%d corner pad pixel not transparent" % src_pv)
			return false

	print("  [OK] atlas overflow normalization, 2px padding & box resampling (v2/v3 -> v3)")
	return true

func _test_texel_map_coverage() -> bool:
	var pp = PP_SCRIPT.new()

	# 1. Меш с обычным, субтексельным тонким и краевым треугольниками (64x64)
	var verts := PackedVector3Array([
		# t0: обычный крупный треугольник
		Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0),
		# t1: очень тонкий субтексельный треугольник (~0.15 px шириной)
		Vector3(2.0, 0.0, 0.0), Vector3(2.5, 0.0, 0.0), Vector3(2.25, 0.01, 0.0),
		# t2: маленький треугольник в углу текселя (не попадает ни в один центр по Проходу 1)
		Vector3(3.0, 0.0, 0.0), Vector3(3.02, 0.0, 0.0), Vector3(3.0, 0.02, 0.0),
	])
	var uvs := PackedVector2Array([
		Vector2(4.0 / 64.0, 4.0 / 64.0), Vector2(12.0 / 64.0, 4.0 / 64.0), Vector2(4.0 / 64.0, 12.0 / 64.0),
		Vector2(24.0 / 64.0, 24.1 / 64.0), Vector2(30.0 / 64.0, 24.1 / 64.0), Vector2(27.0 / 64.0, 24.25 / 64.0),
		Vector2(40.1 / 64.0, 40.1 / 64.0), Vector2(40.35 / 64.0, 40.1 / 64.0), Vector2(40.1 / 64.0, 40.35 / 64.0),
	])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

	var tmap: Dictionary = pp._build_texel_3d_map(m, 64, 64)
	var tri_ids: PackedInt32Array = tmap["tri"]
	var barys: PackedVector3Array = tmap["bary"]
	var seen_tris := {}
	for i in range(tri_ids.size()):
		seen_tris[tri_ids[i]] = true
		var b := barys[i]
		if b.x < -1e-4 or b.y < -1e-4 or b.z < -1e-4 or absf(b.x + b.y + b.z - 1.0) > 1e-3:
			pp.free()
			printerr("  [FAIL] invalid clamped barycentric coords: %s" % str(b))
			return false
	for ti in range(3):
		if not seen_tris.has(ti):
			pp.free()
			printerr("  [FAIL] triangle #%d was skipped by _build_texel_3d_map()" % ti)
			return false

	# 2. Проверка, что на сфере и конусе ни один реальный (ненулевой) треугольник не потерян
	var sph := SphereMesh.new()
	sph.radius = 1.4
	sph.height = 2.8
	sph.radial_segments = 24
	sph.rings = 12
	var sph_res: Dictionary = PP_SCRIPT.unwrap_mesh_charts(sph)
	var sph_mesh: ArrayMesh = sph_res["mesh"]
	var sph_map: Dictionary = pp._build_texel_3d_map(sph_mesh, sph_res["img_w"], sph_res["img_h"])
	var sph_faces := sph_mesh.get_faces()
	var sph_tc := int(sph_faces.size() / 3)
	var sph_seen := {}
	for tid in sph_map["tri"]:
		sph_seen[tid] = true
	var non_degen := 0
	var covered_non_degen := 0
	for t in range(sph_tc):
		var v0 := sph_faces[t * 3]
		var v1 := sph_faces[t * 3 + 1]
		var v2 := sph_faces[t * 3 + 2]
		if ((v1 - v0).cross(v2 - v0)).length() * 0.5 > 1e-6:
			non_degen += 1
			if sph_seen.has(t):
				covered_non_degen += 1
	if covered_non_degen < non_degen:
		pp.free()
		printerr("  [FAIL] sphere missing non-degenerate triangles in texel map: %d / %d" % [covered_non_degen, non_degen])
		return false

	pp.free()
	print("  [OK] _build_texel_3d_map() coverage: 3/3 custom + %d/%d non-degenerate sphere tris covered" % [covered_non_degen, non_degen])
	return true

func _setup_occlusion_td(pp, raw_mesh: Mesh) -> Dictionary:
	var res: Dictionary = PP_SCRIPT.unwrap_mesh_charts(raw_mesh)
	var final_mesh: Mesh = res["mesh"]
	var img_w: int = res["img_w"]
	var img_h: int = res["img_h"]
	var tmap: Dictionary = pp._build_texel_3d_map(final_mesh, img_w, img_h)
	var mi := MeshInstance3D.new()
	mi.mesh = final_mesh
	var base_img := Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
	base_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var target_img: Image = base_img.duplicate() as Image
	var tex := ImageTexture.create_from_image(target_img)
	return {
		"mesh_instance": mi,
		"final_mesh": final_mesh,
		"img": target_img,
		"tex": tex,
		"base_img_before_overlay": base_img,
		"texel_pos": tmap["pos"],
		"texel_nrm": tmap["nrm"],
		"texel_coords": tmap["coords"],
		"density": float(res.get("density", GAME_RULES.PIXEL_DENSITY))
	}

func _run_occlusion_pass(
	pp,
	td: Dictionary,
	loaded_img: Image,
	origin_l: Vector3,
	forward_l: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	poster_size: Vector2
) -> int:
	pp._targets.clear()
	pp._targets.append(td)
	pp._loaded_img = loaded_img
	pp._overlay_active = true
	pp._overlay_base_size = poster_size
	pp._overlay_scale_all = 1.0
	pp._overlay_scale_x = 1.0
	pp._overlay_scale_y = 1.0
	pp._overlay_rot = 0.0
	pp._overlay_offset = Vector2.ZERO
	pp._overlay_flip_x = false
	pp._overlay_flip_y = false
	pp._overlay_opacity = 1.0
	pp._overlay_tile = false
	pp._overlay_pos = origin_l
	pp._overlay_dir = forward_l.normalized()
	pp._overlay_right = right_l.normalized()
	pp._overlay_up = up_l.normalized()

	var t0 := Time.get_ticks_usec()
	pp._update_overlay_render()
	return Time.get_ticks_usec() - t0

func _is_texel_painted(td: Dictionary, idx: int) -> bool:
	var p_coords: PackedInt32Array = td["texel_coords"]
	var img: Image = td["img"]
	var px := img.get_pixel(p_coords[idx * 2], p_coords[idx * 2 + 1])
	return px.a > 0.05 and px.r > 0.5

func _make_two_parallel_slabs_mesh() -> ArrayMesh:
	var b1 := BoxMesh.new()
	b1.size = Vector3(2.0, 2.0, 0.2)
	var b2 := BoxMesh.new()
	b2.size = Vector3(2.0, 2.0, 0.2)
	var f1 := b1.get_faces()
	var f2 := b2.get_faces()
	var verts := PackedVector3Array()
	for v in f1:
		verts.append(v + Vector3(0.0, 0.0, 0.6))
	for v in f2:
		verts.append(v + Vector3(0.0, 0.0, -0.6))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _test_occlusion_concave_shapes() -> bool:
	var pp = PP_SCRIPT.new()
	var loaded_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	loaded_img.fill(Color(1.0, 0.0, 0.0, 1.0))

	# 1. Труба: проекция на внешнюю стенку +Z и отдельно на внутреннюю заднюю стенку
	var pipe_mesh := IO_SCRIPT.make_mesh("pipe", Vector3(2.0, 4.0, 2.0))
	var pipe_td := _setup_occlusion_td(pp, pipe_mesh)
	var pipe_mi: MeshInstance3D = pipe_td["mesh_instance"]
	var pipe_pos: PackedVector3Array = pipe_td["texel_pos"]
	var pipe_nrm: PackedVector3Array = pipe_td["texel_nrm"]
	var pipe_aabb: AABB = pipe_mi.mesh.get_aabb()
	var pipe_outer_z := pipe_aabb.end.z

	var t_pipe_outer := _run_occlusion_pass(
		pp, pipe_td, loaded_img,
		Vector3(0.0, 0.0, pipe_outer_z), Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0),
		Vector2(2.4, 2.4)
	)
	var pipe_outer_front := 0
	var pipe_inner_leaked := 0
	var inner_hit_idx := -1
	var inner_best_nrm := -1.0
	for i in range(pipe_pos.size()):
		if pipe_pos[i].z < -0.1 and pipe_nrm[i].z > 0.8 and absf(pipe_pos[i].y) < 1.0 and absf(pipe_pos[i].x) < 0.8:
			if pipe_nrm[i].z > inner_best_nrm:
				inner_best_nrm = pipe_nrm[i].z
				inner_hit_idx = i
		if not _is_texel_painted(pipe_td, i):
			continue
		if pipe_pos[i].z > 0.5:
			pipe_outer_front += 1
		elif pipe_pos[i].z < -0.1 and pipe_nrm[i].z > 0.05:
			pipe_inner_leaked += 1

	var tm_first = pipe_td.get("tri_mesh")
	if not (tm_first is TriangleMesh):
		pipe_mi.free()
		pp.free()
		printerr("  [FAIL] pipe: TriangleMesh was not cached on target dict")
		return false
	if pipe_outer_front == 0 or pipe_inner_leaked > 0:
		pipe_mi.free()
		pp.free()
		printerr("  [FAIL] pipe outer->inner: front=%d, leaked_inner=%d" % [pipe_outer_front, pipe_inner_leaked])
		return false
	if inner_hit_idx < 0:
		pipe_mi.free()
		pp.free()
		printerr("  [FAIL] pipe: no inner back wall texel found")
		return false

	var t_pipe_inner := _run_occlusion_pass(
		pp, pipe_td, loaded_img,
		pipe_pos[inner_hit_idx], Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0),
		Vector2(2.4, 2.4)
	)
	var tm_second = pipe_td.get("tri_mesh")
	if tm_second != tm_first:
		pipe_mi.free()
		pp.free()
		printerr("  [FAIL] pipe: TriangleMesh cache was regenerated instead of reused")
		return false
	var pipe_inner_painted := 0
	var pipe_outer_leaked := 0
	for i in range(pipe_pos.size()):
		if not _is_texel_painted(pipe_td, i):
			continue
		if pipe_pos[i].z < -0.1 and pipe_nrm[i].z > 0.05:
			pipe_inner_painted += 1
		elif pipe_pos[i].z > 0.5:
			pipe_outer_leaked += 1
	pipe_mi.free()
	if pipe_inner_painted == 0 or pipe_outer_leaked > 0:
		pp.free()
		printerr("  [FAIL] pipe inner wall: inner_painted=%d, outer_leaked=%d" % [pipe_inner_painted, pipe_outer_leaked])
		return false

	# 2. Кольцо: проекция сбоку (+X) не должна пробивать на внутреннюю стенку (-X)
	var ring_mesh := IO_SCRIPT.make_mesh("ring", Vector3(2.0, 0.5, 2.0))
	var ring_td := _setup_occlusion_td(pp, ring_mesh)
	var ring_mi: MeshInstance3D = ring_td["mesh_instance"]
	var ring_pos: PackedVector3Array = ring_td["texel_pos"]
	var ring_nrm: PackedVector3Array = ring_td["texel_nrm"]
	var ring_hit := Vector3.ZERO
	var ring_max_x := -INF
	for i in range(ring_pos.size()):
		if ring_pos[i].x > ring_max_x and ring_nrm[i].x > 0.1:
			ring_max_x = ring_pos[i].x
			ring_hit = ring_pos[i]
	var t_ring := _run_occlusion_pass(
		pp, ring_td, loaded_img,
		ring_hit, Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0),
		Vector2(3.0, 1.2)
	)
	var ring_outer_painted := 0
	var ring_inner_leaked := 0
	for i in range(ring_pos.size()):
		if not _is_texel_painted(ring_td, i):
			continue
		if ring_pos[i].x > 0.5:
			ring_outer_painted += 1
		elif ring_pos[i].x < -0.1 and absf(ring_pos[i].y) < 0.107 and ring_nrm[i].x > 0.05:
			ring_inner_leaked += 1
	ring_mi.free()
	if ring_outer_painted == 0 or ring_inner_leaked > 0:
		pp.free()
		printerr("  [FAIL] ring occlusion: outer=%d, leaked_inner=%d" % [ring_outer_painted, ring_inner_leaked])
		return false

	# 3. Составная фигура / рамка (два параллельных блока в одном ArrayMesh)
	var slabs_mesh := _make_two_parallel_slabs_mesh()
	var slabs_td := _setup_occlusion_td(pp, slabs_mesh)
	var slabs_mi: MeshInstance3D = slabs_td["mesh_instance"]
	var slabs_pos: PackedVector3Array = slabs_td["texel_pos"]
	var slabs_nrm: PackedVector3Array = slabs_td["texel_nrm"]
	var t_slabs := _run_occlusion_pass(
		pp, slabs_td, loaded_img,
		Vector3(0.0, 0.0, 0.7), Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0),
		Vector2(1.4, 1.4)
	)
	var slabs_front := 0
	var slabs_back_leaked := 0
	for i in range(slabs_pos.size()):
		if not _is_texel_painted(slabs_td, i):
			continue
		if slabs_pos[i].z > 0.3:
			slabs_front += 1
		elif slabs_pos[i].z < -0.3 and slabs_nrm[i].z > 0.05:
			slabs_back_leaked += 1
	slabs_mi.free()
	if slabs_front == 0 or slabs_back_leaked > 0:
		pp.free()
		printerr("  [FAIL] composite slabs occlusion: front=%d, leaked_back=%d" % [slabs_front, slabs_back_leaked])
		return false

	# 4. Текст: проекция с +X не должна пробивать через внешнюю дугу на внутреннюю левую дугу
	var text_mesh := IO_SCRIPT.make_text_mesh({"text": "O", "fsize": 1.5, "depth": 0.4})
	if text_mesh == null or text_mesh.get_surface_count() == 0 or text_mesh.get_faces().size() < 3:
		pp.free()
		printerr("  [FAIL] text mesh generation failed in headless mode")
		return false
	var text_td := _setup_occlusion_td(pp, text_mesh)
	var text_mi: MeshInstance3D = text_td["mesh_instance"]
	var text_pos: PackedVector3Array = text_td["texel_pos"]
	var text_nrm: PackedVector3Array = text_td["texel_nrm"]
	var text_aabb: AABB = text_mi.mesh.get_aabb()
	var text_cx := text_aabb.get_center().x
	var text_hit := text_aabb.get_center()
	text_hit.x = text_aabb.end.x
	var t_text := _run_occlusion_pass(
		pp, text_td, loaded_img,
		text_hit, Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0),
		Vector2(maxf(0.4, text_aabb.size.z * 1.5), maxf(0.8, text_aabb.size.y * 0.9))
	)
	var text_outer := 0
	var text_inner_leaked := 0
	for i in range(text_pos.size()):
		if not _is_texel_painted(text_td, i):
			continue
		if text_pos[i].x > text_cx:
			text_outer += 1
		elif text_pos[i].x < text_cx and absf(text_pos[i].z) < 0.199 and text_nrm[i].x > 0.2:
			text_inner_leaked += 1
	text_mi.free()
	if text_outer == 0 or text_inner_leaked > 0:
		pp.free()
		printerr("  [FAIL] text occlusion: outer=%d, leaked_inner=%d" % [text_outer, text_inner_leaked])
		return false

	pp.free()
	print("  [OK] occlusion checks: pipe(out=%d/0, in=%d/0, %.1f+%.1f ms), ring(%d/0, %.1f ms), slabs(%d/0, %.1f ms), text(%d/0, %.1f ms)" % [
		pipe_outer_front, pipe_inner_painted,
		float(t_pipe_outer) / 1000.0, float(t_pipe_inner) / 1000.0,
		ring_outer_painted, float(t_ring) / 1000.0,
		slabs_front, float(t_slabs) / 1000.0,
		text_outer, float(t_text) / 1000.0
	])
	return true

func _test_pipe_transform_no_spikes() -> bool:
	var pp = PP_SCRIPT.new()
	var base_pipe := IO_SCRIPT.make_mesh("pipe", Vector3.ONE)
	var unwrap_res: Dictionary = PP_SCRIPT.unwrap_mesh_charts(base_pipe)
	var mesh0: ArrayMesh = unwrap_res["mesh"]
	var img_w: int = unwrap_res["img_w"]
	var img_h: int = unwrap_res["img_h"]
	var tmap0: Dictionary = pp._build_texel_3d_map(mesh0, img_w, img_h)

	var img := Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var pos0: PackedVector3Array = tmap0["pos"]
	var coords0: PackedInt32Array = tmap0["coords"]
	var init_red := 0
	for i in range(pos0.size()):
		if absf(pos0[i].y) <= 0.6:
			img.set_pixel(coords0[i * 2], coords0[i * 2 + 1], Color(1.0, 0.0, 0.0, 1.0))
			init_red += 1

	var od: Dictionary = {
		"type": "pipe",
		"paint_png": Marshalls.raw_to_base64(img.save_png_to_buffer()),
		"paint_uv": PP_SCRIPT.to_flat_uv(unwrap_res["uvs"])
	}

	var scales: Array[Vector3] = [
		Vector3(1.5, 0.8, 1.0),
		Vector3(0.9, 1.4, 1.2),
		Vector3(1.3, 1.1, 0.8),
		Vector3(0.85, 1.3, 1.15),
		Vector3(1.0, 1.0, 1.0)
	]
	var last_faces := PackedVector3Array()
	for sc in scales:
		var m_sc: Mesh = IO_SCRIPT.make_mesh("pipe", sc)
		last_faces = m_sc.get_faces()
		var old_uvs: PackedVector2Array = PP_SCRIPT.from_flat_uv(od.get("paint_uv", []))
		if old_uvs.size() != last_faces.size():
			pp.free()
			printerr("  [FAIL] pipe transform: UV count mismatch (%d vs %d)" % [old_uvs.size(), last_faces.size()])
			return false
		PP_SCRIPT.reunwrap_and_remap_paint(od, last_faces, old_uvs)

	var final_img := Image.new()
	var buf := Marshalls.base64_to_raw(str(od["paint_png"]))
	if buf.is_empty() or final_img.load_png_from_buffer(buf) != OK:
		pp.free()
		printerr("  [FAIL] pipe transform: failed to decode final paint_png")
		return false

	var final_uvs: PackedVector2Array = PP_SCRIPT.from_flat_uv(od["paint_uv"])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = last_faces
	arr[Mesh.ARRAY_TEX_UV] = final_uvs
	var final_mesh := ArrayMesh.new()
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

	var final_map: Dictionary = pp._build_texel_3d_map(final_mesh, final_img.get_width(), final_img.get_height())
	var f_pos: PackedVector3Array = final_map["pos"]
	var f_coords: PackedInt32Array = final_map["coords"]
	var mid_red := 0
	var spike_red := 0
	for i in range(f_pos.size()):
		var px := final_img.get_pixel(f_coords[i * 2], f_coords[i * 2 + 1])
		if px.a > 0.05 and px.r > 0.5:
			if absf(f_pos[i].y) <= 0.5:
				mid_red += 1
			elif absf(f_pos[i].y) > 0.85:
				spike_red += 1

	if mid_red <= 500 or spike_red > 0:
		pp.free()
		printerr("  [FAIL] pipe transform spikes: init=%d, mid_red=%d, spike_red=%d" % [init_red, mid_red, spike_red])
		return false

	# Проверка S2: точный поток редактора (make_pipe_mesh + create_unwrapped_complex_mesh с pipe_wall=0.35),
	# сжатие ниже 0.8 (0.5, 0.5, 0.5) и резкое растяжение (5.0, 0.5, 1.0)
	var wall_v := 0.35
	var s2_mesh0 := IO_SCRIPT.make_pipe_mesh(Vector3.ONE, wall_v)
	var s2_unwrap: Dictionary = PP_SCRIPT.unwrap_mesh_charts(s2_mesh0)
	var s2_m0: ArrayMesh = s2_unwrap["mesh"]
	var s2_iw: int = s2_unwrap["img_w"]
	var s2_ih: int = s2_unwrap["img_h"]
	var s2_map0: Dictionary = pp._build_texel_3d_map(s2_m0, s2_iw, s2_ih)
	var s2_img := Image.create(s2_iw, s2_ih, false, Image.FORMAT_RGBA8)
	s2_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var s2_pos0: PackedVector3Array = s2_map0["pos"]
	var s2_coords0: PackedInt32Array = s2_map0["coords"]
	for i in range(s2_pos0.size()):
		if absf(s2_pos0[i].y) <= 1.2:
			var r_grad := clampf((s2_pos0[i].y + 1.2) / 2.4, 0.0, 1.0)
			s2_img.set_pixel(s2_coords0[i * 2], s2_coords0[i * 2 + 1], Color(r_grad, 1.0, 0.0, 1.0))

	var s2_od: Dictionary = {
		"type": "pipe",
		"pipe_wall": wall_v,
		"scale": [1.0, 1.0, 1.0],
		"paint_png": Marshalls.raw_to_base64(s2_img.save_png_to_buffer()),
		"paint_uv": PP_SCRIPT.to_flat_uv(s2_unwrap["uvs"]),
		"paint_box": false,
		"paint_unwrapped": true,
		"paint_v": 2
	}
	var s2_mi := MeshInstance3D.new()
	s2_mi.mesh = PP_SCRIPT.create_unwrapped_complex_mesh("pipe", Vector3.ONE, s2_od["paint_uv"], s2_od)
	var s2_steps: Array[Vector3] = [Vector3(0.5, 0.5, 0.5), Vector3(5.0, 0.5, 1.0)]
	for sc_next in s2_steps:
		s2_od["scale"] = [sc_next.x, sc_next.y, sc_next.z]
		var old_s2_uvs := PP_SCRIPT.from_flat_uv(s2_od.get("paint_uv", []))
		var base_s2_m := IO_SCRIPT.make_pipe_mesh(sc_next, IO_SCRIPT.pipe_wall_of(s2_od))
		var faces_s2 := base_s2_m.get_faces()
		var prev_s2_faces := s2_mi.mesh.get_faces() if s2_mi.mesh != null else PackedVector3Array()
		if old_s2_uvs.size() == faces_s2.size():
			PP_SCRIPT.reunwrap_and_remap_paint(s2_od, faces_s2, old_s2_uvs)
		else:
			PP_SCRIPT.reunwrap_and_remap_paint(s2_od, faces_s2, PackedVector2Array(), prev_s2_faces, old_s2_uvs)
		s2_mi.mesh = PP_SCRIPT.create_unwrapped_complex_mesh("pipe", sc_next, s2_od.get("paint_uv", []), s2_od)

	var s2_final_faces := s2_mi.mesh.get_faces()
	var s2_final_uvs := PP_SCRIPT.from_flat_uv(s2_od.get("paint_uv", []))
	var s2_final_img := Image.new()
	var s2_buf := Marshalls.base64_to_raw(str(s2_od["paint_png"]))
	if s2_buf.is_empty() or s2_final_img.load_png_from_buffer(s2_buf) != OK:
		s2_mi.free()
		pp.free()
		printerr("  [FAIL] pipe S2 transform: failed to decode final paint_png")
		return false
	if s2_final_faces.size() != 576 or s2_final_uvs.size() != 576:
		s2_mi.free()
		pp.free()
		printerr("  [FAIL] pipe S2 transform: expected 576 faces & uvs, got faces=%d uvs=%d" % [s2_final_faces.size(), s2_final_uvs.size()])
		return false

	var s2_fmap: Dictionary = pp._build_texel_3d_map(s2_mi.mesh, s2_final_img.get_width(), s2_final_img.get_height())
	var s2_fpos: PackedVector3Array = s2_fmap["pos"]
	var s2_fcoords: PackedInt32Array = s2_fmap["coords"]
	var s2_spikes := 0
	var s2_bad_r := 0
	var s2_inside := 0
	for i in range(s2_fpos.size()):
		var px := s2_final_img.get_pixel(s2_fcoords[i * 2], s2_fcoords[i * 2 + 1])
		if px.a <= 0.05:
			continue
		var ay := absf(s2_fpos[i].y)
		if ay > 0.75:
			s2_spikes += 1
		elif ay <= 0.45:
			s2_inside += 1
			var exp_r := clampf((s2_fpos[i].y + 0.60) / 1.20, 0.0, 1.0)
			if absf(px.r - exp_r) > 0.15:
				s2_bad_r += 1
	s2_mi.free()
	pp.free()
	if s2_inside <= 500 or s2_spikes > 0 or s2_bad_r > 0:
		printerr("  [FAIL] pipe S2 shrink+stretch artifacts: inside=%d, spikes=%d, bad_r=%d" % [s2_inside, s2_spikes, s2_bad_r])
		return false
	print("  [OK] pipe 5x transform + S2 shrink+stretch (wall=0.35) no spikes/shear: init=%d, mid_red=%d, s2_inside=%d, spikes=0, bad_r=0" % [init_red, mid_red, s2_inside])
	return true

func _make_l_carved_raw() -> PackedFloat32Array:
	var b1 := BoxMesh.new()
	b1.size = Vector3(2.0, 1.0, 1.0)
	var b2 := BoxMesh.new()
	b2.size = Vector3(1.0, 1.0, 1.0)
	var flat := PackedFloat32Array()
	for v in b1.get_faces():
		var p := v + Vector3(0.0, -0.5, 0.0)
		flat.append(p.x)
		flat.append(p.y)
		flat.append(p.z)
	for v in b2.get_faces():
		var p := v + Vector3(-0.5, 0.5, 0.0)
		flat.append(p.x)
		flat.append(p.y)
		flat.append(p.z)
	return flat

func _pick_surface_sample(
	p_pos: PackedVector3Array,
	p_nrm: PackedVector3Array,
	aabb_center: Vector3,
	forward_l: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	edge_dir: Vector3 = Vector3.ZERO
) -> Dictionary:
	var best_idx := -1
	var best_score := -INF
	var has_edge := edge_dir.length_squared() > 1e-6
	var ed := edge_dir.normalized() if has_edge else Vector3.ZERO
	for i in range(p_pos.size()):
		if p_nrm[i].dot(-forward_l) <= 0.55:
			continue
		var rel := p_pos[i] - aabb_center
		var score := 0.0
		if has_edge:
			score = rel.dot(ed) + 0.1 * rel.dot(-forward_l)
		else:
			var px := rel.dot(right_l)
			var py := rel.dot(up_l)
			score = rel.dot(-forward_l) - 0.5 * sqrt(px * px + py * py)
		if score > best_score:
			best_score = score
			best_idx = i
	if best_idx < 0:
		return {"pos": aabb_center, "nrm": -forward_l}
	return {"pos": p_pos[best_idx], "nrm": p_nrm[best_idx]}

func _setup_full_target_td(pp, ty: String, final_mesh: Mesh, img_w: int, img_h: int, density: float, is_box: bool) -> Dictionary:
	var topo: Dictionary = PP_SCRIPT._build_mesh_unfold_topology(final_mesh)
	var tmap: Dictionary = pp._build_texel_3d_map(final_mesh, img_w, img_h, topo.get("smooth_normals", PackedVector3Array()))
	var mi := MeshInstance3D.new()
	mi.mesh = final_mesh
	var base_img := Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
	base_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var target_img: Image = base_img.duplicate() as Image
	var tex := ImageTexture.create_from_image(target_img)
	return {
		"type": ty,
		"obj": {"type": ty},
		"is_box": is_box,
		"mesh_instance": mi,
		"final_mesh": final_mesh,
		"img": target_img,
		"tex": tex,
		"base_img_before_overlay": base_img,
		"texel_pos": tmap["pos"],
		"texel_nrm": tmap["nrm"],
		"texel_smooth_nrm": tmap.get("smooth_nrm", tmap["nrm"]),
		"texel_coords": tmap["coords"],
		"texel_tri": tmap.get("tri", PackedInt32Array()),
		"texel_bary": tmap.get("bary", PackedVector3Array()),
		"unfold_topo": topo,
		"density": density
	}

func _free_tds(tds_by_type: Dictionary, extra_td: Dictionary = {}) -> void:
	for k in tds_by_type.keys():
		var mi = tds_by_type[k].get("mesh_instance")
		if mi is MeshInstance3D and is_instance_valid(mi):
			(mi as MeshInstance3D).free()
	var ex_mi = extra_td.get("mesh_instance")
	if ex_mi is MeshInstance3D and is_instance_valid(ex_mi):
		(ex_mi as MeshInstance3D).free()

func _check_all_tris_covered(final_mesh: Mesh, td: Dictionary, img_w: int, img_h: int, label: String) -> bool:
	var arr := final_mesh.surface_get_arrays(0)
	if arr.is_empty():
		printerr("  [FAIL] %s: empty mesh surface" % label)
		return false
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr.size() > Mesh.ARRAY_TEX_UV and arr[Mesh.ARRAY_TEX_UV] is PackedVector2Array else PackedVector2Array()
	var has_idx := idxs.size() > 0
	var tc := int(idxs.size() / 3) if has_idx else int(verts.size() / 3)
	var seen := {}
	for tid in td.get("texel_tri", PackedInt32Array()):
		seen[tid] = true
	var cov := {}
	var coords: PackedInt32Array = td.get("texel_coords", PackedInt32Array())
	for i in range(int(coords.size() / 2)):
		cov[Vector2i(coords[i * 2], coords[i * 2 + 1])] = true
	var non_degen := 0
	var covered := 0
	for t in range(tc):
		var i0 := idxs[t * 3] if has_idx else t * 3
		var i1 := idxs[t * 3 + 1] if has_idx else t * 3 + 1
		var i2 := idxs[t * 3 + 2] if has_idx else t * 3 + 2
		var v0 := verts[i0]
		var v1 := verts[i1]
		var v2 := verts[i2]
		if ((v1 - v0).cross(v2 - v0)).length() * 0.5 > 1e-6:
			non_degen += 1
			if seen.has(t):
				covered += 1
			elif uvs.size() > maxi(i0, maxi(i1, i2)):
				var p0 := Vector2(uvs[i0].x * float(img_w), uvs[i0].y * float(img_h))
				var p1 := Vector2(uvs[i1].x * float(img_w), uvs[i1].y * float(img_h))
				var p2 := Vector2(uvs[i2].x * float(img_w), uvs[i2].y * float(img_h))
				var area2d := absf((p1 - p0).cross(p2 - p0)) * 0.5
				var c_uv := (p0 + p1 + p2) / 3.0
				var c_px := Vector2i(clampi(int(floor(c_uv.x)), 0, img_w - 1), clampi(int(floor(c_uv.y)), 0, img_h - 1))
				if area2d < 1.0 and cov.has(c_px):
					covered += 1
	if covered < non_degen:
		printerr("  [FAIL] %s: missed triangles in texel map (%d / %d)" % [label, covered, non_degen])
		return false
	return true

func _count_proj_front_back(td: Dictionary, forward_l: Vector3) -> Array[int]:
	var p_pos: PackedVector3Array = td["texel_pos"]
	var p_nrm: PackedVector3Array = td.get("texel_smooth_nrm", td["texel_nrm"])
	var front := 0
	var back := 0
	for i in range(p_pos.size()):
		if not _is_texel_painted(td, i):
			continue
		if p_nrm[i].dot(-forward_l) <= PP_SCRIPT.OVERLAY_FACING_MIN:
			back += 1
		else:
			front += 1
	return [front, back]

func _test_9_reference_shapes_and_modes() -> bool:
	var pp = PP_SCRIPT.new()
	if pp._overlay_mode != PP_SCRIPT.OVERLAY_MODE.PROJECTION:
		pp.free()
		printerr("  [FAIL] default _overlay_mode must be PROJECTION")
		return false

	# Проверка is_target_wrappable() для всех классов форм
	var wrap_expect := {
		"block": true, "wall": true, "slab": true, "beam": true, "pillar": true, "tile": true,
		"column": true, "cylinder": true, "disc": true, "stick": true, "prism": true, "hexcol": true,
		"sphere": true, "capsule": true, "ring": false, "pipe": false, "carved": false, "text": false, "baked": false
	}
	for ty in wrap_expect.keys():
		var td_chk := {"type": ty, "is_box": PP_SCRIPT.is_box_type(ty), "obj": {"type": ty}}
		if PP_SCRIPT.is_target_wrappable(td_chk) != bool(wrap_expect[ty]):
			pp.free()
			printerr("  [FAIL] is_target_wrappable mismatch for type=%s" % ty)
			return false
	if PP_SCRIPT.is_target_wrappable({"type": "block", "is_box": true, "obj": {"type": "block", "deformed": true}}):
		pp.free()
		printerr("  [FAIL] deformed block should not be wrappable")
		return false
	if PP_SCRIPT.is_target_wrappable({"type": "column", "is_box": false, "obj": {"type": "column", "deformed": true}}):
		pp.free()
		printerr("  [FAIL] deformed column should not be wrappable")
		return false

	var loaded_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	loaded_img.fill(Color(1.0, 0.0, 0.0, 1.0))

	# Подготовка 9 тестовых фигур из справочника (раздел 9)
	var shapes: Array[Dictionary] = []

	var box_sz := Vector3(4.0, 1.5, 0.8)
	var box_layout: Dictionary = PP_SCRIPT.calc_uniform_box_layout(box_sz)
	var box_mesh: ArrayMesh = PP_SCRIPT.create_unwrapped_box_mesh(box_sz)
	var box_uvs: PackedVector2Array = box_mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	shapes.append({"label": "1.Блок", "type": "block", "is_box": true, "mesh": box_mesh, "img_w": box_layout["img_w"], "img_h": box_layout["img_h"], "uvs": box_uvs, "density": float(box_layout["density"])})

	var raw_specs: Array[Array] = [
		["2.Цилиндр", "column", IO_SCRIPT.make_mesh("column", Vector3(1.6, 1.0, 1.6))],
		["3.Сфера", "sphere", IO_SCRIPT.make_mesh("sphere", Vector3(1.4, 1.4, 1.4))],
		["4.Капсула", "capsule", IO_SCRIPT.make_mesh("capsule", Vector3(1.8, 0.8, 1.8))],
		["5.Кольцо", "ring", IO_SCRIPT.make_mesh("ring", Vector3(1.5, 0.6, 1.5))],
		["6.Труба", "pipe", IO_SCRIPT.make_pipe_mesh(Vector3(1.5, 1.5, 1.5), 0.2)],
		["7.Carved", "carved", PP_SCRIPT.create_unwrapped_carved_mesh(_make_l_carved_raw(), [])],
		["8.Текст", "text", IO_SCRIPT.make_text_mesh({"text": "A", "fsize": 1.4, "depth": 0.4})],
		["9.Составная(baked)", "baked", IO_SCRIPT.make_baked_base_mesh({"type": "baked", "parts": [{"type": "block", "pos": [-0.8, 0.0, 0.0], "scale": [0.8, 1.0, 0.6], "rot": [0, 0, 0]}, {"type": "column", "pos": [1.0, 0.0, 0.0], "scale": [1.0, 0.5, 1.0], "rot": [0, 0, 0]}]}, Vector3.ONE)],
	]
	for spec in raw_specs:
		var un: Dictionary = PP_SCRIPT.unwrap_mesh_charts(spec[2])
		shapes.append({"label": spec[0], "type": spec[1], "is_box": false, "mesh": un["mesh"], "img_w": un["img_w"], "img_h": un["img_h"], "uvs": un["uvs"], "density": float(un["density"])})

	var forward_l := Vector3(0.0, 0.0, -1.0)
	var right_l := Vector3(1.0, 0.0, 0.0)
	var up_l := Vector3(0.0, 1.0, 0.0)

	var tds_by_type: Dictionary = {}
	for sh in shapes:
		var lbl: String = sh["label"]
		var sw: int = sh["img_w"]
		var sh_h: int = sh["img_h"]
		if sw > 2048 or sh_h > 2048 or sw < 32 or sh_h < 32:
			_free_tds(tds_by_type)
			pp.free()
			printerr("  [FAIL] %s: invalid atlas size %dx%d" % [lbl, sw, sh_h])
			return false
		for uv in (sh["uvs"] as PackedVector2Array):
			if uv.x < -1e-5 or uv.x > 1.0 + 1e-5 or uv.y < -1e-5 or uv.y > 1.0 + 1e-5:
				_free_tds(tds_by_type)
				pp.free()
				printerr("  [FAIL] %s: UV out of [0,1]: %s" % [lbl, str(uv)])
				return false

		var td := _setup_full_target_td(pp, sh["type"], sh["mesh"], sw, sh_h, sh["density"], sh["is_box"])
		if not _check_all_tris_covered(sh["mesh"], td, sw, sh_h, lbl):
			_free_tds(tds_by_type, td)
			pp.free()
			return false

		var aabb: AABB = (td["mesh_instance"] as MeshInstance3D).mesh.get_aabb()
		var center_hit: Dictionary = _pick_surface_sample(td["texel_pos"], td["texel_nrm"], aabb.get_center(), forward_l, right_l, up_l)
		var edge_hit: Dictionary = _pick_surface_sample(td["texel_pos"], td["texel_nrm"], aabb.get_center(), forward_l, right_l, up_l, Vector3(1.0, 1.0, 0.0))

		pp._set_overlay_mode(PP_SCRIPT.OVERLAY_MODE.PROJECTION)
		_run_occlusion_pass(pp, td, loaded_img, center_hit["pos"], forward_l, right_l, up_l, Vector2(1.2, 1.2))
		var c_counts := _count_proj_front_back(td, forward_l)
		if c_counts[0] == 0 or c_counts[1] > 0:
			_free_tds(tds_by_type, td)
			pp.free()
			printerr("  [FAIL] %s center projection: front=%d, back=%d" % [lbl, c_counts[0], c_counts[1]])
			return false

		_run_occlusion_pass(pp, td, loaded_img, edge_hit["pos"], forward_l, right_l, up_l, Vector2(1.2, 1.2))
		var e_counts := _count_proj_front_back(td, forward_l)
		if e_counts[0] == 0 or e_counts[1] > 0:
			_free_tds(tds_by_type, td)
			pp.free()
			printerr("  [FAIL] %s edge projection: front=%d, back=%d" % [lbl, e_counts[0], e_counts[1]])
			return false

		pp._overlay_tile = true
		pp._update_overlay_render()
		var t_counts := _count_proj_front_back(td, forward_l)
		pp._overlay_tile = false
		if t_counts[0] < c_counts[0] or t_counts[1] > 0:
			_free_tds(tds_by_type, td)
			pp.free()
			printerr("  [FAIL] %s tile projection: tile=%d < center=%d or back=%d" % [lbl, t_counts[0], c_counts[0], t_counts[1]])
			return false

		tds_by_type[sh["type"]] = td

	# Проверка режима «Обернуть» на кубе у ребра
	var cube_sz := Vector3(2.0, 2.0, 2.0)
	var cube_layout: Dictionary = PP_SCRIPT.calc_uniform_box_layout(cube_sz)
	var cube_mesh: ArrayMesh = PP_SCRIPT.create_unwrapped_box_mesh(cube_sz)
	var cube_td := _setup_full_target_td(pp, "block", cube_mesh, cube_layout["img_w"], cube_layout["img_h"], float(cube_layout["density"]), true)
	pp._set_overlay_mode(PP_SCRIPT.OVERLAY_MODE.PROJECTION)
	_run_occlusion_pass(pp, cube_td, loaded_img, Vector3(0.85, 0.85, 1.0), forward_l, right_l, up_l, Vector2(1.4, 1.4))
	var cube_pos: PackedVector3Array = cube_td["texel_pos"]
	var cube_nrm: PackedVector3Array = cube_td["texel_nrm"]
	var proj_side := 0
	for i in range(cube_pos.size()):
		if _is_texel_painted(cube_td, i) and cube_nrm[i].x > 0.5:
			proj_side += 1
	if proj_side != 0:
		(cube_td["mesh_instance"] as MeshInstance3D).free()
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] cube projection should not paint perpendicular +X face, got %d" % proj_side)
		return false

	pp._set_overlay_mode(PP_SCRIPT.OVERLAY_MODE.WRAP)
	if pp._overlay_mode != PP_SCRIPT.OVERLAY_MODE.WRAP:
		(cube_td["mesh_instance"] as MeshInstance3D).free()
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] failed to switch to WRAP mode on cube")
		return false

	# Проверка: постер в центре передней грани куба не копируется на соседние грани
	_run_occlusion_pass(pp, cube_td, loaded_img, Vector3(0.0, 0.0, 1.0), forward_l, right_l, up_l, Vector2(1.4, 1.4))
	var cube_center_front := 0
	var cube_center_top_leak := 0
	var cube_center_right_leak := 0
	for i in range(cube_pos.size()):
		if not _is_texel_painted(cube_td, i):
			continue
		if cube_nrm[i].z > 0.5:
			cube_center_front += 1
		elif cube_nrm[i].y > 0.5:
			cube_center_top_leak += 1
		elif cube_nrm[i].x > 0.5:
			cube_center_right_leak += 1
	if cube_center_front == 0 or cube_center_top_leak > 0 or cube_center_right_leak > 0:
		(cube_td["mesh_instance"] as MeshInstance3D).free()
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] cube center WRAP leaked to adjacent faces: front=%d, top=%d, right=%d" % [cube_center_front, cube_center_top_leak, cube_center_right_leak])
		return false

	# Проверка: постер у ребра/угла куба плавно переходит на соседние грани без протечки на заднюю грань
	_run_occlusion_pass(pp, cube_td, loaded_img, Vector3(0.85, 0.85, 1.0), forward_l, right_l, up_l, Vector2(1.4, 1.4))
	var wrap_front := 0
	var wrap_side := 0
	var wrap_back_leak := 0
	for i in range(cube_pos.size()):
		if not _is_texel_painted(cube_td, i):
			continue
		if cube_nrm[i].z > 0.5:
			wrap_front += 1
		elif cube_nrm[i].x > 0.5 or cube_nrm[i].y > 0.5:
			wrap_side += 1
		elif cube_nrm[i].z < -0.5:
			wrap_back_leak += 1
	(cube_td["mesh_instance"] as MeshInstance3D).free()
	if wrap_front == 0 or wrap_side == 0 or wrap_back_leak > 0:
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] cube WRAP edge/corner check failed: front=%d, side=%d, back_leak=%d" % [wrap_front, wrap_side, wrap_back_leak])
		return false

	# Проверка режима «Обернуть» на цилиндре (оборачивание за пределы 90° от проектора)
	var cyl_td: Dictionary = tds_by_type["column"]
	pp._targets.clear()
	pp._targets.append(cyl_td)
	pp._set_overlay_mode(PP_SCRIPT.OVERLAY_MODE.WRAP)
	if pp._overlay_mode != PP_SCRIPT.OVERLAY_MODE.WRAP:
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] failed to switch to WRAP mode on cylinder")
		return false
	_run_occlusion_pass(pp, cyl_td, loaded_img, Vector3(0.0, 0.0, 0.8), forward_l, right_l, up_l, Vector2(3.6, 1.4))
	var cyl_nrm: PackedVector3Array = cyl_td["texel_nrm"]
	var cyl_pos: PackedVector3Array = cyl_td["texel_pos"]
	var cyl_coords: PackedInt32Array = cyl_td["texel_coords"]
	var cyl_img: Image = cyl_td["img"]
	var cyl_wrap_front := 0
	var cyl_wrap_beyond90 := 0
	for i in range(cyl_nrm.size()):
		if not _is_texel_painted(cyl_td, i):
			continue
		if cyl_nrm[i].z > 0.05:
			cyl_wrap_front += 1
		elif cyl_nrm[i].z <= 0.0:
			cyl_wrap_beyond90 += 1
	if cyl_wrap_front == 0 or cyl_wrap_beyond90 == 0:
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] cylinder WRAP failed to wrap beyond 90 deg: front=%d, beyond90=%d" % [cyl_wrap_front, cyl_wrap_beyond90])
		return false

	# Двухцветный постер (левая половина красная, правая синяя) для проверки крышки и нахлёста
	var split_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for py in range(32):
		for px in range(32):
			split_img.set_pixel(px, py, Color(1.0, 0.0, 0.0, 1.0) if px < 16 else Color(0.0, 0.0, 1.0, 1.0))

	# Проверка: выход картинки на верхнюю крышку цилиндра без веерного смешивания
	_run_occlusion_pass(pp, cyl_td, split_img, Vector3(0.0, 1.5, 0.8), forward_l, right_l, up_l, Vector2(1.4, 1.6))
	var cap_painted := 0
	var cap_bad_color := 0
	for i in range(cyl_pos.size()):
		if cyl_nrm[i].y <= 0.75:
			continue
		var px := cyl_img.get_pixel(cyl_coords[i * 2], cyl_coords[i * 2 + 1])
		if px.a <= 0.05:
			continue
		cap_painted += 1
		if cyl_pos[i].x < -0.05 and not (px.r > 0.7 and px.b < 0.2):
			cap_bad_color += 1
		elif cyl_pos[i].x > 0.05 and not (px.b > 0.7 and px.r < 0.2):
			cap_bad_color += 1
	if cap_painted <= 20 or cap_bad_color > 0:
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] cylinder cap WRAP check failed: painted=%d, bad_color=%d" % [cap_painted, cap_bad_color])
		return false

	# Проверка самоперекрытия «как лист бумаги» на цилиндре при обхвате > 360°
	_run_occlusion_pass(pp, cyl_td, split_img, Vector3(0.0, 0.0, 0.8), forward_l, right_l, up_l, Vector2(6.2, 1.4))
	var back_overlap_blue := 0
	var back_overlap_red := 0
	for i in range(cyl_pos.size()):
		if cyl_nrm[i].z >= -0.85 or absf(cyl_pos[i].x) >= 0.3 or cyl_pos[i].z >= -0.7:
			continue
		var px := cyl_img.get_pixel(cyl_coords[i * 2], cyl_coords[i * 2 + 1])
		if px.a <= 0.05:
			continue
		if px.b > 0.7 and px.r < 0.2:
			back_overlap_blue += 1
		elif px.r > 0.7 and px.b < 0.2:
			back_overlap_red += 1
	if back_overlap_blue == 0 or back_overlap_red > 0:
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] cylinder paper-overlap at 180 deg failed: blue=%d, red=%d" % [back_overlap_blue, back_overlap_red])
		return false

	# Проверка режима «Обернуть» на шаре (полное обёртывание 360°)
	var sph_td: Dictionary = tds_by_type["sphere"]
	pp._targets.clear()
	pp._targets.append(sph_td)
	pp._set_overlay_mode(PP_SCRIPT.OVERLAY_MODE.WRAP)
	if pp._overlay_mode != PP_SCRIPT.OVERLAY_MODE.WRAP:
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] failed to switch to WRAP mode on sphere")
		return false
	_run_occlusion_pass(pp, sph_td, loaded_img, Vector3(0.0, 0.0, 1.4), forward_l, right_l, up_l, Vector2(9.0, 4.6))
	var sph_nrm: PackedVector3Array = sph_td["texel_nrm"]
	var sph_wrap_front := 0
	var sph_wrap_back := 0
	for i in range(sph_nrm.size()):
		if not _is_texel_painted(sph_td, i):
			continue
		if sph_nrm[i].z > 0.1:
			sph_wrap_front += 1
		elif sph_nrm[i].z < -0.1:
			sph_wrap_back += 1
	if sph_wrap_front == 0 or sph_wrap_back == 0:
		for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
		pp.free()
		printerr("  [FAIL] sphere full 360 WRAP failed: front=%d, back=%d" % [sph_wrap_front, sph_wrap_back])
		return false

	# Проверка запрета/отката WRAP на кольце и carved
	for non_wrap_ty in ["ring", "carved"]:
		var nw_td: Dictionary = tds_by_type[non_wrap_ty]
		pp._targets.clear()
		pp._targets.append(nw_td)
		pp._set_overlay_mode(PP_SCRIPT.OVERLAY_MODE.WRAP)
		if pp._overlay_mode != PP_SCRIPT.OVERLAY_MODE.PROJECTION:
			for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
			pp.free()
			printerr("  [FAIL] %s allowed WRAP mode via _set_overlay_mode" % non_wrap_ty)
			return false
		# Принудительно ставим WRAP в обход UI и убеждаемся в безопасном откате на проекцию
		pp._overlay_mode = PP_SCRIPT.OVERLAY_MODE.WRAP
		var nw_aabb: AABB = (nw_td["mesh_instance"] as MeshInstance3D).mesh.get_aabb()
		var nw_hit: Dictionary = _pick_surface_sample(nw_td["texel_pos"], nw_td["texel_nrm"], nw_aabb.get_center(), forward_l, right_l, up_l)
		_run_occlusion_pass(pp, nw_td, loaded_img, nw_hit["pos"], forward_l, right_l, up_l, Vector2(2.0, 2.0))
		var nw_fb := _count_proj_front_back(nw_td, forward_l)
		if nw_fb[0] == 0 or nw_fb[1] > 0:
			for k in tds_by_type.keys(): (tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
			pp.free()
			printerr("  [FAIL] %s forced WRAP fallback failed: front=%d, back=%d" % [non_wrap_ty, nw_fb[0], nw_fb[1]])
			return false

	for k in tds_by_type.keys():
		(tds_by_type[k]["mesh_instance"] as MeshInstance3D).free()
	pp.free()
	print("  [OK] all 9 reference shapes (center/edge/tile) & PROJECTION/WRAP modes verified (cube_side=%d, cyl_cap=%d, cyl_overlap_b=%d, sph_back=%d)" % [wrap_side, cap_painted, back_overlap_blue, sph_wrap_back])
	return true

func _test_smooth_surface_normal() -> bool:
	var pp = PP_SCRIPT.new()

	# 1. Цилиндр (16 сегментов): плавная нормаль вдоль дуги 90° и плоская на верхней крышке
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 2.0
	cyl.radial_segments = 16
	cyl.rings = 1
	var cyl_un: Dictionary = PP_SCRIPT.unwrap_mesh_charts(cyl)
	var cyl_mesh: ArrayMesh = cyl_un["mesh"]
	var cyl_topo: Dictionary = PP_SCRIPT._build_mesh_unfold_topology(cyl_mesh)

	var prev_n := Vector3.ZERO
	var max_cyl_step_deg := 0.0
	for k in range(20):
		var a := deg_to_rad(float(k) * 90.0 / 19.0)
		var radial := Vector3(sin(a), 0.0, cos(a))
		var p := radial * 0.98
		var sn := PP_SCRIPT._sample_smooth_surface_normal(cyl_topo, p, -1, radial)
		if k > 0:
			var step_deg := rad_to_deg(prev_n.angle_to(sn))
			max_cyl_step_deg = maxf(max_cyl_step_deg, step_deg)
		prev_n = sn
	if max_cyl_step_deg >= 8.0:
		pp.free()
		printerr("  [FAIL] cylinder smooth normal jumped %.2f deg (expected < 8 deg)" % max_cyl_step_deg)
		return false

	for cap_p in [Vector3(0.0, 1.0, 0.0), Vector3(0.85, 1.0, 0.2), Vector3(-0.6, 1.0, 0.7)]:
		var cap_n := PP_SCRIPT._sample_smooth_surface_normal(cyl_topo, cap_p, -1, Vector3.UP)
		var cap_err := rad_to_deg(cap_n.angle_to(Vector3.UP))
		if cap_err >= 0.5:
			pp.free()
			printerr("  [FAIL] cylinder cap normal tilted by %.2f deg at %s" % [cap_err, str(cap_p)])
			return false

	# Проверка texel_smooth_nrm на боковом треугольнике у силуэта (плавный переход facing)
	var cyl_tmap: Dictionary = pp._build_texel_3d_map(cyl_mesh, cyl_un["img_w"], cyl_un["img_h"], cyl_topo["smooth_normals"])
	var c_tris: PackedInt32Array = cyl_tmap["tri"]
	var c_nrms: PackedVector3Array = cyl_tmap["nrm"]
	var c_snrms: PackedVector3Array = cyl_tmap["smooth_nrm"]
	var tri_min_f: Dictionary = {}
	var tri_max_f: Dictionary = {}
	for i in range(c_tris.size()):
		if absf(c_nrms[i].y) > 0.2 or c_nrms[i].z < 0.05 or c_nrms[i].z > 0.45:
			continue
		var tid := c_tris[i]
		var f := c_snrms[i].dot(Vector3(0.0, 0.0, 1.0))
		tri_min_f[tid] = minf(float(tri_min_f.get(tid, f)), f)
		tri_max_f[tid] = maxf(float(tri_max_f.get(tid, f)), f)
	var max_tri_span := 0.0
	for tid in tri_min_f.keys():
		max_tri_span = maxf(max_tri_span, float(tri_max_f[tid]) - float(tri_min_f[tid]))
	if max_tri_span <= 0.05:
		pp.free()
		printerr("  [FAIL] cylinder texel_smooth_nrm has no smooth variation across silhouette tri (span=%.4f)" % max_tri_span)
		return false

	# 2. Сфера (16x8): плавная нормаль по экватору и меридиану
	var sph := SphereMesh.new()
	sph.radius = 1.4
	sph.height = 2.8
	sph.radial_segments = 16
	sph.rings = 8
	var sph_un: Dictionary = PP_SCRIPT.unwrap_mesh_charts(sph)
	var sph_topo: Dictionary = PP_SCRIPT._build_mesh_unfold_topology(sph_un["mesh"])
	var max_sph_step_deg := 0.0
	prev_n = Vector3.ZERO
	for k in range(20):
		var a := deg_to_rad(float(k) * 90.0 / 19.0)
		var dir := Vector3(sin(a), 0.0, cos(a))
		var sn := PP_SCRIPT._sample_smooth_surface_normal(sph_topo, dir * 1.38, -1, dir)
		if k > 0:
			max_sph_step_deg = maxf(max_sph_step_deg, rad_to_deg(prev_n.angle_to(sn)))
		prev_n = sn
	prev_n = Vector3.ZERO
	for k in range(20):
		var phi := deg_to_rad(-60.0 + float(k) * 120.0 / 19.0)
		var dir := Vector3(0.0, sin(phi), cos(phi))
		var sn := PP_SCRIPT._sample_smooth_surface_normal(sph_topo, dir * 1.38, -1, dir)
		if k > 0:
			max_sph_step_deg = maxf(max_sph_step_deg, rad_to_deg(prev_n.angle_to(sn)))
		prev_n = sn
	if max_sph_step_deg >= 10.0:
		pp.free()
		printerr("  [FAIL] sphere smooth normal jumped %.2f deg (expected < 10 deg)" % max_sph_step_deg)
		return false

	# 3. Куб: на грани у ребра нормаль остаётся строго плоской
	var box_mesh := PP_SCRIPT.create_unwrapped_box_mesh(Vector3(2.0, 2.0, 2.0))
	var box_topo: Dictionary = PP_SCRIPT._build_mesh_unfold_topology(box_mesh)
	for bp in [Vector3(0.0, 0.0, 1.0), Vector3(0.95, 0.0, 1.0), Vector3(0.95, 0.95, 1.0)]:
		var bn := PP_SCRIPT._sample_smooth_surface_normal(box_topo, bp, -1, Vector3(0.0, 0.0, 1.0))
		var b_err := rad_to_deg(bn.angle_to(Vector3(0.0, 0.0, 1.0)))
		if b_err >= 0.5:
			pp.free()
			printerr("  [FAIL] cube face normal tilted by %.2f deg near edge %s" % [b_err, str(bp)])
			return false

	pp.free()
	print("  [OK] smooth surface normal: cyl_step=%.2f deg (span=%.3f), sph_step=%.2f deg, cube/cap flat (<0.5 deg)" % [max_cyl_step_deg, max_tri_span, max_sph_step_deg])
	return true

func _run_csg_subtract(base_mesh: Mesh, base_xf: Transform3D, cutter_mesh: Mesh, cutter_xf: Transform3D, max_tris: int = 1000) -> Dictionary:
	var comb := CSGCombiner3D.new()
	comb.snap = 0.0008
	var c_base := CSGMesh3D.new()
	c_base.mesh = base_mesh
	c_base.transform = base_xf
	c_base.operation = CSGShape3D.OPERATION_UNION
	c_base.snap = 0.0008
	comb.add_child(c_base)

	var c_cut := CSGMesh3D.new()
	c_cut.mesh = cutter_mesh
	c_cut.transform = cutter_xf
	c_cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	c_cut.snap = 0.0008
	comb.add_child(c_cut)

	get_root().add_child(comb)
	comb._update_shape()
	var raw_res: ArrayMesh = comb.bake_static_mesh()
	get_root().remove_child(comb)
	comb.free()

	if raw_res == null or raw_res.get_faces().size() < 3:
		return {}
	var opt_fcs: PackedVector3Array = ED_SEL_SCRIPT._simplify_carved_faces(raw_res.get_faces(), max_tris, IO_SCRIPT.MIN_MAP_OBJECT_SIZE)
	if opt_fcs.size() < 3:
		return {}

	var bmin := opt_fcs[0]
	var bmax := opt_fcs[0]
	for v in opt_fcs:
		bmin = bmin.min(v)
		bmax = bmax.max(v)
	var ctr := (bmin + bmax) * 0.5
	var local_fcs := PackedVector3Array()
	for t_i in range(0, opt_fcs.size() - 2, 3):
		var p0 := opt_fcs[t_i] - ctr
		var p1 := opt_fcs[t_i + 1] - ctr
		var p2 := opt_fcs[t_i + 2] - ctr
		var lv0 := Vector3(snappedf(p0.x, 0.0005), snappedf(p0.y, 0.0005), snappedf(p0.z, 0.0005))
		var lv1 := Vector3(snappedf(p1.x, 0.0005), snappedf(p1.y, 0.0005), snappedf(p1.z, 0.0005))
		var lv2 := Vector3(snappedf(p2.x, 0.0005), snappedf(p2.y, 0.0005), snappedf(p2.z, 0.0005))
		if lv0 == lv1 or lv1 == lv2 or lv2 == lv0:
			continue
		local_fcs.append(lv0)
		local_fcs.append(lv1)
		local_fcs.append(lv2)
	return {"verts": local_fcs, "ctr": ctr}

func _decode_paint_png(od: Dictionary) -> Image:
	var buf := Marshalls.base64_to_raw(str(od.get("paint_png", "")))
	var img := Image.new()
	if buf.is_empty() or img.load_png_from_buffer(buf) != OK:
		return null
	return img

func _test_cut_holes_and_deform_paint() -> bool:
	var pp = PP_SCRIPT.new()
	var box_sz := Vector3(2.0, 2.0, 2.0)
	var world_pos := Vector3(1.0, 2.0, -0.5)
	var layout: Dictionary = PP_SCRIPT.calc_uniform_box_layout(box_sz, 2)
	var bm: ArrayMesh = PP_SCRIPT.create_unwrapped_box_mesh(box_sz, box_sz, 2)
	var tmap0: Dictionary = pp._build_texel_3d_map(bm, layout["img_w"], layout["img_h"])
	var img0 := Image.create(layout["img_w"], layout["img_h"], false, Image.FORMAT_RGBA8)
	img0.fill(Color(0.0, 0.0, 0.0, 0.0))

	var pos0: PackedVector3Array = tmap0["pos"]
	var nrm0: PackedVector3Array = tmap0["nrm"]
	var coords0: PackedInt32Array = tmap0["coords"]
	for i in range(pos0.size()):
		if nrm0[i].z > 0.9 and absf(pos0[i].x) <= 0.85 and absf(pos0[i].y) <= 0.85:
			var rc := clampf((pos0[i].x + 0.85) / 1.70, 0.0, 1.0)
			var gc := clampf((pos0[i].y + 0.85) / 1.70, 0.0, 1.0)
			img0.set_pixel(coords0[i * 2], coords0[i * 2 + 1], Color(rc, gc, 0.25, 1.0))

	var base_b64 := Marshalls.raw_to_base64(img0.save_png_to_buffer())
	var base_od: Dictionary = {
		"type": "block",
		"pos": [world_pos.x, world_pos.y, world_pos.z],
		"rot": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0],
		"paint_png": base_b64,
		"paint_box": true,
		"paint_unwrapped": true,
		"paint_v": 3,
		"paint_size": [box_sz.x, box_sz.y, box_sz.z]
	}
	var soup0: Dictionary = PP_SCRIPT.extract_object_paint_soup(base_od)
	var old_local_verts: PackedVector3Array = soup0["verts"]
	var old_uvs: PackedVector2Array = soup0["uvs"]
	var old_world_verts := PackedVector3Array()
	old_world_verts.resize(old_local_verts.size())
	for i in range(old_local_verts.size()):
		old_world_verts[i] = old_local_verts[i] + world_pos
	var base_xf := Transform3D(Basis.IDENTITY, world_pos)

	# 1. Сквозное круглое отверстие прямо по картинке
	var hole_mesh: ArrayMesh = ED_SEL_SCRIPT._build_hole_cutter_mesh("circle", 0.35, 3.0)
	var hole_res := _run_csg_subtract(bm, base_xf, hole_mesh, Transform3D(Basis.IDENTITY, world_pos), 600)
	if hole_res.is_empty():
		pp.free()
		printerr("  [FAIL] CSG hole subtract returned empty mesh")
		return false
	var hole_nd := {"type": "carved", "paint_png": base_b64}
	PP_SCRIPT.reunwrap_and_remap_paint(hole_nd, hole_res["verts"], PackedVector2Array(), old_world_verts, old_uvs, hole_res["ctr"])
	var hole_img := _decode_paint_png(hole_nd)
	var hole_carved := PP_SCRIPT.create_unwrapped_carved_mesh(IO_SCRIPT.opt2_soup_to_flat(hole_res["verts"]), hole_nd["paint_uv"])
	var hole_map: Dictionary = pp._build_texel_3d_map(hole_carved, hole_img.get_width(), hole_img.get_height())
	var h_pos: PackedVector3Array = hole_map["pos"]
	var h_nrm: PackedVector3Array = hole_map["nrm"]
	var h_coords: PackedInt32Array = hole_map["coords"]
	var hole_front_ok := 0
	var hole_front_bad := 0
	var hole_wall_leaked := 0
	var hole_outside_leaked := 0
	for i in range(h_pos.size()):
		var wp: Vector3 = h_pos[i] + (hole_res["ctr"] as Vector3)
		var dx := wp.x - world_pos.x
		var dy := wp.y - world_pos.y
		var r_xy := sqrt(dx * dx + dy * dy)
		var px := hole_img.get_pixel(h_coords[i * 2], h_coords[i * 2 + 1])
		if h_nrm[i].z > 0.9:
			if r_xy >= 0.42 and absf(dx) <= 0.78 and absf(dy) <= 0.78:
				var exp_r := (dx + 0.85) / 1.70
				var exp_g := (dy + 0.85) / 1.70
				if px.a > 0.5 and absf(px.r - exp_r) < 0.08 and absf(px.g - exp_g) < 0.08:
					hole_front_ok += 1
				else:
					hole_front_bad += 1
			elif absf(dx) > 0.90 or absf(dy) > 0.90:
				if px.a > 0.05:
					hole_outside_leaked += 1
		elif r_xy < 0.40 and px.a > 0.05:
			hole_wall_leaked += 1
	if hole_front_ok < 500 or hole_front_bad > 0 or hole_wall_leaked > 0 or hole_outside_leaked > 0:
		pp.free()
		printerr("  [FAIL] CSG hole paint remap: ok=%d, bad=%d, wall_leaked=%d, out_leaked=%d" % [hole_front_ok, hole_front_bad, hole_wall_leaked, hole_outside_leaked])
		return false

	# 2. Отсечение правой части со сдвигом центра + проверка ctr == Vector3.ZERO
	var cut_half := BoxMesh.new()
	cut_half.size = Vector3(1.5, 3.0, 3.0)
	var cut_res := _run_csg_subtract(bm, base_xf, cut_half, Transform3D(Basis.IDENTITY, world_pos + Vector3(0.85, 0.0, 0.0)))
	if cut_res.is_empty():
		pp.free()
		printerr("  [FAIL] CSG half-cut returned empty mesh")
		return false
	var cut_nd := {"type": "carved", "paint_png": base_b64}
	PP_SCRIPT.reunwrap_and_remap_paint(cut_nd, cut_res["verts"], PackedVector2Array(), old_world_verts, old_uvs, cut_res["ctr"])
	var cut_img := _decode_paint_png(cut_nd)
	var cut_carved := PP_SCRIPT.create_unwrapped_carved_mesh(IO_SCRIPT.opt2_soup_to_flat(cut_res["verts"]), cut_nd["paint_uv"])
	var cut_map: Dictionary = pp._build_texel_3d_map(cut_carved, cut_img.get_width(), cut_img.get_height())
	var c_pos: PackedVector3Array = cut_map["pos"]
	var c_nrm: PackedVector3Array = cut_map["nrm"]
	var c_coords: PackedInt32Array = cut_map["coords"]
	var cut_ok := 0
	var cut_bad := 0
	var cut_wall_leaked := 0
	for i in range(c_pos.size()):
		var wp: Vector3 = c_pos[i] + (cut_res["ctr"] as Vector3)
		var dx := wp.x - world_pos.x
		var dy := wp.y - world_pos.y
		var px := cut_img.get_pixel(c_coords[i * 2], c_coords[i * 2 + 1])
		if c_nrm[i].z > 0.9 and dx >= -0.78 and dx <= 0.03 and absf(dy) <= 0.78:
			var exp_r := (dx + 0.85) / 1.70
			var exp_g := (dy + 0.85) / 1.70
			if px.a > 0.5 and absf(px.r - exp_r) < 0.08 and absf(px.g - exp_g) < 0.08:
				cut_ok += 1
			else:
				cut_bad += 1
		elif c_nrm[i].x > 0.9 and px.a > 0.05:
			cut_wall_leaked += 1
	if cut_ok < 400 or cut_bad > 0 or cut_wall_leaked > 0:
		pp.free()
		printerr("  [FAIL] CSG half-cut remap: ok=%d, bad=%d, wall_leaked=%d" % [cut_ok, cut_bad, cut_wall_leaked])
		return false

	# Доп. проверка: когда центр нового куска совпадает с Vector3.ZERO (rescale_old_aabb=false по умолчанию)
	var z_old_world := PackedVector3Array()
	z_old_world.resize(old_local_verts.size())
	var z_shift := Vector3(0.45, 0.0, 0.0)
	for i in range(old_local_verts.size()):
		z_old_world[i] = old_local_verts[i] + z_shift
	var z_res := _run_csg_subtract(bm, Transform3D(Basis.IDENTITY, z_shift), cut_half, Transform3D(Basis.IDENTITY, z_shift + Vector3(0.85, 0.0, 0.0)))
	var z_nd := {"type": "carved", "paint_png": base_b64}
	PP_SCRIPT.reunwrap_and_remap_paint(z_nd, z_res["verts"], PackedVector2Array(), z_old_world, old_uvs, Vector3.ZERO)
	var z_img := _decode_paint_png(z_nd)
	var z_carved := PP_SCRIPT.create_unwrapped_carved_mesh(IO_SCRIPT.opt2_soup_to_flat(z_res["verts"]), z_nd["paint_uv"])
	var z_map: Dictionary = pp._build_texel_3d_map(z_carved, z_img.get_width(), z_img.get_height())
	var z_ok := 0
	var z_bad := 0
	for i in range((z_map["pos"] as PackedVector3Array).size()):
		var wp: Vector3 = z_map["pos"][i]
		var dx := wp.x - z_shift.x
		var dy := wp.y - z_shift.y
		var px := z_img.get_pixel(z_map["coords"][i * 2], z_map["coords"][i * 2 + 1])
		if z_map["nrm"][i].z > 0.9 and dx >= -0.78 and dx <= 0.03 and absf(dy) <= 0.78:
			if px.a > 0.5 and absf(px.r - (dx + 0.85) / 1.70) < 0.08 and absf(px.g - (dy + 0.85) / 1.70) < 0.08:
				z_ok += 1
			else:
				z_bad += 1
	if z_ok < 400 or z_bad > 0:
		pp.free()
		printerr("  [FAIL] CSG cut with ctr==ZERO caused AABB distortion: ok=%d, bad=%d" % [z_ok, z_bad])
		return false

	# 3. Разделение объекта на две половинки
	var split_cutter := BoxMesh.new()
	split_cutter.size = Vector3(0.4, 3.0, 3.0)
	var split_res := _run_csg_subtract(bm, base_xf, split_cutter, base_xf)
	if split_res.is_empty():
		pp.free()
		printerr("  [FAIL] CSG split returned empty mesh")
		return false
	var split_nd := {"type": "carved", "paint_png": base_b64}
	PP_SCRIPT.reunwrap_and_remap_paint(split_nd, split_res["verts"], PackedVector2Array(), old_world_verts, old_uvs, split_res["ctr"])
	var split_img := _decode_paint_png(split_nd)
	var split_carved := PP_SCRIPT.create_unwrapped_carved_mesh(IO_SCRIPT.opt2_soup_to_flat(split_res["verts"]), split_nd["paint_uv"])
	var split_map: Dictionary = pp._build_texel_3d_map(split_carved, split_img.get_width(), split_img.get_height())
	var s_pos: PackedVector3Array = split_map["pos"]
	var s_nrm: PackedVector3Array = split_map["nrm"]
	var s_coords: PackedInt32Array = split_map["coords"]
	var left_ok := 0
	var right_ok := 0
	var split_bad := 0
	var split_inner_leaked := 0
	for i in range(s_pos.size()):
		var wp: Vector3 = s_pos[i] + (split_res["ctr"] as Vector3)
		var dx := wp.x - world_pos.x
		var dy := wp.y - world_pos.y
		var px := split_img.get_pixel(s_coords[i * 2], s_coords[i * 2 + 1])
		if s_nrm[i].z > 0.9 and absf(dy) <= 0.78:
			if (dx >= -0.78 and dx <= -0.25) or (dx >= 0.25 and dx <= 0.78):
				if px.a > 0.5 and absf(px.r - (dx + 0.85) / 1.70) < 0.08 and absf(px.g - (dy + 0.85) / 1.70) < 0.08:
					if dx < 0.0:
						left_ok += 1
					else:
						right_ok += 1
				else:
					split_bad += 1
		elif absf(dx) < 0.23 and absf(s_nrm[i].x) > 0.9 and px.a > 0.05:
			split_inner_leaked += 1
	if left_ok < 200 or right_ok < 200 or split_bad > 0 or split_inner_leaked > 0:
		pp.free()
		printerr("  [FAIL] CSG split remap: left=%d, right=%d, bad=%d, inner_leaked=%d" % [left_ok, right_ok, split_bad, split_inner_leaked])
		return false

	# 4. Объёмная шарообразная впадина на передней грани
	var sph_cut := SphereMesh.new()
	sph_cut.radius = 0.55
	sph_cut.height = 1.10
	sph_cut.radial_segments = 16
	sph_cut.rings = 8
	var sph_res := _run_csg_subtract(bm, base_xf, sph_cut, Transform3D(Basis.IDENTITY, world_pos + Vector3(0.0, 0.0, 1.0)))
	if sph_res.is_empty():
		pp.free()
		printerr("  [FAIL] CSG sphere cavity returned empty mesh")
		return false
	var sph_nd := {"type": "carved", "paint_png": base_b64}
	PP_SCRIPT.reunwrap_and_remap_paint(sph_nd, sph_res["verts"], PackedVector2Array(), old_world_verts, old_uvs, sph_res["ctr"])
	var sph_img := _decode_paint_png(sph_nd)
	var sph_carved := PP_SCRIPT.create_unwrapped_carved_mesh(IO_SCRIPT.opt2_soup_to_flat(sph_res["verts"]), sph_nd["paint_uv"])
	var sph_map: Dictionary = pp._build_texel_3d_map(sph_carved, sph_img.get_width(), sph_img.get_height())
	var sc_pos: PackedVector3Array = sph_map["pos"]
	var sc_nrm: PackedVector3Array = sph_map["nrm"]
	var sc_coords: PackedInt32Array = sph_map["coords"]
	var cav_front_ok := 0
	var cav_front_bad := 0
	var cav_inside_leaked := 0
	for i in range(sc_pos.size()):
		var wp: Vector3 = sc_pos[i] + (sph_res["ctr"] as Vector3)
		var dx := wp.x - world_pos.x
		var dy := wp.y - world_pos.y
		var dz := wp.z - world_pos.z
		var r_xy := sqrt(dx * dx + dy * dy)
		var px := sph_img.get_pixel(sc_coords[i * 2], sc_coords[i * 2 + 1])
		if dz < 0.97 and r_xy < 0.53:
			if px.a > 0.05:
				cav_inside_leaked += 1
		elif sc_nrm[i].z > 0.9 and r_xy >= 0.62 and absf(dx) <= 0.78 and absf(dy) <= 0.78:
			if px.a > 0.5 and absf(px.r - (dx + 0.85) / 1.70) < 0.08 and absf(px.g - (dy + 0.85) / 1.70) < 0.08:
				cav_front_ok += 1
			else:
				cav_front_bad += 1
	if cav_front_ok < 350 or cav_front_bad > 0 or cav_inside_leaked > 0:
		pp.free()
		printerr("  [FAIL] CSG sphere cavity remap: ok=%d, bad=%d, crater_leaked=%d" % [cav_front_ok, cav_front_bad, cav_inside_leaked])
		return false

	# 5. Эластичное растяжение при деформации клеткой (CageDeform), пластике (SculptMesh) и трансформации не-бокса
	# 5a) Деформация клеткой 3x3x3
	var cg_box := AABB(Vector3(-1.0, -1.0, -1.0), Vector3(2.0, 2.0, 2.0))
	var cage: PackedVector3Array = CG_SCRIPT.lattice(cg_box)
	for ci in range(CG_SCRIPT.NP):
		if cage[ci].y > 0.5:
			cage[ci] += Vector3(0.8, 0.6, 0.0)
	var sub_res: Array = CG_SCRIPT.subdivide_with_uv(old_local_verts, old_uvs, 0.5, 1000)
	var def_verts: PackedVector3Array = CG_SCRIPT.deform_soup(sub_res[0], cg_box, cage)
	var def_uvs: PackedVector2Array = sub_res[1]
	var d_min := def_verts[0]
	var d_max := def_verts[0]
	for p in def_verts:
		d_min = d_min.min(p)
		d_max = d_max.max(p)
	var d_ctr := (d_min + d_max) * 0.5
	var def_local := PackedVector3Array()
	def_local.resize(def_verts.size())
	for vi in range(def_verts.size()):
		var lv := def_verts[vi] - d_ctr
		def_local[vi] = Vector3(snappedf(lv.x, 0.001), snappedf(lv.y, 0.001), snappedf(lv.z, 0.001))
	var cg_nd := {"type": "carved", "paint_png": base_b64}
	PP_SCRIPT.reunwrap_and_remap_paint(cg_nd, def_local, def_uvs)
	var cg_img := _decode_paint_png(cg_nd)
	var cg_carved := PP_SCRIPT.create_unwrapped_carved_mesh(IO_SCRIPT.opt2_soup_to_flat(def_local), cg_nd["paint_uv"])
	var cg_map: Dictionary = pp._build_texel_3d_map(cg_carved, cg_img.get_width(), cg_img.get_height())
	var cg_stretched_ok := 0
	for i in range((cg_map["pos"] as PackedVector3Array).size()):
		var wp: Vector3 = cg_map["pos"][i] + d_ctr
		if wp.y > 1.05 and cg_map["nrm"][i].z > 0.8:
			var px := cg_img.get_pixel(cg_map["coords"][i * 2], cg_map["coords"][i * 2 + 1])
			if px.a > 0.5 and px.g > 0.7:
				cg_stretched_ok += 1
	if cg_stretched_ok < 100:
		pp.free()
		printerr("  [FAIL] CageDeform elastic paint failed: stretched_ok=%d" % cg_stretched_ok)
		return false

	# 5b) Пластика (SculptMesh)
	var sm = SCULPT_SCRIPT.from_soup(old_local_verts, 0.001, old_uvs)
	sm.tessellate(0.35, 1000)
	sm.build_hash(0.7)
	sm.apply_brush(Vector3(0.0, 0.0, 1.0), 0.7, 0.45, 1, Vector3.BACK)
	var s_verts: PackedVector3Array = sm.to_soup()
	var s_uvs: PackedVector2Array = sm.to_soup_uvs()
	var pl_nd := {"type": "carved", "paint_png": base_b64}
	PP_SCRIPT.reunwrap_and_remap_paint(pl_nd, s_verts, s_uvs)
	var pl_img := _decode_paint_png(pl_nd)
	var pl_carved := PP_SCRIPT.create_unwrapped_carved_mesh(IO_SCRIPT.opt2_soup_to_flat(s_verts), pl_nd["paint_uv"])
	var pl_map: Dictionary = pp._build_texel_3d_map(pl_carved, pl_img.get_width(), pl_img.get_height())
	var pl_bulge_ok := 0
	for i in range((pl_map["pos"] as PackedVector3Array).size()):
		if pl_map["pos"][i].z > 1.15:
			var px := pl_img.get_pixel(pl_map["coords"][i * 2], pl_map["coords"][i * 2 + 1])
			if px.a > 0.5:
				pl_bulge_ok += 1
	if pl_bulge_ok < 40:
		pp.free()
		printerr("  [FAIL] SculptMesh elastic paint failed: bulge_ok=%d" % pl_bulge_ok)
		return false

	# 5c) Масштабирование не-бокса (сфера с разным числом сегментов -> rescale_old_aabb=true)
	var sph_small := SphereMesh.new()
	sph_small.radius = 0.6
	sph_small.height = 1.2
	sph_small.radial_segments = 12
	sph_small.rings = 6
	var sph_un: Dictionary = PP_SCRIPT.unwrap_mesh_charts(sph_small)
	var sph_img0 := Image.create(sph_un["img_w"], sph_un["img_h"], false, Image.FORMAT_RGBA8)
	sph_img0.fill(Color(0.2, 0.8, 0.4, 1.0))
	var sph_od := {
		"type": "sphere",
		"paint_png": Marshalls.raw_to_base64(sph_img0.save_png_to_buffer()),
		"paint_uv": PP_SCRIPT.to_flat_uv(sph_un["uvs"])
	}
	var sph_big := SphereMesh.new()
	sph_big.radius = 1.8
	sph_big.height = 2.6
	sph_big.radial_segments = 16
	sph_big.rings = 8
	var sph_big_faces := sph_big.get_faces()
	PP_SCRIPT.reunwrap_and_remap_paint(sph_od, sph_big_faces, PackedVector2Array(), sph_small.get_faces(), sph_un["uvs"], Vector3.ZERO, true)
	var sph_big_img := _decode_paint_png(sph_od)
	var sph_big_mesh := PP_SCRIPT.create_unwrapped_complex_mesh("sphere", Vector3(1.8, 1.3, 1.8), sph_od["paint_uv"], sph_od)
	var sph_big_map: Dictionary = pp._build_texel_3d_map(sph_big_mesh, sph_big_img.get_width(), sph_big_img.get_height())
	var sph_painted := 0
	for i in range((sph_big_map["coords"] as PackedInt32Array).size() / 2):
		var px := sph_big_img.get_pixel(sph_big_map["coords"][i * 2], sph_big_map["coords"][i * 2 + 1])
		if px.a > 0.5 and px.g > 0.6:
			sph_painted += 1
	if sph_painted < 1000:
		pp.free()
		printerr("  [FAIL] Sphere rescale_old_aabb elastic paint failed: painted=%d" % sph_painted)
		return false

	pp.free()
	print("  [OK] cut/hole/split/cavity & elastic deform: hole=%d, cut=%d (ctr0=%d), split=%d+%d, cavity=%d, cage=%d, sculpt=%d, sph_scale=%d" % [
		hole_front_ok, cut_ok, z_ok, left_ok, right_ok, cav_front_ok, cg_stretched_ok, pl_bulge_ok, sph_painted
	])
	return true
