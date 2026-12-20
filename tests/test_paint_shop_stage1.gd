extends SceneTree

# ==============================================================================
# test_paint_shop_stage1.gd: Проверка Этапа 1 плана PLAN-paint-shop
#   1.1: Умный авто-холст 256/512/1024, WebP lossy/lossless, мипмапы, обратная совместимость paint_png, roundtrip .obimap
#   1.2: Единый шейдер object_paint_layered.gdshader (основа + краска в 1 проход), смена основы, кэш, MultiMesh 50x inst/baked
#   1.3: Отключение use_anti_pattern под iGPU, расчёт бюджета карты calc_media_budget, авто-ужатие фото <= 512px WebP
# ==============================================================================

const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const PartLib = preload("res://scripts/maps/part_lib.gd")
const ArenaThemes = preload("res://scripts/maps/arena_themes.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")
const PixelMeshUnwrap = preload("res://scripts/maps/painter/pixel_mesh_unwrap.gd")
const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const LAYERED_SHADER: Shader = preload("res://shaders/object_paint_layered.gdshader")

var _tmp_files: Array[String] = []


func _cleanup() -> void:
	for fp in _tmp_files:
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fp))
	TextureLib.set_anti_pattern_allowed(true)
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


func _make_painted_canvas(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y in range(h):
		for x in range(w):
			if x >= 16 and x < w - 16 and y >= 16 and y < h - 16:
				var grad := float(x) / float(maxi(1, w))
				img.set_pixel(x, y, Color(0.1 + 0.8 * grad, 0.9 - 0.5 * grad, 0.25, 0.85))
	return img


func _make_pattern_img(w: int, h: int, tint: Color) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var c := tint if ((x / 8 + y / 8) % 2 == 0) else tint.darkened(0.35)
			c.a = 1.0
			img.set_pixel(x, y, c)
	return img


func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   STAGE 1 PAINT SHOP VERIFICATION")
	print("=".repeat(60))

	# --- 1.1 Умный авто-холст, WebP lossy/lossless, мипмапы, совместимость и roundtrip ---
	if not _check(PixelMeshUnwrap.calc_smart_canvas_max_dim(Vector3(2.0, 2.0, 2.0)) == 256, "Small 2m cube must use 256 smart canvas"):
		return
	if not _check(PixelMeshUnwrap.calc_smart_canvas_max_dim(Vector3(4.0, 4.0, 0.4)) == 512, "Standard 4x4x0.4 wall must use 512 smart canvas"):
		return
	if not _check(PixelMeshUnwrap.calc_smart_canvas_max_dim(Vector3(20.0, 10.0, 2.0)) == 1024, "Huge 20x10x2 wall must use 1024 smart canvas"):
		return

	var smart_layout := PixelMeshUnwrap.calc_uniform_box_layout(Vector3(4.0, 4.0, 0.4), PixelMeshUnwrap.BOX_FACE_PAD, 512, true)
	if not _check(int(smart_layout["img_w"]) <= 512 and int(smart_layout["img_h"]) <= 512 and maxi(int(smart_layout["img_w"]), int(smart_layout["img_h"])) >= 256, "Smart box layout must fit <=512 and utilize canvas"):
		return

	var sp_m := SphereMesh.new()
	var sp_uw := PixelMeshUnwrap.unwrap_mesh_charts(sp_m, 256, true)
	if not _check(int(sp_uw["img_w"]) <= 256 and int(sp_uw["img_h"]) <= 256, "Smart mesh unwrap must fit <=256"):
		return

	var paint_img := _make_painted_canvas(256, 256)
	var png_raw := paint_img.save_png_to_buffer()
	var enc_lin := CustomMapIO.encode_paint_image(paint_img, "linear")
	if not _check(str(enc_lin.get("key", "")) == "paint_webp" and str(enc_lin.get("fmt", "")) == "webp", "Linear paint must encode to WebP"):
		return
	if not _check(int(enc_lin.get("bytes", 999999)) < png_raw.size(), "WebP linear paint (%d B) must be smaller than PNG (%d B)" % [int(enc_lin.get("bytes", 0)), png_raw.size()]):
		return

	var px_src := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	px_src.fill(Color(0, 0, 0, 0))
	px_src.set_pixel(3, 4, Color(1.0, 0.0, 0.25, 1.0))
	px_src.set_pixel(11, 9, Color(0.0, 1.0, 0.5, 1.0))
	var enc_near := CustomMapIO.encode_paint_image(px_src, "nearest")
	var dec_near := CustomMapIO.decode_paint_image_bytes(Marshalls.base64_to_raw(str(enc_near.get("b64", ""))))
	if not _check(dec_near != null and dec_near.get_pixel(3, 4).is_equal_approx(px_src.get_pixel(3, 4)) and dec_near.get_pixel(11, 9).is_equal_approx(px_src.get_pixel(11, 9)), "Nearest lossless WebP must preserve exact pixel colors"):
		return

	var b64_lin := str(enc_lin["b64"])
	var ptex1 := CustomMapIO.get_cached_paint_tex(b64_lin, true)
	var ptex2 := CustomMapIO.get_cached_paint_tex(b64_lin, true)
	if not _check(ptex1 != null and ptex1 == ptex2 and ptex1.get_image().has_mipmaps(), "Cached paint ImageTexture must generate mipmaps and reuse instance"):
		return

	# Обратная совместимость старых paint_png карт (без paint_filter/paint_layered)
	var leg_b64 := Marshalls.raw_to_base64(px_src.save_png_to_buffer())
	var leg_obj := {"type": "block", "pos": [0, 0, 0], "scale": [1, 1, 1], "color": [0.2, 0.4, 0.8, 1.0], "paint_png": leg_b64, "paint_v": 3, "paint_box": true, "paint_unwrapped": true}
	if not _check(not CustomMapIO.is_paint_layered(leg_obj) and CustomMapIO.get_paint_filter(leg_obj) == "nearest", "Legacy paint_png must keep non-layered NEAREST defaults"):
		return
	var leg_node := CustomMapIO.build_object(leg_obj, false, false, false, false)
	var leg_mi := leg_node.get_child(0) as MeshInstance3D
	if not _check(leg_mi != null and leg_mi.material_override is StandardMaterial3D and (leg_mi.material_override as StandardMaterial3D).texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, "Legacy paint_png must render via StandardMaterial3D TEXTURE_FILTER_NEAREST"):
		leg_node.free()
		return
	leg_node.free()
	print("  ✅ 1.1 Smart canvas, WebP lossy/lossless, mipmaps, cache & legacy paint_png compatibility OK")

	# --- 1.2 Единый шейдер, смена основы под рисунком, roundtrip .obimap и MultiMesh 50x ---
	var tex_rec1 := TextureLib.build_from_image(_make_pattern_img(64, 64, Color(0.85, 0.25, 0.15)), "Кирпич 1", "Тест", 64, false)
	var tex_rec2 := TextureLib.build_from_image(_make_pattern_img(64, 64, Color(0.15, 0.45, 0.9)), "Бетон 2", "Тест", 64, false)
	var tid1 := str(tex_rec1.get("id", ""))
	var tid2 := str(tex_rec2.get("id", ""))
	if not _check(TextureLib.id_ok(tid1) and TextureLib.id_ok(tid2), "Failed to build test TextureLib records"):
		return
	TextureLib.set_textures({tid1: tex_rec1, tid2: tex_rec2})

	var layered_obj := {
		"type": "block",
		"pos": [0, 0, 0],
		"rot": [0, 0, 0],
		"scale": [1, 1, 1],
		"color": [0.8, 0.8, 0.8, 1.0],
		"tex_id": tid1,
		"tex_scale": 0.5,
		"tex_random": true,
		"paint_webp": b64_lin,
		"paint_filter": "linear",
		"paint_layered": true,
		"paint_max_dim": 256,
		"paint_v": 4,
		"paint_box": true,
		"paint_unwrapped": true,
	}
	var lp_node := CustomMapIO.build_object(layered_obj, false, false, false, false)
	var lp_mi := lp_node.get_child(0) as MeshInstance3D
	var lp_sm := lp_mi.material_override as ShaderMaterial if lp_mi != null else null
	if not _check(lp_sm != null and lp_sm.shader == LAYERED_SHADER and lp_sm.next_pass == null, "Layered painted object must use single-pass object_paint_layered.gdshader without next_pass"):
		lp_node.free()
		return
	if not _check(bool(lp_sm.get_shader_parameter("use_base_tex")) == true and bool(lp_sm.get_shader_parameter("paint_use_nearest")) == false, "Layered shader must enable base_tex and linear paint sampler"):
		lp_node.free()
		return
	if not _check(lp_sm.get_shader_parameter("base_tex") == TextureLib.get_image_texture(tid1), "Layered shader base_tex must match tid1"):
		lp_node.free()
		return
	lp_node.free()

	# Смена основы под рисунком сохраняет рисунок и меняет base_tex
	layered_obj["tex_id"] = tid2
	var lp_node2 := CustomMapIO.build_object(layered_obj, false, false, false, false)
	var lp_sm2 := (lp_node2.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	if not _check(lp_sm2 != null and lp_sm2.get_shader_parameter("base_tex") == TextureLib.get_image_texture(tid2) and str(layered_obj.get("paint_webp", "")) == b64_lin, "Changing base tex_id must switch base_tex while preserving paint_webp"):
		lp_node2.free()
		return
	lp_node2.free()

	# Roundtrip .obimap с новыми полями
	var tmp_map_path := "user://test_paint_shop_stage1_tmp.obimap"
	_tmp_files.append(tmp_map_path)
	var map_data := CustomMapIO.new_map("PaintShopStage1Test", "TestUser")
	map_data["textures"] = {tid1: tex_rec1, tid2: tex_rec2}
	map_data["objects"] = [layered_obj.duplicate(true)]
	if not _check(CustomMapIO.write_map(tmp_map_path, map_data), "write_map failed for layered paint map"):
		return
	var read_back := CustomMapIO.read_map(tmp_map_path)
	var rb_objs: Array = read_back.get("objects", [])
	if not _check(rb_objs.size() == 1 and str((rb_objs[0] as Dictionary).get("paint_webp", "")) == b64_lin and bool((rb_objs[0] as Dictionary).get("paint_layered", false)) == true and str((rb_objs[0] as Dictionary).get("paint_filter", "")) == "linear", "read_map must preserve paint_webp, paint_layered, paint_filter"):
		return

	# MultiMesh-батчинг 50 копий покрашенного inst и 50 копий покрашенного baked
	var p_bp := CustomMapIO.bp_pack("PaintedInstPart", [], [{"type": "block", "pos": [0, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1]}], {})
	var part_rec := PartLib.from_bp(p_bp, "Тест")
	var pid := str(part_rec.get("id", ""))
	if not _check(not pid.is_empty(), "PartLib.from_bp failed"):
		return
	PartLib.set_parts({pid: part_rec})

	var batch_objs: Array = []
	for k in range(50):
		batch_objs.append({
			"type": "inst",
			"part": pid,
			"pos": [float(k % 10) * 2.5, 1.0, float(k / 10) * 2.5],
			"rot": [0.0, float(k * 7), 0.0],
			"scale": [1.0, 1.0, 1.0],
			"color": [1.0, 1.0, 1.0, 1.0],
			"tex_id": tid1,
			"paint_webp": b64_lin,
			"paint_filter": "linear",
			"paint_layered": true,
			"paint_max_dim": 256,
			"paint_v": 4,
			"paint_box": true,
			"paint_unwrapped": true,
		})
	for k2 in range(50):
		batch_objs.append({
			"type": "baked",
			"pos": [float(k2 % 10) * 2.5, 4.0, float(k2 / 10) * 2.5],
			"rot": [0.0, float(k2 * 5), 0.0],
			"scale": [1.0, 1.0, 1.0],
			"color": [1.0, 1.0, 1.0, 1.0],
			"parts": [{"type": "block", "pos": [0, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1]}],
			"tex_id": tid2,
			"paint_webp": b64_lin,
			"paint_filter": "linear",
			"paint_layered": true,
			"paint_max_dim": 256,
			"paint_v": 4,
			"paint_box": true,
			"paint_unwrapped": true,
		})

	var host_all := Node3D.new()
	root.add_child(host_all)
	CustomMapIO.build_all(host_all, batch_objs, false, false)
	var mm_all_cnt := 0
	var inst_all_total := 0
	var mats_all := {}
	for ch in host_all.get_children():
		if ch is MultiMeshInstance3D:
			mm_all_cnt += 1
			var mmi := ch as MultiMeshInstance3D
			inst_all_total += mmi.multimesh.instance_count
			if mmi.material_override != null:
				mats_all[mmi.material_override.get_instance_id()] = true
	if not _check(mm_all_cnt <= 2 and inst_all_total == 100 and mats_all.size() <= 2, "build_all must batch 50 inst + 50 baked into <=2 MultiMeshInstance3Ds (got mm=%d, instances=%d)" % [mm_all_cnt, inst_all_total]):
		host_all.free()
		return
	host_all.free()

	var host_fast := Node3D.new()
	root.add_child(host_fast)
	var fast_rest: Array = []
	CustomMapIO._fast_build(host_fast, batch_objs, fast_rest, true)
	var mm_fast_cnt := 0
	var inst_fast_total := 0
	for ch_f in host_fast.get_children():
		if ch_f is MultiMeshInstance3D:
			mm_fast_cnt += 1
			inst_fast_total += (ch_f as MultiMeshInstance3D).multimesh.instance_count
	if not _check(fast_rest.is_empty() and mm_fast_cnt <= 2 and inst_fast_total == 100, "_fast_build must batch 50 inst + 50 baked into <=2 MultiMeshInstance3Ds with empty rest (got mm=%d, instances=%d, rest=%d)" % [mm_fast_cnt, inst_fast_total, fast_rest.size()]):
		host_fast.free()
		return
	host_fast.free()
	print("  ✅ 1.2 Single-pass layered shader, base tex swap, .obimap roundtrip & 50x inst/baked MultiMesh OK")

	# --- 1.3 iGPU anti-pattern, SettingsService tier, media budget, photo optimize ---
	var mat_obj_ap := TextureLib.get_object_material(tid1, Color.WHITE, 0.5, false, 0.0, false, false, false, true, true)
	var mat_obj_noap := TextureLib.get_object_material(tid1, Color.WHITE, 0.5, false, 0.0, false, false, false, true, false)
	var mat_floor_ap := ArenaThemes.load_library_floor_material(tid1, 0.25, true, false) as ShaderMaterial
	TextureLib.set_anti_pattern_allowed(false)
	if not _check(bool(mat_obj_ap.get_shader_parameter("use_anti_pattern")) == false and bool(lp_sm.get_shader_parameter("use_anti_pattern")) == false and bool(mat_floor_ap.get_shader_parameter("use_anti_pattern")) == false, "set_anti_pattern_allowed(false) must disable use_anti_pattern on object, layered paint & floor shaders"):
		return
	TextureLib.set_anti_pattern_allowed(true)
	if not _check(bool(mat_obj_ap.get_shader_parameter("use_anti_pattern")) == true and bool(mat_obj_noap.get_shader_parameter("use_anti_pattern")) == false and bool(mat_floor_ap.get_shader_parameter("use_anti_pattern")) == true, "set_anti_pattern_allowed(true) must restore opt-in materials while keeping tex_random=false disabled"):
		return

	var ss = SettingsServiceScript.new()
	ss.graphics_quality_preset = SettingsServiceScript.GFX_PRESET_ESPORTS
	var ap_esports: bool = ss.is_anti_pattern_allowed()
	ss.graphics_quality_preset = SettingsServiceScript.GFX_PRESET_LOW
	var ap_low: bool = ss.is_anti_pattern_allowed()
	ss.graphics_quality_preset = SettingsServiceScript.GFX_PRESET_BALANCED
	ss.shadows_enabled = true
	ss.render_scale = 0.85
	var ap_bal: bool = ss.is_anti_pattern_allowed()
	ss.graphics_quality_preset = SettingsServiceScript.GFX_PRESET_HIGH
	ss.shadows_enabled = true
	ss.render_scale = 1.0
	var ap_high: bool = ss.is_anti_pattern_allowed()
	ss.free()
	if not _check(not ap_esports and not ap_low and not ap_bal and ap_high, "SettingsService.is_anti_pattern_allowed must be false on ESPORTS/LOW/BALANCED and true on HIGH"):
		return

	var budget_data := {
		"textures": {tid1: tex_rec1},
		"objects": batch_objs.slice(0, 50),
		"decals": [{}, {}, {}],
	}
	var bres := CustomMapIO.calc_media_budget(budget_data)
	if not _check(int(bres["paint_objects_count"]) == 50 and int(bres["paint_unique_count"]) == 1 and int(bres["decals_count"]) == 3 and int(bres["decals_limit"]) == 64 and str(bres["status"]) == "ok", "calc_media_budget must deduplicate 50 copies into 1 unique paint and count decals"):
		return
	if not _check(int(bres["total_bytes"]) == int(bres["textures_bytes"]) + int(bres["paint_bytes"]) + int(bres["decals_bytes"]), "calc_media_budget total_bytes mismatch"):
		return
	var over_decals: Array = []
	for _di in range(65):
		over_decals.append({})
	var bres_over := CustomMapIO.calc_media_budget({"decals": over_decals})
	if not _check(str(bres_over["status"]) == "over", "calc_media_budget must report 'over' when decals > 64"):
		return

	var big_photo := _make_pattern_img(2000, 1200, Color(0.3, 0.7, 0.4))
	var opt_photo := TextureLib.optimize_user_photo(big_photo, 512)
	if not _check(bool(opt_photo.get("ok", false)) and bool(opt_photo.get("resized", false)) and int(opt_photo.get("w", 0)) == 512 and int(opt_photo.get("h", 0)) == 307 and str(opt_photo.get("fmt", "")) == "webp", "optimize_user_photo must downsize 2000x1200 to 512x307 WebP"):
		return

	print("  ✅ 1.3 iGPU anti-pattern toggle, SettingsService tier, media budget & photo optimize OK")
	_cleanup()
	print("\n✅ ALL STAGE 1 PAINT SHOP TESTS PASSED!")
	quit(0)
