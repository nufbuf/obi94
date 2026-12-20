extends SceneTree

# ==============================================================================
# test_p9_stage5_loading_caches.gd:
# Тест Этапа 5 П9 — даунскейл текстур на «Картошке» только в игровом режиме,
# ArenaTextureGen TEX_SIZE=128, быстрый TextureLib.validate, nearest/linear,
# отключение OccluderInstance3D, масштабирование OPT_VIS_TIERS, clear_runtime_caches.
# ==============================================================================

const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const TextureLib := preload("res://scripts/maps/texture_lib.gd")
const ArenaTextureGen := preload("res://scripts/maps/arena_texture_gen.gd")
const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")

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


func _make_test_b64(w: int, h: int, alpha_border: bool = false) -> String:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.8, 0.2, 0.1, 1.0))
	if alpha_border:
		for x in range(w):
			img.set_pixel(x, 0, Color(0.0, 0.0, 0.0, 0.0))
	var buf := img.save_png_to_buffer()
	return Marshalls.raw_to_base64(buf)


func _cleanup_all() -> void:
	CustomMapIO.set_runtime_game_mode(false)
	CustomMapIO.clear_runtime_caches()
	for n in _cleanup:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup.clear()


func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   P9 STAGE 5: LOADING, DOWNSCALE, OCCLUDERS & CACHES TEST")
	print("=".repeat(60))
	call_deferred("_run")


