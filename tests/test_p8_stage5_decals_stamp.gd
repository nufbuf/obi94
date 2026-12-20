extends SceneTree

# ==============================================================================
# test_p8_stage5_decals_stamp.gd: Проверка Этапа 6 плана P8
#   - Переключатель режима в «Наклейки»: Штамп (∞) по умолчанию vs Живая (N/64)
#   - Единый поток: пак «FPV-арена», «Мои стикеры», фото с ПК (+сохранение в «Мои стикеры»)
#   - Скрытие кнопок тестового чекера
#   - 5 багов впекания:
#     1) modified=true только у реально изменённых объектов при мульти-покраске
#     2) немедленная дилатация (_dilate_dirty_targets) после впекания (pad_dirty == false)
#     3) авто-WRAP на гладких/цилиндрических формах при штамповке и впекании наклейки
#     4) опциональный HD-апскейл (1024 px) при впекании живой наклейки
#     5) корректный Ctrl+Z + неон в glow-маску
# ==============================================================================

const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const DecalPackLib = preload("res://scripts/maps/painter/decal_pack_lib.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")

var _cleanup_nodes: Array[Node] = []
var _cleanup_sticker_ids: Array[String] = []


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
	TextureLib.set_textures({})
	TextureLib.clear_caches()
	DecalPackLib.clear_caches()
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


func _make_obj_node(type_name: String, scale_v: Vector3, pos_v: Vector3 = Vector3.ZERO) -> Dictionary:
	var n := Node3D.new()
	n.position = pos_v
	var mi := MeshInstance3D.new()
	mi.mesh = CustomMapIO.make_mesh(type_name, scale_v)
	n.add_child(mi)
	var obj := {
		"type": type_name,
		"pos": [pos_v.x, pos_v.y, pos_v.z],
		"rot": [0.0, 0.0, 0.0],
		"scale": [scale_v.x, scale_v.y, scale_v.z],
		"color": [0.65, 0.68, 0.72, 1.0],
		"tex": 0,
	}
	_cleanup_nodes.append(n)
	return {"node": n, "obj": obj}


func _make_color_img(w: int, h: int, col: Color) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(col)
	return img


func _count_painted_pixels(im: Image) -> int:
	if im == null:
		return 0
	var cnt := 0
	for y in range(0, im.get_height(), 2):
		for x in range(0, im.get_width(), 2):
			if im.get_pixel(x, y).a > 0.05:
				cnt += 1
	return cnt


func _count_padding_pixels(td: Dictionary) -> int:
	var im := td.get("img") as Image
	var uv_mask_v = td.get("uv_mask")
	if im == null or not (uv_mask_v is PackedByteArray):
		return 0
	var mask := uv_mask_v as PackedByteArray
	var w := im.get_width()
	var h := im.get_height()
	if mask.size() != w * h:
		return 0
	var cnt := 0
	for py in range(h):
		for px in range(w):
			if mask[py * w + px] == 0 and im.get_pixel(px, py).a > 0.05:
				cnt += 1
	return cnt


func _has_button_with_tooltip(node: Node, needle: String) -> bool:
	if node is Button:
		var b := node as Button
		if b.visible and needle in b.tooltip_text:
			return true
	for ch in node.get_children():
		if _has_button_with_tooltip(ch, needle):
			return true
	return false


