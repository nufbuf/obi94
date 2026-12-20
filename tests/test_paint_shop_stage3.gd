extends SceneTree

# ==============================================================================
# test_paint_shop_stage3.gd: Проверка Этапа 3 плана PLAN-paint-shop
#   3.1: Общая библиотека наклеек (Decal из TextureLib), сохранение в .obimap,
#        защита FPS на iGPU (лимит <= 64, distance_fade, глубина, cull_mask,
#        изоляция слоёв дрона/мяча, сохранение MultiMesh-батчинга),
#        ползунок «Вживить в стену» (albedo_mix + прозрачность) и неон-стикеры
#   3.2: Размещение наклеек 3D-рамкой PixelOverlayGizmo, «Впечь в краску»
#        (включая перенос неона в glow-маску и Undo), стартовый пак «FPV-арена»
#        (15 стикеров, 0 байт в .obimap) и лента «Мои стикеры»
# ==============================================================================

const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const DecalPackLib = preload("res://scripts/maps/painter/decal_pack_lib.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")
const DroneModelBuilder = preload("res://scripts/drone/drone_model_builder.gd")
const DroneMeshModel = preload("res://scripts/world/drone_mesh_model.gd")

var _tmp_files: Array[String] = []
var _cleanup_sticker_ids: Array[String] = []
var _cleanup_nodes: Array[Node] = []


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()
	for sid in _cleanup_sticker_ids:
		DecalPackLib.remove_user_sticker(sid)
	_cleanup_sticker_ids.clear()
	for fp in _tmp_files:
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fp))
	_tmp_files.clear()
	TextureLib.set_textures({})
	DecalPackLib.clear_caches()
	CustomMapIO._decal_flip_tex_cache.clear()


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _make_test_photo(w: int, h: int, col: Color, with_alpha_hole: bool = false) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var c := Color(
				clampf(col.r + 0.25 * sin(float(x) * 0.08), 0.0, 1.0),
				clampf(col.g + 0.20 * cos(float(y) * 0.07), 0.0, 1.0),
				col.b,
				col.a
			)
			if with_alpha_hole and x < 16 and y < 16:
				c = Color(0.0, 0.0, 0.0, 0.0)
			img.set_pixel(x, y, c)
	return img


