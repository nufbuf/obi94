extends SceneTree

# ==============================================================================
# test_stage6_textures.gd: Комплексный тест Этапа 6 (библиотека текстур,
#   коды/подписи, паки .obipack, бесшовный шейдер, пол и превью на шарике)
# ==============================================================================

const ObiContainer = preload("res://scripts/maps/obi_container.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const TextureStore = preload("res://scripts/maps/texture_store.gd")
const TextureSpherePreview = preload("res://scripts/maps/texture_sphere_preview.gd")
const PartLib = preload("res://scripts/maps/part_lib.gd")
const PartStore = preload("res://scripts/maps/part_store.gd")
const ArenaThemes = preload("res://scripts/maps/arena_themes.gd")
const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")

var _cleanup_files: Array[String] = []
var _cleanup_tex_ids: Array[String] = []
var _cleanup_part_ids: Array[String] = []


func _cleanup() -> void:
	for tid in _cleanup_tex_ids:
		TextureStore.remove(tid)
		TextureSpherePreview.invalidate(tid)
	for pid in _cleanup_part_ids:
		PartStore.remove(pid)
	for fp in _cleanup_files:
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fp))
	TextureLib.set_textures({})
	PartLib.set_parts({})
	TextureLib.clear_caches()


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _make_test_image(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			# Резкий контраст слева/справа и сверху/снизу, чтобы проверить сшивку шва
			var r: float = 0.9 if x < (w >> 1) else 0.1
			var g: float = 0.85 if y < (h >> 1) else 0.15
			var b: float = 0.25 + 0.5 * float((x + y) % 32) / 31.0
			img.set_pixel(x, y, Color(r, g, b, 1.0))
	return img


func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(56))
	print("   STAGE 6 TEXTURES & PACKS VERIFICATION")
	print("=".repeat(56))

	var obi_st: String = ObiContainer.selftest()
	if not _check(obi_st == "OK", "ObiContainer.selftest() failed: " + obi_st):
		return
	print("  ✅ 1. ObiContainer.selftest() OK")

	# 1. Проверка ObiContainer kind="tex" + подпись + порча
	var priv_key: CryptoKey = AuthorCrypto.get_or_create_key()
	if not _check(priv_key != null, "AuthorCrypto.get_or_create_key() returned null"):
		return
	var tex_bytes := ObiContainer.pack("tex", {"tex": {"id": "t_0123abcd", "name": "TestTex"}}, {"name": "TestTex"}, priv_key)
	if not _check(not tex_bytes.is_empty(), "ObiContainer.pack('tex') returned empty"):
		return
	var tex_unpacked := ObiContainer.unpack(tex_bytes)
	if not _check(bool(tex_unpacked.get("ok", false)) and str(tex_unpacked.get("kind", "")) == "tex", "ObiContainer.unpack('tex') failed"):
		return
	if not _check(str(tex_unpacked.get("sig_status", "")) == AuthorCrypto.SIG_VALID, "ObiContainer('tex') signature should be SIG_VALID"):
		return
	var corrupt_bytes := tex_bytes.duplicate()
	corrupt_bytes[corrupt_bytes.size() - 3] = int(corrupt_bytes[corrupt_bytes.size() - 3]) ^ 0x55
	var corrupt_u := ObiContainer.unpack(corrupt_bytes)
	if not _check(not bool(corrupt_u.get("ok", false)) or str(corrupt_u.get("sig_status", "")) == AuthorCrypto.SIG_INVALID, "Corrupted 'tex' container must fail"):
		return
	print("  ✅ 2. ObiContainer kind='tex' + AuthorCrypto signature OK")

	# 2. Проверка TextureLib: resize, seamless, коды, ImageTexture, материалы, prune
	var src_img := _make_test_image(768, 512)
	var edge_before: float = absf(src_img.get_pixel(0, 256).r - src_img.get_pixel(767, 256).r)
	if not _check(edge_before > 0.6, "Precondition: raw test image must have a visible edge jump"):
		return

	var rec := TextureLib.build_from_image(src_img, "Кирпич Тест", "ТестАвтор", 512, true)
	if not _check(not rec.is_empty(), "TextureLib.build_from_image returned empty"):
		return
	if not _check(int(rec.get("w", 0)) <= 512 and int(rec.get("h", 0)) <= 512, "Image must be resized to <=512"):
		return
	if not _check(TextureLib.id_ok(str(rec.get("id", ""))), "Invalid texture id: " + str(rec.get("id", ""))):
		return
	if not _check(TextureLib.get_tex_code(rec) != "-" and TextureLib.get_author_code(rec) != "-", "Tex code and Author code must be formatted"):
		return

	var decoded_img := TextureLib.decode_image(rec)
	if not _check(decoded_img != null and not decoded_img.is_empty(), "TextureLib.decode_image failed"):
		return
	var dw: int = decoded_img.get_width()
	var dh: int = decoded_img.get_height()
	var edge_after_x: float = absf(decoded_img.get_pixel(0, dh >> 1).r - decoded_img.get_pixel(dw - 1, dh >> 1).r)
	var edge_after_y: float = absf(decoded_img.get_pixel(dw >> 1, 0).g - decoded_img.get_pixel(dw >> 1, dh - 1).g)
	if not _check(edge_after_x < 0.12 and edge_after_y < 0.12, "Seamless edges did not stitch smoothly: dx=%.3f dy=%.3f" % [edge_after_x, edge_after_y]):
		return

	var img_tex := TextureLib.get_image_texture_from_rec(rec)
	if not _check(img_tex != null and img_tex.get_width() == dw, "TextureLib.get_image_texture_from_rec failed"):
		return

	var tid := str(rec["id"])
	var map_d := {"textures": {}}
	TextureLib.set_textures(map_d["textures"])
	map_d["textures"][tid] = rec
	var mat_opaque := TextureLib.get_object_material(tid, Color.WHITE, 0.5, false, 0.0, false, false, false, true)
	var mat_alpha := TextureLib.get_object_material(tid, Color(1, 0.5, 0.2, 0.6), 0.8, true, 5.0, true, true, true, false, false)
	if not _check(mat_opaque != null and mat_alpha != null, "get_object_material failed"):
		return
	if not _check(bool(mat_opaque.get_shader_parameter("use_anti_pattern")) == true and bool(mat_alpha.get_shader_parameter("use_anti_pattern")) == false, "use_anti_pattern shader param mismatch"):
		return
	if not _check(bool(mat_opaque.get_meta("is_lib_tex", false)) and str(mat_opaque.get_meta("tex_id", "")) == tid, "Material metadata missing"):
		return
	if not _check(mat_opaque.shader != mat_alpha.shader, "Opaque and alpha/cull_disabled variants must use distinct shaders"):
		return

	# Проверка prune_unused
	var fake_tid := "t_deadbeef"
	map_d["textures"][fake_tid] = rec.duplicate()
	map_d["textures"][fake_tid]["id"] = fake_tid
	map_d["objects"] = [{"type": "block", "tex_id": tid}]
	var pruned := TextureLib.prune_unused(map_d)
	if not _check(pruned == 1 and (map_d["textures"] as Dictionary).has(tid) and not (map_d["textures"] as Dictionary).has(fake_tid), "TextureLib.prune_unused failed"):
		return
	print("  ✅ 3. TextureLib seamless, decode, shader variants & prune OK")

	# 3. Проверка TextureStore полный цикл
	var tmp_png := "user://tmp_stage6_src.png"
	_cleanup_files.append(tmp_png)
	src_img.save_png(tmp_png)
	var imp_res := TextureStore.import_image(tmp_png, "Камень Стор", "ПилотТест", 512, true, true)
	if not _check(bool(imp_res.get("ok", false)), "TextureStore.import_image failed: " + str(imp_res.get("err", ""))):
		return
	var store_tid := str(imp_res["id"])
	_cleanup_tex_ids.append(store_tid)
	var list_items := TextureStore.list()
	var found_in_list := false
	for li in list_items:
		if str((li as Dictionary).get("id", "")) == store_tid:
			found_in_list = true
			if not _check(str((li as Dictionary).get("sig_status", "")) == AuthorCrypto.SIG_VALID, "Imported store texture must have SIG_VALID"):
				return
	if not _check(found_in_list, "TextureStore.list() did not return imported texture"):
		return
	var tmp_obitex := "user://tmp_stage6_export.obitex"
	_cleanup_files.append(tmp_obitex)
	if not _check(TextureStore.export_texture(store_tid, tmp_obitex, {"protected": true}), "TextureStore.export_texture failed"):
		return
	var read_tex_card := TextureStore.add_file(tmp_obitex)
	if not _check(bool(read_tex_card.get("ok", false)) and str(read_tex_card.get("sig_status", "")) == AuthorCrypto.SIG_VALID, "TextureStore.add_file failed"):
		return
	print("  ✅ 4. TextureStore import/list/export/verify OK")

	# 4. Проверка PartStore единых паков .obipack (3 режима + обратная совместимость)
	var test_part := PartLib.from_bp(CustomMapIO.bp_pack("ТексДеталь", [], [{"type": "block", "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [1.0, 1.0, 1.0, 1.0], "tex_id": store_tid}], {}), "ПилотТест")
	if not _check(not test_part.is_empty(), "PartLib.from_bp returned empty"):
		return
	var test_part_id := PartStore.install(test_part)
	if not _check(not test_part_id.is_empty(), "PartStore.install failed"):
		return
	_cleanup_part_ids.append(test_part_id)

	# 4a. Обратная совместимость: старый вызов export_pack только с деталями
	var clean_part := PartLib.from_bp(CustomMapIO.bp_pack("ОбычДеталь", [], [{"type": "block", "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [1.0, 1.0, 1.0, 1.0]}], {}), "ПилотТест")
	var pack_parts_only := "user://tmp_stage6_parts_only.obipack"
	_cleanup_files.append(pack_parts_only)
	if not _check(PartStore.export_pack([clean_part], pack_parts_only, {"name": "LegacyPack", "author": "ПилотТест", "protected": true}), "Legacy PartStore.export_pack failed"):
		return
	var c_legacy := PartStore.add_file(pack_parts_only)
	if not _check(bool(c_legacy.get("ok", false)) and (c_legacy.get("parts", []) as Array).size() == 1 and (c_legacy.get("textures", []) as Array).is_empty(), "Legacy pack parse failed"):
		return

	# 4b. Комбинированный пак (деталь + текстура)
	var pack_combo := "user://tmp_stage6_combo.obipack"
	_cleanup_files.append(pack_combo)
	if not _check(PartStore.export_pack([test_part], pack_combo, {"name": "ComboPack", "author": "ПилотТест", "protected": true}, [store_tid]), "Combo export_pack failed"):
		return
	var c_combo := PartStore.add_file(pack_combo)
	if not _check(bool(c_combo.get("ok", false)) and str(c_combo.get("sig_status", "")) == AuthorCrypto.SIG_VALID, "Combo pack signature invalid"):
		return
	if not _check((c_combo.get("parts", []) as Array).size() == 1 and (c_combo.get("textures", []) as Array).size() == 1, "Combo pack must contain 1 part and 1 texture"):
		return

	# 4c. Пак только с текстурами + переустановка после удаления
	var pack_tex_only := "user://tmp_stage6_tex_only.obipack"
	_cleanup_files.append(pack_tex_only)
	if not _check(PartStore.export_pack([], pack_tex_only, {"name": "TexOnlyPack", "author": "ПилотТест", "protected": true}, [store_tid]), "Tex-only export_pack failed"):
		return
	TextureStore.remove(store_tid)
	var c_tex_only := PartStore.add_file(pack_tex_only)
	if not _check(bool(c_tex_only.get("ok", false)) and str(c_tex_only.get("sig_status", "")) == AuthorCrypto.SIG_VALID and (c_tex_only.get("textures", []) as Array).size() == 1, "Tex-only pack parse failed"):
		return
	var inst_all := PartStore.install_card_all(c_tex_only)
	if not _check((inst_all.get("textures", []) as Array).has(store_tid), "install_card_all failed for tex-only pack"):
		return
	var reloaded_tex := TextureStore.load_texture(store_tid)
	if not _check(not reloaded_tex.is_empty() and str(reloaded_tex.get("_sig_status", "")) == AuthorCrypto.SIG_VALID and TextureLib.get_author_code(reloaded_tex) != "-", "Re-installed texture lost signature or author code"):
		return
	print("  ✅ 5. PartStore unified .obipack (legacy, combo, tex-only) OK")

	# 5. Интеграция в .obimap + дедупликация + JSON roundtrip + батчинг в MultiMeshInstance3D
	var map_data := CustomMapIO.new_map("Тест Текстуры", "ПилотТест")
	var loaded_rec := TextureStore.load_texture(store_tid)
	map_data["textures"] = {store_tid: TextureLib.clean_rec(loaded_rec)}
	map_data["arena_themes"] = {"floor": {"type": "lib_tex", "tex_id": store_tid, "uv_scale": 0.25, "anti_pattern": true}}
	var objs: Array = []
	for i in range(20):
		objs.append({
			"type": "block",
			"pos": [float(i) * 2.5, 1.0, 0.0],
			"rot": [0.0, 0.0, 0.0],
			"scale": [1.5, 1.0, 1.5],
			"color": [0.8, 0.3, 0.2, 1.0],
			"tex": 4,
			"tex_id": store_tid,
			"tex_scale": 0.5,
			"tex_tint": (i % 2 == 0),
			"tex_random": (i < 10),
		})
	objs.append({
		"type": "carved",
		"pos": [0.0, 4.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0],
		"color": [1.0, 1.0, 1.0, 1.0],
		"v": PackedFloat32Array([0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0]),
		"tex_id": store_tid,
		"tex_scale": 0.5,
	})
	map_data["objects"] = objs

	var tmp_map := "user://tmp_stage6_map.obimap"
	_cleanup_files.append(tmp_map)
	if not _check(CustomMapIO.write_map(tmp_map, map_data, true, false), "CustomMapIO.write_map failed"):
		return
	var read_back := CustomMapIO.read_map(tmp_map)
	if not _check(not read_back.is_empty() and (read_back.get("textures", {}) as Dictionary).size() == 1, "Map textures deduplication/load failed"):
		return
	var net_json := JSON.stringify(read_back)
	var net_parsed := CustomMapIO.opt_parse_net(net_json)
	if not _check(not net_parsed.is_empty() and (net_parsed.get("textures", {}) as Dictionary).has(store_tid), "Network JSON roundtrip lost textures"):
		return
	if not _check(CustomMapIO.opt2_parts_setup(read_back) == "", "opt2_parts_setup returned warning"):
		return

	var single_obj := CustomMapIO.build_object(objs[0], true, false, true, true)
	if not _check(single_obj != null and single_obj.get_child(0) is MeshInstance3D, "build_object failed"):
		return
	var single_mi := single_obj.get_child(0) as MeshInstance3D
	if not _check(single_mi.material_override is ShaderMaterial and bool((single_mi.material_override as ShaderMaterial).get_meta("is_lib_tex", false)), "build_object did not apply ShaderMaterial"):
		return
	single_obj.free()

	var host := Node3D.new()
	root.add_child(host)
	CustomMapIO.build_all(host, read_back["objects"], false, false)
	var mm_count := 0
	var ltex_mm_found := false
	for ch in host.get_children():
		if ch is MultiMeshInstance3D:
			mm_count += 1
			var mmi := ch as MultiMeshInstance3D
			if mmi.material_override is ShaderMaterial and bool((mmi.material_override as ShaderMaterial).get_meta("is_lib_tex", false)):
				ltex_mm_found = true
	if not _check(mm_count > 0 and ltex_mm_found, "build_all must batch textured primitives into MultiMeshInstance3D with lib_tex ShaderMaterial"):
		host.queue_free()
		return
	host.queue_free()

	var fast_host := Node3D.new()
	root.add_child(fast_host)
	var fast_rest: Array = []
	CustomMapIO._fast_build(fast_host, read_back["objects"], fast_rest, true)
	var fast_mm_true := false
	var fast_mm_false := false
	for fch in fast_host.get_children():
		if fch is MultiMeshInstance3D:
			var fmmi := fch as MultiMeshInstance3D
			if fmmi.material_override is ShaderMaterial and bool((fmmi.material_override as ShaderMaterial).get_meta("is_lib_tex", false)):
				var fap := bool((fmmi.material_override as ShaderMaterial).get_shader_parameter("use_anti_pattern"))
				if fap:
					fast_mm_true = true
				else:
					fast_mm_false = true
	if not _check(fast_mm_true and fast_mm_false and fast_rest.size() == 1, "_fast_build must create separate MultiMesh batches for tex_random true/false and send only carved to rest"):
		fast_host.queue_free()
		return
	fast_host.queue_free()
	print("  ✅ 6. .obimap save/load, JSON roundtrip, build_object, build_all & _fast_build batching OK")

	# 6. Проверка TextureSpherePreview и дискового кэша
	TextureSpherePreview.invalidate(loaded_rec)
	var sp_tex := TextureSpherePreview.render_sphere_software(loaded_rec, 64)
	if not _check(sp_tex != null and sp_tex.get_width() == 64, "TextureSpherePreview.render_sphere_software failed"):
		return
	TextureSpherePreview.clear_mem_cache()
	var sp_cached := TextureSpherePreview.get_cached(loaded_rec)
	if not _check(sp_cached != null and sp_cached.get_width() == 64, "TextureSpherePreview disk cache hit failed"):
		return
	print("  ✅ 7. TextureSpherePreview sphere render & disk cache OK")

	# 7. Проверка ArenaThemes.load_library_floor_material и set_floor_anti_pattern
	var floor_mat := ArenaThemes.load_library_floor_material(store_tid, 0.25, true, true)
	if not _check(floor_mat is ShaderMaterial, "load_library_floor_material must return ShaderMaterial"):
		return
	var fsm := floor_mat as ShaderMaterial
	if not _check(bool(fsm.get_shader_parameter("horizon_fade_enabled")) and bool(fsm.get_shader_parameter("use_anti_pattern")), "Floor shader params not set"):
		return
	var floor_mat_off := ArenaThemes.load_library_floor_material(store_tid, 0.25, false, true) as ShaderMaterial
	if not _check(floor_mat_off != null and bool(floor_mat_off.get_shader_parameter("use_anti_pattern")) == false, "Floor anti_pattern=false failed"):
		return
	var ind_fl := ArenaThemes.create_floor_material("industrial", false)
	var ind_toggled := ArenaThemes.set_floor_anti_pattern(ind_fl, false, true) as ShaderMaterial
	if not _check(ind_toggled != null and ind_toggled != ind_fl and bool(ind_toggled.get_shader_parameter("use_anti_pattern")) == false and bool((ind_fl as ShaderMaterial).get_shader_parameter("use_anti_pattern")) == true, "set_floor_anti_pattern must toggle duplicate without mutating cache"):
		return
	print("  ✅ 8. ArenaThemes.load_library_floor_material & set_floor_anti_pattern OK")

	# 9. Проверка обнаружения раскрашенных объектов/шаблонов и флага tex_override_paint
	var p_img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	p_img.fill(Color(0.9, 0.2, 0.2, 1.0))
	var p_b64 := Marshalls.raw_to_base64(p_img.save_png_to_buffer())
	var plain_obj := {"type": "block", "pos": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [1.0, 1.0, 1.0, 1.0]}
	var painted_obj := {"type": "block", "pos": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [1.0, 1.0, 1.0, 1.0], "paint_png": p_b64, "tex_id": store_tid}
	var painted_baked := {
		"type": "baked",
		"pos": [0.0, 0.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0],
		"color": [1.0, 1.0, 1.0, 1.0],
		"parts": [{"type": "block", "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [1.0, 1.0, 1.0, 1.0], "paint_png": p_b64}],
		"tex_id": store_tid,
	}
	var painted_part := PartLib.from_bp(CustomMapIO.bp_pack("РаскрашДеталь", [], [{"type": "block", "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [1.0, 1.0, 1.0, 1.0], "paint_png": p_b64}], {}), "ПилотТест")
	var painted_pid := str(painted_part.get("id", ""))
	if not _check(not painted_pid.is_empty(), "PartLib.from_bp for painted_part failed"):
		return
	PartLib.set_parts({painted_pid: painted_part})
	var painted_inst := {"type": "inst", "part": painted_pid, "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [1.0, 1.0, 1.0, 1.0], "tex_id": store_tid}

	if not _check(not CustomMapIO.is_obj_painted(plain_obj) and CustomMapIO.is_obj_painted(painted_obj) and CustomMapIO.is_obj_painted(painted_baked) and CustomMapIO.is_obj_painted(painted_inst), "CustomMapIO.is_obj_painted detection failed"):
		PartLib.set_parts({})
		return

	var n_blk_keep := CustomMapIO.build_object(painted_obj, false, false, false, true)
	var mi_blk_keep := n_blk_keep.get_child(0) as MeshInstance3D
	if not _check(mi_blk_keep != null and not (mi_blk_keep.material_override is ShaderMaterial and bool((mi_blk_keep.material_override as ShaderMaterial).get_meta("is_lib_tex", false))), "Painted block without tex_override_paint must keep paint material"):
		n_blk_keep.free()
		PartLib.set_parts({})
		return
	n_blk_keep.free()

	painted_obj["tex_override_paint"] = true
	var n_blk_ovr := CustomMapIO.build_object(painted_obj, false, false, false, true)
	var mi_blk_ovr := n_blk_ovr.get_child(0) as MeshInstance3D
	if not _check(mi_blk_ovr != null and mi_blk_ovr.material_override is ShaderMaterial and bool((mi_blk_ovr.material_override as ShaderMaterial).get_meta("is_lib_tex", false)) and str(painted_obj.get("paint_png", "")) == p_b64, "Painted block with tex_override_paint must render lib tex and preserve paint_png"):
		n_blk_ovr.free()
		PartLib.set_parts({})
		return
	n_blk_ovr.free()

	var n_bak_keep := CustomMapIO.build_object(painted_baked, false, false, false, true)
	var mi_bak_keep := n_bak_keep.get_child(0) as MeshInstance3D
	if not _check(mi_bak_keep != null and not (mi_bak_keep.material_override is ShaderMaterial and bool((mi_bak_keep.material_override as ShaderMaterial).get_meta("is_lib_tex", false))), "Painted baked without tex_override_paint must preserve painted parts"):
		n_bak_keep.free()
		PartLib.set_parts({})
		return
	n_bak_keep.free()

	painted_baked["tex_override_paint"] = true
	var n_bak_ovr := CustomMapIO.build_object(painted_baked, false, false, false, true)
	var mi_bak_ovr := n_bak_ovr.get_child(0) as MeshInstance3D
	if not _check(mi_bak_ovr != null and mi_bak_ovr.visible and mi_bak_ovr.material_override is ShaderMaterial and bool((mi_bak_ovr.material_override as ShaderMaterial).get_meta("is_lib_tex", false)) and n_bak_ovr.get_child_count() == 1, "Painted baked with tex_override_paint must apply lib tex on visible baked mesh"):
		n_bak_ovr.free()
		PartLib.set_parts({})
		return
	n_bak_ovr.free()

	var n_inst_keep := CustomMapIO.build_object(painted_inst, false, false, false, true)
	var mi_inst_keep := n_inst_keep.get_child(0) as MeshInstance3D
	if not _check(mi_inst_keep != null and not mi_inst_keep.visible and n_inst_keep.get_child_count() >= 2, "Painted inst without tex_override_paint must show painted part children"):
		n_inst_keep.free()
		PartLib.set_parts({})
		return
	n_inst_keep.free()

	painted_inst["tex_override_paint"] = true
	var n_inst_ovr := CustomMapIO.build_object(painted_inst, false, false, false, true)
	var mi_inst_ovr := n_inst_ovr.get_child(0) as MeshInstance3D
	if not _check(mi_inst_ovr != null and mi_inst_ovr.visible and mi_inst_ovr.material_override is ShaderMaterial and bool((mi_inst_ovr.material_override as ShaderMaterial).get_meta("is_lib_tex", false)) and n_inst_ovr.get_child_count() == 1, "Painted inst with tex_override_paint must apply lib tex on visible inst mesh"):
		n_inst_ovr.free()
		PartLib.set_parts({})
		return
	n_inst_ovr.free()
	PartLib.set_parts({})
	print("  ✅ 9. Painted objects/baked/inst detection & tex_override_paint OK")

	_cleanup()
	print("\n✅ ALL STAGE 6 TEXTURE TESTS PASSED!")
	quit(0)