func _run() -> void:
	var ss: Node = root.get_node_or_null("SettingsService")
	var prev_preset: int = SettingsServiceScript.GFX_PRESET_HIGH
	if ss != null:
		prev_preset = int(ss.get("graphics_quality_preset"))
	else:
		ss = SettingsServiceScript.new()
		ss.name = "SettingsService"
		root.add_child(ss)
		_cleanup.append(ss)

	CustomMapIO.clear_runtime_caches()

	# 1. ArenaTextureGen: 128 на Картошке, 256 на Высоких
	ss.call("set_graphics_preset", SettingsServiceScript.GFX_PRESET_POTATO)
	_check(ArenaTextureGen.get_effective_tex_size() == 128, "ArenaTextureGen на Картошке должен использовать 128")
	var p_tex_potato: Dictionary = ArenaTextureGen.get_pattern_textures("dark_carbon", {})
	var alb_p: ImageTexture = p_tex_potato.get("albedo") as ImageTexture
	_check(alb_p != null and alb_p.get_width() == 128, "Текстура темы на Картошке должна быть 128x128")

	ss.call("set_graphics_preset", SettingsServiceScript.GFX_PRESET_HIGH)
	_check(ArenaTextureGen.get_effective_tex_size() == 256, "ArenaTextureGen на Высоких должен использовать 256")
	var p_tex_high: Dictionary = ArenaTextureGen.get_pattern_textures("dark_carbon", {})
	var alb_h: ImageTexture = p_tex_high.get("albedo") as ImageTexture
	_check(alb_h != null and alb_h.get_width() == 256, "Текстура темы на Высоких должна быть 256x256")

	# 2. Даунскейл покраски строго в игровом режиме на Картошке + не кэшировать _paint_img_cache
	var b64_512 := _make_test_b64(512, 512, true)
	ss.call("set_graphics_preset", SettingsServiceScript.GFX_PRESET_POTATO)

	CustomMapIO.set_runtime_game_mode(true)
	CustomMapIO.clear_runtime_caches()
	var tex_game_lin: ImageTexture = CustomMapIO.get_cached_paint_tex(b64_512, true)
	_check(tex_game_lin != null and tex_game_lin.get_width() == 256, "В игре на Картошке linear покраска 512 должна ужаться до 256")
	_check(tex_game_lin != null and tex_game_lin.get_image().has_mipmaps(), "Linear покраска должна сохранять мипмапы")
	_check(CustomMapIO._paint_img_cache.is_empty(), "В игровом режиме сырой CPU Image не должен сохраняться в _paint_img_cache")

	var tex_game_near: ImageTexture = CustomMapIO.get_cached_paint_tex(b64_512, false)
	_check(tex_game_near != null and tex_game_near.get_width() == 256, "В игре на Картошке nearest покраска 512 должна ужаться до 256")
	_check(tex_game_near != null and not tex_game_near.get_image().has_mipmaps(), "Nearest покраска не должна генерировать мипмапы")

	CustomMapIO.set_runtime_game_mode(false)
	var tex_editor: ImageTexture = CustomMapIO.get_cached_paint_tex(b64_512, true)
	_check(tex_editor != null and tex_editor.get_width() == 512, "В редакторе/Цехе покраски даже на Картошке размер должен оставаться 512")

	# 3. TextureLib: быстрый validate и даунскейл только в игре
	var raw_rec := TextureLib.build_sticker_from_image(Image.create(512, 512, false, Image.FORMAT_RGBA8), "TestTex", "", 512)
	_check(not raw_rec.is_empty(), "build_sticker_from_image должен создать валидную запись")
	var tid: String = str(raw_rec.get("id", ""))
	var tx_dict := {tid: raw_rec.duplicate(true)}
	var v_err := TextureLib.validate(tx_dict, true)
	_check(v_err == "" and tx_dict.has(tid), "Быстрый TextureLib.validate должен пропускать валидную OBI2-запись")

	CustomMapIO.set_runtime_game_mode(true)
	var lib_tex_game: ImageTexture = TextureLib.get_image_texture_from_rec(raw_rec)
	_check(lib_tex_game != null and lib_tex_game.get_width() == 256, "TextureLib в игре на Картошке должен ужать 512 до 256")
	CustomMapIO.set_runtime_game_mode(false)
	var lib_tex_ed: ImageTexture = TextureLib.get_image_texture_from_rec(raw_rec)
	_check(lib_tex_ed != null and lib_tex_ed.get_width() == 512, "TextureLib в редакторе должен сохранять 512")

	# 4. OPT_VIS_TIERS масштабируется только для мелкого декора (< 1.5 м)
	ss.call("set_graphics_preset", SettingsServiceScript.GFX_PRESET_POTATO)
	_check(is_equal_approx(CustomMapIO.opt_vis_end(0.2), 15.0), "На Картошке (0.5x) мелкий декор < 0.25 м должен иметь дальность 15.0")
	_check(is_equal_approx(CustomMapIO.opt_vis_end(1.0), 55.0), "На Картошке (0.5x) декор < 1.5 м должен иметь дальность 55.0")
	_check(is_equal_approx(CustomMapIO.opt_vis_end(2.0), 0.0), "Крупные объекты (>= 1.5 м) не должны ограничиваться по дальности")

	# 5. OccluderInstance3D пропускается при выключенном use_occlusion_culling
	var wall_obj := {"type": "wall", "scale": [10.0, 4.0, 1.0], "color": [1.0, 1.0, 1.0, 1.0]}
	root.use_occlusion_culling = false
	var wall_no_occ := CustomMapIO.build_object(wall_obj, false, false, false, false)
	var occ_cnt_0 := 0
	for ch in wall_no_occ.get_children():
		if ch is OccluderInstance3D:
			occ_cnt_0 += 1
	_check(occ_cnt_0 == 0, "При use_occlusion_culling = false OccluderInstance3D не должен создаваться")
	wall_no_occ.free()

	root.use_occlusion_culling = true
	var wall_with_occ := CustomMapIO.build_object(wall_obj, false, false, false, false)
	var occ_cnt_1 := 0
	for ch in wall_with_occ.get_children():
		if ch is OccluderInstance3D:
			occ_cnt_1 += 1
	_check(occ_cnt_1 == 1, "При use_occlusion_culling = true OccluderInstance3D должен создаваться для крупной стены")
	wall_with_occ.free()
	root.use_occlusion_culling = false

	# 6. clear_runtime_caches очищает все кэши безопасно
	CustomMapIO.clear_runtime_caches()
	_check(CustomMapIO._paint_tex_cache.is_empty(), "clear_runtime_caches должен очищать _paint_tex_cache")
	_check(CustomMapIO._paint_img_cache.is_empty(), "clear_runtime_caches должен очищать _paint_img_cache")
	_check(TextureLib._img_tex_cache.is_empty(), "clear_runtime_caches должен очищать TextureLib._img_tex_cache")
	_check(ArenaTextureGen._tex_cache.is_empty(), "clear_runtime_caches должен очищать ArenaTextureGen._tex_cache")

	if ss.get_parent() != root:
		pass
	else:
		ss.call("set_graphics_preset", prev_preset)

	_cleanup_all()
	if _failed == 0:
		print("✅ PASS: P9 Stage 5 (loading, downscale, occluders, vis tiers, caches)")
		quit(0)
	else:
		printerr("❌ FAILED: %d checks" % _failed)
		quit(1)