func _collect_mesh_instances(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for ch in node.get_children():
		_collect_mesh_instances(ch, out)


func _make_painter_cube(scale_v: Vector3 = Vector3(2.0, 2.0, 2.0), map_data: Dictionary = {}) -> Dictionary:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = scale_v * 2.0
	mi.mesh = bm
	n.add_child(mi)
	var obj := {
		"type": "block",
		"pos": [0.0, 0.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [scale_v.x, scale_v.y, scale_v.z],
		"color": [0.55, 0.58, 0.62, 1.0],
		"tex": 0,
	}
	var pp := PixelPainter.new()
	root.add_child(pp)
	pp.setup_multi([n], [obj], map_data)
	_cleanup_nodes.append(pp)
	_cleanup_nodes.append(n)
	return {"pp": pp, "node": n, "obj": obj}


func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   STAGE 3 PAINT SHOP VERIFICATION (DECALS & FPV PACK)")
	print("=".repeat(60))

	# ------------------------------------------------------------------
	# Test 1: Стартовый пак «FPV-арена» (DecalPackLib)
	# ------------------------------------------------------------------
	print("\n--- Test 1: Starter pack 'FPV-arena' (15 stickers, 256x256, mipmaps) ---")
	if not _check(DecalPackLib.PACK_ITEMS.size() == 15, "Starter pack must contain 15 items (got %d)" % DecalPackLib.PACK_ITEMS.size()):
		return
	var expected_ids := [
		"fpv_arrow", "fpv_chevron", "fpv_goal", "fpv_hazard", "fpv_crosshair", "fpv_scuff",
		"fpv_01", "fpv_02", "fpv_03", "fpv_04", "fpv_05", "fpv_06", "fpv_07", "fpv_08", "fpv_09"
	]
	for pid in expected_ids:
		if not _check(DecalPackLib.is_pack_id(pid), "is_pack_id must accept " + pid):
			return
		var im := DecalPackLib.get_sticker_image(pid)
		if not _check(im != null and not im.is_empty() and im.get_width() == 256 and im.get_height() == 256 and im.get_format() == Image.FORMAT_RGBA8, "Pack sticker image invalid for " + pid):
			return
		var opaque_px := 0
		for py in range(0, 256, 8):
			for px in range(0, 256, 8):
				if im.get_pixel(px, py).a > 0.2:
					opaque_px += 1
		if not _check(opaque_px >= 10, "Pack sticker has too few visible pixels: " + pid):
			return
		var tx1 := DecalPackLib.get_sticker_texture(pid)
		var tx2 := DecalPackLib.get_sticker_texture(pid)
		if not _check(tx1 != null and tx1 == tx2 and tx1.get_image().has_mipmaps(), "Pack sticker texture must have mipmaps and cache: " + pid):
			return
	if not _check(not DecalPackLib.is_pack_id("fpv_99") and not DecalPackLib.is_pack_id("unknown"), "Invalid pack id must be rejected"):
		return
	print("✅ Test 1 PASS: All 15 FPV-arena starter stickers verified")

	# ------------------------------------------------------------------
	# Test 2: Общая библиотека стикеров (TextureLib + DecalPackLib)
	# ------------------------------------------------------------------
	print("\n--- Test 2: Shared TextureLib sticker library & user://stickers ---")
	var big_sticker_img := _make_test_photo(1024, 768, Color(0.95, 0.35, 0.15, 1.0), true)
	var sticker_rec := TextureLib.build_sticker_from_image(big_sticker_img, "ТестСтикер", "Пилот", TextureLib.DEFAULT_IMPORT_DIM)
	if not _check(not sticker_rec.is_empty() and str(sticker_rec.get("kind", "")) == "sticker", "build_sticker_from_image must return sticker record"):
		return
	var st_id := str(sticker_rec["id"])
	if not _check(int(sticker_rec.get("w", 0)) <= 512 and int(sticker_rec.get("h", 0)) <= 512 and str(sticker_rec.get("fmt", "")) == "webp", "Sticker must be auto-compressed to <= 512 WebP"):
		return

	_cleanup_sticker_ids.append(st_id)
	if not _check(DecalPackLib.save_user_sticker(sticker_rec), "save_user_sticker failed"):
		return
	var ulist := DecalPackLib.list_user_stickers({"textures": {st_id: sticker_rec}, "decals": []})
	var found_st := false
	for uitem in ulist:
		if str((uitem as Dictionary).get("id", "")) == st_id:
			found_st = true
			break
	if not _check(found_st, "list_user_stickers must return saved sticker"):
		return

	var unused_rec := TextureLib.build_sticker_from_image(_make_test_photo(128, 128, Color(0.2, 0.8, 0.4, 1.0)), "Лишний")
	var unused_id := str(unused_rec["id"])
	var tex_map := {st_id: sticker_rec, unused_id: unused_rec}
	TextureLib.set_textures(tex_map)

	var reused_decals: Array = []
	for di in range(30):
		reused_decals.append({
			"id": "d_re_%02d" % di,
			"tex_id": st_id,
			"pos": [float(di) * 0.5, 1.0, 0.0],
			"rot": [0.0, 0.0, 0.0],
			"size": [1.2, 0.35, 1.2],
		})
	var first_tex := CustomMapIO.resolve_decal_texture(reused_decals[0])
	if not _check(first_tex != null, "resolve_decal_texture returned null"):
		return
	for di2 in range(1, reused_decals.size()):
		if not _check(CustomMapIO.resolve_decal_texture(reused_decals[di2]) == first_tex, "All 30 decals with same tex_id must share single ImageTexture"):
			return

	var prune_test_data := {"textures": tex_map.duplicate(false), "objects": [], "decals": reused_decals}
	var used_ids := TextureLib.collect_used_ids(prune_test_data)
	if not _check(used_ids.has(st_id) and not used_ids.has(unused_id), "collect_used_ids must track decals tex_id"):
		return
	var pruned_cnt := TextureLib.prune_unused(prune_test_data)
	if not _check(pruned_cnt == 1 and (prune_test_data["textures"] as Dictionary).has(st_id) and not (prune_test_data["textures"] as Dictionary).has(unused_id), "prune_unused must keep decal tex_id and drop unused"):
		return
	print("✅ Test 2 PASS: Shared TextureLib sticker reuse, compression & prune_unused verified")

	# ------------------------------------------------------------------
	# Test 3: Защита FPS на iGPU, Decal свойства и изоляция дрона
	# ------------------------------------------------------------------
	print("\n--- Test 3: Decal iGPU safeguards, Blend-to-Wall, Neon, Flip & Actor layer isolation ---")
	var over_80: Array = []
	for oi in range(80):
		over_80.append({
			"pack_id": "fpv_arrow",
			"pos": [float(oi), 2.0, 0.0],
			"size": [1.5, 9.5 if (oi % 2 == 0) else 0.001, 1.5],
			"blend": 2.5,
			"opacity": 0.001,
			"neon": (oi % 2 == 0),
			"neon_energy": 12.0,
		})
	var cleaned_64 := CustomMapIO.clean_decals_array(over_80)
	if not _check(cleaned_64.size() == CustomMapIO.MAX_MAP_DECALS and CustomMapIO.MAX_MAP_DECALS == 64, "clean_decals_array must clamp count to 64"):
		return
	var cd0: Dictionary = cleaned_64[0]
	var cd1: Dictionary = cleaned_64[1]
	if not _check(is_equal_approx(float(cd0["size"][1]), CustomMapIO.DECAL_MAX_DEPTH) and is_equal_approx(float(cd1["size"][1]), CustomMapIO.DECAL_MIN_DEPTH), "Decal depth must clamp to [DECAL_MIN_DEPTH, DECAL_MAX_DEPTH]"):
		return
	if not _check(is_equal_approx(float(cd0["blend"]), 1.0) and is_equal_approx(float(cd0["opacity"]), 0.05) and is_equal_approx(float(cd0["neon_energy"]), 4.0), "Decal blend/opacity/neon_energy clamping mismatch"):
		return

	var host_decals := Node3D.new()
	root.add_child(host_decals)
	_cleanup_nodes.append(host_decals)
	var sample_decals := [
		{"id": "d_plain", "pack_id": "fpv_goal", "pos": [0.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "size": [2.0, 0.3, 1.0], "blend": 0.0, "opacity": 1.0, "neon": false},
		{"id": "d_blend_neon", "pack_id": "fpv_arrow", "pos": [3.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "size": [2.0, 0.3, 2.0], "blend": 1.0, "opacity": 1.0, "neon": true, "neon_energy": 2.4},
		{"id": "d_flipped", "tex_id": st_id, "pos": [6.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "size": [1.5, 0.3, 1.5], "flip_x": true, "flip_y": true},
	]
	var decals_root := CustomMapIO.build_decals(host_decals, sample_decals, false)
	if not _check(decals_root != null and decals_root.get_child_count() == 3, "build_decals must create MapDecals with 3 Decal nodes"):
		return
	var dn_plain := decals_root.get_child(0) as Decal
	var dn_blend := decals_root.get_child(1) as Decal
	var dn_flip := decals_root.get_child(2) as Decal
	if not _check(dn_plain.cull_mask == CustomMapIO.DECAL_CULL_MASK and CustomMapIO.DECAL_CULL_MASK == 1, "Decal cull_mask must equal DECAL_CULL_MASK (1)"):
		return
	if not _check(dn_plain.distance_fade_enabled == true and is_equal_approx(dn_plain.albedo_mix, 1.0) and dn_plain.texture_emission == null and is_equal_approx(dn_plain.emission_energy, 0.0), "Plain decal properties mismatch"):
		return
	if not _check(is_equal_approx(dn_blend.albedo_mix, 0.50) and dn_blend.modulate.a < 0.85 and dn_blend.texture_emission != null and is_equal_approx(dn_blend.emission_energy, 2.4), "Blend + Neon decal properties mismatch"):
		return
	if not _check(dn_flip.texture_albedo != null and dn_flip.texture_albedo != first_tex, "Flipped decal must produce flipped ImageTexture"):
		return

	var decals_prev_root := CustomMapIO.build_decals(host_decals, sample_decals, true)
	var dn_prev := decals_prev_root.get_child(0) as Decal
	if not _check(dn_prev.distance_fade_enabled == false, "Preview decal must disable distance_fade"):
		return

	# Изоляция слоёв дронов (layers == 4, не пересекается с cull_mask = 1)
	var cine_drone := DroneModelBuilder.build_cinewhoop("hybrid", false)
	_cleanup_nodes.append(cine_drone)
	var cine_meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(cine_drone, cine_meshes)
	if not _check(not cine_meshes.is_empty(), "DroneModelBuilder.build_cinewhoop produced no MeshInstance3Ds"):
		return
	for dm in cine_meshes:
		if not _check(dm.layers == CustomMapIO.ACTOR_VISUAL_LAYER and (dm.layers & CustomMapIO.DECAL_CULL_MASK) == 0, "Drone mesh layer must be excluded from Decal cull_mask"):
			return

	var simple_drone := DroneModelBuilder.build_simple("hybrid")
	_cleanup_nodes.append(simple_drone)
	var simple_meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(simple_drone, simple_meshes)
	if not _check(not simple_meshes.is_empty(), "DroneModelBuilder.build_simple produced no MeshInstance3Ds"):
		return
	for sm_i in simple_meshes:
		if not _check(sm_i.layers == CustomMapIO.ACTOR_VISUAL_LAYER and (sm_i.layers & CustomMapIO.DECAL_CULL_MASK) == 0, "Simple drone mesh layer must be excluded from Decal cull_mask"):
			return

	var mesh_model := DroneMeshModel.new()
	root.add_child(mesh_model)
	_cleanup_nodes.append(mesh_model)
	var mm_meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(mesh_model, mm_meshes)
	if not _check(not mm_meshes.is_empty(), "DroneMeshModel produced no MeshInstance3Ds"):
		return
	for mm_i in mm_meshes:
		if not _check(mm_i.layers == CustomMapIO.ACTOR_VISUAL_LAYER and (mm_i.layers & CustomMapIO.DECAL_CULL_MASK) == 0, "DroneMeshModel mesh layer must be excluded from Decal cull_mask"):
			return
	print("✅ Test 3 PASS: iGPU limits, Blend/Neon/Flip, preview mode & actor layer isolation verified")

	# ------------------------------------------------------------------
	# Test 4: .obimap roundtrip, бюджет медиа и сохранение MultiMesh стен
	# ------------------------------------------------------------------
	print("\n--- Test 4: .obimap roundtrip, media budget (0B pack, 30x reuse) & MultiMesh ---")
	var wall_rec := TextureLib.build_from_image(_make_test_photo(256, 256, Color(0.45, 0.48, 0.52, 1.0)), "Стена", "Тест", 256, true)
	var wall_tid := str(wall_rec["id"])
	var map_d := CustomMapIO.new_map("DecalStage3Test", "Tester")
	map_d["textures"] = {wall_tid: wall_rec, st_id: sticker_rec}
	var objs: Array = []
	for wi in range(10):
		objs.append({
			"type": "block",
			"pos": [float(wi) * 4.0, 1.0, 0.0],
			"rot": [0.0, 0.0, 0.0],
			"scale": [1.0, 2.0, 1.0],
			"color": [1.0, 1.0, 1.0, 1.0],
			"tex_id": wall_tid,
			"tex_scale": 0.5,
			"tex_random": false,
		})
	map_d["objects"] = objs

	var map_decals: Array = []
	for pi in range(5):
		map_decals.append({
			"id": "d_pk_%02d" % pi,
			"pack_id": expected_ids[pi],
			"pos": [float(pi) * 4.0, 1.0, 1.01],
			"rot": [90.0, 0.0, 0.0],
			"size": [1.4, 0.30, 1.4],
			"blend": 0.35,
			"opacity": 0.95,
			"neon": (pi % 2 == 0),
			"neon_energy": 2.0,
		})
	for ui in range(30):
		map_decals.append({
			"id": "d_st_%02d" % ui,
			"tex_id": st_id,
			"pos": [float(ui % 10) * 4.0, 1.5, -1.01],
			"rot": [-90.0, 0.0, 0.0],
			"size": [1.0, 0.25, 1.0],
			"flip_x": (ui % 3 == 0),
		})
	map_d["decals"] = map_decals

	# 0 байт на стартовый пак FPV-арена
	var pack_only_budget := CustomMapIO.calc_media_budget({"decals": map_decals.slice(0, 5)})
	if not _check(int(pack_only_budget["total_bytes"]) == 0 and int(pack_only_budget["decals_count"]) == 5, "Starter pack decals must add 0 bytes to map budget"):
		return

	var full_budget := CustomMapIO.calc_media_budget(map_d)
	if not _check(int(full_budget["decals_count"]) == 35 and int(full_budget["decals_bytes"]) == 0 and int(full_budget["textures_count"]) == 2 and int(full_budget["textures_bytes"]) < 120000, "30 reused decals must use only single TextureLib entry without duplicating bytes"):
		return

	var tmp_map := "user://tmp_paint_shop_stage3_test.obimap"
	_tmp_files.append(tmp_map)
	if not _check(CustomMapIO.write_map(tmp_map, map_d), "write_map failed"):
		return
	var loaded_map := CustomMapIO.read_map(tmp_map)
	if not _check(not loaded_map.is_empty() and loaded_map.get("decals") is Array and (loaded_map["decals"] as Array).size() == 35, "read_map must restore all 35 decals"):
		return
	var ld0: Dictionary = loaded_map["decals"][0]
	var ld30: Dictionary = loaded_map["decals"][5]
	if not _check(str(ld0.get("pack_id", "")) == expected_ids[0] and is_equal_approx(float(ld0.get("blend", 0.0)), 0.35) and bool(ld0.get("neon", false)) == true and str(ld30.get("tex_id", "")) == st_id and bool(ld30.get("flip_x", false)) == true, "Loaded decal fields mismatch after roundtrip"):
		return

	TextureLib.set_textures(loaded_map["textures"] as Dictionary)
	var host_mm := Node3D.new()
	root.add_child(host_mm)
	_cleanup_nodes.append(host_mm)
	CustomMapIO.build_all(host_mm, loaded_map["objects"] as Array, false, false)
	CustomMapIO.build_decals(host_mm, loaded_map["decals"] as Array, false)
	var mm_cnt := 0
	var mm_inst := 0
	for ch in host_mm.get_children():
		if ch is MultiMeshInstance3D:
			mm_cnt += 1
			mm_inst += (ch as MultiMeshInstance3D).multimesh.instance_count
	var map_decals_node := host_mm.get_node_or_null("MapDecals")
	if not _check(mm_cnt >= 1 and mm_cnt <= 3 and mm_inst == 10 and map_decals_node != null and map_decals_node.get_child_count() == 35, "Decals must coexist with MultiMesh wall batching (mm=%d, inst=%d)" % [mm_cnt, mm_inst]):
		return
	print("✅ Test 4 PASS: .obimap roundtrip, budget (0B pack, 30x reuse) & MultiMesh intact")

	# ------------------------------------------------------------------
	# Test 5: Интеграция PixelPainter (3D-рамка, дубликат, «Впечь в краску», лимит 64)
	# ------------------------------------------------------------------
	print("\n--- Test 5: PixelPainter decal gizmo, duplicate, bake-to-paint + glow & save signal ---")
	TextureLib.set_textures({st_id: sticker_rec})
	var p_map_data := {
		"textures": {st_id: sticker_rec},
		"decals": [],
	}
	var ctx := _make_painter_cube(Vector3(2.0, 2.0, 2.0), p_map_data)
	await process_frame
	var pp: PixelPainter = ctx["pp"]
	var saved_capture := {"fired": false, "decals": [], "added_tex": {}}
	pp.decals_applied.connect(func(d_arr: Array, added_t: Dictionary):
		saved_capture["fired"] = true
		saved_capture["decals"] = d_arr
		saved_capture["added_tex"] = added_t
	)

	var spawned := pp._spawn_pack_decal("fpv_arrow")
	if not _check(not spawned.is_empty() and pp._decal_mode_active and pp._working_decals.size() == 1 and pp._decals_modified, "_spawn_pack_decal must activate decal mode and create Decal"):
		return
	var first_did := str(spawned["id"])
	var live_decal := pp._decal_nodes.get(first_did) as Decal
	if not _check(live_decal != null and is_instance_valid(live_decal), "Live Decal node missing in PixelPainter._pivot"):
		return

	# Проверка синхронизации слайдеров/параметров (вживление, неон, глубина, поворот, отражение)
	pp._decal_blend = 0.75
	pp._decal_neon = true
	pp._decal_neon_energy = 2.6
	pp._decal_depth = 0.28
	pp._overlay_rot = 45.0
	pp._overlay_flip_x = true
	pp._update_overlay_preview()
	var updated_d: Dictionary = pp._working_decals[0]
	if not _check(is_equal_approx(float(updated_d["blend"]), 0.75) and bool(updated_d["neon"]) and is_equal_approx(float(updated_d["size"][1]), 0.28) and bool(updated_d["flip_x"]), "Decal state must sync from gizmo controls"):
		return
	if not _check(live_decal.texture_emission != null and is_equal_approx(live_decal.emission_energy, 2.6) and live_decal.albedo_mix < 0.7, "Live Decal node must reflect blend and neon changes"):
		return

	# Проверка «По грани» и дублирования
	pp._fit_overlay_to_face()
	var dup_d := pp._duplicate_active_decal()
	if not _check(not dup_d.is_empty() and str(dup_d["id"]) != first_did and pp._working_decals.size() == 2, "_duplicate_active_decal must create second decal with distinct id"):
		return
	var dup_did := str(dup_d["id"])

	# Проверка «Впечь в краску» (перенос краски + неон-маски + освобождение слота + Undo)
	var td0: Dictionary = pp._targets[0]
	var img_before := (td0["img"] as Image).duplicate() as Image
	pp._decal_neon = true
	pp._update_overlay_preview()
	var bake_ok := pp._bake_active_decal_to_paint()
	if not _check(bake_ok and pp._working_decals.size() == 1 and not pp._decal_mode_active and not pp._decal_nodes.has(dup_did), "_bake_active_decal_to_paint must bake and free the decal slot"):
		return
	var painted_diff := 0
	var img_after := td0["img"] as Image
	for py in range(0, img_after.get_height(), 2):
		for px in range(0, img_after.get_width(), 2):
			if img_after.get_pixel(px, py) != img_before.get_pixel(px, py):
				painted_diff += 1
	if not _check(painted_diff >= 10, "Baked decal must paint visible pixels onto target image (diff=%d)" % painted_diff):
		return
	if not _check(bool(td0.get("has_neon", false)) and td0.get("glow_img") is Image, "Baking neon decal must stamp neon glow mask"):
		return
	var gim := td0["glow_img"] as Image
	var glow_max := 0.0
	for gy in range(gim.get_height()):
		for gx in range(gim.get_width()):
			glow_max = maxf(glow_max, gim.get_pixel(gx, gy).r)
	if not _check(glow_max > 0.2, "Baked neon decal glow mask must contain non-zero values"):
		return

	# Откат Undo запечённой в краску наклейки
	pp._do_undo()
	var restored_diff := 0
	for py2 in range(0, img_after.get_height(), 4):
		for px2 in range(0, img_after.get_width(), 4):
			if (td0["img"] as Image).get_pixel(px2, py2) != img_before.get_pixel(px2, py2):
				restored_diff += 1
	if not _check(restored_diff == 0 and not bool(td0.get("has_neon", false)), "Undo after baking decal must restore paint and neon mask"):
		return

	# Проверка удаления оставшейся наклейки и затем добавления пользовательского стикера + лимита 64
	pp._delete_decal_by_id(first_did)
	if not _check(pp._working_decals.is_empty(), "_delete_decal_by_id must remove decal"):
		return

	var imp_img := _make_test_photo(640, 480, Color(0.15, 0.85, 0.95, 1.0))
	var imp_d := pp._import_sticker_from_loaded_image(imp_img, "ИмпортТест")
	if not _check(not imp_d.is_empty() and pp._working_decals.size() == 1, "_import_sticker_from_loaded_image failed"):
		return
	var imp_tid := str(imp_d.get("tex_id", ""))
	if not imp_tid.is_empty():
		_cleanup_sticker_ids.append(imp_tid)
	pp._finish_decal_edit()

	# Проверка лимита 64
	while pp._working_decals.size() < CustomMapIO.MAX_MAP_DECALS:
		pp._working_decals.append(CustomMapIO.clean_decal_dict({"pack_id": "fpv_01", "pos": [0.0, 1.0, 0.0]}))
	var overflow := pp._spawn_pack_decal("fpv_02")
	if not _check(overflow.is_empty() and pp._working_decals.size() == 64, "Spawner must refuse adding 65th decal"):
		return

	# Проверка сигнала decals_applied при сохранении
	pp._on_save_pressed()
	if not _check(bool(saved_capture["fired"]) and (saved_capture["decals"] as Array).size() == 64 and (saved_capture["added_tex"] as Dictionary).has(imp_tid), "_on_save_pressed must emit decals_applied with 64 decals and added sticker texture"):
		return
	await process_frame
	print("✅ Test 5 PASS: PixelPainter 3D gizmo, duplicate, bake-to-paint+glow+Undo, limit 64 & save signal verified")

	print("\n" + "=".repeat(60))
	print("✅ ALL STAGE 3 PAINT SHOP TESTS PASSED!")
	print("=".repeat(60))
	_cleanup()
	quit(0)