func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   P8 STAGE 6 VERIFICATION (STAMP MODE & 5 BAKE FIXES)")
	print("=".repeat(60))

	var host := Control.new()
	host.size = Vector2(1366.0, 768.0)
	root.add_child(host)
	_cleanup_nodes.append(host)

	# ------------------------------------------------------------------
	# Test 1: Переключатель режима, штамп из пака, неон, Ctrl+Z, сохранение в Мои стикеры, скрытие чекера
	# ------------------------------------------------------------------
	print("\n--- Test 1: Stamp default mode, neon stamp, Undo, save-to-stickers & hidden checker ---")
	var b0 := _make_obj_node("block", Vector3(2.0, 2.0, 2.0))
	var pp := PixelPainter.new()
	host.add_child(pp)
	pp.setup_multi([b0["node"]], [b0["obj"]], {"textures": {}, "objects": [b0["obj"]], "decals": []})
	_cleanup_nodes.append(pp)
	await process_frame

	if not _check(pp._decal_place_mode == pp.DECAL_PLACE_MODE.STAMP, "Default decal place mode must be STAMP"):
		return
	if not _check(not _has_button_with_tooltip(pp, "Проверочный плакат"), "Test checker poster button must be hidden from UI"):
		return

	pp._set_active_tab(pp.STUDIO_TAB.DECALS)
	pp._on_pack_sticker_clicked("fpv_arrow")
	if not _check(pp._overlay_active and not pp._decal_mode_active and pp._working_decals.is_empty(), "Pack click in STAMP mode must open GPU overlay without consuming decal slots"):
		return

	pp._overlay_neon = true
	pp._update_overlay_neon_ui()
	pp._bake_overlay()
	var td0: Dictionary = pp._targets[0]
	if not _check(pp._working_decals.is_empty() and _count_painted_pixels(td0["img"] as Image) > 10, "Baked stamp must paint pixels without adding live decal"):
		return
	if not _check(bool(td0.get("has_neon", false)) and td0.get("glow_img") is Image, "Neon stamp must populate glow_img"):
		return

	pp._do_undo()
	if not _check(_count_painted_pixels(td0["img"] as Image) == 0 and not bool(td0.get("has_neon", false)), "Undo after neon stamp must restore blank canvas and clear neon"):
		return

	# Сохранение фото в «Мои стикеры» прямо из оверлея
	var photo_im := _make_color_img(128, 128, Color(0.1, 0.75, 0.95, 1.0))
	pp._start_overlay(photo_im, 128, 128, "my_photo.png", true, "my_photo")
	var saved_rec := pp._save_current_overlay_to_stickers()
	var saved_tid := str(saved_rec.get("id", ""))
	if not saved_tid.is_empty():
		_cleanup_sticker_ids.append(saved_tid)
	if not _check(not saved_rec.is_empty() and pp._added_sticker_textures.has(saved_tid), "Save to My Stickers from overlay must create user sticker record"):
		return
	pp._cancel_overlay()

	# Переключение в режим Живая наклейка (N / 64)
	pp._set_decal_place_mode(pp.DECAL_PLACE_MODE.LIVE)
	pp._on_pack_sticker_clicked("fpv_arrow")
	if not _check(pp._decal_mode_active and pp._working_decals.size() == 1, "Pack click in LIVE mode must spawn live Decal"):
		return
	pp._delete_decal_by_id(str(pp._working_decals[0]["id"]))
	print("✅ Test 1 PASS: Mode switcher, stamp flow, neon stamp + Undo & save-to-stickers OK")

	# ------------------------------------------------------------------
	# Test 2: Баг 1 — modified=true только на реально изменённом объекте при мульти-покраске
	# ------------------------------------------------------------------
	print("\n--- Test 2: Multi-object selective modified flag (stamp & live decal bake) ---")
	var m0 := _make_obj_node("block", Vector3(1.5, 1.5, 1.5), Vector3(0.0, 0.0, 0.0))
	var m1 := _make_obj_node("block", Vector3(1.5, 1.5, 1.5), Vector3(14.0, 0.0, 0.0))
	var m2 := _make_obj_node("block", Vector3(1.5, 1.5, 1.5), Vector3(28.0, 0.0, 0.0))
	var pp_m := PixelPainter.new()
	host.add_child(pp_m)
	pp_m.setup_multi([m0["node"], m1["node"], m2["node"]], [m0["obj"], m1["obj"], m2["obj"]], {"textures": {}, "objects": [m0["obj"], m1["obj"], m2["obj"]]})
	_cleanup_nodes.append(pp_m)
	await process_frame

	pp_m._activate_target(0)
	var stamp_im := _make_color_img(128, 128, Color(0.95, 0.2, 0.2, 1.0))
	pp_m._start_stamp_from_image(stamp_im, "MultiStamp", false)
	# Ставим штамп чётко на грань первого блока (m0)
	var mi0 := pp_m._targets[0]["mesh_instance"] as MeshInstance3D
	pp_m._set_overlay_surface_point(mi0.transform.origin + Vector3(0.0, 0.0, 1.5), Vector3.BACK)
	pp_m._overlay_scale_all = 0.6
	pp_m._bake_overlay()

	if not _check(bool(pp_m._targets[0]["modified"]) == true, "Target 0 (stamped) must have modified=true"):
		return
	if not _check(bool(pp_m._targets[1]["modified"]) == false and bool(pp_m._targets[2]["modified"]) == false, "Untouched neighbors must stay modified=false"):
		return

	# То же при впекании живой наклейки
	pp_m._set_decal_place_mode(pp_m.DECAL_PLACE_MODE.LIVE)
	pp_m._activate_target(0)
	var d_live := pp_m._spawn_pack_decal("fpv_goal")
	if not _check(not d_live.is_empty(), "Failed to spawn live decal for multi-object bake check"):
		return
	pp_m._set_overlay_surface_point(mi0.transform.origin + Vector3(0.0, 0.0, 1.5), Vector3.BACK)
	pp_m._overlay_scale_all = 0.5
	pp_m._bake_active_decal_to_paint()
	if not _check(bool(pp_m._targets[1]["modified"]) == false and bool(pp_m._targets[2]["modified"]) == false, "Neighbors must stay modified=false after _bake_active_decal_to_paint"):
		return
	print("✅ Test 2 PASS: Multi-object selective modified flag verified")

	# ------------------------------------------------------------------
	# Test 3: Баги 2 и 3 — Авто-WRAP и немедленная дилатация на цилиндре
	# ------------------------------------------------------------------
	print("\n--- Test 3: Auto-WRAP and immediate UV padding dilation on cylinder ---")
	var cyl := _make_obj_node("column", Vector3(1.5, 2.0, 1.5))
	var pp_cyl := PixelPainter.new()
	host.add_child(pp_cyl)
	pp_cyl.setup_multi([cyl["node"]], [cyl["obj"]], {"textures": {}, "objects": [cyl["obj"]]})
	_cleanup_nodes.append(pp_cyl)
	await process_frame

	var wrap_im := _make_color_img(128, 128, Color(0.2, 0.9, 0.4, 1.0))
	pp_cyl._start_stamp_from_image(wrap_im, "WrapTest", false)
	if not _check(pp_cyl._overlay_mode == pp_cyl.OVERLAY_MODE.WRAP, "Smooth/cylinder shape must auto-enable WRAP mode"):
		return
	pp_cyl._set_overlay_surface_point(Vector3(0.0, 0.0, 1.5), Vector3.BACK)
	pp_cyl._overlay_scale_all = 1.4
	pp_cyl._bake_overlay()
	var td_cyl: Dictionary = pp_cyl._targets[0]
	if not _check(bool(td_cyl.get("pad_dirty", false)) == false, "_bake_overlay must immediately clear pad_dirty via _dilate_dirty_targets"):
		return
	if not _check(_count_padding_pixels(td_cyl) > 0, "Immediate dilation after bake must fill UV padding pixels on cylinder"):
		return

	# И для впекания живой наклейки на цилиндре
	pp_cyl._do_undo()
	var d_cyl := pp_cyl._spawn_pack_decal("fpv_chevron")
	if not _check(not d_cyl.is_empty(), "Failed to spawn live decal on cylinder"):
		return
	pp_cyl._set_overlay_surface_point(Vector3(0.0, 0.0, 1.5), Vector3.BACK)
	pp_cyl._overlay_scale_all = 1.2
	pp_cyl._bake_active_decal_to_paint()
	if not _check(bool(td_cyl.get("pad_dirty", false)) == false and _count_padding_pixels(td_cyl) > 0, "_bake_active_decal_to_paint on cylinder must wrap and dilate padding immediately"):
		return
	print("✅ Test 3 PASS: Auto-WRAP and immediate UV dilation verified")

	# ------------------------------------------------------------------
	# Test 4: Баги 4 и 5 — Опциональный HD-апскейл при впекании живой наклейки + Ctrl+Z + неон
	# ------------------------------------------------------------------
	print("\n--- Test 4: Optional HD 1024 upscale on live decal bake + neon + Ctrl+Z ---")
	var small_b := _make_obj_node("block", Vector3(1.0, 1.0, 1.0))
	var pp_hd := PixelPainter.new()
	host.add_child(pp_hd)
	pp_hd.setup_multi([small_b["node"]], [small_b["obj"]], {"textures": {}, "objects": [small_b["obj"]]})
	_cleanup_nodes.append(pp_hd)
	await process_frame

	var td_hd: Dictionary = pp_hd._targets[0]
	var old_w := int(td_hd["img_w"])
	if not _check(old_w <= 256, "Small cube should start <=256 px (got %d)" % old_w):
		return
	if not _check(pp_hd._decal_hd_bake == false, "_decal_hd_bake must default to false"):
		return

	var hd_decal := pp_hd._spawn_pack_decal("fpv_arrow")
	if not _check(not hd_decal.is_empty(), "Failed to spawn live decal for HD bake test"):
		return
	pp_hd._decal_neon = true
	pp_hd._decal_hd_bake = true
	pp_hd._sync_overlay_behavior_toggles()
	pp_hd._bake_active_decal_to_paint()

	if not _check(int(td_hd["paint_max_dim"]) == 1024 and int(td_hd["img_w"]) > old_w, "HD live decal bake must upgrade canvas to 1024 px"):
		return
	if not _check(bool(td_hd.get("has_neon", false)) and _count_painted_pixels(td_hd["img"] as Image) > 10, "HD live decal bake must paint pixels and neon glow"):
		return

	pp_hd._do_undo()
	if not _check(_count_painted_pixels(td_hd["img"] as Image) == 0 and not bool(td_hd.get("has_neon", false)), "Ctrl+Z after HD neon decal bake must restore empty canvas and clear neon"):
		return
	print("✅ Test 4 PASS: Optional HD decal bake + neon + Undo verified")

	print("\n" + "=".repeat(60))
	print("✅ ALL P8 STAGE 6 STAMP & DECAL TESTS PASSED!")
	print("=".repeat(60))
	_cleanup()
	quit(0)
